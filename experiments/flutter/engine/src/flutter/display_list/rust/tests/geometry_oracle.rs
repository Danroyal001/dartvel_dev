// Not an upstream file: byte comparison of the Rust DlRegion and DlRTree with
// unchanged upstream dl_region.cc and dl_rtree.cc. Upstream's
// TestAgainstSkRegion (dl_region_unittests.cc) checks DlRegion against
// SkRegion on random rectangles; Skia is not part of the port, so the same
// loop (max sizes 100/400/800, 1/10/100/1000 rects per side, positions
// 0..4000) runs here against upstream's own DlRegion, with more outputs
// compared per case.
//
// Upstream source: DL_UPSTREAM_SRC (an engine `src` directory holding
// `flutter/display_list`, `flutter/impeller/geometry` and `flutter/fml` at the
// pinned commit), default the experiments tree's own `engine/src`. The
// compiler is DL_GEOMETRY_ORACLE_CXX, default `clang++`. A missing compiler
// or source fails the test; there is no silent skip.
#![forbid(unsafe_code)]
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

fn build_oracle() -> PathBuf {
    let manifest = Path::new(env!("CARGO_MANIFEST_DIR"));
    let src = match std::env::var("DL_UPSTREAM_SRC") {
        Ok(dir) => PathBuf::from(dir),
        Err(_) => manifest.join("../../../.."),
    };
    let src = src.canonicalize().expect("DL_UPSTREAM_SRC");
    let work = std::env::temp_dir().join(format!("display-list-geometry-oracle-{}", std::process::id()));
    std::fs::create_dir_all(&work).unwrap();
    let binary = work.join("geometry_dump");
    let cxx = std::env::var("DL_GEOMETRY_ORACLE_CXX").unwrap_or_else(|_| "clang++".into());
    let output = Command::new(&cxx)
        .args(["-std=c++20", "-O2", "-DNDEBUG", "-fno-exceptions", "-fno-rtti"])
        // libstdc++ does not reach <cstring> through the headers dl_region.cc
        // includes, as libc++ does.
        .args(["-include", "cstring"])
        .arg("-I")
        .arg(&src)
        .arg("-I")
        .arg(src.join("flutter"))
        .arg("-I")
        .arg(manifest.join("oracle/shim"))
        .arg(manifest.join("oracle/geometry_dump.cc"))
        .arg(src.join("flutter/display_list/geometry/dl_region.cc"))
        .arg(src.join("flutter/display_list/geometry/dl_rtree.cc"))
        .arg(src.join("flutter/display_list/dl_color.cc"))
        .arg(src.join("flutter/display_list/dl_storage.cc"))
        .arg(src.join("flutter/fml/logging.cc"))
        .arg(src.join("flutter/fml/log_settings.cc"))
        .arg(src.join("flutter/fml/log_settings_state.cc"))
        .arg("-o")
        .arg(&binary)
        .output()
        .unwrap_or_else(|e| panic!("C++ oracle compiler {cxx}: {e}"));
    assert!(output.status.success(), "C++ build failed: {}", String::from_utf8_lossy(&output.stderr));
    binary
}

fn run(binary: &Path, input: &str) -> Vec<u8> {
    let input_path = std::env::temp_dir().join(format!(
        "display-list-geometry-input-{}-{}",
        std::process::id(),
        binary.file_name().unwrap().to_string_lossy()
    ));
    std::fs::write(&input_path, input).unwrap();
    let output = Command::new(binary)
        .stdin(std::fs::File::open(&input_path).unwrap())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .output()
        .unwrap();
    std::fs::remove_file(input_path).unwrap();
    assert!(output.status.success(), "{}: {}", binary.display(), String::from_utf8_lossy(&output.stderr));
    assert!(output.stderr.is_empty(), "unexpected stderr");
    output.stdout
}

fn compare(cpp: &Path, rust: &Path, input: &str) {
    let expected = run(cpp, input);
    let actual = run(rust, input);
    if expected != actual {
        let e = String::from_utf8_lossy(&expected);
        let a = String::from_utf8_lossy(&actual);
        let index = e.lines().zip(a.lines()).position(|(x, y)| x != y).unwrap_or(0);
        panic!(
            "oracle difference at line {index}: C++ {:?}, Rust {:?}",
            e.lines().nth(index),
            a.lines().nth(index)
        );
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
    fn range(&mut self, lo: i64, hi: i64) -> i64 {
        lo + (self.next() % ((hi - lo + 1) as u64)) as i64
    }
}

fn irects(rng: &mut Rng, count: usize, pos: i64, max_size: i64) -> String {
    let mut s = format!(" {count}");
    for _ in 0..count {
        let (x, y) = (rng.range(0, pos), rng.range(0, pos));
        let (w, h) = (rng.range(1, max_size), rng.range(1, max_size));
        s.push_str(&format!(" {x} {y} {} {}", x + w, y + h));
    }
    s
}

#[test]
fn region_and_rtree_match_upstream_cpp() {
    let cpp = build_oracle();
    let rust = Path::new(env!("CARGO_BIN_EXE_display_list_geometry_dump"));
    let seed: u64 = std::env::var("DL_ORACLE_SEED_BASE").unwrap_or_else(|_| "1".into()).parse().unwrap();
    let mut rng = Rng(seed);

    // TestAgainstSkRegion's loop.
    for max_size in [100, 400, 800] {
        for iterations_1 in [1usize, 10, 100, 1000] {
            let mut input = String::new();
            for iterations_2 in [1usize, 10, 100, 1000] {
                input.push_str("region");
                input.push_str(&irects(&mut rng, iterations_1, 4000, max_size));
                input.push_str(&irects(&mut rng, iterations_2, 4000, max_size));
                input.push('\n');
            }
            compare(&cpp, rust, &input);
        }
    }

    // Dense, touching and negative coordinates, and the binary-search paths
    // (more than 10 lines on one side, starting below the other's top).
    let mut input = String::new();
    for _ in 0..200 {
        let n1 = rng.range(0, 40) as usize;
        let n2 = rng.range(0, 40) as usize;
        let pos = rng.range(4, 200);
        let size = rng.range(1, 30);
        let mut a = irects(&mut rng, n1, pos, size);
        let b = irects(&mut rng, n2, pos, size);
        if rng.range(0, 3) == 0 {
            // Shift side a far down so binary search applies.
            let shifted: Vec<String> = a
                .split_ascii_whitespace()
                .enumerate()
                .map(|(i, w)| {
                    if i > 0 && (i % 4 == 2 || i % 4 == 0) { (w.parse::<i64>().unwrap() + 150).to_string() } else { w.to_string() }
                })
                .collect();
            a = format!(" {}", shifted.join(" "));
        }
        let negate = rng.range(0, 4) == 0;
        if negate {
            a = a
                .split_ascii_whitespace()
                .enumerate()
                .map(|(i, w)| if i == 0 { w.to_string() } else { (w.parse::<i64>().unwrap() - 100).to_string() })
                .fold(String::new(), |s, w| s + " " + &w);
        }
        input.push_str(&format!("region{a}{b}\n"));
    }
    compare(&cpp, rust, &input);

    // R-trees: integer-aligned and fractional rects, empty and NaN rects
    // (never indexed), and queries that hit, miss, are empty or infinite.
    let specials = [0.0f32, -0.0, 0.25, 0.5, f32::NAN, f32::INFINITY, f32::NEG_INFINITY];
    for count in [0usize, 1, 2, 10, 11, 12, 121, 122, 500] {
        let mut input = String::from("rtree");
        let value = |rng: &mut Rng| -> f32 {
            if rng.range(0, 30) == 0 {
                specials[rng.range(0, specials.len() as i64 - 1) as usize]
            } else {
                rng.range(-200, 2000) as f32 / if rng.range(0, 2) == 0 { 1.0 } else { 4.0 }
            }
        };
        input.push_str(&format!(" {count}"));
        for _ in 0..count {
            let (l, t) = (value(&mut rng), value(&mut rng));
            let (w, h) = (rng.range(-2, 60) as f32 / 2.0, rng.range(-2, 60) as f32 / 2.0);
            input.push_str(&format!(" {} {} {} {}", l.to_bits(), t.to_bits(), (l + w).to_bits(), (t + h).to_bits()));
        }
        let queries = 24;
        input.push_str(&format!(" {queries}"));
        for q in 0..queries {
            let (l, t, r, b) = match q {
                0 => (f32::NEG_INFINITY, f32::NEG_INFINITY, f32::INFINITY, f32::INFINITY),
                1 => (0.0, 0.0, 0.0, 0.0),
                2 => (-1e6, -1e6, 1e6, 1e6),
                _ => {
                    let (l, t) = (value(&mut rng), value(&mut rng));
                    (l, t, l + rng.range(0, 400) as f32, t + rng.range(0, 400) as f32)
                }
            };
            input.push_str(&format!(" {} {} {} {}", l.to_bits(), t.to_bits(), r.to_bits(), b.to_bits()));
        }
        input.push('\n');
        compare(&cpp, rust, &input);
    }
    // Colors: every space, in-range and extended components, clamped
    // alpha, opacities around the modulation edges. Inputs whose upstream
    // result is undefined (NaN components, or out-of-range components
    // converted to 8 bits in sRGB) are left out.
    let mut input = String::new();
    let unit = |rng: &mut Rng| -> f32 {
        match rng.range(0, 9) {
            0 => 0.0,
            1 => 1.0,
            2 => -0.0,
            3 => rng.range(0, 255) as f32 / 255.0,
            _ => rng.range(0, 1_000_000) as f32 / 1_000_000.0,
        }
    };
    for case in 0..4000 {
        let space = case % 3;
        let alpha = match rng.range(0, 5) {
            0 => rng.range(-100, 200) as f32 / 100.0,
            1 => f32::INFINITY,
            2 => f32::NEG_INFINITY,
            _ => unit(&mut rng),
        };
        let component = |rng: &mut Rng| -> f32 {
            if space == 0 { unit(rng) } else { rng.range(-1500, 2500) as f32 / 1000.0 }
        };
        let (r, g, b) = (component(&mut rng), component(&mut rng), component(&mut rng));
        let opacity = match rng.range(0, 4) {
            0 => rng.range(-2, 3) as f32 / 2.0,
            _ => unit(&mut rng),
        };
        input.push_str(&format!(
            "color {} {} {} {} {space} {}\n",
            alpha.to_bits(),
            r.to_bits(),
            g.to_bits(),
            b.to_bits(),
            opacity.to_bits()
        ));
    }
    compare(&cpp, rust, &input);

    // Storage: growth across page and power-of-two edges, then trim.
    let mut input = String::new();
    for _ in 0..100 {
        let n = rng.range(1, 30);
        input.push_str(&format!("storage {n}"));
        for _ in 0..n {
            let bytes = match rng.range(0, 4) {
                0 => 4096,
                1 => rng.range(1, 9000),
                _ => rng.range(1, 300),
            };
            input.push_str(&format!(" {bytes}"));
        }
        input.push('\n');
    }
    compare(&cpp, rust, &input);
    std::fs::remove_dir_all(cpp.parent().unwrap()).unwrap();
}
