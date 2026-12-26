// Port of flutter/display_list/geometry/dl_rtree_unittests.cc. The three
// debug-only death tests (null rect list with a count, negative count, null
// results vector) have no Rust counterpart: a slice carries its own length
// and cannot be null, and `results` is a `&mut Vec`. Every other TEST is
// ported in order.
#![forbid(unsafe_code)]
use display_list::geometry::dl_geometry_types::{DlIRect, DlRect};
use display_list::geometry::dl_rtree::DlRTree;

fn xywh(x: i32, y: i32, w: i32, h: i32) -> DlRect {
    DlRect::make_xywh(x as f32, y as f32, w as f32, h as f32)
}
fn ltrb(l: i32, t: i32, r: i32, b: i32) -> DlRect {
    DlRect::make_ltrb(l as f32, t as f32, r as f32, b as f32)
}

#[test]
fn null_rect_list_zero_count() {
    let tree = DlRTree::new(&[], None);
    assert_eq!(tree.leaf_count(), 0);
    assert_eq!(tree.node_count(), 0);
    let mut results = Vec::new();
    let huge = DlRect::make_ltrb(-1e6, -1e6, 1e6, 1e6);
    tree.search(&huge, &mut results);
    assert_eq!(results.len(), 0);
    let list = tree.search_and_consolidate_rects(&huge, true);
    assert_eq!(list.len(), 0);
}

#[test]
fn many_sizes() {
    // A diagonal of non-overlapping 10x10 rectangles spaced 20 pixels apart.
    const K_MAX_N: i32 = 250;
    let rects: Vec<DlRect> = (0..=K_MAX_N).map(|i| xywh(i * 20, i * 20, 10, 10)).collect();
    let ids: Vec<i32> = (0..=K_MAX_N).map(|i| i + 42).collect();
    let mut results = Vec::new();
    for n in 0..=K_MAX_N {
        let tree = DlRTree::new(&rects[..n as usize], Some(&ids));
        let desc = format!("node count = {n}");
        assert_eq!(tree.leaf_count(), n, "{desc}");
        assert!(tree.node_count() >= n, "{desc}");
        assert_eq!(tree.id(-1), -1, "{desc}");
        assert_eq!(*tree.bounds_at(-1), DlRect::default(), "{desc}");
        assert_eq!(tree.id(n), -1, "{desc}");
        assert_eq!(*tree.bounds_at(n), DlRect::default(), "{desc}");
        results.clear();
        tree.search(&DlRect::default(), &mut results);
        assert_eq!(results.len(), 0, "{desc}");
        results.clear();
        tree.search(&ltrb(2, 2, 8, 8), &mut results);
        if n == 0 {
            assert_eq!(results.len(), 0, "{desc}");
        } else {
            assert_eq!(results.len(), 1, "{desc}");
            assert_eq!(results[0], 0, "{desc}");
            assert_eq!(tree.id(results[0]), ids[0], "{desc}");
            assert_eq!(*tree.bounds_at(results[0]), rects[0], "{desc}");
            for i in 1..n {
                results.clear();
                let query = xywh(i * 20 + 2, i * 20 + 2, 6, 6);
                tree.search(&query, &mut results);
                assert_eq!(results.len(), 1, "{desc}");
                assert_eq!(results[0], i, "{desc}");
                assert_eq!(tree.id(results[0]), ids[i as usize], "{desc}");
                assert_eq!(*tree.bounds_at(results[0]), rects[i as usize], "{desc}");
                let list = tree.search_and_consolidate_rects(&query, true);
                assert_eq!(list.len(), 1);
                assert_eq!(*list.front().unwrap(), rects[i as usize]);
            }
        }
    }
}

#[test]
fn huge_size() {
    const N: i32 = 10000;
    let rects: Vec<DlRect> = (0..N).map(|i| xywh(i * 20, i * 20, 10, 10)).collect();
    let ids: Vec<i32> = (0..N).map(|i| i + 42).collect();
    let tree = DlRTree::new(&rects, Some(&ids));
    assert_eq!(tree.leaf_count(), N);
    assert!(tree.node_count() >= N);
    assert_eq!(tree.id(-1), -1);
    assert_eq!(*tree.bounds_at(-1), DlRect::default());
    assert_eq!(tree.id(N), -1);
    assert_eq!(*tree.bounds_at(N), DlRect::default());
    let mut results = Vec::new();
    tree.search(&DlRect::default(), &mut results);
    assert_eq!(results.len(), 0);
    for i in 0..N {
        results.clear();
        tree.search(&xywh(i * 20 + 2, i * 20 + 2, 6, 6), &mut results);
        assert_eq!(results.len(), 1);
        assert_eq!(results[0], i);
        assert_eq!(tree.id(results[0]), ids[i as usize]);
        assert_eq!(*tree.bounds_at(results[0]), rects[i as usize]);
    }
}

#[test]
fn grid() {
    const ROWS: i32 = 10;
    const COLS: i32 = 10;
    const N: i32 = ROWS * COLS;
    let mut rects = vec![DlRect::default(); N as usize];
    let mut ids = vec![0; N as usize];
    for r in 0..ROWS {
        let y = r * 20 + 5;
        for c in 0..COLS {
            let x = c * 20 + 5;
            let i = (r * COLS + c) as usize;
            rects[i] = xywh(x, y, 10, 10);
            ids[i] = i as i32 + 42;
        }
    }
    let tree = DlRTree::new(&rects, Some(&ids));
    assert_eq!(tree.leaf_count(), N);
    assert!(tree.node_count() >= N);
    assert_eq!(tree.id(-1), -1);
    assert_eq!(*tree.bounds_at(-1), DlRect::default());
    assert_eq!(tree.id(N), -1);
    assert_eq!(*tree.bounds_at(N), DlRect::default());
    let mut results = Vec::new();
    tree.search(&DlRect::default(), &mut results);
    assert_eq!(results.len(), 0);
    // Testing each rect for a single hit
    for r in 0..ROWS {
        let y = r * 20 + 5;
        for c in 0..COLS {
            let x = c * 20 + 5;
            let i = r * COLS + c;
            let desc = format!("row {}, col {}", r + 1, c + 1);
            results.clear();
            let query = xywh(x + 2, y + 2, 6, 6);
            tree.search(&query, &mut results);
            assert_eq!(results.len(), 1, "{desc}");
            assert_eq!(results[0], i, "{desc}");
            assert_eq!(tree.id(results[0]), ids[i as usize], "{desc}");
            assert_eq!(*tree.bounds_at(results[0]), rects[i as usize], "{desc}");
            let list = tree.search_and_consolidate_rects(&query, true);
            assert_eq!(list.len(), 1);
            assert_eq!(*list.front().unwrap(), rects[i as usize]);
        }
    }
    // Testing inside each gap for no hits
    for r in 1..ROWS {
        let y = r * 20 + 5;
        for c in 1..COLS {
            let x = c * 20 + 5;
            let desc = format!("row {}, col {}", r + 1, c + 1);
            results.clear();
            let query = xywh(x - 8, y - 8, 6, 6);
            tree.search(&query, &mut results);
            assert_eq!(results.len(), 0, "{desc}");
            let list = tree.search_and_consolidate_rects(&query, true);
            assert_eq!(list.len(), 0, "{desc}");
        }
    }
    // Spanning each gap for a quad of hits
    for r in 1..ROWS {
        let y = r * 20 + 5;
        for c in 1..COLS {
            let x = c * 20 + 5;
            let i = r * COLS + c;
            let desc = format!("row {}, col {}", r + 1, c + 1);
            results.clear();
            let query = xywh(x - 11, y - 11, 12, 12);
            tree.search(&query, &mut results);
            assert_eq!(results.len(), 4, "{desc}");
            for (k, expected) in [i - COLS - 1, i - COLS, i - 1, i].into_iter().enumerate() {
                assert_eq!(results[k], expected, "{desc}");
                assert_eq!(tree.id(results[k]), ids[expected as usize], "{desc}");
                assert_eq!(*tree.bounds_at(results[k]), rects[expected as usize], "{desc}");
            }
            let mut list = tree.search_and_consolidate_rects(&query, true);
            assert_eq!(list.len(), 4);
            for remove in [i - COLS - 1, i - COLS, i - 1, i] {
                let target = rects[remove as usize];
                list = list.into_iter().filter(|rect| *rect != target).collect();
            }
            assert_eq!(list.len(), 0);
        }
    }
}

#[test]
fn overlapping_rects() {
    let mut rects = [DlRect::default(); 9];
    for r in 0..3 {
        let y = 15 + 20 * r;
        for c in 0..3 {
            let x = 15 + 20 * c;
            rects[(r * 3 + c) as usize] = ltrb(x - 15, y - 15, x + 15, y + 15);
        }
    }
    let tree = DlRTree::new(&rects, None);
    // Tiny rects only intersecting a single source rect
    for r in 0..3 {
        let y = 15 + 20 * r;
        for c in 0..3 {
            let x = 15 + 20 * c;
            let query = ltrb(x - 1, y - 1, x + 1, y + 1);
            let list = tree.search_and_consolidate_rects(&query, true);
            assert_eq!(list.len(), 1);
            assert_eq!(*list.front().unwrap(), rects[(r * 3 + c) as usize]);
        }
    }
    // Wide rects intersecting 3 source rects horizontally
    for r in 0..3 {
        let c = 1;
        let y = 15 + 20 * r;
        let x = 15 + 20 * c;
        let query = ltrb(x - 6, y - 1, x + 6, y + 1);
        let list = tree.search_and_consolidate_rects(&query, true);
        assert_eq!(list.len(), 1);
        assert_eq!(*list.front().unwrap(), ltrb(x - 35, y - 15, x + 35, y + 15));
    }
    // Tall rects intersecting 3 source rects vertically
    for c in 0..3 {
        let r = 1;
        let x = 15 + 20 * c;
        let y = 15 + 20 * r;
        let query = ltrb(x - 1, y - 6, x + 1, y + 6);
        let list = tree.search_and_consolidate_rects(&query, true);
        assert_eq!(list.len(), 1);
        assert_eq!(*list.front().unwrap(), ltrb(x - 15, y - 35, x + 15, y + 35));
    }
    // Finally intersecting all 9 rects
    let query = ltrb(35 - 6, 35 - 6, 35 + 6, 35 + 6);
    let list = tree.search_and_consolidate_rects(&query, true);
    assert_eq!(list.len(), 1);
    assert_eq!(*list.front().unwrap(), ltrb(0, 0, 70, 70));
}

#[test]
fn region() {
    let rect: Vec<DlRect> = (0..9).map(|i| xywh(i * 10, i * 10, 20, 20)).collect();
    let rtree = DlRTree::new(&rect, None);
    let region = rtree.region();
    let rects = region.get_rects(true);
    let expected_rects = [
        DlIRect::make_ltrb(0, 0, 20, 10),
        DlIRect::make_ltrb(0, 10, 30, 20),
        DlIRect::make_ltrb(10, 20, 40, 30),
        DlIRect::make_ltrb(20, 30, 50, 40),
        DlIRect::make_ltrb(30, 40, 60, 50),
        DlIRect::make_ltrb(40, 50, 70, 60),
        DlIRect::make_ltrb(50, 60, 80, 70),
        DlIRect::make_ltrb(60, 70, 90, 80),
        DlIRect::make_ltrb(70, 80, 100, 90),
        DlIRect::make_ltrb(80, 90, 100, 100),
    ];
    assert_eq!(rects.len(), expected_rects.len());
}
