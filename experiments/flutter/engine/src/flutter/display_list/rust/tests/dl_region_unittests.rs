// Port of flutter/display_list/geometry/dl_region_unittests.cc. Every TEST is
// ported in order. TestAgainstSkRegion compares with SkRegion, which is not
// ported (Skia is out of scope); its loop runs here against the upstream C++
// DlRegion instead, in tests/region_oracle.rs.
#![forbid(unsafe_code)]
use display_list::geometry::dl_geometry_types::DlIRect;
use display_list::geometry::dl_region::DlRegion;

fn xywh(x: i32, y: i32, w: i32, h: i32) -> DlIRect {
    DlIRect::make_xywh(x, y, w, h)
}
fn ltrb(l: i32, t: i32, r: i32, b: i32) -> DlIRect {
    DlIRect::make_ltrb(l, t, r, b)
}

#[test]
fn empty_region() {
    let region = DlRegion::new();
    assert!(region.is_empty());
    assert!(region.get_rects(true).is_empty());
}

#[test]
fn single_rectangle() {
    let region = DlRegion::from_rects(&[ltrb(10, 10, 50, 50)]);
    let rects = region.get_rects(true);
    assert_eq!(rects.len(), 1);
    assert_eq!(rects[0], ltrb(10, 10, 50, 50));
}

#[test]
fn non_overlapping_rectangles1() {
    let rects_in: Vec<DlIRect> = (0..10).map(|i| xywh(50 * i, 50 * i, 50, 50)).collect();
    let region = DlRegion::from_rects(&rects_in);
    let rects = region.get_rects(true);
    let expected: Vec<DlIRect> = (0..10)
        .map(|i| ltrb(50 * i, 50 * i, 50 * i + 50, 50 * i + 50))
        .collect();
    assert_eq!(rects, expected);
}

#[test]
fn non_overlapping_rectangles2() {
    let region = DlRegion::from_rects(&[
        xywh(5, 5, 10, 10),
        xywh(25, 5, 10, 10),
        xywh(5, 25, 10, 10),
        xywh(25, 25, 10, 10),
    ]);
    let rects = region.get_rects(true);
    let expected = vec![
        xywh(5, 5, 10, 10),
        xywh(25, 5, 10, 10),
        xywh(5, 25, 10, 10),
        xywh(25, 25, 10, 10),
    ];
    assert_eq!(rects, expected);
}

#[test]
fn non_overlapping_rectangles3() {
    let region = DlRegion::from_rects(&[
        xywh(0, 0, 10, 10),
        xywh(-11, -11, 10, 10),
        xywh(11, 11, 10, 10),
        xywh(-11, 0, 10, 10),
        xywh(0, 11, 10, 10),
        xywh(0, -11, 10, 10),
        xywh(11, 0, 10, 10),
        xywh(11, -11, 10, 10),
        xywh(-11, 11, 10, 10),
    ]);
    let rects = region.get_rects(true);
    let expected = vec![
        xywh(-11, -11, 10, 10),
        xywh(0, -11, 10, 10),
        xywh(11, -11, 10, 10),
        xywh(-11, 0, 10, 10),
        xywh(0, 0, 10, 10),
        xywh(11, 0, 10, 10),
        xywh(-11, 11, 10, 10),
        xywh(0, 11, 10, 10),
        xywh(11, 11, 10, 10),
    ];
    assert_eq!(rects, expected);
}

#[test]
fn merge_touching_rectangles() {
    let region = DlRegion::from_rects(&[
        xywh(0, 0, 10, 10),
        xywh(-10, -10, 10, 10),
        xywh(10, 10, 10, 10),
        xywh(-10, 0, 10, 10),
        xywh(0, 10, 10, 10),
        xywh(0, -10, 10, 10),
        xywh(10, 0, 10, 10),
        xywh(10, -10, 10, 10),
        xywh(-10, 10, 10, 10),
    ]);
    let rects = region.get_rects(true);
    assert_eq!(rects, vec![xywh(-10, -10, 30, 30)]);
}

#[test]
fn overlapping_rectangles() {
    let rects_in: Vec<DlIRect> = (0..10).map(|i| xywh(10 * i, 10 * i, 50, 50)).collect();
    let region = DlRegion::from_rects(&rects_in);
    let rects = region.get_rects(true);
    let expected = vec![
        ltrb(0, 0, 50, 10),
        ltrb(0, 10, 60, 20),
        ltrb(0, 20, 70, 30),
        ltrb(0, 30, 80, 40),
        ltrb(0, 40, 90, 50),
        ltrb(10, 50, 100, 60),
        ltrb(20, 60, 110, 70),
        ltrb(30, 70, 120, 80),
        ltrb(40, 80, 130, 90),
        ltrb(50, 90, 140, 100),
        ltrb(60, 100, 140, 110),
        ltrb(70, 110, 140, 120),
        ltrb(80, 120, 140, 130),
        ltrb(90, 130, 140, 140),
    ];
    assert_eq!(rects, expected);
}

#[test]
fn deband() {
    let region = DlRegion::from_rects(&[
        xywh(0, 0, 50, 50),
        xywh(60, 0, 20, 20),
        xywh(90, 0, 50, 50),
    ]);

    let rects_with_deband = region.get_rects(true);
    let expected = vec![xywh(60, 0, 20, 20), xywh(0, 0, 50, 50), xywh(90, 0, 50, 50)];
    assert_eq!(rects_with_deband, expected);

    let rects_without_deband = region.get_rects(false);
    let expected_without_deband = vec![
        xywh(0, 0, 50, 20),
        xywh(60, 0, 20, 20),
        xywh(90, 0, 50, 20),
        xywh(0, 20, 50, 30),
        xywh(90, 20, 50, 30),
    ];
    assert_eq!(rects_without_deband, expected_without_deband);
}

#[test]
fn intersects1() {
    let region1 = DlRegion::from_rects(&[xywh(0, 0, 20, 20), xywh(20, 20, 20, 20)]);
    let region2 = DlRegion::from_rects(&[xywh(20, 0, 20, 20), xywh(0, 20, 20, 20)]);
    assert!(!region1.intersects(&region2));
    assert!(!region2.intersects(&region1));

    assert!(region1.intersects_rect(region2.bounds()));
    assert!(region2.intersects_rect(region1.bounds()));

    assert!(region1.intersects_rect(&xywh(0, 0, 20, 20)));
    assert!(!region1.intersects_rect(&xywh(20, 0, 20, 20)));

    assert!(region1.intersects(&DlRegion::from_rects(&[xywh(0, 0, 20, 20)])));
    assert!(!region1.intersects(&DlRegion::from_rects(&[xywh(20, 0, 20, 20)])));

    assert!(!region1.intersects_rect(&xywh(-1, -1, 1, 1)));
    assert!(region1.intersects_rect(&xywh(0, 0, 1, 1)));

    assert!(!region1.intersects_rect(&xywh(40, 40, 1, 1)));
    assert!(region1.intersects_rect(&xywh(39, 39, 1, 1)));
}

#[test]
fn intersects2() {
    let region1 = DlRegion::from_rects(&[xywh(-10, -10, 20, 20), xywh(-30, -30, 20, 20)]);
    let region2 = DlRegion::from_rects(&[xywh(20, 20, 5, 5), xywh(0, 0, 20, 20)]);
    assert!(region1.intersects(&region2));
    assert!(region2.intersects(&region1));
}

#[test]
fn intersection1() {
    let region1 = DlRegion::from_rects(&[xywh(0, 0, 20, 20), xywh(20, 20, 20, 20)]);
    let region2 = DlRegion::from_rects(&[xywh(20, 0, 20, 20), xywh(0, 20, 20, 20)]);
    let i = DlRegion::make_intersection(&region1, &region2);
    assert_eq!(*i.bounds(), DlIRect::default());
    assert!(i.is_empty());
    assert!(i.get_rects(true).is_empty());
}

#[test]
fn intersection2() {
    let region1 = DlRegion::from_rects(&[xywh(0, 0, 20, 20), xywh(20, 20, 20, 20)]);
    let region2 = DlRegion::from_rects(&[xywh(0, 0, 20, 20), xywh(20, 20, 20, 20)]);
    let i = DlRegion::make_intersection(&region1, &region2);
    assert_eq!(*i.bounds(), xywh(0, 0, 40, 40));
    let rects = i.get_rects(true);
    assert_eq!(rects, vec![xywh(0, 0, 20, 20), xywh(20, 20, 20, 20)]);
}

#[test]
fn intersection3() {
    let region1 = DlRegion::from_rects(&[xywh(0, 0, 20, 20)]);
    let region2 = DlRegion::from_rects(&[xywh(-10, -10, 20, 20), xywh(10, 10, 20, 20)]);
    let i = DlRegion::make_intersection(&region1, &region2);
    assert_eq!(*i.bounds(), xywh(0, 0, 20, 20));
    let rects = i.get_rects(true);
    assert_eq!(rects, vec![xywh(0, 0, 10, 10), xywh(10, 10, 10, 10)]);
}

#[test]
fn union1() {
    let region1 = DlRegion::from_rects(&[xywh(0, 0, 20, 20), xywh(20, 20, 20, 20)]);
    let region2 = DlRegion::from_rects(&[xywh(20, 0, 20, 20), xywh(0, 20, 20, 20)]);
    let u = DlRegion::make_union(&region1, &region2);
    assert_eq!(*u.bounds(), xywh(0, 0, 40, 40));
    assert!(u.is_simple());
    assert_eq!(u.get_rects(true), vec![xywh(0, 0, 40, 40)]);
}

#[test]
fn union2() {
    let region1 = DlRegion::from_rects(&[xywh(0, 0, 20, 20), xywh(21, 21, 20, 20)]);
    let region2 = DlRegion::from_rects(&[xywh(21, 0, 20, 20), xywh(0, 21, 20, 20)]);
    let u = DlRegion::make_union(&region1, &region2);
    assert_eq!(*u.bounds(), xywh(0, 0, 41, 41));
    let expected = vec![
        xywh(0, 0, 20, 20),
        xywh(21, 0, 20, 20),
        xywh(0, 21, 20, 20),
        xywh(21, 21, 20, 20),
    ];
    assert_eq!(u.get_rects(true), expected);
}

#[test]
fn union3() {
    let region1 = DlRegion::from_rects(&[xywh(-10, -10, 20, 20)]);
    let region2 = DlRegion::from_rects(&[xywh(0, 0, 20, 20)]);
    let u = DlRegion::make_union(&region1, &region2);
    assert_eq!(*u.bounds(), xywh(-10, -10, 30, 30));
    let expected = vec![xywh(-10, -10, 20, 10), xywh(-10, 0, 30, 10), xywh(0, 10, 20, 10)];
    assert_eq!(u.get_rects(true), expected);
}

#[test]
fn union_empty() {
    {
        let region1 = DlRegion::from_rects(&[]);
        let region2 = DlRegion::from_rects(&[]);
        let u = DlRegion::make_union(&region1, &region2);
        assert_eq!(*u.bounds(), DlIRect::default());
        assert!(u.is_empty());
        assert!(u.get_rects(true).is_empty());
    }
    {
        let region1 = DlRegion::from_rects(&[]);
        let region2 = DlRegion::from_rects(&[xywh(0, 0, 20, 20)]);
        let u = DlRegion::make_union(&region1, &region2);
        assert_eq!(*u.bounds(), xywh(0, 0, 20, 20));
        assert_eq!(u.get_rects(true), vec![xywh(0, 0, 20, 20)]);
    }
    {
        let region1 = DlRegion::from_rects(&[xywh(0, 0, 20, 20)]);
        let region2 = DlRegion::from_rects(&[]);
        let u = DlRegion::make_union(&region1, &region2);
        assert_eq!(*u.bounds(), xywh(0, 0, 20, 20));
        assert_eq!(u.get_rects(true), vec![xywh(0, 0, 20, 20)]);
    }
}
