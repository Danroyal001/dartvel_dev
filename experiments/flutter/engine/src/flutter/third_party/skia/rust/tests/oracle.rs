// Not an upstream file: byte-for-byte comparison of the Rust SkPath subset
// with unchanged Skia. The harness compiles Skia's own SkPath.cpp,
// SkPathBuilder.cpp, SkPathData.cpp, SkPathPriv.cpp, SkRRect.cpp,
// SkGeometry.cpp, SkMatrix.cpp and what they link against (37 files at the
// revision flutter's DEPS pins, ab9b798555a6) with oracle/skia_path_dump.cc,
// runs it and `skia_path_dump` on the same command scripts and compares
// stdout, exit status and stderr.
//
// Skia source: SKIA_SRC, default the directory above this crate (the crate
// sits at engine/src/flutter/third_party/skia/rust, where flutter's DEPS
// checks Skia out). The compiler is SKIA_ORACLE_CXX, default `clang++`. A
// missing compiler or source fails the test; there is no silent skip.
#![forbid(unsafe_code)]
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

const SKIA_FILES: &[&str] = &[
    "core/SkPath",
    "core/SkPathBuilder",
    "core/SkPathData",
    "core/SkPathPriv",
    "core/SkPathRaw",
    "core/SkPathRawShapes",
    "core/SkPathIter",
    "core/SkRRect",
    "core/SkGeometry",
    "core/SkMatrix",
    "core/SkPoint",
    "core/SkRect",
    "core/SkCubicClipper",
    "core/SkEdgeClipper",
    "core/SkCubics",
    "core/SkBezierCurves",
    "core/SkContainers",
    "core/SkTDArray",
    "core/SkLineClipper",
    "core/SkBuffer",
    "core/SkString",
    "core/SkStringUtils",
    "core/SkDebug",
    "core/SkLog",
    "ports/SkMemory_malloc",
    "ports/SkLog_stdio",
    "core/SkIDChangeListener",
    "core/SkSemaphore",
    "core/SkThreadID",
    "core/SkUtils",
    "core/SkSafeMath",
    "core/SkFloatingPoint",
    "core/SkMalloc",
    "utils/SkLogHandler",
    "core/SkQuads",
    "core/SkUTF",
];

// libc++ as the engine and Skia build with it: which <cmath> overloads are in
// scope changes results (unqualified pow(float, float) is float under libc++,
// double under libstdc++).
const CXX_FLAGS: &[&str] = &["-std=c++20", "-O2", "-DNDEBUG", "-fno-exceptions", "-fno-rtti", "-stdlib=libc++"];

fn build_oracle() -> PathBuf {
    let manifest = Path::new(env!("CARGO_MANIFEST_DIR"));
    let skia = match std::env::var("SKIA_SRC") {
        Ok(dir) => PathBuf::from(dir),
        Err(_) => manifest.join(".."),
    };
    let skia = skia.canonicalize().expect("SKIA_SRC");
    assert!(skia.join("include/core/SkPath.h").exists(), "no Skia checkout at {}", skia.display());
    let work = std::env::temp_dir().join(format!("skia-path-oracle-{}", std::process::id()));
    std::fs::create_dir_all(&work).unwrap();
    let cxx = std::env::var("SKIA_ORACLE_CXX").unwrap_or_else(|_| "clang++".into());
    let mut sources: Vec<PathBuf> = SKIA_FILES.iter().map(|f| skia.join(format!("src/{f}.cpp"))).collect();
    sources.push(manifest.join("oracle/skia_path_dump.cc"));
    // Compile in parallel batches of 4 to bound memory on the shared server.
    let mut objects = Vec::new();
    for chunk in sources.chunks(4) {
        let mut children = Vec::new();
        for src in chunk {
            let obj = work.join(format!("{}.o", src.file_stem().unwrap().to_string_lossy()));
            let child = Command::new(&cxx)
                .args(CXX_FLAGS)
                .arg("-I")
                .arg(&skia)
                .arg("-c")
                .arg(src)
                .arg("-o")
                .arg(&obj)
                .stderr(Stdio::piped())
                .spawn()
                .unwrap_or_else(|e| panic!("C++ oracle compiler {cxx}: {e}"));
            children.push((src.clone(), child));
            objects.push(obj);
        }
        for (src, child) in children {
            let output = child.wait_with_output().unwrap();
            assert!(output.status.success(), "{}: {}", src.display(), String::from_utf8_lossy(&output.stderr));
        }
    }
    let binary = work.join("skia_path_dump");
    let output = Command::new(&cxx).arg("-stdlib=libc++").args(&objects).arg("-o").arg(&binary).output().unwrap();
    assert!(output.status.success(), "C++ link failed: {}", String::from_utf8_lossy(&output.stderr));
    binary
}

fn run(binary: &Path, input: &str, tag: &str) -> Vec<u8> {
    let input_path = std::env::temp_dir().join(format!("skia-path-input-{}-{tag}", std::process::id()));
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

pub fn compare(cpp: &Path, rust: &Path, input: &str) -> usize {
    let expected = run(cpp, input, "cpp");
    let actual = run(rust, input, "rust");
    if expected != actual {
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

/// A float from the edges a path meets: small integers (so rects, lines
/// and closes line up), halves, random values, signed zero, and with
/// `wild` also huge, subnormal, infinite and NaN values.
fn float(rng: &mut Rng, wild: bool) -> f32 {
    let pick = rng.below(if wild { 14 } else { 10 });
    match pick {
        0..=3 => (rng.below(41) as i32 - 20) as f32,
        4 => (rng.below(81) as i32 - 40) as f32 * 0.5,
        5 => -0.0,
        6..=9 => (rng.unit() - 0.5) * 400.0,
        10 => [1e30f32, -1e30, 3.0e38, -3.0e38][rng.below(4) as usize],
        11 => [1e-40f32, -1e-40, 1.0e-30][rng.below(3) as usize],
        12 => [f32::INFINITY, f32::NEG_INFINITY][rng.below(2) as usize],
        _ => f32::NAN,
    }
}

fn h(f: f32) -> String {
    format!(" {:08x}", f.to_bits())
}

fn pt(rng: &mut Rng, wild: bool) -> String {
    format!("{}{}", h(float(rng, wild)), h(float(rng, wild)))
}

fn rect(rng: &mut Rng, wild: bool) -> String {
    format!("{}{}", pt(rng, wild), pt(rng, wild))
}

fn weight(rng: &mut Rng, wild: bool) -> String {
    let w = match rng.below(if wild { 8 } else { 6 }) {
        0 => 1.0,
        1 => std::f32::consts::FRAC_1_SQRT_2,
        2 => rng.unit() * 3.0,
        3 => rng.unit(),
        4 => 0.0,
        5 => -rng.unit(),
        6 => f32::INFINITY,
        _ => f32::NAN,
    };
    h(w)
}

fn radius(rng: &mut Rng, wild: bool) -> String {
    let r = match rng.below(if wild { 7 } else { 5 }) {
        0 => 0.0,
        1 => rng.below(12) as f32,
        2 => rng.unit() * 50.0,
        3 => -(rng.below(3) as f32),
        4 => 1000.0,
        5 => f32::INFINITY,
        _ => f32::NAN,
    };
    h(r)
}

fn radii(rng: &mut Rng, wild: bool) -> String {
    (0..8).map(|_| radius(rng, wild)).collect()
}

fn angle(rng: &mut Rng, wild: bool) -> String {
    let a = match rng.below(if wild { 9 } else { 7 }) {
        0 => (rng.below(9) as f32) * 45.0,
        1 => -(rng.below(9) as f32) * 45.0,
        2 => (rng.unit() - 0.5) * 1440.0,
        3 => [359.5f32, -359.5, 359.99, 360.0, 0.0, 720.0][rng.below(6) as usize],
        4 => rng.unit() * 1e-4,
        5 => 90.0,
        6 => -90.0,
        7 => f32::INFINITY,
        _ => f32::NAN,
    };
    h(a)
}

/// One builder command.
fn builder_op(rng: &mut Rng, wild: bool, saved: usize) -> String {
    match rng.below(if saved > 0 { 16 } else { 15 }) {
        0 | 1 => format!("m{}", pt(rng, wild)),
        2..=4 => format!("l{}", pt(rng, wild)),
        5 => format!("q{}{}", pt(rng, wild), pt(rng, wild)),
        6 => format!("c{}{}{}", pt(rng, wild), pt(rng, wild), weight(rng, wild)),
        7 => format!("k{}{}{}", pt(rng, wild), pt(rng, wild), pt(rng, wild)),
        8 => "z".into(),
        9 => format!("ar{} {} {}", rect(rng, wild), rng.below(2), rng.below(6)),
        10 => format!("ao{} {} {}", rect(rng, wild), rng.below(2), rng.below(6)),
        11 => format!("ac{}{} {}", pt(rng, wild), radius(rng, wild), rng.below(2)),
        12 => format!("arr{}{} {} {}", rect(rng, wild), radii(rng, wild), rng.below(2), rng.below(10)),
        13 => format!("arxy{}{}{} {}", rect(rng, wild), radius(rng, wild), radius(rng, wild), rng.below(2)),
        14 => format!("at{}{}{} {}", rect(rng, wild), angle(rng, wild), angle(rng, wild), rng.below(2)),
        _ => format!("ap {}", rng.below(saved as u64)),
    }
}

fn path_factory(rng: &mut Rng, wild: bool) -> String {
    match rng.below(9) {
        0 => format!("Prect{} {} {} {}", rect(rng, wild), rng.below(4), rng.below(2), rng.below(6)),
        1 => format!("Poval{} {} {}", rect(rng, wild), rng.below(2), rng.below(6)),
        2 => format!("Pcircle{}{} {}", pt(rng, wild), radius(rng, wild), rng.below(2)),
        3 => format!("Prrect{}{} {} {}", rect(rng, wild), radii(rng, wild), rng.below(2), rng.below(10)),
        4 => format!("Prxy{}{}{} {}", rect(rng, wild), radius(rng, wild), radius(rng, wild), rng.below(2)),
        5 => {
            let n = rng.below(7);
            let pts: String = (0..n).map(|_| pt(rng, wild)).collect();
            format!("Ppoly {n}{pts} {} {}", rng.below(2), rng.below(4))
        }
        6 => format!("Pline{}{}", pt(rng, wild), pt(rng, wild)),
        _ => {
            // Mostly valid verb sequences, sometimes broken ones.
            let nv = rng.below(9) as usize;
            let mut verbs = Vec::new();
            let mut np = 0;
            let mut nc = 0;
            for i in 0..nv {
                let v = if i == 0 && rng.below(8) != 0 { 0 } else { rng.below(6) as usize };
                np += [1, 1, 2, 2, 3, 0][v];
                nc += (v == 3) as usize;
                verbs.push(v);
            }
            if rng.below(6) == 0 {
                np += 1;
            }
            let vs: String = verbs.iter().map(|v| format!(" {v}")).collect();
            let ps: String = (0..np).map(|_| pt(rng, wild)).collect();
            let cs: String = (0..nc).map(|_| weight(rng, wild)).collect();
            format!("Praw {nv}{vs} {np}{ps} {nc}{cs} {}", rng.below(4))
        }
    }
}

/// A probe point for contains(): near the bounds, on corners and edges,
/// and random.
fn probe(rng: &mut Rng) -> String {
    match rng.below(4) {
        0 => pt(rng, false),
        1 => format!("{}{}", h(rng.below(41) as f32 - 20.0), h(rng.below(41) as f32 - 20.0)),
        2 => format!("{}{}", h((rng.below(81) as f32 - 40.0) * 0.5), h((rng.below(81) as f32 - 40.0) * 0.5)),
        _ => format!("{}{}", h((rng.unit() - 0.5) * 60.0), h((rng.unit() - 0.5) * 60.0)),
    }
}

fn script(rng: &mut Rng, wild: bool, lines: usize) -> String {
    let mut s = String::new();
    let mut saved = 0usize;
    while s.lines().count() < lines {
        match rng.below(10) {
            0..=4 => {
                s.push_str("b\n");
                if rng.below(3) == 0 {
                    s.push_str(&format!("ft {}\n", rng.below(4)));
                }
                if saved > 0 && rng.below(5) == 0 {
                    s.push_str(&format!("from {}\n", rng.below(saved as u64)));
                }
                for _ in 0..rng.below(9) {
                    s.push_str(&builder_op(rng, wild, saved));
                    s.push('\n');
                }
                for _ in 0..rng.below(3) {
                    s.push_str(&format!("bct{}\n", probe(rng)));
                }
                s.push_str(if rng.below(2) == 0 { "snap\n" } else { "det\n" });
                saved += 1;
            }
            5 | 6 => {
                s.push_str(&path_factory(rng, wild));
                s.push('\n');
                saved += 1;
            }
            7 if saved > 0 => {
                let i = rng.below(saved as u64);
                match rng.below(3) {
                    0 => s.push_str(&format!("tr {i}{}\n", pt(rng, wild))),
                    1 => s.push_str(&format!("mft {i} {}\n", rng.below(4))),
                    _ => s.push_str(&format!("vol {i} {}\n", rng.below(2))),
                }
                saved += 1;
            }
            8 if saved > 0 => {
                let i = rng.below(saved as u64);
                for _ in 0..1 + rng.below(6) {
                    s.push_str(&format!("ct {i}{}\n", probe(rng)));
                }
                s.push_str(&format!("eq {i} {}\n", rng.below(saved as u64)));
            }
            _ => match rng.below(3) {
                0 => s.push_str(&format!("rr{}{}\n", rect(rng, wild), radii(rng, wild))),
                1 => s.push_str(&format!("rrxy{}{}{}\n", rect(rng, wild), radius(rng, wild), radius(rng, wild))),
                _ => s.push_str(&format!("rro{}\n", rect(rng, wild))),
            },
        }
    }
    s
}

/// The cases Skia's own tests single out, as fixed scripts.
fn fixed_cases() -> String {
    let f = |v: f32| h(v);
    let mut s = String::new();
    // PathTest test_isRect / test_rect_isRect style contours.
    let contours: &[&[(f32, f32)]] = &[
        &[(0., 0.), (1., 0.), (1., 1.), (0., 1.)],
        &[(0., 0.), (0., 1.), (1., 1.), (1., 0.)],
        &[(0., 0.), (1., 0.), (1., 1.), (0., 1.), (0., 0.)],
        &[(0., 0.), (0.5, 0.), (1., 0.), (1., 1.), (0., 1.)],
        &[(0., 0.), (1., 0.), (1., 1.)],
        &[(0., 0.), (1., 0.), (0., 0.), (1., 0.)],
        &[(0., 0.), (1., 0.), (1., 2.), (0., 1.)],
        &[(1., 0.), (1., 1.), (1., 0.), (1., 1.)],
        &[(0., 0.), (0., 2.), (2., 2.), (2., 0.), (1., 0.)],
        &[(0., 0.), (2., 0.), (2., 2.), (0., 2.), (0., 1.), (0., 0.5)],
    ];
    for c in contours {
        for close in [false, true] {
            s.push_str("b\n");
            for (i, (x, y)) in c.iter().enumerate() {
                s.push_str(&format!("{}{}{}\n", if i == 0 { "m" } else { "l" }, f(*x), f(*y)));
            }
            if close {
                s.push_str("z\n");
            }
            s.push_str("det\n");
        }
    }
    // Arcs at the angles DlPath::MakeArc and the canvas pass.
    for (start, sweep) in [(0., 90.), (0., 360.), (45., -270.), (0., 359.99), (10., 0.), (0., -360.), (30., 1e-5)] {
        for center in [false, true] {
            s.push_str("b\n");
            if center {
                s.push_str(&format!("m{}{}\n", f(5.), f(5.)));
            }
            s.push_str(&format!("at{}{}{}{}{}{} {}\n", f(0.), f(0.), f(10.), f(10.), f(start), f(sweep), !center as i32));
            if center {
                s.push_str("z\n");
            }
            s.push_str("det\n");
        }
    }
    s
}

#[test]
fn skia_path_matches_upstream_cpp() {
    let cpp = build_oracle();
    let rust = Path::new(env!("CARGO_BIN_EXE_skia_path_dump"));
    let seed_base: u64 = std::env::var("SKIA_ORACLE_SEED_BASE").unwrap_or_else(|_| "1".into()).parse().unwrap();
    let mut bytes = compare(&cpp, rust, &fixed_cases());
    for seed in 0..64u64 {
        let mut rng = Rng(seed_base.wrapping_mul(1000).wrapping_add(seed));
        // finite inputs mostly; every fourth script adds infinities, NaN,
        // huge and subnormal values
        let input = script(&mut rng, seed % 4 == 3, 600);
        bytes += compare(&cpp, rust, &input);
    }
    eprintln!("skia_path oracle: 65 scripts, {bytes} bytes identical");
}
