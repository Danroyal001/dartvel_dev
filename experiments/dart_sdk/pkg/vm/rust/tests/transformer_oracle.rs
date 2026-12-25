// Differential test of the TFA transformer port against upstream (not a
// mirrored file; see ../README.md).
//
// tool/ci/tfa_transformer_oracle.dart runs upstream's type-flow stage step
// by step on each component and writes one directory per component
// (input.dill, c0.dill, analysis.dill, c1.dill, stock.dill, final.dill).
// For every such directory under TFA_TRANSFORMER_ORACLE this test runs the
// port's steps (src/bin/tfa_transformer.rs) and compares the bytes:
//
//   keys   analysis.dill -> the dump read, keys put back, dump dropped
//          == c0.dill (upstream's analysis results reach the port whole,
//          and the key carrier leaves the tree as it was)
//   c0     input.dill -> CleanupAnnotations + MoveFieldInitializers
//          == c0.dill
//
// The tree shaker (c1) and the rest of the stage (final) are not ported
// yet; their counts are printed as not run.
#![allow(non_snake_case)]

use std::path::PathBuf;
use std::process::Command;

fn compare(step: &str, input: &PathBuf, expected: &PathBuf, out: &PathBuf) -> Result<(), String> {
    let status = Command::new(env!("CARGO_BIN_EXE_tfa_transformer"))
        .arg(step)
        .arg(input)
        .arg(out)
        .status()
        .map_err(|e| e.to_string())?;
    if !status.success() {
        return Err(format!("{step} failed on {}", input.display()));
    }
    let a = std::fs::read(out).map_err(|e| e.to_string())?;
    let b = std::fs::read(expected).map_err(|e| e.to_string())?;
    if a == b {
        return Ok(());
    }
    let first = a.iter().zip(b.iter()).position(|(x, y)| x != y).unwrap_or(a.len().min(b.len()));
    Err(format!("{step} differs on {}: {} vs {} bytes, first difference at {first}", input.display(), a.len(), b.len()))
}

#[test]
fn transformer_oracle() {
    let root = PathBuf::from(std::env::var("TFA_TRANSFORMER_ORACLE").expect("TFA_TRANSFORMER_ORACLE is not set"));
    let mut dirs: Vec<PathBuf> = std::fs::read_dir(&root)
        .unwrap()
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.join("analysis.dill").exists() && p.join("c0.dill").exists())
        .collect();
    dirs.sort();
    assert!(!dirs.is_empty(), "no oracle directories under {}", root.display());
    let work = std::env::temp_dir().join(format!("tfa-transformer-oracle-{}", std::process::id()));
    std::fs::create_dir_all(&work).unwrap();
    let mut failures = Vec::new();
    let (mut keysSame, mut c0Same) = (0, 0);
    for dir in &dirs {
        let name = dir.file_name().unwrap().to_string_lossy().into_owned();
        match compare("keys", &dir.join("analysis.dill"), &dir.join("c0.dill"), &work.join(format!("{name}-keys.dill"))) {
            Ok(()) => keysSame += 1,
            Err(e) => failures.push(e),
        }
        match compare("c0", &dir.join("input.dill"), &dir.join("c0.dill"), &work.join(format!("{name}-c0.dill"))) {
            Ok(()) => c0Same += 1,
            Err(e) => failures.push(e),
        }
    }
    let _ = std::fs::remove_dir_all(&work);
    eprintln!(
        "transformer oracle: {} components; keys {keysSame}/{n} identical, c0 {c0Same}/{n} identical; c1 and final not ported",
        dirs.len(),
        n = dirs.len()
    );
    assert!(failures.is_empty(), "{}", failures.join("\n"));
}
