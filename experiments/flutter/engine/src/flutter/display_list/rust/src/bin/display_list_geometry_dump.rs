// Not an upstream file: the Rust side of oracle/geometry_dump.cc; same input,
// same output, for byte comparison with upstream dl_region and dl_rtree.
#![forbid(unsafe_code)]
use std::io::{Read, Write};

use display_list::dl_color::{DlColor, DlColorSpace};
use display_list::dl_storage::DisplayListStorage;
use display_list::geometry::dl_geometry_types::{DlIRect, DlRect};
use display_list::geometry::dl_region::DlRegion;
use display_list::geometry::dl_rtree::DlRTree;

fn irect(out: &mut String, r: &DlIRect) {
    out.push_str(&format!(" [{} {} {} {}]", r.get_left(), r.get_top(), r.get_right(), r.get_bottom()));
}

fn rect(out: &mut String, r: &DlRect) {
    out.push_str(&format!(
        " [{:08x} {:08x} {:08x} {:08x}]",
        r.get_left().to_bits(),
        r.get_top().to_bits(),
        r.get_right().to_bits(),
        r.get_bottom().to_bits()
    ));
}

fn region(out: &mut String, name: &str, region: &DlRegion) {
    out.push_str(&format!(
        "{name} empty={} simple={} complex={} bounds",
        region.is_empty() as i32,
        region.is_simple() as i32,
        region.is_complex() as i32
    ));
    irect(out, region.bounds());
    out.push_str(&format!("\n{name} rects"));
    for r in region.get_rects(false) {
        irect(out, &r);
    }
    out.push_str(&format!("\n{name} deband"));
    for r in region.get_rects(true) {
        irect(out, &r);
    }
    out.push('\n');
}

fn main() {
    let mut input = String::new();
    std::io::stdin().read_to_string(&mut input).unwrap();
    let mut out = String::new();
    let input: &'static str = Box::leak(input.into_boxed_str());
    let mut words = input.split_ascii_whitespace();
    let mut take = move || words.next();
    while let Some(op) = take() {
        let mut int = |take: &mut dyn FnMut() -> Option<&'static str>| -> i64 { take().unwrap().parse().unwrap() };
        let mut irects = |take: &mut dyn FnMut() -> Option<&'static str>| -> Vec<DlIRect> {
            let n = int(take);
            (0..n)
                .map(|_| {
                    let v: Vec<i32> = (0..4).map(|_| int(take) as i32).collect();
                    DlIRect::make_ltrb(v[0], v[1], v[2], v[3])
                })
                .collect()
        };
        match op {
            "region" => {
                let rects1 = irects(&mut take);
                let rects2 = irects(&mut take);
                let region1 = DlRegion::from_rects(&rects1);
                let region2 = DlRegion::from_rects(&rects2);
                region(&mut out, "a", &region1);
                region(&mut out, "b", &region2);
                out.push_str(&format!(
                    "intersects {} {}\n",
                    region1.intersects(&region2) as i32,
                    region2.intersects(&region1) as i32
                ));
                out.push_str("intersects-rect");
                for r in region2.get_rects(true) {
                    out.push_str(&format!(" {}", region1.intersects_rect(&r) as i32));
                }
                for r in &rects1 {
                    out.push_str(&format!(" {}", region2.intersects_rect(r) as i32));
                }
                out.push('\n');
                region(&mut out, "union", &DlRegion::make_union(&region1, &region2));
                region(&mut out, "intersection", &DlRegion::make_intersection(&region1, &region2));
                if let Some(first) = rects1.first() {
                    region(&mut out, "single", &DlRegion::from_rect(first));
                    region(&mut out, "single-union", &DlRegion::make_union(&DlRegion::from_rect(first), &region2));
                    region(
                        &mut out,
                        "single-intersection",
                        &DlRegion::make_intersection(&region2, &DlRegion::from_rect(first)),
                    );
                }
            }
            "rtree" => {
                let mut rects_of = |take: &mut dyn FnMut() -> Option<&'static str>| -> Vec<DlRect> {
                    let n = int(take);
                    (0..n)
                        .map(|_| {
                            let v: Vec<f32> = (0..4).map(|_| f32::from_bits(int(take) as u32)).collect();
                            DlRect::make_ltrb(v[0], v[1], v[2], v[3])
                        })
                        .collect()
                };
                let rects = rects_of(&mut take);
                let queries = rects_of(&mut take);
                let ids: Vec<i32> = (0..rects.len()).map(|i| (i * 7 + 3) as i32).collect();
                for variant in 0..3 {
                    let tree = match variant {
                        0 => DlRTree::new(&rects, None),
                        1 => DlRTree::new(&rects, Some(&ids)),
                        _ => DlRTree::with_predicate(&rects, Some(&ids), |id| id % 3 != 0, -7),
                    };
                    out.push_str(&format!(
                        "tree {variant} leaves={} nodes={} bytes={} bounds",
                        tree.leaf_count(),
                        tree.node_count(),
                        tree.bytes_used()
                    ));
                    rect(&mut out, tree.bounds());
                    out.push('\n');
                    for i in -1..=tree.leaf_count() {
                        out.push_str(&format!("leaf {i} id={}", tree.id(i)));
                        rect(&mut out, tree.bounds_at(i));
                        out.push('\n');
                    }
                    region(&mut out, "tree-region", tree.region());
                    for q in &queries {
                        let mut results = Vec::new();
                        tree.search(q, &mut results);
                        out.push_str("search");
                        for r in results {
                            out.push_str(&format!(" {r}"));
                        }
                        out.push_str("\nconsolidate");
                        for r in tree.search_and_consolidate_rects(q, true) {
                            rect(&mut out, &r);
                        }
                        out.push_str("\nconsolidate-nodeband");
                        for r in tree.search_and_consolidate_rects(q, false) {
                            rect(&mut out, &r);
                        }
                        out.push('\n');
                        region(&mut out, "query-region", &tree.region_query(q));
                    }
                }
            }
            "color" => {
                let bits: Vec<u32> = (0..4).map(|_| int(&mut take) as u32).collect();
                let space = match int(&mut take) {
                    0 => DlColorSpace::SRGB,
                    1 => DlColorSpace::ExtendedSRGB,
                    _ => DlColorSpace::DisplayP3,
                };
                let opacity = f32::from_bits(int(&mut take) as u32);
                let f = |i: usize| f32::from_bits(bits[i]);
                let color = DlColor::with_space(f(0), f(1), f(2), f(3), space);
                let print = |out: &mut String, name: &str, c: &DlColor| {
                    out.push_str(&format!(
                        "{name} {:08x} {:08x} {:08x} {:08x} {}\n",
                        c.get_alpha_f().to_bits(),
                        c.get_red_f().to_bits(),
                        c.get_green_f().to_bits(),
                        c.get_blue_f().to_bits(),
                        c.get_color_space() as i32
                    ));
                };
                print(&mut out, "color", &color);
                let srgb = color.with_color_space(DlColorSpace::SRGB);
                print(&mut out, "srgb", &srgb);
                print(&mut out, "extended", &color.with_color_space(DlColorSpace::ExtendedSRGB));
                out.push_str(&format!(
                    "argb {:08x} opaque={} transparent={}\n",
                    color.argb(),
                    color.is_opaque() as i32,
                    color.is_transparent() as i32
                ));
                out.push_str(&format!(
                    "channels {} {} {} {}\n",
                    srgb.get_alpha(),
                    srgb.get_red(),
                    srgb.get_green(),
                    srgb.get_blue()
                ));
                print(&mut out, "modulated", &srgb.modulate_opacity(opacity));
                print(&mut out, "with", &srgb.with_alpha(0x12).with_red(0x34).with_green(0x56).with_blue(0x78));
                print(
                    &mut out,
                    "withf",
                    &color.with_alpha_f(opacity).with_red_f(f(3)).with_green_f(f(1)).with_blue_f(f(2)),
                );
                out.push_str(&format!(
                    "close {} {} eq {}\n",
                    color.is_close(&srgb) as i32,
                    color.is_close_delta(&srgb, opacity) as i32,
                    (color == srgb) as i32
                ));
                out.push_str(&format!(
                    "alpha {} opacity {:08x}\n",
                    DlColor::to_alpha(srgb.get_alpha_f()),
                    DlColor::to_opacity((bits[0] & 0xff) as u8).to_bits()
                ));
            }
            "storage" => {
                let n = int(&mut take) as usize;
                let mut storage = DisplayListStorage::new();
                for i in 0..n {
                    let bytes = int(&mut take) as usize;
                    let offset = storage.size();
                    let block = storage.allocate(bytes);
                    for (k, byte) in block.iter_mut().enumerate() {
                        *byte = (i + k) as u8;
                    }
                    out.push_str(&format!(
                        "storage size={} capacity={} offset={offset}\n",
                        storage.size(),
                        storage.capacity()
                    ));
                }
                storage.trim();
                let mut sum: u32 = 0;
                for byte in storage.as_slice() {
                    sum = sum.wrapping_mul(31).wrapping_add(*byte as u32);
                }
                out.push_str(&format!(
                    "trim size={} capacity={} sum={sum} next={}\n",
                    storage.size(),
                    storage.capacity(),
                    DisplayListStorage::next_power_of_two_size(n * 1000 + 1)
                ));
            }
            _ => {
                eprintln!("unknown op {op}");
                std::process::exit(1);
            }
        }
    }
    std::io::stdout().write_all(out.as_bytes()).unwrap();
}
