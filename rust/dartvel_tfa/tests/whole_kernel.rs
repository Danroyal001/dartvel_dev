// Ours: the driver with the Rust type-flow stage must write the kernel the
// SDK's own gen_kernel writes, byte for byte, not just a kernel that gives
// the same AOT snapshot. The transformer oracle checks the stage alone; this
// checks the round trip around it (the component written for the stage and
// read back, then upstream's passes after the stage and its writer).
//
// Needs the driver snapshot (DARTVEL_TFA_DRIVER, built as
// packages/dartvel_cli/tool/embed_rust_type_flow.dart builds it) and the
// Dart SDK it was built with (DART_SDK, else ~/sdk/flutter-3.50.2's); the
// library is DARTVEL_TFA_LIBRARY or the one cargo built beside this test.
// Without a driver it says so and passes, as the other oracles do without
// their inputs.
#![allow(non_snake_case)]

use std::path::{Path, PathBuf};
use std::process::Command;

/// The Dart whose gen_kernel the driver is: Flutter 3.50.2's.
const PINNED_DART: &str = "3.14.2";

fn sdk() -> Option<PathBuf> {
    let dir = std::env::var("DART_SDK")
        .map(PathBuf::from)
        .unwrap_or_else(|_| PathBuf::from(std::env::var("HOME").unwrap_or_default()).join("sdk/flutter-3.50.2/bin/cache/dart-sdk"));
    let version = std::fs::read_to_string(dir.join("version")).ok()?;
    (version.trim() == PINNED_DART).then_some(dir)
}

fn library() -> PathBuf {
    if let Ok(l) = std::env::var("DARTVEL_TFA_LIBRARY") {
        return PathBuf::from(l);
    }
    // target/<profile>/deps/whole_kernel-<hash> -> target/<profile>/libdartvel_tfa.so
    let exe = std::env::current_exe().unwrap();
    exe.parent().unwrap().parent().unwrap().join("libdartvel_tfa.so")
}

/// Every program: ours (tests/programs) and the transformer oracle's.
fn programs() -> Vec<PathBuf> {
    let here = Path::new(env!("CARGO_MANIFEST_DIR"));
    let mut out = Vec::new();
    for dir in [here.join("tests/programs"), here.join("../dart_sdk/pkg/vm/rust/oracle/programs")] {
        for entry in std::fs::read_dir(&dir).unwrap() {
            let main = entry.unwrap().path().join("main.dart");
            if main.exists() {
                out.push(main);
            }
        }
    }
    out.sort();
    out
}

fn genKernel(sdk: &Path, program: &[&str], main: &Path, out: &Path, env: &[(&str, &std::ffi::OsStr)]) -> String {
    let platform = sdk.join("lib/_internal/vm_platform_product.dill");
    let mut command = Command::new(sdk.join("bin/dartaotruntime"));
    command.args(program).arg("--platform").arg(&platform).args(["--aot", "--target-os=linux", "-Ddart.vm.product=true", "-o"]).arg(out).arg(main);
    for (k, v) in env {
        command.env(k, v);
    }
    let result = command.output().unwrap();
    let text = String::from_utf8_lossy(&result.stdout).into_owned() + &String::from_utf8_lossy(&result.stderr);
    assert!(result.status.success(), "{} on {}: {text}", program[0], main.display());
    text
}

#[test]
fn driver_writes_the_sdks_kernel() {
    let Ok(driver) = std::env::var("DARTVEL_TFA_DRIVER") else {
        eprintln!("DARTVEL_TFA_DRIVER not set: no driver to check");
        return;
    };
    let Some(sdk) = sdk() else {
        panic!("no Dart {PINNED_DART} SDK (DART_SDK, ~/sdk/flutter-3.50.2): the driver runs only on the Dart it was built with");
    };
    let library = library();
    assert!(library.exists(), "no library at {}", library.display());
    let work = std::env::temp_dir().join(format!("dartvel_tfa-whole-{}", std::process::id()));
    std::fs::create_dir_all(&work).unwrap();
    let stock = sdk.join("bin/snapshots/gen_kernel_aot.dart.snapshot");
    let mut differ = Vec::new();
    for main in programs() {
        let name = main.parent().unwrap().file_name().unwrap().to_string_lossy().into_owned();
        let expected = work.join(format!("{name}-sdk.dill"));
        let actual = work.join(format!("{name}-rust.dill"));
        genKernel(&sdk, &[stock.to_str().unwrap()], &main, &expected, &[]);
        // The library writes the kernel (the default), and the driver reads
        // the stage's component back and runs upstream's passes after it
        // (what it does when an option needs them in Dart).
        for readBack in ["0", "1"] {
            let said = genKernel(&sdk, &[driver.as_str()], &main, &actual, &[("DARTVEL_TFA_LIBRARY", library.as_os_str()), ("DARTVEL_TFA_READ_BACK", std::ffi::OsStr::new(readBack))]);
            assert!(said.contains("dartvel_tfa: rust"), "{name}: the Rust stage did not run: {said}");
            let (a, b) = (std::fs::read(&expected).unwrap(), std::fs::read(&actual).unwrap());
            let way = if readBack == "1" { "read back" } else { "written by the library" };
            if a != b {
                let at = a.iter().zip(&b).position(|(x, y)| x != y).unwrap_or(a.len().min(b.len()));
                differ.push(format!("{name} ({way}): {} vs {} bytes, first difference at byte {at}", a.len(), b.len()));
            } else {
                eprintln!("{name} ({way}): identical ({} bytes)", a.len());
            }
        }
    }
    std::fs::remove_dir_all(&work).ok();
    assert!(differ.is_empty(), "kernels differ from the SDK's gen_kernel:\n{}", differ.join("\n"));
}
