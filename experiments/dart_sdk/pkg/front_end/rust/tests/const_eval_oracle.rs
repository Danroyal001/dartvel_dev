// The constant evaluator's oracle (not a mirrored file; see ../README.md).
#![allow(non_snake_case)]
//
// For every program of the corpus, upstream's front end (this checkout's
// source, on the Dart VM in $DART) compiles it with oracle/capture.dart,
// which writes the component exactly as constant evaluation gets it (the
// unevaluated constant expressions) and as it leaves it; then
// oracle/evaluate.dart runs upstream's `constants.transformLibraries` on
// the first, read back from its bytes, writing the reference output and
// every message reported. The port then gets the same bytes and must
// either write the reference output byte for byte, or decline (the caller
// keeps Dart's answer). It may never answer differently, and it must
// decline wherever upstream reports a message.
//
// The corpus:
//   - upstream's constant-evaluation test suite: the data files of
//     pkg/front_end/test/id_tests/constant_test.dart
//     (pkg/_fe_analyzer_shared/test/constants/data), and every test case of
//     pkg/front_end/testcases whose path names `const`;
//   - the programs of the kernel oracle's corpus
//     (pkg/kernel/rust/tests/kernel_corpus);
//   - CONST_EVAL_EXTRA: more `<entry.dart>` paths, one per line, or
//     `captured:<prefix>` for a component captured beforehand (the VM
//     platform with oracle/capture_platform.dart, the Dartvel CLI with
//     capture.dart and its package config): its <prefix>.pre.dill,
//     .inproc.dill and .libs are copied in instead of compiled.
//
// Environment: DART (the VM), ORACLE_PACKAGES (a package config naming
// this checkout's kernel, front_end, vm and _fe_analyzer_shared),
// CONST_EVAL_PLATFORM (vm_platform.dill built from this checkout),
// CONST_EVAL_WORK (scratch; each chunk's files are deleted once compared),
// CONST_EVAL_ALL (optional: every test case, not only those naming const),
// CONST_EVAL_LIMIT (optional: only the first N programs), CONST_EVAL_SDK
// (optional: the upstream checkout the corpus is read from, when this
// crate sits in a tree without it).

use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant};

use front_end::kernel::constant_evaluator::{CapturedLibraries, transformComponentBytes};

fn sdkRoot() -> PathBuf {
    if let Ok(root) = std::env::var("CONST_EVAL_SDK") {
        return PathBuf::from(root);
    }
    Path::new(env!("CARGO_MANIFEST_DIR")).join("../../..").canonicalize().unwrap()
}

fn env(name: &str) -> String {
    std::env::var(name).unwrap_or_else(|_| panic!("set {name} (see the top of this file)"))
}

fn dartFiles(dir: &Path, out: &mut Vec<PathBuf>, filter: &dyn Fn(&Path) -> bool) {
    let mut entries: Vec<PathBuf> = fs::read_dir(dir).unwrap_or_else(|e| panic!("{}: {e}", dir.display())).map(|e| e.unwrap().path()).collect();
    entries.sort();
    for p in entries {
        if p.is_dir() {
            dartFiles(&p, out, filter);
        } else if p.extension().is_some_and(|x| x == "dart") && filter(&p) {
            out.push(p);
        }
    }
}

/// A `captured:<prefix>` entry of CONST_EVAL_EXTRA.
fn preCaptured(program: &Path) -> Option<&str> {
    program.to_str()?.strip_prefix("captured:")
}

fn corpus() -> Vec<PathBuf> {
    let root = sdkRoot();
    let mut programs = Vec::new();
    dartFiles(&root.join("pkg/_fe_analyzer_shared/test/constants/data"), &mut programs, &|_| true);
    let testcases = root.join("pkg/front_end/testcases");
    dartFiles(&testcases, &mut programs, &|p| {
        let text = p.strip_prefix(&testcases).unwrap().to_string_lossy();
        let all = std::env::var("CONST_EVAL_ALL").is_ok();
        (all || text.contains("const")) && !text.starts_with("incremental/") && !text.starts_with("expression/")
    });
    let kernelCorpus = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../kernel/rust/tests/kernel_corpus");
    if kernelCorpus.read_dir().map(|mut d| d.next().is_some()).unwrap_or(false) {
        dartFiles(&kernelCorpus, &mut programs, &|_| true);
    }
    if let Ok(extra) = std::env::var("CONST_EVAL_EXTRA") {
        for line in fs::read_to_string(extra).unwrap().lines().filter(|l| !l.is_empty()) {
            programs.push(PathBuf::from(line));
        }
    }
    if let Ok(limit) = std::env::var("CONST_EVAL_LIMIT") {
        programs.truncate(limit.parse().unwrap());
    }
    programs
}

#[derive(Default)]
struct Tally {
    identical: usize,
    declined: usize,
    differ: usize,
    notCaptured: usize,
    upstreamRefused: usize,
    unfaithful: usize,
    withMessages: usize,
    rustTime: Duration,
}

#[test]
fn constant_evaluation_matches_upstream() {
    let dart = env("DART");
    let packages = env("ORACLE_PACKAGES");
    let platform = env("CONST_EVAL_PLATFORM");
    let work = PathBuf::from(env("CONST_EVAL_WORK"));
    fs::create_dir_all(&work).unwrap();
    let oracle = Path::new(env!("CARGO_MANIFEST_DIR")).join("oracle");
    let programs = corpus();
    let mut report = fs::File::create(work.join("report.txt")).unwrap();
    let mut tally = Tally::default();
    let mut reasons: std::collections::BTreeMap<String, usize> = Default::default();
    for (chunkIndex, chunk) in programs.chunks(20).enumerate() {
        let names: Vec<String> = (0..chunk.len()).map(|i| work.join(format!("c{chunkIndex}_{i}")).to_string_lossy().into_owned()).collect();
        let captureList = work.join("capture.list");
        let evaluateList = work.join("evaluate.list");
        fs::write(&captureList, chunk.iter().zip(&names).filter(|(p, _)| preCaptured(p).is_none()).map(|(p, n)| format!("{} {n}\n", p.display())).collect::<String>()).unwrap();
        fs::write(&evaluateList, names.iter().map(|n| format!("{n} {n}.post\n")).collect::<String>()).unwrap();
        for (program, name) in chunk.iter().zip(&names) {
            if let Some(prefix) = preCaptured(program) {
                for suffix in [".pre.dill", ".inproc.dill", ".libs"] {
                    fs::copy(format!("{prefix}{suffix}"), format!("{name}{suffix}")).unwrap_or_else(|e| panic!("{prefix}{suffix}: {e}"));
                }
            }
        }
        let status = Command::new(&dart)
            .arg(format!("--packages={packages}"))
            .arg(oracle.join("capture.dart"))
            .arg(&platform)
            .arg("--batch")
            .arg(&captureList)
            .stderr(fs::File::create(work.join("capture.log")).unwrap())
            .status()
            .unwrap();
        assert!(status.success(), "capture.dart failed (see capture.log)");
        let status = Command::new(&dart)
            .arg(format!("--packages={packages}"))
            .arg(oracle.join("evaluate.dart"))
            .arg("--batch")
            .arg(&evaluateList)
            .status()
            .unwrap();
        assert!(status.success(), "evaluate.dart failed");
        for (program, name) in chunk.iter().zip(&names) {
            let pre = format!("{name}.pre.dill");
            let outcome: String = if !Path::new(&pre).exists() || !Path::new(&format!("{name}.libs")).exists() {
                tally.notCaptured += 1;
                "not captured (upstream ran no constant evaluation)".into()
            } else if Path::new(&format!("{name}.post.refused")).exists() {
                tally.upstreamRefused += 1;
                let why = fs::read_to_string(format!("{name}.post.refused")).unwrap();
                format!("upstream cannot read its own pre-evaluation kernel: {}", why.lines().next().unwrap_or(""))
            } else {
                let reference = fs::read(format!("{name}.post.dill")).unwrap();
                let inProcess = fs::read(format!("{name}.inproc.dill")).unwrap();
                let diags = fs::read_to_string(format!("{name}.post.diags")).unwrap();
                if reference != inProcess {
                    tally.unfaithful += 1;
                }
                if !diags.is_empty() {
                    tally.withMessages += 1;
                }
                let bytes = fs::read(&pre).unwrap();
                let libraries = CapturedLibraries::parse(&fs::read_to_string(format!("{name}.libs")).unwrap());
                let started = Instant::now();
                let result = std::thread::Builder::new()
                    .stack_size(512 << 20)
                    .spawn(move || transformComponentBytes(&bytes, &libraries))
                    .unwrap()
                    .join()
                    .unwrap();
                tally.rustTime += started.elapsed();
                match result {
                    Ok(bytes) if !diags.is_empty() => {
                        tally.differ += 1;
                        let _ = bytes;
                        format!("DIFFERS: upstream reports messages and the port answered:\n{diags}")
                    }
                    Ok(bytes) if bytes == reference => {
                        tally.identical += 1;
                        "identical".into()
                    }
                    Ok(bytes) => {
                        tally.differ += 1;
                        let at = bytes.iter().zip(&reference).position(|(a, b)| a != b).unwrap_or(bytes.len().min(reference.len()));
                        fs::write(format!("{name}.rust.dill"), &bytes).unwrap();
                        format!("DIFFERS at byte {at} ({} against {} bytes; kept {name}.rust.dill)", bytes.len(), reference.len())
                    }
                    Err(declined) => {
                        tally.declined += 1;
                        let reason = declined.0.split(':').take(2).collect::<Vec<_>>().join(":");
                        *reasons.entry(reason).or_default() += 1;
                        format!("declined: {}", declined.0)
                    }
                }
            };
            writeln!(report, "{}: {outcome}", program.display()).unwrap();
            if !outcome.starts_with("DIFFERS") {
                for suffix in [".pre.dill", ".inproc.dill", ".post.dill", ".post.diags", ".libs", ".post.refused"] {
                    let _ = fs::remove_file(format!("{name}{suffix}"));
                }
            }
        }
    }
    let summary = format!(
        "constant evaluation oracle: {} programs: {} identical, {} declined, {} differ; {} not captured, {} that upstream cannot read back; \
         {} with messages; {} where the in-process result differs from evaluate.dart's; port time {:.2?}",
        programs.len(),
        tally.identical,
        tally.declined,
        tally.differ,
        tally.notCaptured,
        tally.upstreamRefused,
        tally.withMessages,
        tally.unfaithful,
        tally.rustTime
    );
    writeln!(report, "\n{summary}").unwrap();
    for (reason, count) in &reasons {
        writeln!(report, "  declined {count}: {reason}").unwrap();
    }
    println!("{summary} (report: {})", work.join("report.txt").display());
    assert_eq!(tally.differ, 0, "the port answered differently from upstream (see the report)");
}
