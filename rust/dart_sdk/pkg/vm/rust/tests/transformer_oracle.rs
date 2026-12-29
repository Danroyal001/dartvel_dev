// Differential test of the TFA transformer port against upstream (not a
// mirrored file; see ../README.md).
//
// tool/ci/tfa_transformer_oracle.dart runs upstream's type-flow stage step
// by step on each component and writes one directory per component
// (input.dill, c0.dill, analysis.dill, c1.dill, stock.dill, final.dill; any
// of them may be gzipped, `<name>.dill.gz`). For every such directory under
// TFA_TRANSFORMER_ORACLE this test runs the port's steps
// (src/bin/tfa_transformer.rs) and compares the bytes:
//
//   keys   analysis.dill -> the dump read, keys put back, dump dropped
//          == c0.dill (upstream's analysis results reach the port whole,
//          and the key carrier leaves the tree as it was)
//   c0     input.dill -> CleanupAnnotations + MoveFieldInitializers
//          == c0.dill
//   c1     analysis.dill -> the tree shaker, fed upstream's analysis
//          results, keys put back == c1.dill (run where c1.dill exists)
//
// `stage` runs the whole stage on the port alone and must equal
// stock.dill, or decline (the CLI then runs Dart's); `TFA_FINAL=off`
// skips it.
//
// Each step runs in its own process with a time limit
// (TFA_ORACLE_TIMEOUT seconds, default 900): a step that hangs fails its
// case instead of the whole run.
#![allow(non_snake_case)]

use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

/// [dir]/[name].dill, or its gzipped copy unpacked into [work].
fn oracleFile(dir: &Path, name: &str, work: &Path) -> Option<PathBuf> {
    let plain = dir.join(format!("{name}.dill"));
    if plain.exists() {
        return Some(plain);
    }
    let gz = dir.join(format!("{name}.dill.gz"));
    if !gz.exists() {
        return None;
    }
    let out = work.join(format!("{}-{name}.dill", dir.file_name().unwrap().to_string_lossy()));
    let file = std::fs::File::create(&out).ok()?;
    let status = Command::new("gzip").arg("-dc").arg(&gz).stdout(file).status().ok()?;
    status.success().then_some(out)
}

fn timeout() -> Duration {
    let seconds = std::env::var("TFA_ORACLE_TIMEOUT").ok().and_then(|s| s.parse().ok()).unwrap_or(900);
    Duration::from_secs(seconds)
}

/// Runs the port's [step] on [input] with a time limit; its stderr is kept
/// for the failure message.
fn runStep(step: &str, input: &Path, out: &Path) -> Result<(), String> {
    let errPath = out.with_extension("stderr");
    let errFile = std::fs::File::create(&errPath).map_err(|e| e.to_string())?;
    let mut child = Command::new(env!("CARGO_BIN_EXE_tfa_transformer"))
        .arg(step)
        .arg(input)
        .arg(out)
        .stdout(Stdio::null())
        .stderr(errFile)
        .spawn()
        .map_err(|e| e.to_string())?;
    let limit = timeout();
    let start = Instant::now();
    let status = loop {
        if let Some(status) = child.try_wait().map_err(|e| e.to_string())? {
            break status;
        }
        if start.elapsed() > limit {
            let _ = child.kill();
            let _ = child.wait();
            return Err(format!("{step} timed out after {}s on {}", limit.as_secs(), input.display()));
        }
        std::thread::sleep(Duration::from_millis(50));
    };
    let stderr = std::fs::read_to_string(&errPath).unwrap_or_default();
    let _ = std::fs::remove_file(&errPath);
    if !status.success() {
        let tail: Vec<&str> = stderr.lines().rev().take(5).collect();
        return Err(format!("{step} failed on {}: {}", input.display(), tail.into_iter().rev().collect::<Vec<_>>().join(" | ")));
    }
    Ok(())
}

fn compare(step: &str, input: &Path, expected: &Path, out: &Path) -> Result<(), String> {
    runStep(step, input, out)?;
    let a = std::fs::read(out).map_err(|e| e.to_string())?;
    let b = std::fs::read(expected).map_err(|e| e.to_string())?;
    let _ = std::fs::remove_file(out);
    if a == b {
        return Ok(());
    }
    let first = a.iter().zip(b.iter()).position(|(x, y)| x != y).unwrap_or(a.len().min(b.len()));
    Err(format!("{step} differs on {}: {} vs {} bytes, first difference at {first}", input.display(), a.len(), b.len()))
}

#[test]
fn transformer_oracle() {
    let root = PathBuf::from(std::env::var("TFA_TRANSFORMER_ORACLE").expect("TFA_TRANSFORMER_ORACLE is not set"));
    let has = |p: &Path, name: &str| p.join(format!("{name}.dill")).exists() || p.join(format!("{name}.dill.gz")).exists();
    let mut dirs: Vec<PathBuf> = std::fs::read_dir(&root)
        .unwrap()
        .flatten()
        .map(|e| e.path())
        .filter(|p| has(p, "analysis") && has(p, "c0"))
        .collect();
    dirs.sort();
    if let Ok(only) = std::env::var("TFA_ORACLE_ONLY") {
        dirs.retain(|d| d.file_name().unwrap().to_string_lossy().contains(only.as_str()));
    }
    assert!(!dirs.is_empty(), "no oracle directories under {}", root.display());
    let work = std::env::temp_dir().join(format!("tfa-transformer-oracle-{}", std::process::id()));
    std::fs::create_dir_all(&work).unwrap();
    let mut failures = Vec::new();
    let (mut keysSame, mut c0Same, mut c1Same, mut c1Run, mut stageSame, mut stageRun) = (0, 0, 0, 0, 0, 0);
    let (mut finalSame, mut finalDeclined, mut finalRun) = (0, 0, 0);
    let mut declines: Vec<String> = Vec::new();
    for dir in &dirs {
        let name = dir.file_name().unwrap().to_string_lossy().into_owned();
        let analysis = oracleFile(dir, "analysis", &work).unwrap();
        let c0 = oracleFile(dir, "c0", &work).unwrap();
        match compare("keys", &analysis, &c0, &work.join(format!("{name}-keys.out"))) {
            Ok(()) => keysSame += 1,
            Err(e) => failures.push(e),
        }
        if let Some(input) = oracleFile(dir, "input", &work) {
            match compare("c0", &input, &c0, &work.join(format!("{name}-c0.out"))) {
                Ok(()) => c0Same += 1,
                Err(e) => failures.push(e),
            }
            if std::env::var("TFA_STAGE").as_deref() != Ok("off") {
                if let Some(c1) = oracleFile(dir, "c1", &work) {
                    stageRun += 1;
                    match compare("stage-c1", &input, &c1, &work.join(format!("{name}-stage.out"))) {
                        Ok(()) => stageSame += 1,
                        Err(e) => {
                            eprintln!("{e}");
                            failures.push(e)
                        }
                    }
                }
            }
            if std::env::var("TFA_FINAL").as_deref() != Ok("off") {
                if let Some(stock) = oracleFile(dir, "stock", &work) {
                    finalRun += 1;
                    match compare("stage", &input, &stock, &work.join(format!("{name}-final.out"))) {
                        Ok(()) => finalSame += 1,
                        // A decline is the port handing the component back to Dart.
                        Err(e) if e.contains("declined: ") => {
                            finalDeclined += 1;
                            declines.push(format!("{name}: {}", e.rsplit("declined: ").next().unwrap_or("")));
                        }
                        Err(e) => {
                            eprintln!("{e}");
                            failures.push(e)
                        }
                    }
                    let _ = std::fs::remove_file(work.join(format!("{name}-stock.dill")));
                }
            }
            let _ = std::fs::remove_file(work.join(format!("{name}-input.dill")));
        }
        if let Some(c1) = oracleFile(dir, "c1", &work) {
            c1Run += 1;
            match compare("c1", &analysis, &c1, &work.join(format!("{name}-c1.out"))) {
                Ok(()) => c1Same += 1,
                Err(e) => {
                    eprintln!("{e}");
                    failures.push(e)
                }
            }
            let _ = std::fs::remove_file(work.join(format!("{name}-c1.dill")));
        }
        let _ = std::fs::remove_file(work.join(format!("{name}-analysis.dill")));
        let _ = std::fs::remove_file(work.join(format!("{name}-c0.dill")));
    }
    let _ = std::fs::remove_dir_all(&work);
    let n = dirs.len();
    eprintln!(
        "transformer oracle: {n} components; keys {keysSame}/{n} identical, c0 {c0Same}/{n} identical, \
         c1 {c1Same}/{c1Run} identical; stage-c1 (the port alone from input) {stageSame}/{stageRun} identical; \
         whole stage (input to final, vs stock) {finalSame}/{finalRun} identical, {finalDeclined} declined to Dart"
    );
    for d in &declines {
        eprintln!("declined {d}");
    }
    assert!(failures.is_empty(), "{}", failures.join("\n"));
}
