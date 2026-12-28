// Ported from flutter/display_list/geometry/dl_path_builder_unittests.cc (flutter c3f5b027df2b): 21 of 21 tests.
//
// Every TEST is one #[test], in upstream order. The gmock
// `StrictMock<DlPathReceiverMock>` from
// flutter/display_list/testing/dl_test_mock_path_receiver.h is the recording
// receiver below: it records every call, answers ConicTo with the value the
// test's `WillOnce(Return(...))` gives (always true in this file), and the
// recorded calls must match the `InSequence` expectations exactly, one for
// one (a StrictMock fails on any call it was not told to expect, and an unmet
// expectation fails too). `PointEq` and this file's `ScalarEq` matchers are
// the tolerance matchers below (both `<= kEhCloseEnough`).
//
// Upstream's fluent `DlPathBuilder{}.A().B()` returns a reference to the
// temporary; `auto builder = DlPathBuilder{}...` copies it. Here the methods
// return `&mut Self` and those copies are `.clone()`.
#![forbid(unsafe_code)]

use display_list::geometry::dl_geometry_types::{
    DlDegrees, DlPoint, DlRect, DlRoundRect, DlRoundSuperellipse, DlRoundingRadii, DlScalar, DlSize,
    K_EH_CLOSE_ENOUGH,
};
use display_list::geometry::dl_path::{DlPath, DlPathFillType};
use display_list::geometry::dl_path_builder::DlPathBuilder;
use impeller_geometry::constants::{kEhCloseEnough, kSqrt2Over2};
use impeller_geometry::path_source::{PathReceiver, PathSource};

// ---------------------------------------------------------------------------
// dl_test_mock_path_receiver.h (and this file's ScalarEq matcher)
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

/// gmock's default argument matching (`==`), or the `ScalarEq` matcher.
#[derive(Clone, Copy, Debug)]
enum ScalarMatcher {
    Equals(DlScalar),
    /// `MATCHER_P(ScalarEq, a)`: `abs(arg - a) <= impeller::kEhCloseEnough`.
    ScalarEq(DlScalar),
}

impl ScalarMatcher {
    fn matches(&self, actual: DlScalar) -> bool {
        match self {
            ScalarMatcher::Equals(expected) => actual == *expected,
            ScalarMatcher::ScalarEq(expected) => (actual - expected).abs() <= kEhCloseEnough,
        }
    }
}

/// An expected call, as an `EXPECT_CALL(mock_receiver, ...)` line states it.
#[derive(Clone, Copy, Debug)]
enum ExpectedCall {
    MoveTo(PointMatcher, bool),
    LineTo(PointMatcher),
    QuadTo(PointMatcher, PointMatcher),
    ConicTo(PointMatcher, PointMatcher, ScalarMatcher),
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
            ) => control.matches(actual_control) && end.matches(actual_end) && weight.matches(*actual_weight),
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
/// Every ConicTo in this file is `.WillOnce(Return(true))`.
fn dispatch_and_verify(path: &DlPath, expected: &[ExpectedCall]) {
    let mut mock_receiver = DlPathReceiverMock::new(true);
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

/// Argument matched with `==`.
fn exactly(x: DlScalar, y: DlScalar) -> PointMatcher {
    PointMatcher::Equals(dl_point(x, y))
}

/// `PointEq(DlPoint(x, y))`.
fn point_eq(x: DlScalar, y: DlScalar) -> PointMatcher {
    PointMatcher::PointEq(dl_point(x, y))
}

/// Weight matched with `==`.
fn weight(value: DlScalar) -> ScalarMatcher {
    ScalarMatcher::Equals(value)
}

/// `ScalarEq(value)`.
fn scalar_eq(value: DlScalar) -> ScalarMatcher {
    ScalarMatcher::ScalarEq(value)
}

fn ltrb(left: DlScalar, top: DlScalar, right: DlScalar, bottom: DlScalar) -> DlRect {
    DlRect::make_ltrb(left, top, right, bottom)
}

/// The radii AddRoundRect and AddRoundSuperellipse share.
fn test_radii() -> DlRoundingRadii {
    DlRoundingRadii {
        top_left: DlSize::new(2.0, 12.0),
        top_right: DlSize::new(3.0, 13.0),
        bottom_left: DlSize::new(4.0, 14.0),
        bottom_right: DlSize::new(5.0, 15.0),
    }
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

#[test]
fn default_constructor() {
    let mut builder = DlPathBuilder::new();
    let path = builder.take_path();

    assert!(path.is_empty());
    assert!(path.get_bounds().is_empty());
    assert_eq!(path, DlPath::default());
    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);
}

#[test]
fn set_fill_type() {
    let mut builder = DlPathBuilder::new();
    builder.set_fill_type(DlPathFillType::kOdd);
    let path = builder.take_path();

    assert_eq!(path.get_fill_type(), DlPathFillType::kOdd);
}

#[test]
fn copy_path_does_not_reset_path() {
    let mut builder = DlPathBuilder::new();
    builder.set_fill_type(DlPathFillType::kOdd);
    builder.move_to(dl_point(10.0, 10.0));
    builder.line_to(dl_point(20.0, 10.0));
    builder.quadratic_curve_to(dl_point(20.0, 20.0), dl_point(10.0, 20.0));
    let before_path = builder.copy_path();

    assert!(!before_path.is_empty());
    assert_eq!(before_path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert_ne!(before_path, DlPath::default());
    assert_eq!(before_path.get_fill_type(), DlPathFillType::kOdd);

    let after_path = builder.take_path();

    assert!(!after_path.is_empty());
    assert_eq!(after_path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert_ne!(after_path, DlPath::default());
    assert_eq!(after_path, before_path);
    assert_eq!(after_path.get_fill_type(), DlPathFillType::kOdd);
}

#[test]
fn take_path_resets_path() {
    let mut builder = DlPathBuilder::new();
    builder.set_fill_type(DlPathFillType::kOdd);
    builder.move_to(dl_point(10.0, 10.0));
    builder.line_to(dl_point(20.0, 10.0));
    builder.quadratic_curve_to(dl_point(20.0, 20.0), dl_point(10.0, 20.0));
    let before_path = builder.take_path();

    assert!(!before_path.is_empty());
    assert_eq!(before_path.get_bounds(), ltrb(10.0, 10.0, 20.0, 20.0));
    assert_ne!(before_path, DlPath::default());
    assert_eq!(before_path.get_fill_type(), DlPathFillType::kOdd);

    let after_path = builder.take_path();

    assert!(after_path.is_empty());
    assert!(after_path.get_bounds().is_empty());
    assert_eq!(after_path, DlPath::default());
    assert_eq!(after_path.get_fill_type(), DlPathFillType::kNonZero);
}

#[test]
fn line_to_inserts_move_to() {
    let mut builder = DlPathBuilder::new();
    builder.line_to(dl_point(10.0, 10.0));
    let path = builder.take_path();

    dispatch_and_verify(
        &path,
        &[ExpectedCall::MoveTo(exactly(0.0, 0.0), false), ExpectedCall::LineTo(exactly(10.0, 10.0))],
    );
}

#[test]
fn quad_to_inserts_move_to() {
    let mut builder = DlPathBuilder::new();
    builder.quadratic_curve_to(dl_point(10.0, 10.0), dl_point(10.0, 0.0));
    let path = builder.take_path();

    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(0.0, 0.0), false),
            ExpectedCall::QuadTo(exactly(10.0, 10.0), exactly(10.0, 0.0)),
        ],
    );
}

#[test]
fn conic_to_inserts_move_to() {
    let mut builder = DlPathBuilder::new();
    builder.conic_curve_to(dl_point(10.0, 10.0), dl_point(10.0, 0.0), 0.5);
    let path = builder.take_path();

    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(0.0, 0.0), false),
            ExpectedCall::ConicTo(exactly(10.0, 10.0), exactly(10.0, 0.0), weight(0.5)),
        ],
    );
}

#[test]
fn cubic_to_inserts_move_to() {
    let mut builder = DlPathBuilder::new();
    builder.cubic_curve_to(dl_point(10.0, 10.0), dl_point(10.0, 0.0), dl_point(0.0, 10.0));
    let path = builder.take_path();

    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(0.0, 0.0), false),
            ExpectedCall::CubicTo(exactly(10.0, 10.0), exactly(10.0, 0.0), exactly(0.0, 10.0)),
        ],
    );
}

#[test]
fn conic_with_non_positive_weights_insert_line_to() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(dl_point(10.0, 10.0));
    builder.conic_curve_to(dl_point(20.0, 10.0), dl_point(10.0, 20.0), -1.0);
    builder.conic_curve_to(dl_point(20.0, 20.0), dl_point(10.0, 30.0), 0.0);
    builder.conic_curve_to(dl_point(20.0, 30.0), dl_point(10.0, 40.0), DlScalar::NAN);
    let path = builder.take_path();

    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(10.0, 10.0), false),
            ExpectedCall::LineTo(exactly(10.0, 20.0)),
            ExpectedCall::LineTo(exactly(10.0, 30.0)),
            ExpectedCall::LineTo(exactly(10.0, 40.0)),
        ],
    );
}

#[test]
fn conic_with_weight1_inserts_quad_to() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(dl_point(10.0, 10.0));
    builder.conic_curve_to(dl_point(20.0, 10.0), dl_point(10.0, 20.0), 1.0);
    let path = builder.take_path();

    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(10.0, 10.0), false),
            ExpectedCall::QuadTo(exactly(20.0, 10.0), exactly(10.0, 20.0)),
        ],
    );
}

#[test]
fn add_rect() {
    let path = DlPathBuilder::new().add_rect(&ltrb(10.0, 10.0, 20.0, 20.0)).take_path();

    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(10.0, 10.0), true),
            ExpectedCall::LineTo(exactly(20.0, 10.0)),
            ExpectedCall::LineTo(exactly(20.0, 20.0)),
            ExpectedCall::LineTo(exactly(10.0, 20.0)),
            ExpectedCall::LineTo(exactly(10.0, 10.0)),
            ExpectedCall::Close,
        ],
    );
}

#[test]
fn add_oval() {
    let path = DlPathBuilder::new().add_oval(&ltrb(10.0, 10.0, 30.0, 20.0)).take_path();

    let wt = weight(kSqrt2Over2);
    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(30.0, 15.0), true),
            ExpectedCall::ConicTo(exactly(30.0, 20.0), exactly(20.0, 20.0), wt),
            ExpectedCall::ConicTo(exactly(10.0, 20.0), exactly(10.0, 15.0), wt),
            ExpectedCall::ConicTo(exactly(10.0, 10.0), exactly(20.0, 10.0), wt),
            ExpectedCall::ConicTo(exactly(30.0, 10.0), exactly(30.0, 15.0), wt),
            ExpectedCall::Close,
        ],
    );
}

#[test]
fn add_circle() {
    let path = DlPathBuilder::new().add_circle(dl_point(15.0, 15.0), 5.0).take_path();

    let wt = weight(kSqrt2Over2);
    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(20.0, 15.0), true),
            ExpectedCall::ConicTo(exactly(20.0, 20.0), exactly(15.0, 20.0), wt),
            ExpectedCall::ConicTo(exactly(10.0, 20.0), exactly(10.0, 15.0), wt),
            ExpectedCall::ConicTo(exactly(10.0, 10.0), exactly(15.0, 10.0), wt),
            ExpectedCall::ConicTo(exactly(20.0, 10.0), exactly(20.0, 15.0), wt),
            ExpectedCall::Close,
        ],
    );
}

#[test]
fn add_round_rect() {
    let bounds = ltrb(10.0, 10.0, 100.0, 100.0);
    let radii = test_radii();
    let path = DlPathBuilder::new().add_round_rect(&DlRoundRect::make_rect_radii(&bounds, &radii)).take_path();

    let wt = weight(kSqrt2Over2);
    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(10.0, 86.0), true),
            ExpectedCall::LineTo(exactly(10.0, 22.0)),
            ExpectedCall::ConicTo(exactly(10.0, 10.0), exactly(12.0, 10.0), wt),
            ExpectedCall::LineTo(exactly(97.0, 10.0)),
            ExpectedCall::ConicTo(exactly(100.0, 10.0), exactly(100.0, 23.0), wt),
            ExpectedCall::LineTo(exactly(100.0, 85.0)),
            ExpectedCall::ConicTo(exactly(100.0, 100.0), exactly(95.0, 100.0), wt),
            ExpectedCall::LineTo(exactly(14.0, 100.0)),
            ExpectedCall::ConicTo(exactly(10.0, 100.0), exactly(10.0, 86.0), wt),
            ExpectedCall::Close,
        ],
    );
}

#[test]
fn add_round_superellipse() {
    let bounds = ltrb(10.0, 10.0, 100.0, 100.0);
    let radii = test_radii();
    let path = DlPathBuilder::new()
        .add_round_superellipse(&DlRoundSuperellipse::make_rect_radii(&bounds, &radii))
        .take_path();

    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(46.0, 10.0), true),
            // 1
            ExpectedCall::ConicTo(point_eq(94.8672, 9.99998), point_eq(95.7708, 10.0493), scalar_eq(3.63127851)),
            ExpectedCall::ConicTo(point_eq(96.6558, 10.0976), point_eq(97.1856, 10.2338), scalar_eq(1.22087204)),
            ExpectedCall::CubicTo(point_eq(97.9096, 10.367), point_eq(98.5976, 11.6373), point_eq(99.1213, 13.8076)),
            // 2
            ExpectedCall::CubicTo(point_eq(99.5784, 15.7987), point_eq(99.8618, 18.4156), point_eq(99.9232, 21.2114)),
            ExpectedCall::ConicTo(point_eq(99.9636, 23.0102), point_eq(99.9805, 25.6229), scalar_eq(1.17059147)),
            ExpectedCall::ConicTo(point_eq(100.0, 28.6213), point_eq(100.0, 51.7857), scalar_eq(2.12785244)),
            // 3
            ExpectedCall::ConicTo(point_eq(100.0, 78.514), point_eq(99.9675, 81.9736), scalar_eq(2.12785244)),
            ExpectedCall::ConicTo(point_eq(99.9393, 84.9882), point_eq(99.872, 87.0638), scalar_eq(1.17059147)),
            ExpectedCall::CubicTo(point_eq(99.7697, 90.2897), point_eq(99.2973, 93.3092), point_eq(98.5355, 95.6066)),
            // 4
            ExpectedCall::CubicTo(point_eq(97.6834, 98.0734), point_eq(96.5625, 99.532), point_eq(95.3799, 99.7131)),
            ExpectedCall::ConicTo(point_eq(94.5196, 99.8799), point_eq(93.1037, 99.9395), scalar_eq(1.16898668)),
            ExpectedCall::ConicTo(point_eq(91.6668, 100.0), point_eq(50.0, 100.0), scalar_eq(3.63127851)),
            // 5
            ExpectedCall::ConicTo(point_eq(16.6667, 100.0), point_eq(15.5171, 99.9435), scalar_eq(3.63127851)),
            ExpectedCall::ConicTo(point_eq(14.3843, 99.8879), point_eq(13.6961, 99.7323), scalar_eq(1.16898668)),
            ExpectedCall::CubicTo(point_eq(12.75, 99.5632), point_eq(11.8533, 98.2018), point_eq(11.1716, 95.8995)),
            // 6
            ExpectedCall::CubicTo(point_eq(10.5569, 93.7323), point_eq(10.1777, 90.8822), point_eq(10.0993, 87.8409)),
            ExpectedCall::ConicTo(point_eq(10.0462, 85.8435), point_eq(10.0244, 82.8947), scalar_eq(1.2416352)),
            ExpectedCall::ConicTo(point_eq(10.0, 79.594), point_eq(10.0, 51.5385), scalar_eq(1.77972043)),
            // 7
            ExpectedCall::ConicTo(point_eq(10.0, 27.4909), point_eq(10.0122, 24.6616), scalar_eq(1.77972043)),
            ExpectedCall::ConicTo(point_eq(10.0231, 22.1342), point_eq(10.0496, 20.4221), scalar_eq(1.2416352)),
            ExpectedCall::CubicTo(point_eq(10.0888, 17.8153), point_eq(10.2785, 15.3723), point_eq(10.5858, 13.5147)),
            // 8
            ExpectedCall::CubicTo(point_eq(10.9349, 11.5114), point_eq(11.3936, 10.3388), point_eq(11.8762, 10.2158)),
            ExpectedCall::ConicTo(point_eq(12.2295, 10.0901), point_eq(12.8195, 10.0455), scalar_eq(1.22087204)),
            ExpectedCall::ConicTo(point_eq(13.4216, 10.0), point_eq(46.0, 10.0), scalar_eq(3.63127851)),
            ExpectedCall::LineTo(point_eq(46.0, 10.0)),
            ExpectedCall::Close,
        ],
    );
}

#[test]
fn add_arc_no_center() {
    let path = DlPathBuilder::new()
        .add_arc(&ltrb(10.0, 10.0, 30.0, 20.0), DlDegrees::new(90.0), DlDegrees::new(90.0), false)
        .take_path();

    let wt = weight(kSqrt2Over2);
    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(20.0, 20.0), false),
            ExpectedCall::ConicTo(exactly(10.0, 20.0), exactly(10.0, 15.0), wt),
        ],
    );
}

#[test]
fn add_arc_with_center() {
    let path = DlPathBuilder::new()
        .add_arc(&ltrb(10.0, 10.0, 30.0, 20.0), DlDegrees::new(90.0), DlDegrees::new(90.0), true)
        .take_path();

    let wt = weight(kSqrt2Over2);
    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(20.0, 15.0), true),
            ExpectedCall::LineTo(exactly(20.0, 20.0)),
            ExpectedCall::ConicTo(exactly(10.0, 20.0), exactly(10.0, 15.0), wt),
            ExpectedCall::LineTo(exactly(20.0, 15.0)),
            ExpectedCall::Close,
        ],
    );
}

#[test]
fn simple_unclosed_path() {
    let path = DlPathBuilder::new()
        .move_to(dl_point(0.0, 0.0))
        .line_to(dl_point(100.0, 100.0))
        .quadratic_curve_to(dl_point(200.0, 200.0), dl_point(300.0, 300.0))
        .conic_curve_to(dl_point(200.0, 200.0), dl_point(100.0, 100.0), 0.75)
        .cubic_curve_to(dl_point(300.0, 300.0), dl_point(400.0, 400.0), dl_point(500.0, 500.0))
        .take_path();

    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(0.0, 0.0), false),
            ExpectedCall::LineTo(exactly(100.0, 100.0)),
            ExpectedCall::QuadTo(exactly(200.0, 200.0), exactly(300.0, 300.0)),
            ExpectedCall::ConicTo(exactly(200.0, 200.0), exactly(100.0, 100.0), weight(0.75)),
            ExpectedCall::CubicTo(exactly(300.0, 300.0), exactly(400.0, 400.0), exactly(500.0, 500.0)),
        ],
    );
}

#[test]
fn simple_closed_path() {
    let path = DlPathBuilder::new()
        .move_to(dl_point(0.0, 0.0))
        .line_to(dl_point(100.0, 100.0))
        .quadratic_curve_to(dl_point(200.0, 200.0), dl_point(300.0, 300.0))
        .conic_curve_to(dl_point(200.0, 200.0), dl_point(100.0, 100.0), 0.75)
        .cubic_curve_to(dl_point(300.0, 300.0), dl_point(400.0, 400.0), dl_point(500.0, 500.0))
        .close()
        .take_path();

    dispatch_and_verify(
        &path,
        &[
            ExpectedCall::MoveTo(exactly(0.0, 0.0), true),
            ExpectedCall::LineTo(exactly(100.0, 100.0)),
            ExpectedCall::QuadTo(exactly(200.0, 200.0), exactly(300.0, 300.0)),
            ExpectedCall::ConicTo(exactly(200.0, 200.0), exactly(100.0, 100.0), weight(0.75)),
            ExpectedCall::CubicTo(exactly(300.0, 300.0), exactly(400.0, 400.0), exactly(500.0, 500.0)),
            ExpectedCall::LineTo(exactly(0.0, 0.0)),
            ExpectedCall::Close,
        ],
    );
}

#[test]
fn even_odd_append_non_zero_stays_even_odd() {
    let mut even_odd_path_builder = DlPathBuilder::new()
        .set_fill_type(DlPathFillType::kOdd)
        .move_to(dl_point(0.0, 0.0))
        .line_to(dl_point(100.0, 0.0))
        .line_to(dl_point(0.0, 100.0))
        .close()
        .clone();
    let mut non_zero_path_builder = DlPathBuilder::new()
        .set_fill_type(DlPathFillType::kNonZero)
        .move_to(dl_point(200.0, 200.0))
        .line_to(dl_point(300.0, 200.0))
        .line_to(dl_point(200.0, 300.0))
        .close()
        .clone();

    even_odd_path_builder.add_path(&non_zero_path_builder.take_path());
    let path = even_odd_path_builder.take_path();

    assert_eq!(path.get_fill_type(), DlPathFillType::kOdd);
}

#[test]
fn non_zero_append_even_odd_append_stays_non_zero() {
    let mut even_odd_path_builder = DlPathBuilder::new()
        .set_fill_type(DlPathFillType::kOdd)
        .move_to(dl_point(0.0, 0.0))
        .line_to(dl_point(100.0, 0.0))
        .line_to(dl_point(0.0, 100.0))
        .close()
        .clone();
    let mut non_zero_path_builder = DlPathBuilder::new()
        .set_fill_type(DlPathFillType::kNonZero)
        .move_to(dl_point(200.0, 200.0))
        .line_to(dl_point(300.0, 200.0))
        .line_to(dl_point(200.0, 300.0))
        .close()
        .clone();

    non_zero_path_builder.add_path(&even_odd_path_builder.take_path());
    let path = non_zero_path_builder.take_path();

    assert_eq!(path.get_fill_type(), DlPathFillType::kNonZero);
}
