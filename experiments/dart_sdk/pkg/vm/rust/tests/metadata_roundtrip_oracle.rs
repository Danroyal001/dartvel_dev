// Differential test of the kernel writer's metadata against upstream (not a
// mirrored file; see ../README.md).
//
// For every component in the corpus, upstream's BinaryBuilderWithMetadata
// reads it into a component holding every VM metadata repository and its
// BinaryPrinter writes it (oracle/metadata_roundtrip.dart); the Rust port
// does the same (src/bin/metadata_roundtrip.rs). The outputs must be
// identical byte for byte, metadata section included.
//
// Environment:
//   DART             a Dart that runs this checkout's pkg/vm (3.15.0-dev).
//   ORACLE_PACKAGES  a package config resolving `kernel`, `vm` and their
//                    dependencies to this checkout's upstream sources.
//   KERNEL_CORPUS    `.dill` files and directories of them, separated by `:`.
//   KERNEL_WORK      scratch directory (default: target/metadata_oracle).
#![allow(non_snake_case)]

use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant};

const TIME_LIMIT: Duration = Duration::from_secs(1800);

fn crate_root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).to_path_buf()
}

fn required(name: &str) -> String {
    std::env::var(name).unwrap_or_else(|_| panic!("{name} is not set (see the top of this file)"))
}

fn run(command: &mut Command) {
    let description = format!("{command:?}");
    let mut child = command.spawn().unwrap_or_else(|e| panic!("cannot run {description}: {e}"));
    let deadline = Instant::now() + TIME_LIMIT;
    loop {
        if let Some(status) = child.try_wait().unwrap() {
            assert!(status.success(), "{description} failed: {status}");
            return;
        }
        if Instant::now() > deadline {
            let _ = child.kill();
            panic!("{description} exceeded {TIME_LIMIT:?}");
        }
        std::thread::sleep(Duration::from_millis(50));
    }
}

fn corpus() -> Vec<PathBuf> {
    let mut files = Vec::new();
    for root in required("KERNEL_CORPUS").split(':').filter(|r| !r.is_empty()) {
        let root = PathBuf::from(root);
        if root.is_dir() {
            let mut found: Vec<PathBuf> = fs::read_dir(&root)
                .unwrap()
                .flatten()
                .map(|e| e.path())
                .filter(|p| p.extension().is_some_and(|e| e == "dill"))
                .collect();
            found.sort();
            files.extend(found);
        } else {
            files.push(root);
        }
    }
    assert!(!files.is_empty(), "the kernel corpus is empty");
    files
}

#[test]
fn metadata_round_trips_are_identical_to_upstream() {
    let work = std::env::var("KERNEL_WORK")
        .map(PathBuf::from)
        .unwrap_or_else(|_| crate_root().join("../../../target/metadata_oracle"));
    let _ = fs::remove_dir_all(&work);
    fs::create_dir_all(work.join("dart")).unwrap();
    fs::create_dir_all(work.join("rust")).unwrap();
    let files = corpus();
    let mut dart_args = Vec::new();
    let mut rust_args = Vec::new();
    for (i, file) in files.iter().enumerate() {
        let name = format!("{i:04}-{}", file.file_name().unwrap().to_string_lossy());
        dart_args.push(file.clone());
        dart_args.push(work.join("dart").join(&name));
        rust_args.push(file.clone());
        rust_args.push(work.join("rust").join(&name));
    }
    run(Command::new(required("DART"))
        .arg(format!("--packages={}", required("ORACLE_PACKAGES")))
        .arg(crate_root().join("oracle/metadata_roundtrip.dart"))
        .args(&dart_args));
    // One process per file: a refusal names its file.
    let mut differences = Vec::new();
    let mut withMetadata = 0;
    for (dart_pair, rust_pair) in dart_args.chunks(2).zip(rust_args.chunks(2)) {
        let expected = fs::read(&dart_pair[1]).unwrap();
        let output = Command::new(env!("CARGO_BIN_EXE_metadata_roundtrip")).args(rust_pair).output().unwrap();
        if !output.status.success() {
            differences.push(format!(
                "{}: the port refused it: {}",
                rust_pair[0].display(),
                String::from_utf8_lossy(&output.stderr).trim()
            ));
            continue;
        }
        let actual = fs::read(&rust_pair[1]).unwrap();
        // A metadata section that is not empty ends with a count above 0.
        if hasMetadata(&expected) {
            withMetadata += 1;
        }
        if expected != actual {
            let first = expected.iter().zip(&actual).position(|(a, b)| a != b).unwrap_or(expected.len().min(actual.len()));
            differences.push(format!(
                "{}: {} bytes upstream, {} in Rust, first difference at byte {first}",
                dart_pair[0].display(),
                expected.len(),
                actual.len()
            ));
        } else {
            fs::remove_file(&dart_pair[1]).unwrap();
            fs::remove_file(&rust_pair[1]).unwrap();
        }
    }
    println!(
        "metadata round trip: {} of {} components identical ({} with metadata)",
        files.len() - differences.len(),
        files.len(),
        withMetadata
    );
    assert!(
        differences.is_empty(),
        "{} of {} components differ:\n{}",
        differences.len(),
        files.len(),
        differences.join("\n")
    );
}

/// Whether a single-component file's metadata mappings list any subsection:
/// the UInt32 just before the string table.
fn hasMetadata(bytes: &[u8]) -> bool {
    let n = bytes.len();
    let word = |at: usize| u32::from_be_bytes(bytes[at..at + 4].try_into().unwrap()) as usize;
    let libraryCount = word(n - 8);
    // The index: nine fixed fields (the seventh is the string table's
    // offset), the library offsets and one more, the library count and
    // the file size.
    let index = n - 4 * (9 + libraryCount + 1 + 2);
    let stringTable = word(index + 4 * 6);
    stringTable >= 4 && word(stringTable - 4) > 0
}
