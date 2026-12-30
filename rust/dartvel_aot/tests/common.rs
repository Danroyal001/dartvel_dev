// Ours (not a ported file): helpers the integration tests share.
#![allow(dead_code)]

use std::path::{Path, PathBuf};
use std::process::Command;

use dartvel_aot::Mode;

pub fn programs_dir() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/programs")
}

/// Every benchmark program, by name (without `.dart`).
pub fn programs() -> Vec<String> {
    let mut names: Vec<String> = std::fs::read_dir(programs_dir())
        .unwrap()
        .filter_map(|e| {
            let name = e.unwrap().file_name().into_string().unwrap();
            name.strip_suffix(".dart").map(str::to_string)
        })
        .collect();
    names.sort();
    names
}

pub fn scratch(test: &str) -> PathBuf {
    let dir = std::env::temp_dir().join(format!("dartvel_aot-{test}-{}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

/// Compiles programs/<name>.dart in [mode] to an executable in [dir].
pub fn build(name: &str, mode: Mode, dir: &Path) -> (PathBuf, dartvel_aot::Compiled) {
    let path = programs_dir().join(format!("{name}.dart"));
    let source = std::fs::read_to_string(&path).unwrap();
    let compiled = dartvel_aot::compile(&source, path.to_str().unwrap(), mode)
        .unwrap_or_else(|e| panic!("{name} ({}) did not compile: {e}", mode.name()));
    let exe = dir.join(format!("{name}-{}", mode.name()));
    dartvel_aot::build_executable(&compiled.c_source, &exe)
        .unwrap_or_else(|e| panic!("{name} ({}) did not build: {e}", mode.name()));
    (exe, compiled)
}

pub fn run(exe: &Path) -> (Vec<u8>, i32) {
    let out = Command::new(exe).output().unwrap();
    (out.stdout, out.status.code().unwrap_or(-1))
}

/// The Dart Dartvel ships (Flutter 3.50.2's), whose output the
/// `.expected` files record. Another Dart on PATH (a snap's 3.13, say)
/// prints differently and is not the reference, so it is skipped.
pub const PINNED_DART: &str = "3.14.2";

/// The stock Dart SDK at [PINNED_DART]: $DART, then the Flutter SDK at
/// $FLUTTER_ROOT or ~/sdk/flutter-3.50.2 (where tool/publish.sh looks),
/// then `dart` on PATH; the first of them that is that version.
pub fn dart() -> Option<String> {
    let mut candidates: Vec<String> = Vec::new();
    if let Ok(d) = std::env::var("DART") {
        candidates.push(d);
    }
    let flutter = |root: &str| format!("{root}/bin/cache/dart-sdk/bin/dart");
    if let Ok(root) = std::env::var("FLUTTER_ROOT") {
        candidates.push(flutter(&root));
    }
    if let Ok(home) = std::env::var("HOME") {
        candidates.push(flutter(&format!("{home}/sdk/flutter-3.50.2")));
    }
    candidates.push("dart".into());
    candidates.into_iter().find(|dart| dart_version(dart).as_deref() == Some(PINNED_DART))
}

/// `dart --version`'s version number, or None when [dart] does not run.
fn dart_version(dart: &str) -> Option<String> {
    let out = Command::new(dart).arg("--version").output().ok().filter(|o| o.status.success())?;
    let text = String::from_utf8_lossy(&out.stdout).into_owned() + &String::from_utf8_lossy(&out.stderr);
    let after = text.split("version: ").nth(1)?;
    Some(after.split_whitespace().next()?.to_string())
}
