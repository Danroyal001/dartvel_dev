// Ported from flutter/display_list/geometry/dl_path_unittests.cc (flutter c3f5b027df2b): 37 of 37 tests.
//
// Every TEST is one #[test], in upstream order. The gmock
// `StrictMock<DlPathReceiverMock>` from
// flutter/display_list/testing/dl_test_mock_path_receiver.h is the recording
// receiver below: it records every call, answers ConicTo with the value the
// test's `WillOnce(Return(...))` gives, and the recorded calls must match the
// `InSequence` expectations exactly, one for one (a StrictMock fails on any
// call it was not told to expect, and an unmet expectation fails too).
//
// The two CannotConstructFromSkiaInverse* tests are death tests under
// `#ifndef NDEBUG` upstream (an FML_DCHECK on SkPathFillType_IsInverse).
// Here they are `#[cfg(debug_assertions)] #[should_panic]` on the matching
// `debug_assert!` in `DlPath::from_sk_path`.
#![forbid(unsafe_code)]

use display_list::geometry::dl_geometry_types::{DlPoint, DlRect, DlRoundRect, DlScalar, K_EH_CLOSE_ENOUGH};
use display_list::geometry::dl_path::{DlPath, DlPathFillType};
use display_list::geometry::dl_path_builder::DlPathBuilder;
use impeller_geometry::constants::kSqrt2Over2;
use impeller_geometry::path_source::{PathReceiver, PathSource};
use skia_path::{SkPath, SkPathBuilder, SkPathDirection, SkPathFillType, SkPoint, SkRect};

// ---------------------------------------------------------------------------
// dl_test_mock_path_receiver.h
// ---------------------------------------------------------------------------

/// One call a `PathReceiver` received, in the order it arrived.
#[derive(Clone, Copy, Debug, PartialEq)]
enum PathCall {
    MoveTo(DlPoint, bool),
    LineTo(DlPoint),
    QuadTo(DlPoint, DlPoint),
    ConicTo(DlPoint, DlPoint, DlScalar),
    CubicTo(DlPoint, DlPoint, DlPoint),
    Close,
}

/// gmock's default argument matching (`==`), or the `PointEq` matcher.
#[derive(Clone, Copy, Debug)]
enum PointMatcher {
    Equals(DlPoint),
    /// `MATCHER_P(PointEq, p)`: `arg.GetDistance(p) <= kEhCloseEnough`.
    PointEq(DlPoint),
}

impl PointMatcher {
    fn matches(&self, actual: &DlPoint) -> bool {
        match self {
            PointMatcher::Equals(expected) => actual == expected,
            PointMatcher::PointEq(expected) => actual.get_distance(expected) <= K_EH_CLOSE_ENOUGH,
        }
    }
}

/// An expected call, as an `EXPECT_CALL(mock_receiver, ...)` line states it.
#[derive(Clone, Copy, Debug)]
enum ExpectedCall {
    MoveTo(PointMatcher, bool),
    LineTo(PointMatcher),
    QuadTo(PointMatcher, PointMatcher),
    /// Weights here are always matched with `==`, as upstream does.
    ConicTo(PointMatcher, PointMatcher, DlScalar),
    CubicTo(PointMatcher, PointMatcher, PointMatcher),
    Close,
}

impl ExpectedCall {
    fn matches(&self, actual: &PathCall) -> bool {
        match (self, actual) {
            (ExpectedCall::MoveTo(point, closed), PathCall::MoveTo(actual_point, actual_closed)) => {
                point.matches(actual_point) && closed == actual_closed
            }
            (ExpectedCall::LineTo(point), PathCall::LineTo(actual_point)) => point.matches(actual_point),
            (ExpectedCall::QuadTo(control, end), PathCall::QuadTo(actual_control, actual_end)) => {
                control.matches(actual_control) && end.matches(actual_end)
            }
            (
                ExpectedCall::ConicTo(control, end, weight),
                PathCall::ConicTo(actual_control, actual_end, actual_weight),
            ) => control.matches(actual_control) && end.matches(actual_end) && weight == actual_weight,
            (
                ExpectedCall::CubicTo(control1, control2, end),
                PathCall::CubicTo(actual_control1, actual_control2, actual_end),
            ) => control1.matches(actual_control1) && control2.matches(actual_control2) && end.matches(actual_end),
            (ExpectedCall::Close, PathCall::Close) => true,
            _ => false,
        }
    }
}

/// `DlPathReceiverMock`: records each call; `conic_to_result` is what every
/// ConicTo returns (the `WillOnce(Return(...))` of the test).
struct DlPathReceiverMock {
    calls: Vec<PathCall>,
    conic_to_result: bool,
}

impl DlPathReceiverMock {
    fn new(conic_to_result: bool) -> DlPathReceiverMock {
        DlPathReceiverMock { calls: Vec::new(), conic_to_result }
    }

    /// `StrictMock` + `InSequence`: exactly the expected calls, in order.
    fn verify(&self, expected: &[ExpectedCall]) {
        for (index, actual) in self.calls.iter().enumerate() {
            match expected.get(index) {
                Some(expected_call) => assert!(
                    expected_call.matches(actual),
                    "call {index}: got {actual:?}, expected {expected_call:?}\nall calls: {:#?}",
                    self.calls
                ),
                None => panic!("unexpected call {index}: {actual:?}\nall calls: {:#?}", self.calls),
            }
        }
        assert_eq!(
            self.calls.len(),
            expected.len(),
            "unsatisfied expectations from call {}: {:?}",
            self.calls.len(),
            &expected[self.calls.len().min(expected.len())..]
        );
    }
}

impl PathReceiver for DlPathReceiverMock {
    fn move_to(&mut self, p2: &DlPoint, will_be_closed: bool) {
        self.calls.push(PathCall::MoveTo(*p2, will_be_closed));
    }
    fn line_to(&mut self, p2: &DlPoint) {
        self.calls.push(PathCall::LineTo(*p2));
    }
    fn quad_to(&mut self, cp: &DlPoint, p2: &DlPoint) {
        self.calls.push(PathCall::QuadTo(*cp, *p2));
    }
    fn conic_to(&mut self, cp: &DlPoint, p2: &DlPoint, weight: DlScalar) -> bool {
        self.calls.push(PathCall::ConicTo(*cp, *p2, weight));
        self.conic_to_result
    }
    fn cubic_to(&mut self, cp1: &DlPoint, cp2: &DlPoint, p2: &DlPoint) {
        self.calls.push(PathCall::CubicTo(*cp1, *cp2, *p2));
    }
    fn close(&mut self) {
        self.calls.push(PathCall::Close);
    }
}

/// Dispatches `path` to a fresh mock and checks the calls against `expected`.
fn dispatch_and_verify(path: &DlPath, conic_to_result: bool, expected: &[ExpectedCall]) {
    let mut mock_receiver = DlPathReceiverMock::new(conic_to_result);
    path.dispatch(&mut mock_receiver);
    mock_receiver.verify(expected);
}

// ---------------------------------------------------------------------------
// Small constructors for the C++ literals.
// ---------------------------------------------------------------------------

/// `DlPoint(x, y)` / `{x, y}`.
fn dl_point(x: DlScalar, y: DlScalar) -> DlPoint {
    DlPoint::new(x, y)
}

/// `SkPoint` brace literal `{x, y}`.
fn sk_point(x: f32, y: f32) -> SkPoint {
    SkPoint::make(x, y)
}

/// Argument matched with `==`.
fn exactly(x: DlScalar, y: DlScalar) -> PointMatcher {
    PointMatcher::Equals(dl_point(x, y))
}

/// `PointEq(point)`.
fn point_eq(point: DlPoint) -> PointMatcher {
    PointMatcher::PointEq(point)
}

fn ltrb(left: DlScalar, top: DlScalar, right: DlScalar, bottom: DlScalar) -> DlRect {
    DlRect::make_ltrb(left, top, right, bottom)
}

fn sk_ltrb(left: f32, top: f32, right: f32, bottom: f32) -> SkRect {
    SkRect::make_ltrb(left, top, right, bottom)
}

/// `SkPath::Oval(rect)`: upstream's default direction (CW) and start index.
fn sk_oval(rect: &SkRect) -> SkPath {
    SkPath::oval(rect, SkPathDirection::CW)
}

/// `SkPath::RRect(rect, rx, ry)`: upstream's default direction (CW).
fn sk_rrect_xy(rect: &SkRect, x_radius: f32, y_radius: f32) -> SkPath {
    SkPath::rrect_xy(rect, x_radius, y_radius, SkPathDirection::CW)
}

/// `IsLine()` with both out-parameters left as nullptr.
fn is_line_without_points(path: &DlPath) -> bool {
    let mut unused_start = DlPoint::default();
    let mut unused_end = DlPoint::default();
    path.is_line(&mut unused_start, &mut unused_end)
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

#[test]
fn default_construction() {
    let path = DlPath::default();

    assert_eq!(path, DlPath::default());
    assert_eq!(path.get_sk_path(), SkPath::default());
    assert!(path.is_empty());

    assert_eq!(path.get_bounds(), DlRect::default());
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    assert!(!path.is_volatile());

    let mut is_closed = false;
    assert!(!path.is_rect(None, None));
    assert!(!path.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    is_closed = false;
    assert!(!path.is_rect(None, None));
    assert!(!path.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    assert_eq!(path.get_bounds(), DlRect::default());
}

#[test]
fn construct_from_empty_skia_path() {
    let sk_path = SkPath::default();
    let path = DlPath::from_sk_path(sk_path);

    assert_eq!(path, DlPath::default());
    assert_eq!(path.get_sk_path(), SkPath::default());

    assert!(path.is_empty());
    assert!(!path.is_volatile());

    assert_eq!(path.get_bounds(), DlRect::default());
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    let mut is_closed = false;
    assert!(!path.is_rect(None, None));
    assert!(!path.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    is_closed = false;
    assert!(!path.is_rect(None, None));
    assert!(!path.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    assert_eq!(path.get_bounds(), DlRect::default());
}

#[test]
fn construct_from_empty_dl_path_builder() {
    let mut path_builder = DlPathBuilder::new();
    let path = path_builder.take_path();

    assert_eq!(path, DlPath::default());
    assert_eq!(path.get_sk_path(), SkPath::default());

    assert!(path.is_empty());
    assert!(!path.is_volatile());

    assert_eq!(path.get_bounds(), DlRect::default());
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    let mut is_closed = false;
    assert!(!path.is_rect(None, None));
    assert!(!path.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    is_closed = false;
    assert!(!path.is_rect(None, None));
    assert!(!path.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    assert_eq!(path.get_bounds(), DlRect::default());
}

#[test]
fn copy_construct() {
    let sk_path = sk_oval(&sk_ltrb(10.0, 10.0, 20.0, 20.0));
    let path1 = DlPath::from_sk_path(sk_path);
    let path2 = path1.clone();

    assert_eq!(path2, path1);
    assert_eq!(path2, DlPath::from_sk_path(sk_oval(&sk_ltrb(10.0, 10.0, 20.0, 20.0))));
    assert_eq!(path2.get_sk_path(), sk_oval(&sk_ltrb(10.0, 10.0, 20.0, 20.0)));

    assert!(!path2.is_volatile());

    assert_eq!(path2.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(path2.is_convex());
    assert_eq!(path2.get_fill_type(), DlPathFillType::kNonZero);

    let mut is_closed = false;
    assert!(!path2.is_rect(None, None));
    assert!(!path2.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(path2.is_oval(None));
    assert!(!path2.is_round_rect(None));

    is_closed = false;
    assert!(!path2.is_rect(None, None));
    assert!(!path2.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(path2.is_oval(None));
    assert!(!path2.is_round_rect(None));

    assert_eq!(path2.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
}

#[test]
fn construct_from_volatile() {
    let mut sk_path = SkPath::default();
    sk_path.set_is_volatile(true);
    let path = DlPath::from_sk_path(sk_path);

    assert_eq!(path, DlPath::default());
    assert_eq!(path.get_sk_path(), SkPath::default());

    assert!(path.is_empty());
    assert!(path.is_volatile());

    let mut is_closed = false;
    assert!(!path.is_rect(None, None));
    assert!(!path.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    is_closed = false;
    assert!(!path.is_rect(None, None));
    assert!(!path.is_rect(None, Some(&mut is_closed)));
    assert!(!is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    assert_eq!(path.get_bounds(), DlRect::default());
}

#[test]
fn volatile_becomes_non_volatile() {
    let mut sk_path = SkPath::default();
    sk_path.set_is_volatile(true);
    let path = DlPath::from_sk_path(sk_path);

    assert!(path.is_volatile());

    for _ in 0..1000 {
        // not specifying intent to render does not make it non-volatile
        let _ = path.get_sk_path();
    }
    assert!(path.is_volatile());

    for _ in 0..DlPath::K_MAX_VOLATILE_USES {
        // Expressing intent to render will only be volatile the first few times
        path.will_render_sk_path();
        let _ = path.get_sk_path();
        assert!(path.is_volatile());
    }

    for _ in 0..1000 {
        // further uses without expressing intent to render do not make it
        // non-volatile
        let _ = path.get_sk_path();
    }
    assert!(path.is_volatile());

    // One last time makes the path non-volatile
    path.will_render_sk_path();
    let _ = path.get_sk_path();
    assert!(!path.is_volatile());
}

#[test]
fn multiple_volatile_copies_become_non_volatile_together() {
    let mut sk_path = SkPath::default();
    sk_path.set_is_volatile(true);
    let path = DlPath::from_sk_path(sk_path);
    let paths: [DlPath; 4] = [path.clone(), path.clone(), path.clone(), path.clone()];

    assert!(path.is_volatile());

    for index in 0..DlPath::K_MAX_VOLATILE_USES {
        // Expressing intent to render will only be volatile the first few times
        paths[index as usize].will_render_sk_path();
        assert!(path.is_volatile());
        for copy in &paths {
            assert!(copy.is_volatile());
        }
    }

    // One last time makes the path non-volatile
    paths[3].will_render_sk_path();
    assert!(!path.is_volatile());
    for copy in &paths {
        assert!(!copy.is_volatile());
    }
}

#[test]
fn construct_from_rect() {
    let sk_path = SkPath::rect(&sk_ltrb(10.0, 10.0, 20.0, 20.0));
    let path = DlPath::from_sk_path(sk_path);

    assert_eq!(path, DlPath::from_sk_path(SkPath::rect(&sk_ltrb(10.0, 10.0, 20.0, 20.0))));
    assert_eq!(path.get_sk_path(), SkPath::rect(&sk_ltrb(10.0, 10.0, 20.0, 20.0)));

    assert!(!path.is_empty());

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    let mut is_closed = false;
    assert!(path.is_rect(None, None));
    let mut dl_rect = DlRect::default();
    assert!(path.is_rect(Some(&mut dl_rect), Some(&mut is_closed)));
    assert_eq!(dl_rect, ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
}

#[test]
fn construct_from_dl_path_builder_rect() {
    let mut builder = DlPathBuilder::new();
    builder.add_rect(&ltrb(10.0, 10.0, 20.0, 20.0));
    let path = builder.take_path();

    {
        let mut builder2 = DlPathBuilder::new();
        builder2.add_rect(&ltrb(10.0, 10.0, 20.0, 20.0));
        assert_eq!(path, builder2.take_path());
    }

    assert!(!path.get_sk_path().is_empty());
    assert!(!path.is_empty());

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    let mut is_closed = false;
    assert!(path.is_rect(None, None));
    let mut dl_rect = DlRect::default();
    assert!(path.is_rect(Some(&mut dl_rect), Some(&mut is_closed)));
    assert_eq!(dl_rect, ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(is_closed);
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
}

#[test]
fn construct_from_oval() {
    let sk_path = sk_oval(&sk_ltrb(10.0, 10.0, 20.0, 20.0));
    let path = DlPath::from_sk_path(sk_path);

    assert_eq!(path, DlPath::from_sk_path(sk_oval(&sk_ltrb(10.0, 10.0, 20.0, 20.0))));
    assert_eq!(path.get_sk_path(), sk_oval(&sk_ltrb(10.0, 10.0, 20.0, 20.0)));

    assert!(!path.is_empty());

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    assert!(!path.is_rect(None, None));
    assert!(path.is_oval(None));
    let mut dl_bounds = DlRect::default();
    assert!(path.is_oval(Some(&mut dl_bounds)));
    assert_eq!(dl_bounds, ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(!path.is_round_rect(None));

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
}

#[test]
fn construct_from_dl_path_builder_oval() {
    let mut builder = DlPathBuilder::new();
    builder.add_oval(&ltrb(10.0, 10.0, 20.0, 20.0));
    let path = builder.take_path();

    {
        let mut builder2 = DlPathBuilder::new();
        builder2.add_oval(&ltrb(10.0, 10.0, 20.0, 20.0));
        assert_eq!(path, builder2.take_path());
    }

    assert!(!path.get_sk_path().is_empty());
    assert!(!path.is_empty());

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    assert!(!path.is_rect(None, None));
    assert!(path.is_oval(None));
    let mut dl_bounds = DlRect::default();
    assert!(path.is_oval(Some(&mut dl_bounds)));
    assert_eq!(dl_bounds, ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(!path.is_round_rect(None));

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
}

#[test]
fn construct_from_r_rect() {
    let sk_path = sk_rrect_xy(&sk_ltrb(10.0, 10.0, 20.0, 20.0), 1.0, 2.0);
    let path = DlPath::from_sk_path(sk_path);

    assert_eq!(path, DlPath::from_sk_path(sk_rrect_xy(&sk_ltrb(10.0, 10.0, 20.0, 20.0), 1.0, 2.0)));
    assert_eq!(path.get_sk_path(), sk_rrect_xy(&sk_ltrb(10.0, 10.0, 20.0, 20.0), 1.0, 2.0));

    assert!(!path.get_sk_path().is_empty());
    assert!(!path.is_empty());

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    assert!(!path.is_rect(None, None));
    assert!(!path.is_oval(None));
    let mut roundrect = DlRoundRect::default();
    assert!(path.is_round_rect(Some(&mut roundrect)));
    assert_eq!(roundrect, DlRoundRect::make_rect_xy(&ltrb(10.0, 10.0, 20.0, 20.0), 1.0, 2.0));

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
}

#[test]
fn construct_from_dl_path_builder_round_rect() {
    let mut builder = DlPathBuilder::new();
    builder.add_round_rect(&DlRoundRect::make_rect_xy(&ltrb(10.0, 10.0, 20.0, 20.0), 1.0, 2.0));
    let path = builder.take_path();

    {
        let mut builder2 = DlPathBuilder::new();
        builder2.add_round_rect(&DlRoundRect::make_rect_xy(&ltrb(10.0, 10.0, 20.0, 20.0), 1.0, 2.0));
        assert_eq!(path, builder2.take_path());
    }

    assert!(!path.get_sk_path().is_empty());
    assert!(!path.is_empty());

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    assert!(!path.is_rect(None, None));
    assert!(!path.is_oval(None));
    let mut roundrect = DlRoundRect::default();
    assert!(path.is_round_rect(Some(&mut roundrect)));
    assert_eq!(roundrect, DlRoundRect::make_rect_xy(&ltrb(10.0, 10.0, 20.0, 20.0), 1.0, 2.0));

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
}

#[test]
fn construct_from_path() {
    let mut pb1 = SkPathBuilder::new();
    pb1.move_to(sk_point(10.0, 10.0));
    pb1.line_to(sk_point(20.0, 20.0));
    pb1.line_to(sk_point(20.0, 10.0));
    let mut pb2 = SkPathBuilder::new();
    pb2.move_to(sk_point(10.0, 10.0));
    pb2.line_to(sk_point(20.0, 20.0));
    pb2.line_to(sk_point(20.0, 10.0));

    let sk_path1 = pb1.detach();
    let sk_path2 = pb2.detach();

    let path = DlPath::from_sk_path(sk_path1.clone());

    assert_eq!(sk_path1, sk_path2);

    assert_eq!(path, DlPath::from_sk_path(sk_path2.clone()));
    assert_eq!(path.get_sk_path(), sk_path2);

    assert!(!path.is_empty());

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert!(path.is_convex());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);

    assert!(!path.is_rect(None, None));
    assert!(!path.is_oval(None));
    assert!(!path.is_round_rect(None));

    assert_eq!(path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
}

#[test]
fn construct_from_dl_path_builder_equals_construct_from_skia() {
    let mut path_builder = DlPathBuilder::new();
    path_builder.set_fill_type(DlPathFillType::kNonZero);
    path_builder.move_to(dl_point(0.0, 0.0));
    path_builder.line_to(dl_point(100.0, 0.0));
    path_builder.line_to(dl_point(0.0, 100.0));
    path_builder.close();

    let mut sk_path = SkPathBuilder::with_fill_type(SkPathFillType::Winding);
    sk_path.move_to(sk_point(0.0, 0.0));
    sk_path.line_to(sk_point(100.0, 0.0));
    sk_path.line_to(sk_point(0.0, 100.0));
    sk_path.close();

    assert_eq!(path_builder.take_path(), DlPath::from_sk_path(sk_path.detach()));
}

#[test]
fn is_line_from_sk_path() {
    let mut sk_path = SkPathBuilder::new();
    sk_path.move_to(sk_point(0.0, 0.0));
    sk_path.line_to(sk_point(100.0, 100.0));

    let path = DlPath::from_sk_path(sk_path.detach());

    let mut start = DlPoint::default();
    let mut end = DlPoint::default();
    assert!(path.is_line(&mut start, &mut end));
    assert_eq!(start, dl_point(0.0, 0.0));
    assert_eq!(end, dl_point(100.0, 100.0));

    assert!(!is_line_without_points(&DlPath::from_sk_path(SkPath::rect(&sk_ltrb(0.0, 0.0, 100.0, 100.0)))));
}

#[test]
fn is_line_from_path_builder() {
    let mut path_builder = DlPathBuilder::new();
    path_builder.set_fill_type(DlPathFillType::kNonZero);
    path_builder.move_to(dl_point(0.0, 0.0));
    path_builder.line_to(dl_point(100.0, 0.0));
    let path = path_builder.take_path();

    let mut start = DlPoint::default();
    let mut end = DlPoint::default();
    assert!(path.is_line(&mut start, &mut end));
    assert_eq!(start, dl_point(0.0, 0.0));
    assert_eq!(end, dl_point(100.0, 0.0));

    {
        let mut path_builder = DlPathBuilder::new();
        path_builder.set_fill_type(DlPathFillType::kNonZero);
        path_builder.move_to(dl_point(0.0, 0.0));
        path_builder.line_to(dl_point(100.0, 0.0));
        path_builder.line_to(dl_point(100.0, 100.0));

        let path = path_builder.take_path();
        assert!(!is_line_without_points(&path));
    }
}

fn test_path_dispatch_one_of_each_verb(path: &DlPath) {
    dispatch_and_verify(
        path,
        true,
        &[
            ExpectedCall::MoveTo(exactly(100.0, 200.0), true),
            ExpectedCall::LineTo(exactly(101.0, 201.0)),
            ExpectedCall::QuadTo(exactly(110.0, 202.0), exactly(102.0, 210.0)),
            ExpectedCall::ConicTo(exactly(150.0, 240.0), exactly(250.0, 140.0), 0.5),
            ExpectedCall::CubicTo(exactly(300.0, 300.0), exactly(350.0, 300.0), exactly(300.0, 350.0)),
            // Closing LineTo added implicitly to return to first point
            ExpectedCall::LineTo(exactly(100.0, 200.0)),
            ExpectedCall::Close,
        ],
    );
}

#[test]
fn dispatch_skia_path_one_of_each_verb() {
    let mut path = SkPathBuilder::new();

    path.move_to(sk_point(100.0, 200.0));
    path.line_to(sk_point(101.0, 201.0));
    path.quad_to(sk_point(110.0, 202.0), sk_point(102.0, 210.0));
    path.conic_to(sk_point(150.0, 240.0), sk_point(250.0, 140.0), 0.5);
    path.cubic_to(sk_point(300.0, 300.0), sk_point(350.0, 300.0), sk_point(300.0, 350.0));
    path.close();

    test_path_dispatch_one_of_each_verb(&DlPath::from_sk_path(path.detach()));
}

#[test]
fn dispatch_impeller_path_one_of_each_verb() {
    let mut path_builder = DlPathBuilder::new();

    path_builder.move_to(dl_point(100.0, 200.0));
    path_builder.line_to(dl_point(101.0, 201.0));
    path_builder.quadratic_curve_to(dl_point(110.0, 202.0), dl_point(102.0, 210.0));
    path_builder.conic_curve_to(dl_point(150.0, 240.0), dl_point(250.0, 140.0), 0.5);
    path_builder.cubic_curve_to(dl_point(300.0, 300.0), dl_point(350.0, 300.0), dl_point(300.0, 350.0));
    path_builder.close();

    test_path_dispatch_one_of_each_verb(&path_builder.take_path());
}

fn test_path_dispatch_conic_to_quads(path: &DlPath, weight: DlScalar, quad_points: &[DlPoint; 4]) {
    // ConicTo is answered with `Return(false)`, so the path reduces it to quads.
    dispatch_and_verify(
        path,
        false,
        &[
            ExpectedCall::MoveTo(exactly(10.0, 10.0), false),
            ExpectedCall::ConicTo(exactly(20.0, 10.0), exactly(20.0, 20.0), weight),
            ExpectedCall::QuadTo(point_eq(quad_points[0]), point_eq(quad_points[1])),
            ExpectedCall::QuadTo(point_eq(quad_points[2]), point_eq(quad_points[3])),
        ],
    );
}

fn test_skia_path_dispatch_conic_to_quads(weight: DlScalar, quad_points: &[DlPoint; 4]) {
    let mut sk_path = SkPathBuilder::new();
    sk_path.move_to(sk_point(10.0, 10.0));
    sk_path.conic_to(sk_point(20.0, 10.0), sk_point(20.0, 20.0), weight);

    test_path_dispatch_conic_to_quads(&DlPath::from_sk_path(sk_path.detach()), weight, quad_points);
}

fn test_impeller_path_dispatch_conic_to_quads(weight: DlScalar, quad_points: &[DlPoint; 4]) {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(dl_point(10.0, 10.0));
    path_builder.conic_curve_to(dl_point(20.0, 10.0), dl_point(20.0, 20.0), weight);

    test_path_dispatch_conic_to_quads(&path_builder.take_path(), weight, quad_points);
}

#[test]
fn dispatch_skia_path_conic_to_quads_nearly_zero() {
    test_skia_path_dispatch_conic_to_quads(
        K_EH_CLOSE_ENOUGH,
        &[dl_point(10.01, 10.0), dl_point(15.005, 14.995), dl_point(20.0, 19.99), dl_point(20.0, 20.0)],
    );
}

#[test]
fn dispatch_skia_path_conic_to_quads_half() {
    test_skia_path_dispatch_conic_to_quads(
        0.5,
        &[dl_point(13.3333, 10.0), dl_point(16.6667, 13.3333), dl_point(20.0, 16.6667), dl_point(20.0, 20.0)],
    );
}

#[test]
fn dispatch_skia_path_conic_to_quads_circular() {
    test_skia_path_dispatch_conic_to_quads(
        kSqrt2Over2,
        &[dl_point(14.1421, 10.0), dl_point(17.0711, 12.9289), dl_point(20.0, 15.8579), dl_point(20.0, 20.0)],
    );
}

#[test]
fn dispatch_skia_path_conic_to_quads_nearly_one() {
    test_skia_path_dispatch_conic_to_quads(
        1.0 - K_EH_CLOSE_ENOUGH,
        &[dl_point(14.9975, 10.0), dl_point(17.4987, 12.5013), dl_point(20.0, 15.0025), dl_point(20.0, 20.0)],
    );
}

#[test]
fn dispatch_impeller_path_conic_to_quads_nearly_zero() {
    test_impeller_path_dispatch_conic_to_quads(
        K_EH_CLOSE_ENOUGH,
        &[dl_point(10.01, 10.0), dl_point(15.005, 14.995), dl_point(20.0, 19.99), dl_point(20.0, 20.0)],
    );
}

#[test]
fn dispatch_impeller_path_conic_to_quads_half() {
    test_impeller_path_dispatch_conic_to_quads(
        0.5,
        &[dl_point(13.3333, 10.0), dl_point(16.6667, 13.3333), dl_point(20.0, 16.6667), dl_point(20.0, 20.0)],
    );
}

#[test]
fn dispatch_impeller_path_conic_to_quads_circular() {
    test_impeller_path_dispatch_conic_to_quads(
        kSqrt2Over2,
        &[dl_point(14.1421, 10.0), dl_point(17.0711, 12.9289), dl_point(20.0, 15.8579), dl_point(20.0, 20.0)],
    );
}

#[test]
fn dispatch_impeller_path_conic_to_quads_nearly_one() {
    test_impeller_path_dispatch_conic_to_quads(
        1.0 - K_EH_CLOSE_ENOUGH,
        &[dl_point(14.9975, 10.0), dl_point(17.4987, 12.5013), dl_point(20.0, 15.0025), dl_point(20.0, 20.0)],
    );
}

fn test_path_dispatch_unclosed_triangle(path: &DlPath) {
    dispatch_and_verify(
        path,
        true,
        &[
            ExpectedCall::MoveTo(exactly(10.0, 10.0), false),
            ExpectedCall::LineTo(exactly(20.0, 10.0)),
            ExpectedCall::LineTo(exactly(10.0, 20.0)),
        ],
    );
}

#[test]
fn dispatch_unclosed_skia_triangle() {
    let mut sk_path = SkPathBuilder::new();
    sk_path.move_to(sk_point(10.0, 10.0));
    sk_path.line_to(sk_point(20.0, 10.0));
    sk_path.line_to(sk_point(10.0, 20.0));

    test_path_dispatch_unclosed_triangle(&DlPath::from_sk_path(sk_path.detach()));
}

#[test]
fn dispatch_unclosed_impeller_triangle() {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(dl_point(10.0, 10.0));
    path_builder.line_to(dl_point(20.0, 10.0));
    path_builder.line_to(dl_point(10.0, 20.0));

    test_path_dispatch_unclosed_triangle(&path_builder.take_path());
}

fn test_path_dispatch_closed_triangle(path: &DlPath) {
    dispatch_and_verify(
        path,
        true,
        &[
            ExpectedCall::MoveTo(exactly(10.0, 10.0), true),
            ExpectedCall::LineTo(exactly(20.0, 10.0)),
            ExpectedCall::LineTo(exactly(10.0, 20.0)),
            ExpectedCall::LineTo(exactly(10.0, 10.0)),
            ExpectedCall::Close,
        ],
    );
}

#[test]
fn dispatch_closed_skia_triangle() {
    let mut sk_path = SkPathBuilder::new();
    sk_path.move_to(sk_point(10.0, 10.0));
    sk_path.line_to(sk_point(20.0, 10.0));
    sk_path.line_to(sk_point(10.0, 20.0));
    sk_path.close();

    test_path_dispatch_closed_triangle(&DlPath::from_sk_path(sk_path.detach()));
}

#[test]
fn dispatch_closed_path_builder_triangle() {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(dl_point(10.0, 10.0));
    path_builder.line_to(dl_point(20.0, 10.0));
    path_builder.line_to(dl_point(10.0, 20.0));
    path_builder.close();

    test_path_dispatch_closed_triangle(&path_builder.take_path());
}

fn test_path_dispatch_mixed_close_triangles(path: &DlPath) {
    dispatch_and_verify(
        path,
        true,
        &[
            ExpectedCall::MoveTo(exactly(10.0, 10.0), false),
            ExpectedCall::LineTo(exactly(20.0, 10.0)),
            ExpectedCall::LineTo(exactly(10.0, 20.0)),
            ExpectedCall::MoveTo(exactly(110.0, 10.0), true),
            ExpectedCall::LineTo(exactly(120.0, 10.0)),
            ExpectedCall::LineTo(exactly(110.0, 20.0)),
            ExpectedCall::LineTo(exactly(110.0, 10.0)),
            ExpectedCall::Close,
            ExpectedCall::MoveTo(exactly(210.0, 10.0), false),
            ExpectedCall::LineTo(exactly(220.0, 10.0)),
            ExpectedCall::LineTo(exactly(210.0, 20.0)),
        ],
    );
}

#[test]
fn dispatch_mixed_close_skia_path() {
    let mut sk_path = SkPathBuilder::new();
    sk_path.move_to(sk_point(10.0, 10.0));
    sk_path.line_to(sk_point(20.0, 10.0));
    sk_path.line_to(sk_point(10.0, 20.0));
    sk_path.move_to(sk_point(110.0, 10.0));
    sk_path.line_to(sk_point(120.0, 10.0));
    sk_path.line_to(sk_point(110.0, 20.0));
    sk_path.close();
    sk_path.move_to(sk_point(210.0, 10.0));
    sk_path.line_to(sk_point(220.0, 10.0));
    sk_path.line_to(sk_point(210.0, 20.0));

    test_path_dispatch_mixed_close_triangles(&DlPath::from_sk_path(sk_path.detach()));
}

#[test]
fn dispatch_mixed_close_impeller_path() {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(dl_point(10.0, 10.0));
    path_builder.line_to(dl_point(20.0, 10.0));
    path_builder.line_to(dl_point(10.0, 20.0));
    path_builder.move_to(dl_point(110.0, 10.0));
    path_builder.line_to(dl_point(120.0, 10.0));
    path_builder.line_to(dl_point(110.0, 20.0));
    path_builder.close();
    path_builder.move_to(dl_point(210.0, 10.0));
    path_builder.line_to(dl_point(220.0, 10.0));
    path_builder.line_to(dl_point(210.0, 20.0));

    test_path_dispatch_mixed_close_triangles(&path_builder.take_path());
}

fn test_path_dispatch_implicit_move_after_close(path: &DlPath) {
    dispatch_and_verify(
        path,
        true,
        &[
            ExpectedCall::MoveTo(exactly(10.0, 10.0), true),
            ExpectedCall::LineTo(exactly(20.0, 10.0)),
            ExpectedCall::LineTo(exactly(10.0, 20.0)),
            ExpectedCall::LineTo(exactly(10.0, 10.0)),
            ExpectedCall::Close,
            ExpectedCall::MoveTo(exactly(10.0, 10.0), false),
            ExpectedCall::LineTo(exactly(-20.0, 10.0)),
            ExpectedCall::LineTo(exactly(10.0, -20.0)),
        ],
    );
}

#[test]
fn dispatch_implicit_move_after_close_skia_path() {
    let mut sk_path = SkPathBuilder::new();
    sk_path.move_to(sk_point(10.0, 10.0));
    sk_path.line_to(sk_point(20.0, 10.0));
    sk_path.line_to(sk_point(10.0, 20.0));
    sk_path.close();
    sk_path.line_to(sk_point(-20.0, 10.0));
    sk_path.line_to(sk_point(10.0, -20.0));

    test_path_dispatch_implicit_move_after_close(&DlPath::from_sk_path(sk_path.detach()));
}

#[test]
fn dispatch_implicit_move_after_close_path_builder() {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(dl_point(10.0, 10.0));
    path_builder.line_to(dl_point(20.0, 10.0));
    path_builder.line_to(dl_point(10.0, 20.0));
    path_builder.close();
    path_builder.line_to(dl_point(-20.0, 10.0));
    path_builder.line_to(dl_point(10.0, -20.0));

    test_path_dispatch_implicit_move_after_close(&path_builder.take_path());
}

// Tests that verify we don't try to use inverse path modes as they aren't
// supported by either Flutter public APIs or Impeller.
//
// Upstream: `#ifndef NDEBUG` + EXPECT_DEATH_IF_SUPPORTED(new DlPath(...),
// "SkPathFillType_IsInverse"). The Rust counterpart of that FML_DCHECK is
// `debug_assert!(!path.get_fill_type().is_inverse())` in DlPath's
// constructor, so these only exist in debug builds and expect its panic.

#[test]
#[cfg(debug_assertions)]
#[should_panic(expected = "is_inverse")]
fn cannot_construct_from_skia_inverse_winding() {
    let mut sk_path = SkPathBuilder::with_fill_type(SkPathFillType::InverseWinding);
    sk_path.move_to(sk_point(0.0, 0.0));
    sk_path.line_to(sk_point(100.0, 0.0));
    sk_path.line_to(sk_point(0.0, 100.0));
    sk_path.close();

    let _ = DlPath::from_sk_path(sk_path.detach());
}

#[test]
#[cfg(debug_assertions)]
#[should_panic(expected = "is_inverse")]
fn cannot_construct_from_skia_inverse_even_odd() {
    let mut sk_path = SkPathBuilder::with_fill_type(SkPathFillType::InverseEvenOdd);
    sk_path.move_to(sk_point(0.0, 0.0));
    sk_path.line_to(sk_point(100.0, 0.0));
    sk_path.line_to(sk_point(0.0, 100.0));
    sk_path.close();

    let _ = DlPath::from_sk_path(sk_path.detach());
}
