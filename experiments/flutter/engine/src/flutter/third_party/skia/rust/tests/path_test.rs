// Ported from skia tests/PathTest.cpp (ab9b798555a6): the tests of the API
// this crate ports, in upstream order. Assertions that need code outside
// the subset (SkPathPriv::ComputeFirstDirection, SkParsePath, dumps) are
// left out and named where they occur.
#![forbid(unsafe_code)]

use skia_path::core::sk_geometry::{SkConic, sk_eval_cubic_at, sk_eval_quad_at};
use skia_path::core::sk_path_data::SkPathData;
use skia_path::*;

fn p(x: f32, y: f32) -> SkPoint {
    SkPoint::make(x, y)
}

fn check_convexity(path: &SkPath, expected: bool) {
    // A copy so the cached result does not land on the caller's path.
    let copy = path.clone();
    assert_eq!(copy.is_convex(), expected, "{:?}", path.verbs());
}

#[test]
fn test_convexity_doubleback() {
    let mut doubleback = SkPathBuilder::new();
    doubleback.line_to(p(1., 1.));
    check_convexity(&doubleback.snapshot(), true);
    doubleback.line_to(p(2., 2.));
    check_convexity(&doubleback.detach(), true);

    doubleback.line_to(p(1., 0.));
    check_convexity(&doubleback.snapshot(), true);
    doubleback.line_to(p(2., 0.));
    check_convexity(&doubleback.snapshot(), true);
    doubleback.line_to(p(1., 0.));
    check_convexity(&doubleback.detach(), true);

    doubleback.quad_to(p(1., 1.), p(2., 2.));
    check_convexity(&doubleback.detach(), true);

    doubleback.quad_to(p(1., 0.), p(2., 0.));
    check_convexity(&doubleback.snapshot(), true);
    doubleback.quad_to(p(1., 0.), p(0., 0.));
    check_convexity(&doubleback.detach(), true);

    doubleback.line_to(p(1., 0.)).line_to(p(1., 0.)).line_to(p(1., 1.)).line_to(p(1., 1.)).line_to(p(1., 0.));
    check_convexity(&doubleback.detach(), false);

    doubleback.line_to(p(-1., 0.)).line_to(p(-1., 1.)).line_to(p(-1., 0.));
    check_convexity(&doubleback.detach(), false);

    for i in 0..4 {
        doubleback.move_to(p(0., 0.));
        if i == 0 {
            doubleback.line_to(p(-1., -1.)).line_to(p(0., 0.));
        }
        doubleback.line_to(p(0., 1.));
        if i == 1 {
            doubleback.line_to(p(0., 2.)).line_to(p(0., 1.));
        }
        doubleback.line_to(p(1., 1.));
        if i == 2 {
            doubleback.line_to(p(2., 2.)).line_to(p(1., 1.));
        }
        doubleback.line_to(p(0., 0.));
        if i == 3 {
            doubleback.line_to(p(-1., -1.)).line_to(p(0., 0.));
        }
        check_convexity(&doubleback.detach(), false);
    }
}

fn set_from_points(values: &[f32]) -> SkPath {
    let mut b = SkPathBuilder::new();
    for (i, pair) in values.chunks(2).enumerate() {
        if i == 0 {
            b.move_to(p(pair[0], pair[1]));
        } else {
            b.line_to(p(pair[0], pair[1]));
        }
    }
    b.detach()
}

#[test]
fn test_convexity() {
    let mut builder = SkPathBuilder::new();
    check_convexity(&builder.snapshot(), true);
    builder.add_circle(p(0., 0.), 10., SkPathDirection::CW);
    check_convexity(&builder.snapshot(), true);
    builder.add_circle(p(0., 0.), 10., SkPathDirection::CW);
    check_convexity(&builder.detach(), false);

    let r = SkRect::make_ltrb(0., 0., 10., 10.);
    check_convexity(&SkPath::rect_with(&r, SkPathFillType::Winding, SkPathDirection::CCW, 0), true);
    check_convexity(&SkPath::rect_with(&r, SkPathFillType::Winding, SkPathDirection::CW, 0), true);
    // (ComputeFirstDirection checks: not in the ported subset)

    let mut b = SkPathBuilder::new();
    b.quad_to(p(100., 100.), p(50., 50.));
    check_convexity(&b.detach(), true);

    let g_rec: &[(&[f32], bool)] = &[
        (&[], true),
        (&[0., 0.], true),
        (&[0., 0., 10., 10.], true),
        (&[0., 0., 10., 10., 20., 20., 0., 0., 10., 10.], false),
        (&[0., 0., 10., 10., 10., 20.], true),
        (&[0., 0., 10., 10., 10., 0.], true),
        (&[0., 0., 10., 10., 10., 0., 0., 10.], false),
        (&[0., 0., 10., 0., 0., 10., -10., -10.], false),
    ];
    for (values, expected) in g_rec {
        let path = set_from_points(values);
        check_convexity(&path, *expected);
        assert_eq!(*expected, path.is_convex());
    }

    let max = 3.402823466e+38f32;
    let axis = [p(max, 0.), p(0., max), p(-max, 0.), p(0., -max)];
    for index in 0..(11 * axis.len()) {
        let f = index % axis.len();
        let g = (f + 1) % axis.len();
        let mut b = SkPathBuilder::new();
        let curve = index % 11;
        match curve {
            0 => b.move_to(axis[f]),
            1 => b.line_to(axis[f]),
            2 => b.quad_to(axis[f], axis[f]),
            3 => b.quad_to(axis[f], axis[g]),
            4 => b.quad_to(axis[g], axis[f]),
            5 => b.cubic_to(axis[f], axis[f], axis[f]),
            6 => b.cubic_to(axis[f], axis[f], axis[g]),
            7 => b.cubic_to(axis[f], axis[g], axis[f]),
            8 => b.cubic_to(axis[f], axis[g], axis[g]),
            9 => b.cubic_to(axis[g], axis[f], axis[f]),
            _ => b.cubic_to(axis[g], axis[f], axis[g]),
        };
        let path = b.detach();
        if matches!(curve, 0 | 1 | 2 | 5) {
            check_convexity(&path, true);
        } else {
            assert!(!path.clone().is_convex(), "axis case {index}");
        }
    }

    let diag = [p(max, max), p(-max, -max)];
    for index in 0..(7 * diag.len()) {
        let f = index % diag.len();
        let g = (f + 1) % diag.len();
        let mut b = SkPathBuilder::new();
        let curve = index % 11;
        match curve {
            0 => b.move_to(diag[f]),
            1 => b.line_to(diag[f]),
            2 => b.quad_to(diag[f], diag[f]),
            3 => b.quad_to(axis[f], diag[g]),
            4 => b.quad_to(diag[g], axis[f]),
            5 => b.cubic_to(diag[f], diag[f], diag[f]),
            6 => b.cubic_to(diag[f], diag[f], axis[g]),
            7 => b.cubic_to(diag[f], axis[g], diag[f]),
            8 => b.cubic_to(axis[f], diag[g], diag[g]),
            9 => b.cubic_to(diag[g], diag[f], axis[f]),
            _ => b.cubic_to(diag[g], axis[f], diag[g]),
        };
        let path = b.detach();
        if curve == 0 {
            check_convexity(&path, true);
        } else {
            assert!(!path.clone().is_convex(), "diagonal case {index}");
        }
    }

    let bits = |b: u32| f32::from_bits(b);
    let mut b = SkPathBuilder::new();
    b.move_to(p(bits(0xbe9171db), bits(0xbd7eeb5d)))
        .line_to(p(bits(0xbe9171db), bits(0xbd7eea38)))
        .line_to(p(bits(0xbe9171a0), bits(0xbd7ee5a7)))
        .line_to(p(bits(0xbe917147), bits(0xbd7ed886)))
        .line_to(p(bits(0xbe917378), bits(0xbd7ee1a9)))
        .line_to(p(bits(0xbe9171db), bits(0xbd7eeb5d)))
        .close();
    check_convexity(&b.detach(), false);
}

#[test]
fn test_is_line() {
    let path = SkPath::default();
    assert!(path.is_line().is_none());

    let mut builder = SkPathBuilder::new();
    builder.move_to(p(1., 2.));
    assert!(builder.snapshot().is_line().is_none());

    builder.line_to(p(2., 2.));
    let line = builder.snapshot().is_line().unwrap();
    assert!(line[0].equals(1., 2.));
    assert!(line[1].equals(2., 2.));

    builder.line_to(p(0., 0.));
    assert!(builder.snapshot().is_line().is_none());

    builder.reset();
    builder.quad_to(p(1., 1.), p(2., 2.));
    assert!(builder.snapshot().is_line().is_none());
}

#[test]
fn test_is_rect() {
    // test_isRect_open_close
    let mut b = SkPathBuilder::new();
    b.move_to(p(0., 0.)).line_to(p(1., 0.)).line_to(p(1., 1.)).line_to(p(0., 1.)).close();
    let (_, is_closed, _) = b.detach().is_rect().unwrap();
    assert!(is_closed);

    type Case = (&'static [(f32, f32)], bool, bool);
    let tests: &[Case] = &[
        (&[(0., 0.), (1., 0.), (1., 1.), (0., 1.)], true, true),
        (&[(1., 0.), (1., 1.), (0., 1.), (0., 0.)], true, true),
        (&[(1., 1.), (0., 1.), (0., 0.), (1., 0.)], true, true),
        (&[(0., 1.), (0., 0.), (1., 0.), (1., 1.)], true, true),
        (&[(0., 0.), (0., 1.), (1., 1.), (1., 0.)], true, true),
        (&[(0., 1.), (1., 1.), (1., 0.), (0., 0.)], true, true),
        (&[(1., 1.), (1., 0.), (0., 0.), (0., 1.)], true, true),
        (&[(1., 0.), (0., 0.), (0., 1.), (1., 1.)], true, true),
        (&[(0., 1.), (1., 1.), (1., 0.), (0., 0.)], true, true),
        (&[(0., 0.), (0., 0.5), (0., 1.), (0.5, 1.), (1., 1.), (1., 0.5), (1., 0.), (0.5, 0.)], true, true),
        (&[(0., 0.), (0.5, 0.), (1., 0.), (1., 0.5), (1., 1.), (0.5, 1.), (0., 1.), (0., 0.5)], true, true),
        (&[(0., 0.), (1., 0.), (1., 1.), (0., 1.), (0., 0.)], true, true),
        (&[(0., 0.), (0., 1.), (1., 1.), (1., 0.), (0., 0.)], true, true),
        (&[(0., 0.), (1., 0.), (1., 0.), (1., 1.), (0., 1.)], true, true),
        (&[(1., 0.), (8., 0.), (8., 8.), (0., 8.), (0., 0.)], true, true),
        (&[(0., 0.), (1., 0.), (1., 1.)], true, false),
        (&[(0., 0.), (1., 1.), (0., 1.), (1., 0.)], true, false),
        (&[(0., 0.), (1., 0.), (1., 1.), (0., 1.), (0., 0.), (1., 0.)], true, false),
        (&[(0., 0.), (1., 0.), (0., 0.), (1., 0.), (1., 1.), (0., 1.)], true, false),
        (&[(0., 0.), (1., 0.), (1., 1.), (2., 0.)], true, false),
        (&[(0., 0.), (1., 0.), (1., 1.), (0., 1.), (0., 2.)], true, false),
        (&[(0., 0.), (1., 0.), (1., 1.), (0., 2.)], true, false),
        (&[(0., 0.), (1., 0.), (1., 1.), (1., 0.)], true, false),
        (&[(1., 0.), (8., 0.), (8., 8.), (0., 8.), (0., 0.), (2., 0.)], true, false),
        (&[(1., 0.), (8., 0.), (8., 8.), (0., 8.), (0., -1.), (1., -1.)], true, false),
        (&[(1., 0.), (8., 0.), (8., 8.), (0., 8.), (0., 1.)], true, false),
        (&[(0., 0.), (1., 0.), (1., 1.), (0., 1.)], false, true),
        (&[(0., 0.), (1., 0.), (1., 2.), (0., 2.), (0., 1.)], false, true),
        (&[(0., 0.), (1., 0.), (1., 2.), (0., 2.), (0., 1.), (0., 0.)], false, true),
        (&[(0., 0.), (1., 0.), (1., 2.), (0., 2.), (0., 1.), (0., 2.)], false, false),
        (&[(0., 0.), (1., 0.), (1., 2.), (0., 2.), (0., -1.)], false, true),
        (&[(0., 0.), (1., 0.), (1., 2.), (0., 2.), (0., -1.), (0., 0.)], false, false),
    ];
    for (index, (pts, close, is_rect)) in tests.iter().enumerate() {
        let mut b = SkPathBuilder::new();
        b.move_to(p(pts[0].0, pts[0].1));
        for q in &pts[1..] {
            b.line_to(p(q.0, q.1));
        }
        if *close {
            b.close();
        }
        let path = b.detach();
        assert_eq!(path.is_rect().is_some(), *is_rect, "case {index}");
        if *is_rect {
            // d2 overshoots its start: its last point is not part of the rect
            let count = pts.len() - (index == 30) as usize;
            let points: Vec<SkPoint> = pts[..count].iter().map(|q| p(q.0, q.1)).collect();
            let expected = SkRect::bounds(&points).unwrap();
            let (computed, is_closed, _direction) = path.is_rect().unwrap();
            assert_eq!(expected, computed, "case {index}");
            assert_eq!(is_closed, *close, "case {index}");
            // (direction against ComputeFirstDirection: not in the ported subset)
        }
    }

    let r1 = [(0., 0.), (1., 0.), (1., 1.), (0., 1.)];
    // fail, close then line
    let mut b = SkPathBuilder::new();
    b.move_to(p(0., 0.));
    for q in &r1[1..] {
        b.line_to(p(q.0, q.1));
    }
    b.close();
    b.line_to(p(1., 0.));
    assert!(b.detach().is_rect().is_none());

    // fail, move in the middle
    b.move_to(p(0., 0.));
    for (index, q) in r1.iter().enumerate().skip(1) {
        if index == 2 {
            b.move_to(p(1., 0.5));
        }
        b.line_to(p(q.0, q.1));
    }
    b.close();
    assert!(b.detach().is_rect().is_none());

    // fail, move on the edge
    for index in 1..r1.len() {
        b.move_to(p(r1[index - 1].0, r1[index - 1].1));
        b.line_to(p(r1[index].0, r1[index].1));
    }
    b.close();
    assert!(b.detach().is_rect().is_none());

    // fail, quad
    b.move_to(p(0., 0.));
    for (index, q) in r1.iter().enumerate().skip(1) {
        if index == 2 {
            b.quad_to(p(1., 0.5), p(1., 0.5));
        }
        b.line_to(p(q.0, q.1));
    }
    b.close();
    assert!(b.detach().is_rect().is_none());

    // fail, cubic
    b.move_to(p(0., 0.));
    for (index, q) in r1.iter().enumerate().skip(1) {
        if index == 2 {
            b.cubic_to(p(1., 0.5), p(1., 0.5), p(1., 0.5));
        }
        b.line_to(p(q.0, q.1));
    }
    b.close();
    assert!(b.detach().is_rect().is_none());
}

fn check_contains(bu: &SkPathBuilder, pt: SkPoint, expected: bool) {
    let path = bu.snapshot();
    assert_eq!(bu.contains(pt), expected, "builder {pt:?}");
    assert_eq!(path.contains(pt.x, pt.y), expected, "path {pt:?}");
    let pdata = SkPathData::make(bu.points(), bu.verbs(), bu.conic_weights()).unwrap();
    assert_eq!(pdata.contains(pt, bu.fill_type()), expected, "pathdata {pt:?}");
}

#[test]
fn test_contains() {
    let bits = |b: u32| f32::from_bits(b);
    let mut bu = SkPathBuilder::new();
    bu.move_to(p(bits(0xe085e7b1), bits(0x5f512c00)))
        .conic_to(p(bits(0xdfdaa221), bits(0x5eaac338)), p(bits(0x60342f13), bits(0xdf0cbb58)), bits(0x3f3504f3))
        .conic_to(p(bits(0x60ead799), bits(0xdfb76c24)), p(bits(0x609b9872), bits(0xdf730de8)), bits(0x3f3504f4))
        .line_to(p(bits(0x609b9872), bits(0xdf730de8)))
        .conic_to(p(bits(0x6018b296), bits(0xdeee870d)), p(bits(0xe008cd8e), bits(0x5ed5b2db)), bits(0x3f3504f3))
        .conic_to(p(bits(0xe0d526d9), bits(0x5fa67b31)), p(bits(0xe085e7b2), bits(0x5f512c01)), bits(0x3f3504f3));
    // may be true or false depending on numerics, but must not crash
    let _ = bu.contains(p(-77.2027664, 15.3066053));

    bu.reset();
    bu.set_fill_type(SkPathFillType::InverseWinding);
    check_contains(&bu, p(0., 0.), true);
    bu.set_fill_type(SkPathFillType::Winding);
    check_contains(&bu, p(0., 0.), false);
    bu.move_to(p(4., 4.)).line_to(p(6., 8.)).line_to(p(8., 4.));
    for (q, e) in [((6., 4.), true), ((5., 6.), true), ((7., 6.), true), ((4., 0.), false), ((0., 4.), false),
        ((4., 10.), false), ((10., 4.), false), ((5., 7.), false), ((6., 7.), true), ((7., 7.), false)]
    {
        check_contains(&bu, p(q.0, q.1), e);
    }
    bu = SkPathBuilder::new();
    bu.move_to(p(4., 4.)).line_to(p(8., 6.)).line_to(p(4., 8.));
    for (q, e) in [((4., 6.), true), ((6., 5.), true), ((6., 7.), true), ((7., 5.), false), ((7., 6.), true), ((7., 7.), false)] {
        check_contains(&bu, p(q.0, q.1), e);
    }
    bu = SkPathBuilder::new();
    bu.move_to(p(4., 4.)).line_to(p(8., 4.)).line_to(p(8., 8.)).line_to(p(4., 8.));
    for q in [(4., 4.), (8., 4.), (8., 8.), (4., 8.)] {
        check_contains(&bu, p(q.0, q.1), true);
    }
    bu = SkPathBuilder::new();
    bu.move_to(p(4., 4.)).line_to(p(6., 8.)).line_to(p(2., 8.));
    for q in [(5., 6.), (4., 8.), (3., 6.)] {
        check_contains(&bu, p(q.0, q.1), true);
    }
    bu = SkPathBuilder::new();
    bu.move_to(p(4., 4.)).line_to(p(0., 6.)).line_to(p(4., 8.));
    for q in [(2., 5.), (2., 7.), (4., 6.)] {
        check_contains(&bu, p(q.0, q.1), true);
    }
    bu = SkPathBuilder::new();
    bu.move_to(p(4., 0.)).line_to(p(6., 4.)).line_to(p(2., 4.)).move_to(p(4., 0.)).line_to(p(0., 8.)).line_to(p(8., 8.));
    for (q, e) in [((1., 2.), false), ((3., 2.), false), ((4., 0.), false), ((4., 4.), true)] {
        check_contains(&bu, p(q.0, q.1), e);
    }

    // quads
    bu = SkPathBuilder::new();
    bu.move_to(p(4., 4.)).quad_to(p(6., 6.), p(8., 8.)).quad_to(p(6., 8.), p(4., 8.)).quad_to(p(4., 6.), p(4., 4.));
    for (q, e) in [((5., 6.), true), ((6., 5.), false), ((5., 5.), true), ((5., 8.), true), ((4., 5.), true),
        ((4., 4.), true), ((8., 8.), true), ((4., 8.), true)]
    {
        check_contains(&bu, p(q.0, q.1), e);
    }

    bu.reset();
    let q_pts = [p(6., 6.), p(8., 8.), p(6., 8.), p(4., 8.), p(4., 6.), p(4., 4.), p(6., 6.)];
    bu.move_to(q_pts[0]);
    let mut index = 1;
    while index < q_pts.len() {
        bu.quad_to(q_pts[index], q_pts[index + 1]);
        index += 2;
    }
    check_contains(&bu, p(5., 6.), true);
    check_contains(&bu, p(6., 5.), false);
    let mut index = 0;
    while index < q_pts.len() - 2 {
        check_contains(&bu, sk_eval_quad_at(&q_pts[index..], 0.5), true);
        index += 2;
    }

    // conics
    bu.reset();
    let k_pts = [p(4., 4.), p(6., 6.), p(8., 8.), p(6., 8.), p(4., 8.), p(4., 6.), p(4., 4.)];
    bu.move_to(k_pts[0]);
    let mut index = 1;
    while index < k_pts.len() {
        bu.conic_to(k_pts[index], k_pts[index + 1], 0.5);
        index += 2;
    }
    check_contains(&bu, p(5., 6.), true);
    check_contains(&bu, p(6., 5.), false);
    let mut index = 0;
    while index < k_pts.len() - 2 {
        let conic = SkConic::new(&k_pts[index..], 0.5);
        check_contains(&bu, conic.eval_at(0.5), true);
        index += 2;
    }
    for q in [(4., 4.), (8., 8.), (4., 8.)] {
        check_contains(&bu, p(q.0, q.1), true);
    }

    // cubics
    let pts = [p(5., 4.), p(6., 5.), p(7., 6.), p(6., 6.), p(4., 6.), p(5., 7.), p(5., 5.), p(5., 4.), p(6., 5.), p(7., 6.)];
    for i in 0..3 {
        bu = SkPathBuilder::with_fill_type(SkPathFillType::EvenOdd);
        bu.move_to(pts[i]).cubic_to(pts[i + 1], pts[i + 2], pts[i + 3]).cubic_to(pts[i + 4], pts[i + 5], pts[i + 6]).close();
        check_contains(&bu, p(5.5, 5.5), true);
        check_contains(&bu, p(4.5, 5.5), false);
        check_contains(&bu, sk_eval_cubic_at(&pts[i..], 0.5), true);
        check_contains(&bu, sk_eval_cubic_at(&pts[i + 3..], 0.5), true);
        check_contains(&bu, pts[i], true);
        check_contains(&bu, pts[i + 3], true);
        check_contains(&bu, pts[i + 6], true);
    }
}

#[test]
fn test_operator_equal() {
    let mut a = SkPath::default();
    let mut b = SkPath::default();
    assert!(a == a);
    assert!(a == b);
    a.set_fill_type(SkPathFillType::InverseWinding);
    assert!(a != b);
    a = SkPath::default();
    assert!(a == b);
    a = SkPathBuilder::new().line_to(p(1., 1.)).detach();
    assert!(a != b);
    a = SkPath::default();
    assert!(a == b);
    a = SkPathBuilder::new().line_to(p(1., 1.)).detach();
    b = SkPathBuilder::new().line_to(p(1., 2.)).detach();
    assert!(a != b);
    a = SkPathBuilder::new().line_to(p(1., 2.)).detach();
    assert!(a == b);
}

fn collect_iter(path: &SkPath, force_close: bool) -> Vec<(SkPathIterVerb, Vec<SkPoint>)> {
    let mut iter = path.iter(force_close);
    let mut pts = [SkPoint::default(); 4];
    let mut out = Vec::new();
    loop {
        let v = iter.next(&mut pts);
        let n = match v {
            SkPathIterVerb::Move | SkPathIterVerb::Close => 1,
            SkPathIterVerb::Line => 2,
            _ => 0,
        };
        out.push((v, pts[..n].to_vec()));
        if v == SkPathIterVerb::Done {
            return out;
        }
    }
}

#[test]
fn test_iter() {
    use SkPathIterVerb::*;
    let empty = SkPath::default();
    assert_eq!(collect_iter(&empty, false)[0].0, Done);
    assert_eq!(collect_iter(&empty, true)[0].0, Done);

    // "M 1 0" (SkParsePath built by hand)
    let m10 = SkPathBuilder::new().move_to(p(1., 0.)).detach();
    assert_eq!(collect_iter(&m10, false), vec![(Done, vec![])]);
    // "z"
    let z = SkPathBuilder::new().close().detach();
    assert_eq!(collect_iter(&z, false), vec![(Done, vec![])]);
    assert_eq!(collect_iter(&z, true), vec![(Done, vec![])]);
    // "M 1 0 L 1 0 M 0 0 z"
    let path = SkPathBuilder::new().move_to(p(1., 0.)).line_to(p(1., 0.)).move_to(p(0., 0.)).close().detach();
    assert_eq!(
        collect_iter(&path, false),
        vec![
            (Move, vec![p(1., 0.)]),
            (Line, vec![p(1., 0.), p(1., 0.)]),
            (Move, vec![p(0., 0.)]),
            (Close, vec![p(0., 0.)]),
            (Done, vec![]),
        ]
    );
    assert_eq!(
        collect_iter(&path, true),
        vec![
            (Move, vec![p(1., 0.)]),
            (Line, vec![p(1., 0.), p(1., 0.)]),
            (Close, vec![p(1., 0.)]),
            (Move, vec![p(0., 0.)]),
            (Close, vec![p(0., 0.)]),
            (Done, vec![]),
        ]
    );

    assert!(!SkPath::default().iter(false).is_closed_contour());
    let p1 = SkPathBuilder::new().line_to(p(1., 1.)).close().detach();
    assert!(p1.iter(false).is_closed_contour());
    assert!(!SkPath::default().iter(true).is_closed_contour());
    let p2 = SkPathBuilder::new().line_to(p(1., 1.)).detach();
    assert!(p2.iter(true).is_closed_contour());
    let p3 = SkPathBuilder::new().line_to(p(1., 1.)).move_to(p(0., 0.)).line_to(p(2., 2.)).detach();
    assert!(!p3.iter(false).is_closed_contour());

    let mut pts = [SkPoint::default(); 4];
    let q = SkPathBuilder::new().quad_to(p(0., 0.), p(0., 0.)).detach();
    let mut it = q.iter(false);
    it.next(&mut pts);
    assert_eq!(it.next(&mut pts), Quad);

    let c = SkPathBuilder::new().conic_to(p(0., 0.), p(0., 0.), 0.5).detach();
    let mut it = c.iter(false);
    it.next(&mut pts);
    assert_eq!(it.next(&mut pts), Conic);

    let mut builder = SkPathBuilder::new();
    builder.cubic_to(p(0., 0.), p(0., 0.), p(0., 0.));
    let cubic = builder.snapshot();
    let mut it = cubic.iter(false);
    it.next(&mut pts);
    assert_eq!(it.next(&mut pts), Cubic);

    builder.move_to(p(1., 1.)); // a trailing moveto
    let cubic2 = builder.detach();
    let mut it = cubic2.iter(false);
    it.next(&mut pts);
    assert_eq!(it.next(&mut pts), Cubic);

    let radii = [SkVector::make(0., 0.), SkVector::make(0., 0.), SkVector::make(0., 0.), SkVector::make(100., 100.)];
    let rr = SkRRect::make_rect_radii(&SkRect::make_ltrb(0., 0., 100., 100.), &radii);
    let rpath = SkPath::rrect(&rr, SkPathDirection::CW);
    let mut it = rpath.iter(false);
    assert_eq!(it.next(&mut pts), Move);
    assert_eq!(it.next(&mut pts), Line);
}

#[test]
fn path_trivial_isrect() {
    let tests: &[([SkPoint; 4], Option<(SkRect, SkPathDirection)>)] = &[
        ([p(0., 0.); 4], None),
        ([p(10., 10.); 4], None),
        ([p(10., 10.), p(20., 10.), p(20., 10.), p(10., 10.)], None),
        ([p(10., 10.), p(10., 30.), p(10., 30.), p(10., 10.)], None),
        ([p(10., 10.), p(20., 30.), p(20., 30.), p(10., 10.)], None),
        ([p(10., 10.), p(20., 10.), p(20., 30.), p(10., 20.)], None),
        ([p(10., 10.), p(20., 10.), p(20., 30.), p(10., 30.)], Some((SkRect::make_ltrb(10., 10., 20., 30.), SkPathDirection::CW))),
        ([p(10., 10.), p(10., 30.), p(20., 30.), p(20., 10.)], Some((SkRect::make_ltrb(10., 10., 20., 30.), SkPathDirection::CCW))),
    ];
    for (pts, expected) in tests {
        for i in 0..4 {
            let path = SkPathBuilder::new()
                .move_to(pts[i])
                .line_to(pts[(i + 1) % 4])
                .line_to(pts[(i + 2) % 4])
                .line_to(pts[(i + 3) % 4])
                .close()
                .detach();
            let got = path.is_rect();
            assert_eq!(got.is_some(), expected.is_some());
            if let (Some((rect, closed, dir)), Some((er, ed))) = (got, expected) {
                assert_eq!(rect, *er);
                assert!(closed);
                assert_eq!(dir, *ed);
            }
        }
    }
}

#[test]
fn path_infinite_transform() {
    let coord = 1000.0f32;
    let path = SkPath::circle(0., 0., coord, SkPathDirection::CW);
    assert!(path.is_finite());
    assert_eq!(*path.get_bounds(), SkRect::make_ltrb(-coord, -coord, coord, coord));
    for scale in [1.0f32, 1e12, 1e24, 1e36] {
        let mx = SkMatrix::scale(scale, scale);
        if (scale * coord).is_finite() {
            let maybe = path.try_make_transform(&mx).unwrap();
            let r = *maybe.get_bounds();
            assert!(maybe.is_finite() && r.is_finite() && !r.is_empty());
            let newpath = path.make_transform(&mx);
            assert!(newpath.is_finite());
            assert!(newpath == maybe);
        } else {
            assert!(path.try_make_transform(&mx).is_none());
            let newpath = path.make_transform(&mx);
            assert!(!newpath.is_finite());
            assert!(newpath.get_bounds().is_empty());
        }
    }
}

#[test]
fn path_factory_inverted_bounds() {
    let bounds = SkRect::make_ltrb(-10., -10., 10., 10.);
    let inverted = SkRect::make_ltrb(10., 10., -10., -10.);
    assert_eq!(*SkPath::oval(&inverted, SkPathDirection::CW).get_bounds(), bounds);
    assert_eq!(*SkPath::rect(&inverted).get_bounds(), bounds);
    assert_eq!(*SkPath::rrect(&SkRRect::make_rect(&inverted), SkPathDirection::CW).get_bounds(), bounds);
}

#[test]
fn path_empty_iter() {
    let path = SkPath::default();
    let mut pts = [SkPoint::default(); 4];
    assert_eq!(path.iter(false).next(&mut pts), SkPathIterVerb::Done);
}
