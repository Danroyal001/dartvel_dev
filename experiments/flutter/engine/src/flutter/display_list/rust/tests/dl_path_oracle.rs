// Not an upstream file: byte comparison of the Rust DlPath and DlPathBuilder
// with unchanged upstream dl_path.cc and dl_path_builder.cc, built with
// clang++ over unchanged Skia (the SkPath sources the skia_path crate ports,
// at the revision flutter's DEPS pins) and upstream Impeller geometry and
// fml. oracle/dl_path_dump.cc and the `dl_path_dump` binary run the same
// scripts; stdout, exit status and stderr are compared.
//
// DL_UPSTREAM_SRC: an engine `src` holding flutter/display_list,
// flutter/impeller/geometry and flutter/fml at the pinned commit (default
// this tree's engine/src). SKIA_SRC: a Skia checkout at the pinned revision
// (default flutter/third_party/skia under DL_UPSTREAM_SRC, where DEPS puts
// it). Compiler: DL_PATH_ORACLE_CXX, default `clang++`, always with libc++ as
// the engine builds (which <cmath> overloads are in scope changes results). A missing
// compiler or source fails the test; there is no silent skip.
#![forbid(unsafe_code)]
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

const SKIA_FILES: &[&str] = &[
    "core/SkPath", "core/SkPathBuilder", "core/SkPathData", "core/SkPathPriv", "core/SkPathRaw",
    "core/SkPathRawShapes", "core/SkPathIter", "core/SkRRect", "core/SkGeometry", "core/SkMatrix",
    "core/SkPoint", "core/SkRect", "core/SkCubicClipper", "core/SkEdgeClipper", "core/SkCubics",
    "core/SkBezierCurves", "core/SkContainers", "core/SkTDArray", "core/SkLineClipper", "core/SkBuffer",
    "core/SkString", "core/SkStringUtils", "core/SkDebug", "core/SkLog", "ports/SkMemory_malloc",
    "ports/SkLog_stdio", "core/SkIDChangeListener", "core/SkSemaphore", "core/SkThreadID", "core/SkUtils",
    "core/SkSafeMath", "core/SkFloatingPoint", "core/SkMalloc", "utils/SkLogHandler", "core/SkQuads",
    "core/SkUTF",
];

const ENGINE_FILES: &[&str] = &[
    "flutter/display_list/geometry/dl_path.cc",
    "flutter/display_list/geometry/dl_path_builder.cc",
    "flutter/fml/logging.cc",
    "flutter/fml/log_settings.cc",
    "flutter/fml/log_settings_state.cc",
    "flutter/impeller/geometry/constants.cc",
    "flutter/impeller/geometry/matrix.cc",
    "flutter/impeller/geometry/matrix_decomposition.cc",
    "flutter/impeller/geometry/path_source.cc",
    "flutter/impeller/geometry/point.cc",
    "flutter/impeller/geometry/quaternion.cc",
    "flutter/impeller/geometry/rect.cc",
    "flutter/impeller/geometry/round_rect.cc",
    "flutter/impeller/geometry/round_superellipse.cc",
    "flutter/impeller/geometry/round_superellipse_param.cc",
    "flutter/impeller/geometry/rounding_radii.cc",
    "flutter/impeller/geometry/scalar.cc",
    "flutter/impeller/geometry/size.cc",
    "flutter/impeller/geometry/trig.cc",
    "flutter/impeller/geometry/vector.cc",
    "flutter/impeller/geometry/shear.cc",
];

fn build_oracle() -> PathBuf {
    let manifest = Path::new(env!("CARGO_MANIFEST_DIR"));
    let src = match std::env::var("DL_UPSTREAM_SRC") {
        Ok(dir) => PathBuf::from(dir),
        Err(_) => manifest.join("../../../.."),
    };
    let src = src.canonicalize().expect("DL_UPSTREAM_SRC");
    let skia = match std::env::var("SKIA_SRC") {
        Ok(dir) => PathBuf::from(dir),
        Err(_) => src.join("flutter/third_party/skia"),
    };
    let skia = skia.canonicalize().expect("SKIA_SRC");
    assert!(skia.join("include/core/SkPath.h").exists(), "no Skia checkout at {}", skia.display());
    let work = std::env::temp_dir().join(format!("dl-path-oracle-{}", std::process::id()));
    // upstream includes Skia as flutter/third_party/skia/...; give that name
    // to SKIA_SRC wherever it lives
    let shim = work.join("shim/flutter/third_party");
    std::fs::create_dir_all(&shim).unwrap();
    let link = shim.join("skia");
    if !link.exists() {
        std::os::unix::fs::symlink(&skia, &link).unwrap();
    }
    let cxx = std::env::var("DL_PATH_ORACLE_CXX").unwrap_or_else(|_| "clang++".into());
    let mut sources: Vec<PathBuf> = SKIA_FILES.iter().map(|f| skia.join(format!("src/{f}.cpp"))).collect();
    for f in ENGINE_FILES {
        let path = src.join(f);
        if path.exists() {
            sources.push(path);
        } else {
            // not every pinned revision has every impeller file (scalar.cc)
            assert!(f.contains("impeller/geometry/scalar.cc"), "missing upstream source {}", path.display());
        }
    }
    sources.push(manifest.join("oracle/dl_path_dump.cc"));
    let mut objects = Vec::new();
    for (batch, chunk) in sources.chunks(4).enumerate() {
        let mut children = Vec::new();
        for (index, source) in chunk.iter().enumerate() {
            let obj = work.join(format!("{batch}_{index}.o"));
            let child = Command::new(&cxx)
                .args(["-std=c++20", "-O2", "-DNDEBUG", "-fno-exceptions", "-fno-rtti", "-stdlib=libc++"])
                .args(["-include", "cstring"])
                .arg("-I")
                .arg(work.join("shim"))
                .arg("-I")
                .arg(&src)
                .arg("-I")
                .arg(src.join("flutter"))
                .arg("-I")
                .arg(&skia)
                .arg("-c")
                .arg(source)
                .arg("-o")
                .arg(&obj)
                .stderr(Stdio::piped())
                .spawn()
                .unwrap_or_else(|e| panic!("C++ oracle compiler {cxx}: {e}"));
            children.push((source.clone(), child));
            objects.push(obj);
        }
        for (source, child) in children {
            let output = child.wait_with_output().unwrap();
            assert!(output.status.success(), "{}: {}", source.display(), String::from_utf8_lossy(&output.stderr));
        }
    }
    let binary = work.join("dl_path_dump");
    let output = Command::new(&cxx).arg("-stdlib=libc++").args(&objects).arg("-o").arg(&binary).output().unwrap();
    assert!(output.status.success(), "C++ link failed: {}", String::from_utf8_lossy(&output.stderr));
    binary
}

fn run(binary: &Path, input: &str, tag: &str) -> Vec<u8> {
    let input_path = std::env::temp_dir().join(format!("dl-path-input-{}-{tag}", std::process::id()));
    std::fs::write(&input_path, input).unwrap();
    let output = Command::new(binary)
        .stdin(std::fs::File::open(&input_path).unwrap())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .output()
        .unwrap();
    std::fs::remove_file(input_path).unwrap();
    assert!(output.status.success(), "{}: {}", binary.display(), String::from_utf8_lossy(&output.stderr));
    assert!(output.stderr.is_empty(), "unexpected stderr from {}", binary.display());
    output.stdout
}

fn compare(cpp: &Path, rust: &Path, input: &str) -> usize {
    let expected = run(cpp, input, "cpp");
    let actual = run(rust, input, "rust");
    if expected != actual {
        if let Ok(keep) = std::env::var("DL_ORACLE_KEEP_FAILING") {
            std::fs::write(&keep, input).unwrap();
        }
        let e = String::from_utf8_lossy(&expected);
        let a = String::from_utf8_lossy(&actual);
        let index = e.lines().zip(a.lines()).position(|(x, y)| x != y).unwrap_or(0);
        let all_lines: Vec<&str> = e.lines().collect();
        let context: Vec<&str> = all_lines[index.saturating_sub(5)..=index.min(all_lines.len().saturating_sub(1))].iter().rev().copied().collect();
        let (cpp_line, rust_line) = (e.lines().nth(index).unwrap_or(""), a.lines().nth(index).unwrap_or(""));
        let cpp_tokens: Vec<&str> = cpp_line.split(' ').collect();
        let rust_tokens: Vec<&str> = rust_line.split(' ').collect();
        let token = cpp_tokens.iter().zip(rust_tokens.iter()).position(|(x, y)| x != y).unwrap_or(0);
        let window = |tokens: &[&str]| tokens[token.saturating_sub(12)..(token + 4).min(tokens.len())].join(" ");
        eprintln!("first differing token {token}:\n C++  ...{}\n Rust ...{}", window(&cpp_tokens), window(&rust_tokens));
        panic!(
            "oracle difference at line {index}:\n C++  {:?}\n Rust {:?}\n before (reversed): {:?}",
            e.lines().nth(index),
            a.lines().nth(index),
            context
        );
    }
    expected.len()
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
    fn unit(&mut self) -> f32 {
        (self.next() >> 40) as f32 / (1u64 << 24) as f32
    }
}

fn h(f: f32) -> String {
    format!(" {:08x}", f.to_bits())
}

/// Finite values only: DlPath's own callers keep coordinates finite and
/// the SkPath oracle covers the non-finite edges. NaN reaches upstream
/// DCHECKs (DlPath::ReduceConic) that a release build skips.
fn float(rng: &mut Rng) -> f32 {
    match rng.below(10) {
        0..=3 => (rng.below(41) as i32 - 20) as f32,
        4 => (rng.below(81) as i32 - 40) as f32 * 0.5,
        5 => -0.0,
        _ => (rng.unit() - 0.5) * 400.0,
    }
}

fn pt(rng: &mut Rng) -> String {
    format!("{}{}", h(float(rng)), h(float(rng)))
}

fn rect(rng: &mut Rng) -> String {
    format!("{}{}", pt(rng), pt(rng))
}

fn radius(rng: &mut Rng) -> String {
    h(match rng.below(4) {
        0 => 0.0,
        1 => rng.below(12) as f32,
        2 => rng.unit() * 50.0,
        _ => 1000.0,
    })
}

fn radii(rng: &mut Rng) -> String {
    (0..8).map(|_| radius(rng)).collect()
}

fn weight(rng: &mut Rng) -> String {
    h(match rng.below(7) {
        0 => 1.0,
        1 => std::f32::consts::FRAC_1_SQRT_2,
        2 => rng.unit() * 3.0,
        3 => rng.unit(),
        4 => 0.0,
        5 => -rng.unit(),
        _ => f32::INFINITY,
    })
}

fn angle(rng: &mut Rng) -> String {
    h(match rng.below(6) {
        0 => (rng.below(9) as f32) * 45.0,
        1 => -(rng.below(9) as f32) * 45.0,
        2 => (rng.unit() - 0.5) * 1440.0,
        3 => [359.5f32, -359.5, 359.99, 360.0, 0.0, 720.0][rng.below(6) as usize],
        4 => rng.unit() * 1e-4,
        _ => 90.0,
    })
}

fn probe(rng: &mut Rng) -> String {
    match rng.below(3) {
        0 => pt(rng),
        1 => format!("{}{}", h(rng.below(41) as f32 - 20.0), h(rng.below(41) as f32 - 20.0)),
        _ => format!("{}{}", h((rng.unit() - 0.5) * 60.0), h((rng.unit() - 0.5) * 60.0)),
    }
}

fn script(rng: &mut Rng, lines: usize) -> String {
    let mut s = String::new();
    let mut saved = 0usize;
    while s.lines().count() < lines {
        match rng.below(9) {
            0..=3 => {
                s.push_str("b\n");
                if rng.below(3) == 0 {
                    s.push_str(&format!("ft {}\n", rng.below(2)));
                }
                for _ in 0..rng.below(8) {
                    let op = match rng.below(if saved > 0 { 14 } else { 13 }) {
                        0 | 1 => format!("m{}", pt(rng)),
                        2..=4 => format!("l{}", pt(rng)),
                        5 => format!("q{}{}", pt(rng), pt(rng)),
                        6 => format!("c{}{}{}", pt(rng), pt(rng), weight(rng)),
                        7 => format!("k{}{}{}", pt(rng), pt(rng), pt(rng)),
                        8 => "z".into(),
                        9 => format!("ar{}", rect(rng)),
                        10 => match rng.below(2) {
                            0 => format!("ao{}", rect(rng)),
                            _ => format!("ac{}{}", pt(rng), radius(rng)),
                        },
                        11 => match rng.below(2) {
                            0 => format!("arr{}{}", rect(rng), radii(rng)),
                            _ => format!("arse{}{}", rect(rng), radii(rng)),
                        },
                        12 => format!("aa{}{}{} {}", rect(rng), angle(rng), angle(rng), rng.below(2)),
                        _ => format!("ap {}", rng.below(saved as u64)),
                    };
                    s.push_str(&op);
                    s.push('\n');
                }
                s.push_str(if rng.below(2) == 0 { "copy\n" } else { "take\n" });
                saved += 1;
            }
            4 | 5 => {
                let line = match rng.below(10) {
                    0 => format!("Mrect{}", rect(rng)),
                    1 => format!("Mxywh{}", rect(rng)),
                    2 => format!("Moval{}", rect(rng)),
                    3 => format!("Mcircle{}{}", pt(rng), radius(rng)),
                    4 => format!("Mrrect{}{}", rect(rng), radii(rng)),
                    5 => format!("Mrrxy{}{}{} {}", rect(rng), radius(rng), radius(rng), rng.below(2)),
                    6 => format!("Mrse{}{}", rect(rng), radii(rng)),
                    7 => format!("Mline{}{}", pt(rng), pt(rng)),
                    8 => {
                        let n = rng.below(7);
                        let pts: String = (0..n).map(|_| pt(rng)).collect();
                        format!("Mpoly {n}{pts} {} {}", rng.below(2), rng.below(2))
                    }
                    _ => format!("Marc{}{}{} {}", rect(rng), angle(rng), angle(rng), rng.below(2)),
                };
                s.push_str(&line);
                s.push('\n');
                saved += 1;
            }
            6 if saved > 0 => {
                let i = rng.below(saved as u64);
                match rng.below(3) {
                    0 => s.push_str(&format!("off {i}{}\n", if rng.below(4) == 0 { h(0.0) + &h(0.0) } else { pt(rng) })),
                    1 => s.push_str(&format!("wft {i} {}\n", rng.below(2))),
                    _ => s.push_str(&format!("add {i} {}\n", rng.below(saved as u64))),
                }
                saved += 1;
            }
            7 | 8 if saved > 0 => {
                let i = rng.below(saved as u64);
                for _ in 0..1 + rng.below(5) {
                    s.push_str(&format!("ct {i}{}\n", probe(rng)));
                }
                s.push_str(&format!("eq {i} {}\n", rng.below(saved as u64)));
            }
            _ => {}
        }
    }
    s
}

#[test]
fn dl_path_matches_upstream_cpp() {
    let cpp = build_oracle();
    let rust = Path::new(env!("CARGO_BIN_EXE_dl_path_dump"));
    let seed_base: u64 = std::env::var("DL_ORACLE_SEED_BASE").unwrap_or_else(|_| "1".into()).parse().unwrap();
    let mut bytes = 0;
    for seed in 0..48u64 {
        let mut rng = Rng(seed_base.wrapping_mul(7919).wrapping_add(seed));
        bytes += compare(&cpp, rust, &script(&mut rng, 500));
    }
    eprintln!("dl_path oracle: 48 scripts, {bytes} bytes identical");
}
