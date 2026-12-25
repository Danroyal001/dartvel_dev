// Not an upstream file: compares the shell/common port with upstream's own
// base64.cc, pipeline.h/.cc, thread_host.cc and
// resource_cache_limit_calculator.cc, byte for byte, on the same commands
// (see oracle/shell_common_dump.cc).
//
// Needs the upstream C++ beside the crate (experiments/README.md) and
// clang++. SC_ORACLE_STDLIB picks libc++ (default, as the engine is built)
// or libstdc++; SC_ORACLE_CXX another compiler; SC_ORACLE_SEED_BASE and
// SC_ORACLE_SEEDS another corpus.

use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

const UPSTREAM_SOURCES: &[&str] = &[
    "flutter/shell/common/base64.cc",
    "flutter/shell/common/pipeline.cc",
    "flutter/shell/common/thread_host.cc",
    "flutter/shell/common/resource_cache_limit_calculator.cc",
    "flutter/fml/ascii_trie.cc",
    "flutter/fml/logging.cc",
    "flutter/fml/log_settings.cc",
    "flutter/fml/log_settings_state.cc",
    "flutter/fml/delayed_task.cc",
    "flutter/fml/task_source.cc",
    "flutter/fml/message_loop_task_queues.cc",
    "flutter/fml/time/time_point.cc",
    "flutter/fml/synchronization/waitable_event.cc",
    "flutter/fml/synchronization/semaphore.cc",
    "flutter/fml/message_loop.cc",
    "flutter/fml/message_loop_impl.cc",
    "flutter/fml/platform/linux/message_loop_linux.cc",
    "flutter/fml/platform/linux/timerfd.cc",
    "flutter/fml/task_runner.cc",
    "flutter/fml/thread.cc",
    "flutter/fml/concurrent_message_loop.cc",
    "flutter/fml/concurrent_message_loop_factory.cc",
    "flutter/fml/memory/task_runner_checker.cc",
    "flutter/fml/memory/weak_ptr_internal.cc",
    "flutter/fml/memory/thread_checker.cc",
    "flutter/fml/trace_event.cc",
    "flutter/fml/unique_fd.cc",
    "flutter/fml/platform/posix/posix_wrappers_posix.cc",
];

fn build_oracle() -> PathBuf {
    let manifest = Path::new(env!("CARGO_MANIFEST_DIR"));
    let src = manifest.join("../../../..").canonicalize().unwrap();
    let work = std::env::temp_dir().join(format!("shell-common-oracle-{}", std::process::id()));
    std::fs::create_dir_all(&work).unwrap();
    let binary = work.join("shell_common_dump");
    let stdlib = std::env::var("SC_ORACLE_STDLIB").unwrap_or_else(|_| "libc++".into());
    let cxx = std::env::var("SC_ORACLE_CXX").unwrap_or_else(|_| "clang++".into());
    let mut command = Command::new(&cxx);
    // From engine/src with relative paths, as the engine's build does, so
    // that FML_LOG's file names read as the engine's.
    command.current_dir(&src);
    command.args(["-std=c++20", "-O2", "-fwrapv", "-w", "-fmacro-prefix-map=./="]);
    command.arg(format!("-stdlib={stdlib}"));
    if stdlib == "libstdc++" {
        // Upstream's sources reach memcpy and friends through libc++'s
        // transitive includes, which libstdc++'s headers do not make.
        command.args(["-include", "cstring"]);
    }
    if !cfg!(debug_assertions) {
        command.arg("-DNDEBUG");
    }
    command.args([
        "-I",
        "flutter/shell/common/rust/oracle/shim",
        "-I",
        "flutter/fml/rust/oracle/shim",
        "-I",
        ".",
        "-I",
        "flutter",
        "flutter/shell/common/rust/oracle/shell_common_dump.cc",
    ]);
    command.args(UPSTREAM_SOURCES).args(["-lpthread", "-ldl", "-o"]).arg(&binary);
    let output = command.output().unwrap_or_else(|e| panic!("C++ oracle compiler {cxx}: {e}"));
    assert!(output.status.success(), "C++ build failed: {}", String::from_utf8_lossy(&output.stderr));
    binary
}

fn run(binary: &Path, input: &str) -> Vec<u8> {
    let input_path = std::env::temp_dir().join(format!("shell-common-input-{}", std::process::id()));
    std::fs::write(&input_path, input).unwrap();
    let output = Command::new(binary)
        .stdin(std::fs::File::open(&input_path).unwrap())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .output()
        .unwrap();
    std::fs::remove_file(input_path).unwrap();
    assert!(output.status.success(), "{}: {}", binary.display(), String::from_utf8_lossy(&output.stderr));
    let mut all = output.stdout;
    all.extend_from_slice(b"--- stderr\n");
    all.extend_from_slice(&output.stderr);
    all
}

fn compare(cpp: &Path, rust: &Path, input: &str) {
    let expected = run(cpp, input);
    let actual = run(rust, input);
    if expected != actual {
        let expected = String::from_utf8_lossy(&expected);
        let actual = String::from_utf8_lossy(&actual);
        for (i, (e, a)) in expected.lines().zip(actual.lines()).enumerate() {
            assert_eq!(e, a, "line {} differs; input:\n{input}", i + 1);
        }
        panic!("output lengths differ; input:\n{input}");
    }
}

struct Rng(u64);

impl Rng {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9e3779b97f4a7c15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58476d1ce4e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d049bb133111eb);
        z ^ (z >> 31)
    }
    fn below(&mut self, n: u64) -> u64 {
        self.next() % n
    }
}

fn hex(bytes: &[u8]) -> String {
    if bytes.is_empty() {
        return "-".into();
    }
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// Text for the decoder: mostly base64 alphabet, with padding in and out of
/// place, white space, control bytes, NULs, bytes just outside `+`..`z`
/// and high bytes.
fn decoder_input(rng: &mut Rng) -> Vec<u8> {
    const ALPHABET: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let length = rng.below(24) as usize;
    let mut out = Vec::new();
    for _ in 0..length {
        let byte = match rng.below(30) {
            0 => b'=',
            1 => b' ',
            2 => b'\n',
            3 => 0,
            4 => [b'*', b'{', b',', b'-', b'.', b':', b'@', b'[', b'`', b'!', 0x7f][rng.below(11) as usize],
            5 => 0x80 + rng.below(128) as u8,
            6 => 1 + rng.below(31) as u8,
            _ => ALPHABET[rng.below(64) as usize],
        };
        out.push(byte);
    }
    // Now and then end in proper padding.
    match rng.below(5) {
        0 => out.push(b'='),
        1 => out.extend_from_slice(b"=="),
        _ => {}
    }
    out
}

fn base64_case(rng: &mut Rng) -> String {
    let mut input = String::new();
    for _ in 0..32 {
        let length = [0, 1, 2, 3, 4, 5, 6, 7, 30, 31, 32, 100][rng.below(12) as usize];
        let bytes: Vec<u8> = (0..length).map(|_| rng.below(256) as u8).collect();
        input.push_str(&format!("enc {}\n", hex(&bytes)));
        // Round trip, sometimes with white space inserted.
        let mut encoded = Vec::new();
        let alphabet = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        for chunk in bytes.chunks(3) {
            let n = chunk.iter().enumerate().fold(0u32, |acc, (i, &b)| acc | (b as u32) << (16 - 8 * i));
            for k in 0..4 {
                if k <= chunk.len() {
                    encoded.push(alphabet[((n >> (18 - 6 * k)) & 0x3f) as usize]);
                } else {
                    encoded.push(b'=');
                }
            }
            if rng.below(6) == 0 {
                encoded.push(b' ');
            }
        }
        input.push_str(&format!("dec {}\n", hex(&encoded)));
        input.push_str(&format!("dec {}\n", hex(&decoder_input(rng))));
    }
    input
}

fn pipeline_case(rng: &mut Rng) -> String {
    let mut input = format!("pnew {}\n", rng.below(4));
    for _ in 0..40 {
        let slot = rng.below(4);
        match rng.below(8) {
            0 | 1 => input.push_str(&format!("prod {slot}\n")),
            2 => input.push_str(&format!("prodie {slot}\n")),
            3 | 4 => input.push_str(&format!("comp {slot} {}\n", rng.below(20) as i64 - 3)),
            5 => input.push_str(&format!("drop {slot}\n")),
            6 => input.push_str("cons\n"),
            _ => input.push_str(if rng.below(4) == 0 { "consnull\n" } else { "cons\n" }),
        }
    }
    input
}

fn thread_host_case(rng: &mut Rng) -> String {
    let mut input = String::new();
    for _ in 0..8 {
        let ty = [1, 2, 4, 8, 16][rng.below(5) as usize];
        let prefix = ["-", "io.flutter", "a", "dv.test.1"][rng.below(4) as usize];
        input.push_str(&format!("tname {ty} {prefix}\n"));
        input.push_str(&format!("tmask {}", rng.below(64)));
        for _ in 0..rng.below(4) {
            input.push_str([" ui", " platform", " raster", " io", " profiler"][rng.below(5) as usize]);
        }
        input.push_str(" .\n");
    }
    input
}

fn calculator_case(rng: &mut Rng) -> String {
    let threshold = [0, 1, 800, 1 << 20, u64::MAX][rng.below(5) as usize];
    let mut input = format!("rnew {threshold}\n");
    let mut next_id = 0;
    for _ in 0..24 {
        match rng.below(4) {
            0 | 1 => {
                let limit = [0, 1, 100, 300, 1 << 30, u64::MAX, u64::MAX / 2 + 7][rng.below(7) as usize];
                input.push_str(&format!("radd {next_id} {limit}\n"));
                next_id += 1;
            }
            2 => input.push_str(&format!("rdel {}\n", rng.below(next_id.max(1)))),
            _ => input.push_str("rget\n"),
        }
    }
    input.push_str("rget\n");
    input
}

#[test]
fn shell_common_matches_upstream_cpp() {
    let cpp = build_oracle();
    let rust = Path::new(env!("CARGO_BIN_EXE_shell_common_dump"));
    // Upstream's own cases first (base64_unittests.cc), the commented-out
    // bad-padding ones included.
    let mut upstream = String::new();
    for text in ["apple", "BANANA", "Cherry Pie", "fLoCcInAuCiNiHiLiPiLiFiCaTiOn", ""] {
        upstream.push_str(&format!("enc {}\n", hex(text.as_bytes())));
    }
    for text in [
        "ZGF0ZQ==", "RWdncGxhbnQ=", "RmlzaCAmIENoaXBz", "Y X Bwb GU=", "Nuts&Bolts", "Error!", ":",
        "RmlzaCAmIENoaXBz=", "ZGF0ZQ=", "RWdncGxhbnQ", "AnGCgYKEWQ==", "AyQ/aoiF",
    ] {
        upstream.push_str(&format!("dec {}\n", hex(text.as_bytes())));
    }
    compare(&cpp, rust, &upstream);
    let seed_base: u64 = std::env::var("SC_ORACLE_SEED_BASE").ok().and_then(|s| s.parse().ok()).unwrap_or(1);
    let seeds: u64 = std::env::var("SC_ORACLE_SEEDS").ok().and_then(|s| s.parse().ok()).unwrap_or(16);
    for seed in seed_base..seed_base + seeds {
        let mut rng = Rng(seed);
        for _ in 0..16 {
            compare(&cpp, rust, &base64_case(&mut rng));
            compare(&cpp, rust, &pipeline_case(&mut rng));
            compare(&cpp, rust, &thread_host_case(&mut rng));
            compare(&cpp, rust, &calculator_case(&mut rng));
        }
    }
    std::fs::remove_dir_all(cpp.parent().unwrap()).unwrap();
}
