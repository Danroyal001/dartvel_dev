// Differential test of the text printer (src/text/ast_to_text.rs) against
// upstream's lib/text/ast_to_text.dart (not a mirrored file; see
// ../README.md).
//
// For every component in the corpus, upstream reads it with BinaryBuilder
// and prints it with `Printer(buffer, showMetadata: true)
// .writeComponentFile(component)` (oracle/print_text.dart); the port reads
// it and prints it the same way; the two texts must be identical.
//
// Environment:
//   DART          the Dart executable that runs oracle/print_text.dart for
//                 the texts that are missing (default: `dart` on PATH; it
//                 has to run this checkout's pkg/kernel).
//   KERNEL_CORPUS the corpus directory (default: target/kernel_oracle/corpus
//                 under the SDK root).
//   TEXT_ORACLE   where upstream's texts go (default: target/text_oracle).
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

use kernel::binary::ast_from_binary::{loadComponentFromBytes, withDeepStack};
use kernel::reference_index::NodeIndex;
use kernel::text::ast_to_text::{writeComponentFile, writeLibraryFile};

fn sdk_root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("../../..").canonicalize().unwrap()
}

fn under_root(path: String) -> PathBuf {
    let path = PathBuf::from(path);
    if path.is_absolute() { path } else { sdk_root().join(path) }
}

fn corpus() -> Vec<PathBuf> {
    let dir = under_root(std::env::var("KERNEL_CORPUS").unwrap_or_else(|_| "target/kernel_oracle/corpus".into()));
    let mut files: Vec<PathBuf> = fs::read_dir(&dir)
        .unwrap_or_else(|e| panic!("{}: {e}", dir.display()))
        .map(|e| e.unwrap().path())
        .filter(|p| matches!(p.extension().and_then(|e| e.to_str()), Some("dill" | "part")))
        .collect();
    files.sort();
    files
}

fn oracle_dir() -> PathBuf {
    under_root(std::env::var("TEXT_ORACLE").unwrap_or_else(|_| "target/text_oracle".into()))
}

fn expected_path(input: &Path) -> PathBuf {
    oracle_dir().join("upstream").join(format!("{}.txt", input.file_name().unwrap().to_str().unwrap()))
}

fn ensure_upstream(files: &[PathBuf]) {
    let missing: Vec<&PathBuf> = files
        .iter()
        .filter(|f| !expected_path(f).exists() || !expected_path(f).with_extension("libraries.txt").exists())
        .collect();
    if missing.is_empty() {
        return;
    }
    let dir = oracle_dir();
    fs::create_dir_all(&dir).unwrap();
    let packages: Vec<String> = ["kernel", "_fe_analyzer_shared", "meta"]
        .iter()
        .map(|name| {
            format!(
                "    {{\"name\": \"{name}\", \"rootUri\": \"file://{}/\", \"packageUri\": \"lib/\"}}",
                sdk_root().join("pkg").join(name).display()
            )
        })
        .collect();
    let config = dir.join("package_config.json");
    fs::write(&config, format!("{{\n  \"configVersion\": 2,\n  \"packages\": [\n{}\n  ]\n}}\n", packages.join(",\n"))).unwrap();
    let status = Command::new(std::env::var("DART").unwrap_or_else(|_| "dart".into()))
        .arg(format!("--packages={}", config.display()))
        .arg(sdk_root().join("pkg/kernel/rust/oracle/print_text.dart"))
        .arg(dir.join("upstream"))
        .args(missing)
        .status()
        .expect("run oracle/print_text.dart");
    assert!(status.success(), "oracle/print_text.dart failed");
}

/// The first line where [actual] and [expected] differ.
fn first_difference(actual: &str, expected: &str) -> String {
    let a: Vec<&str> = actual.split('\n').collect();
    let e: Vec<&str> = expected.split('\n').collect();
    let mut i = 0;
    while i < a.len() && i < e.len() && a[i] == e[i] {
        i += 1;
    }
    format!(
        "line {}:\n  port:     {}\n  upstream: {}",
        i + 1,
        a.get(i).copied().unwrap_or("<END>"),
        e.get(i).copied().unwrap_or("<END>")
    )
}

#[test]
fn print_corpus() {
    let files = corpus();
    ensure_upstream(&files);
    let mut identical = 0;
    let mut failures = Vec::new();
    for file in &files {
        let name = file.file_name().unwrap().to_str().unwrap().to_string();
        let expected = fs::read_to_string(expected_path(file)).unwrap();
        let expected_libraries = fs::read_to_string(oracle_dir().join("upstream").join(format!("{name}.libraries.txt"))).unwrap();
        let bytes = fs::read(file).unwrap();
        let path = file.clone();
        let name_for_thread = name.clone();
        let actual = withDeepStack(move || {
            std::panic::catch_unwind(|| {
                let name = &name_for_thread;
                let component = loadComponentFromBytes(&bytes).unwrap_or_else(|e| panic!("{}: {e:?}", path.display()));
                let index = NodeIndex::new(&component);
                // Each library on its own (oracle/print_text.dart's
                // `.libraries.txt`).
                let all = name == "vm_platform.dill" || name == "hello-aot.dill";
                let mut libraries = String::new();
                for library in &component.libraries {
                    if name.ends_with(".part") {
                        break;
                    }
                    let uri = index.importUri(library);
                    if !all && uri.starts_with("dart:") {
                        continue;
                    }
                    libraries.push_str(&format!("=== {uri}\n"));
                    libraries.push_str(&writeLibraryFile(&index, library, true));
                }
                (writeComponentFile(&index, true), libraries)
            })
        });
        match actual {
            Ok((text, libraries)) => {
                for (what, text, expected) in [("component", text, &expected), ("libraries", libraries, &expected_libraries)] {
                    if text == *expected {
                        identical += 1;
                        continue;
                    }
                    let lines = expected.lines().count();
                    let same = text.lines().zip(expected.lines()).filter(|(a, b)| a == b).count();
                    failures.push(format!(
                        "{name} ({what}): {same} of {lines} lines identical; first difference at {}",
                        first_difference(&text, expected)
                    ));
                    let _ = fs::write(oracle_dir().join(format!("{name}.{what}.rust.txt")), &text);
                }
            }
            Err(panic) => {
                let message = panic
                    .downcast_ref::<String>()
                    .cloned()
                    .or_else(|| panic.downcast_ref::<&str>().map(|s| s.to_string()))
                    .unwrap_or_default();
                failures.push(format!("{name}: panicked: {message}"));
            }
        }
    }
    eprintln!(
        "ast_to_text: {identical} of {} texts identical to upstream's ({} components, each whole and library by library)",
        2 * files.len(),
        files.len()
    );
    for f in &failures {
        eprintln!("FAIL {f}");
    }
    assert!(failures.is_empty(), "{} of {} components differ", failures.len(), files.len());
}
