// Not an upstream file: the differential test of the Rust ports of
// flutter/impeller/tessellator and the stroke and fill path geometry of
// flutter/impeller/entity/geometry against the upstream C++.
//
// Builds oracle/tessellation_dump.cc against upstream's tessellator.cc,
// path_tessellator.cc, stroke_path_geometry.cc, fill_path_geometry.cc, the
// geometry library and fml's logging, with clang++ and libc++ as the engine
// is built (the stand-in headers in oracle/shim come first on the include
// path), runs it and the port's tessellation_dump over the same seeds, and
// fails unless the outputs are byte-identical: every float as its bit
// pattern, every vertex and index buffer as its bytes.
//
//   TESSELLATION_ORACLE_ENGINE_SRC  upstream engine/src (default: this checkout)
//   TESSELLATION_ORACLE_CXX         compiler (default clang++)
//   TESSELLATION_ORACLE_SEED_BASE   first seed (default 1)
//   TESSELLATION_ORACLE_SEEDS       seeds per suite (default 8)
//   TESSELLATION_ORACLE_CASES       cases per seed (default 300)
//   TESSELLATION_ORACLE_SUITES      comma-separated subset of the suites
//   TESSELLATION_ORACLE_WORK        scratch directory (default <target>/tessellation_oracle)
//
// Compared in release builds only (`cargo test --release`), against a C++
// build with -DNDEBUG, as the geometry oracle is: the inputs include ones
// upstream's FML_DCHECKs reject.

use std::path::{Path, PathBuf};
use std::process::Command;

/// Upstream sources the oracle links, relative to engine/src. The geometry
/// sources are every non-test .cc of impeller/geometry.
const UPSTREAM_SOURCES: &[&str] = &[
    "flutter/fml/logging.cc",
    "flutter/fml/log_settings.cc",
    "flutter/fml/log_settings_state.cc",
    "flutter/impeller/tessellator/tessellator.cc",
    "flutter/impeller/tessellator/path_tessellator.cc",
    "flutter/impeller/entity/geometry/stroke_path_geometry.cc",
    "flutter/impeller/entity/geometry/fill_path_geometry.cc",
];

const SUITES: &[&str] = &["fill", "circles", "stroke", "fillgeom"];

/// The engine's linux-x64 floating-point flags (see the geometry oracle):
/// SSE2 without FMA, so nothing is fused, no -ffast-math, -O2; -fwrapv for
/// the signed overflow upstream leaves undefined.
const FP_FLAGS: &[&str] = &["-std=c++20", "-O2", "-march=x86-64", "-ffp-contract=on", "-fwrapv"];

fn crate_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
}

fn engine_src() -> PathBuf {
    match std::env::var("TESSELLATION_ORACLE_ENGINE_SRC") {
        Ok(dir) => PathBuf::from(dir),
        // CARGO_MANIFEST_DIR is engine/src/flutter/impeller/entity/geometry/rust.
        Err(_) => crate_dir().join("../../../../..").canonicalize().unwrap(),
    }
}

fn env_or(name: &str, default: &str) -> String {
    std::env::var(name).unwrap_or_else(|_| default.to_string())
}

fn work_dir() -> PathBuf {
    let dir = match std::env::var("TESSELLATION_ORACLE_WORK") {
        Ok(d) => PathBuf::from(d),
        Err(_) => {
            let exe = std::env::current_exe().unwrap();
            exe.parent().unwrap().parent().unwrap().parent().unwrap().join("tessellation_oracle")
        }
    };
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

fn files_in(dir: &Path, extension: &str) -> Vec<PathBuf> {
    let mut out: Vec<PathBuf> = std::fs::read_dir(dir)
        .unwrap_or_else(|e| panic!("{}: {e} (is the upstream source there?)", dir.display()))
        .map(|entry| entry.unwrap().path())
        .filter(|path| path.extension().is_some_and(|e| e == extension))
        .collect();
    out.sort();
    out
}

fn all_sources(src: &Path) -> Vec<String> {
    let mut sources: Vec<String> = UPSTREAM_SOURCES.iter().map(|s| s.to_string()).collect();
    for path in files_in(&src.join("flutter/impeller/geometry"), "cc") {
        let name = path.file_name().unwrap().to_str().unwrap().to_string();
        if !name.contains("unittests") && !name.contains("benchmarks") {
            sources.push(format!("flutter/impeller/geometry/{name}"));
        }
    }
    sources
}

/// Builds the C++ oracle unless an up-to-date binary is already there.
fn build_oracle() -> PathBuf {
    let src = engine_src();
    let cxx = env_or("TESSELLATION_ORACLE_CXX", "clang++");
    let out = work_dir().join("tessellation_dump_cxx");
    let driver = crate_dir().join("oracle/tessellation_dump.cc");
    let shim = crate_dir().join("oracle/shim");
    let sources = all_sources(&src);

    let mut inputs: Vec<PathBuf> = vec![driver.clone(), crate_dir().join("tests/oracle.rs")];
    inputs.extend(sources.iter().map(|s| src.join(s)));
    for dir in ["flutter/impeller/geometry", "flutter/impeller/tessellator", "flutter/impeller/entity/geometry"] {
        inputs.extend(files_in(&src.join(dir), "h"));
    }
    let mut shim_dirs = vec![shim.clone()];
    while let Some(dir) = shim_dirs.pop() {
        for entry in std::fs::read_dir(&dir).unwrap() {
            let path = entry.unwrap().path();
            if path.is_dir() {
                shim_dirs.push(path);
            } else {
                inputs.push(path);
            }
        }
    }
    let newest_input = inputs.iter().map(|p| std::fs::metadata(p).and_then(|m| m.modified()).unwrap()).max().unwrap();
    if let Ok(built) = std::fs::metadata(&out).and_then(|m| m.modified()) {
        if built >= newest_input {
            return out;
        }
    }

    // From engine/src, as the engine builds; the shim first, then both roots
    // upstream includes from ("impeller/…" and "flutter/impeller/…").
    let mut cmd = Command::new(&cxx);
    cmd.current_dir(&src);
    cmd.args(FP_FLAGS).arg("-w").arg("-DNDEBUG").arg("-stdlib=libc++");
    cmd.arg("-I").arg(&shim).arg("-I").arg(".").arg("-I").arg("flutter");
    cmd.arg("-o").arg(&out).arg(&driver).args(&sources).arg("-lm");
    let status = cmd.status().unwrap_or_else(|e| panic!("cannot run {cxx}: {e}"));
    assert!(status.success(), "building the C++ oracle with {cxx} failed");
    out
}

fn run(bin: &Path, args: &[&str]) -> Vec<u8> {
    let out = Command::new(bin).args(args).output().unwrap();
    assert!(
        out.status.success(),
        "{} {:?} failed ({}): {}",
        bin.display(),
        args,
        out.status,
        String::from_utf8_lossy(&out.stderr)
    );
    out.stdout
}

fn first_difference(a: &[u8], b: &[u8]) -> String {
    let a = String::from_utf8_lossy(a);
    let b = String::from_utf8_lossy(b);
    let (mut al, mut bl) = (a.lines(), b.lines());
    let mut n = 1;
    let clip = |s: Option<&str>| s.map(|s| s.chars().take(400).collect::<String>());
    loop {
        match (al.next(), bl.next()) {
            (Some(x), Some(y)) if x == y => n += 1,
            (x, y) => return format!("line {n}:\n  c++:  {:?}\n  rust: {:?}", clip(x), clip(y)),
        }
    }
}

#[test]
fn oracle_matches_upstream() {
    if cfg!(debug_assertions) {
        eprintln!("oracle: compared in release builds only (cargo test --release)");
        return;
    }
    let oracle = build_oracle();
    let port = PathBuf::from(env!("CARGO_BIN_EXE_tessellation_dump"));
    let base: u64 = env_or("TESSELLATION_ORACLE_SEED_BASE", "1").parse().unwrap();
    let seeds: u64 = env_or("TESSELLATION_ORACLE_SEEDS", "8").parse().unwrap();
    let cases = env_or("TESSELLATION_ORACLE_CASES", "300");
    let only = env_or("TESSELLATION_ORACLE_SUITES", "");
    let mut failures = Vec::new();
    let mut compared = 0usize;
    for suite in SUITES.iter().filter(|s| only.is_empty() || only.split(',').any(|o| o == **s)) {
        for seed in base..base + seeds {
            let seed = seed.to_string();
            let args = [*suite, seed.as_str(), cases.as_str()];
            let expected = run(&oracle, &args);
            let actual = run(&port, &args);
            assert!(!expected.is_empty(), "{suite} printed nothing");
            compared += expected.len();
            if expected != actual {
                failures.push(format!("{suite} seed {seed}: {}", first_difference(&expected, &actual)));
            }
        }
    }
    assert!(failures.is_empty(), "{} runs differ:\n{}", failures.len(), failures.join("\n"));
    eprintln!("oracle: {compared} bytes identical");
}
