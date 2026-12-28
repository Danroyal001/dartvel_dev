// Not an upstream file: upstream has no icu_util unittest. These check the
// port of flutter/fml/icu_util.cc against what its code does: where it looks
// for the data file, which files it refuses, and the FML_CHECKs that end the
// process when ICU cannot be set up.

use super::file::ScopedTemporaryDirectory;
use super::icu_util::*;
use super::logging_unittests::expect_death;
use super::mapping::{DataMapping, MallocMapping};

/// The smallest ICU common data file `udata_setCommonData` accepts: a
/// `MappedData` header (size, magic 0xda 0x27), a `UDataInfo` for format
/// "CmnD" version 1 in this machine's byte order, then a table of contents
/// with no entries. Built here so the tests do not depend on an
/// `icudtl.dat` being installed.
fn minimal_common_data() -> Vec<u8> {
    let mut data = Vec::new();
    let header_size: u16 = 32;
    data.extend_from_slice(&header_size.to_ne_bytes());
    data.extend_from_slice(&[0xda, 0x27]);
    data.extend_from_slice(&20u16.to_ne_bytes()); // UDataInfo.size
    data.extend_from_slice(&0u16.to_ne_bytes()); // reservedWord
    data.push(if cfg!(target_endian = "big") { 1 } else { 0 }); // isBigEndian
    data.push(0); // charsetFamily: ASCII
    data.push(2); // sizeofUChar
    data.push(0); // reservedByte
    data.extend_from_slice(b"CmnD");
    data.extend_from_slice(&[1, 0, 0, 0]); // formatVersion
    data.extend_from_slice(&[0, 0, 0, 0]); // dataVersion
    data.resize(header_size as usize, 0);
    data.extend_from_slice(&0u32.to_ne_bytes()); // TOC: no entries
    data
}

fn write_file(dir: &ScopedTemporaryDirectory, name: &str, contents: &[u8]) -> String {
    let path = format!("{}/{}", dir.path(), name);
    std::fs::write(&path, contents).unwrap();
    path
}

#[test]
fn context_from_a_valid_data_file_is_valid() {
    let dir = ScopedTemporaryDirectory::new();
    let path = write_file(&dir, "icudtl.dat", &minimal_common_data());
    let context = ICUContext::from_path(&path);
    assert!(context.is_valid());
    assert_eq!(context.get_size(), minimal_common_data().len());
    assert!(!context.get_mapping().is_null());
}

#[test]
fn context_from_a_missing_file_is_invalid() {
    let context = ICUContext::from_path("/nonexistent/flutter/icudtl.dat");
    assert!(!context.is_valid());
    assert!(context.get_mapping().is_null());
    assert_eq!(context.get_size(), 0);
}

#[test]
fn context_from_an_empty_file_is_invalid() {
    let dir = ScopedTemporaryDirectory::new();
    let path = write_file(&dir, "empty.dat", b"");
    let context = ICUContext::from_path(&path);
    assert!(!context.is_valid());
    // SetupMapping keeps no mapping of an empty file.
    assert!(context.get_mapping().is_null());
}

#[test]
fn context_from_a_file_that_is_not_icu_data_is_invalid() {
    let dir = ScopedTemporaryDirectory::new();
    let path = write_file(&dir, "not_icu.dat", b"this is not ICU common data, it is far too short");
    let context = ICUContext::from_path(&path);
    // The file maps, so the mapping stays, but ICU refuses it.
    assert!(!context.is_valid());
    assert!(context.get_size() > 0);
}

#[test]
fn context_finds_a_path_relative_to_the_executable() {
    let (found, directory) = super::paths::get_executable_directory_path();
    assert!(found);
    let directory = String::from_utf8(directory).unwrap();
    let name = format!("icu_util_unittests_{}.dat", std::process::id());
    let absolute = format!("{directory}/{name}");
    std::fs::write(&absolute, minimal_common_data()).unwrap();
    // A bare name that does not exist under the working directory.
    let cwd_has_it = std::path::Path::new(&name).exists();
    let context = ICUContext::from_path(&name);
    std::fs::remove_file(&absolute).unwrap();
    assert!(!cwd_has_it);
    assert!(context.is_valid());
}

#[test]
fn context_from_a_mapping() {
    let context = ICUContext::from_mapping(Some(Box::new(DataMapping::new(minimal_common_data()))));
    assert!(context.is_valid());
    let empty = ICUContext::from_mapping(Some(Box::new(MallocMapping::new())));
    assert!(!empty.is_valid());
    let none = ICUContext::from_mapping(None);
    assert!(!none.is_valid());
    assert!(none.get_mapping().is_null());
}

#[test]
fn initialize_icu_succeeds_once_and_ignores_later_calls() {
    let dir = ScopedTemporaryDirectory::new();
    let path = write_file(&dir, "icudtl.dat", &minimal_common_data());
    expect_survival("icu_util_unittests::initialize_icu_succeeds_once_and_ignores_later_calls", || {
        initialize_icu(&path);
        // The once flag is shared: neither of these runs, so neither checks.
        initialize_icu("/nonexistent/icudtl.dat");
        initialize_icu_from_mapping(Box::new(MallocMapping::new()));
    });
}

#[test]
fn initialize_icu_dies_when_the_data_cannot_be_loaded() {
    expect_death(
        "icu_util_unittests::initialize_icu_dies_when_the_data_cannot_be_loaded",
        "Check failed: context->IsValid(). Must be able to initialize the ICU context. Tried: /nonexistent/icudtl.dat",
        || initialize_icu("/nonexistent/icudtl.dat"),
    );
}

#[test]
fn initialize_icu_from_an_empty_mapping_dies() {
    expect_death(
        "icu_util_unittests::initialize_icu_from_an_empty_mapping_dies",
        "Check failed: context->IsValid(). Unable to initialize the ICU context from a mapping.",
        || initialize_icu_from_mapping(Box::new(MallocMapping::new())),
    );
}

#[test]
fn initialize_icu_from_a_mapping_then_a_bad_path_is_ignored() {
    expect_survival("icu_util_unittests::initialize_icu_from_a_mapping_then_a_bad_path_is_ignored", || {
        initialize_icu_from_mapping(Box::new(DataMapping::new(minimal_common_data())));
        initialize_icu("/nonexistent/icudtl.dat");
    });
}

/// Runs `statement` in a fresh copy of the test binary (the once flag is
/// per process) and checks that it exits normally.
fn expect_survival(test: &str, statement: impl FnOnce()) {
    const ENV: &str = "FML_ICU_SURVIVAL_TEST";
    if std::env::var(ENV).as_deref() == Ok(test) {
        statement();
        std::process::exit(0);
    }
    let out = std::process::Command::new(std::env::current_exe().unwrap())
        .args([test, "--exact", "--nocapture", "--test-threads=1"])
        .env(ENV, test)
        .output()
        .unwrap();
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(out.status.success(), "{test} did not survive: {:?}; stderr: {stderr}", out.status);
}
