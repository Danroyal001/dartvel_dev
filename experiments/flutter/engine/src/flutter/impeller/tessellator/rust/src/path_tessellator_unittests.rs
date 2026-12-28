// flutter/impeller/tessellator/path_tessellator_unittests.cc
//
// gmock's StrictMock with an InSequence becomes a recording receiver whose
// calls are compared, in order and in full, with the expected calls.

use crate::path_tessellator::*;
use crate::testing::{DlPath, DlPathBuilder};
use impeller_geometry::point::Point;
use impeller_geometry::scalar::Scalar;

#[derive(Clone, Copy, Debug, PartialEq)]
enum Call {
    BeginContour(Point, bool),
    RecordLine(Point, Point),
    RecordQuad(Point, Point, Point),
    RecordConic(Point, Point, Point, Scalar),
    RecordCubic(Point, Point, Point, Point),
    EndContour(Point, bool),
    Write(Point),
    WriterEndContour,
}
use Call::*;

#[derive(Default)]
struct MockSegmentReceiver {
    calls: Vec<Call>,
}

impl SegmentReceiver for MockSegmentReceiver {
    fn begin_contour(&mut self, origin: Point, will_be_closed: bool) {
        self.calls.push(BeginContour(origin, will_be_closed));
    }
    fn record_line(&mut self, p1: Point, p2: Point) {
        self.calls.push(RecordLine(p1, p2));
    }
    fn record_quad(&mut self, p1: Point, cp: Point, p2: Point) {
        self.calls.push(RecordQuad(p1, cp, p2));
    }
    fn record_conic(&mut self, p1: Point, cp: Point, p2: Point, weight: Scalar) {
        self.calls.push(RecordConic(p1, cp, p2, weight));
    }
    fn record_cubic(&mut self, p1: Point, cp1: Point, cp2: Point, p2: Point) {
        self.calls.push(RecordCubic(p1, cp1, cp2, p2));
    }
    fn end_contour(&mut self, origin: Point, with_close: bool) {
        self.calls.push(EndContour(origin, with_close));
    }
}

#[derive(Default)]
struct MockPathVertexWriter {
    calls: Vec<Call>,
}

impl VertexWriter for MockPathVertexWriter {
    fn write(&mut self, point: Point) {
        self.calls.push(Write(point));
    }
    fn end_contour(&mut self) {
        self.calls.push(WriterEndContour);
    }
}

fn p(x: Scalar, y: Scalar) -> Point {
    Point::new(x, y)
}

fn segments(path: &DlPath) -> Vec<Call> {
    let mut mock_receiver = MockSegmentReceiver::default();
    PathTessellator::path_to_filled_segments(path, &mut mock_receiver);
    mock_receiver.calls
}

fn vertices(path: &DlPath) -> Vec<Call> {
    let mut mock_writer = MockPathVertexWriter::default();
    PathTessellator::path_to_filled_vertices(path, &mut mock_writer, 1.0);
    mock_writer.calls
}

fn writes(points: &[Point]) -> Vec<Call> {
    points.iter().map(|point| Write(*point)).collect()
}

#[test]
fn EmptyPath() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(0.0, 0.0));
    let path = builder.take_path();

    assert_eq!(segments(&path), vec![]);

    let (points, contours) = PathTessellator::count_fill_storage(&path, 1.0);
    assert_eq!(points, 0);
    assert_eq!(contours, 0);

    assert_eq!(vertices(&path), vec![]);
}

#[test]
fn EmptyPathMultipleMoveTo() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(0.0, 0.0));
    builder.move_to(p(10.0, 10.0));
    builder.move_to(p(20.0, 20.0));
    let path = builder.take_path();

    assert_eq!(segments(&path), vec![]);

    let (points, contours) = PathTessellator::count_fill_storage(&path, 1.0);
    assert_eq!(points, 0);
    assert_eq!(contours, 0);

    assert_eq!(vertices(&path), vec![]);
}

/// The triangle (0, 0) (10, 10) (0, 20) three tests share.
fn check_simple_triangle(path: &DlPath, will_be_closed: bool, with_close: bool) {
    assert_eq!(
        segments(path),
        vec![
            BeginContour(p(0.0, 0.0), will_be_closed),
            RecordLine(p(0.0, 0.0), p(10.0, 10.0)),
            RecordLine(p(10.0, 10.0), p(0.0, 20.0)),
            RecordLine(p(0.0, 20.0), p(0.0, 0.0)),
            EndContour(p(0.0, 0.0), with_close),
        ]
    );

    let (points, contours) = PathTessellator::count_fill_storage(path, 1.0);
    assert_eq!(points, 4);
    assert_eq!(contours, 1);

    let mut expected = writes(&[p(0.0, 0.0), p(10.0, 10.0), p(0.0, 20.0), p(0.0, 0.0)]);
    expected.push(WriterEndContour);
    assert_eq!(vertices(path), expected);
}

#[test]
fn SimpleClosedPath() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(0.0, 0.0));
    builder.line_to(p(10.0, 10.0));
    builder.line_to(p(0.0, 20.0));
    builder.close();
    let path = builder.take_path();

    check_simple_triangle(&path, true, true);
}

#[test]
fn SimpleUnclosedPath() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(0.0, 0.0));
    builder.line_to(p(10.0, 10.0));
    builder.line_to(p(0.0, 20.0));
    // Close not really needed for filled paths
    let path = builder.take_path();

    check_simple_triangle(&path, false, false);
}

#[test]
fn SimplePathTrailingMoveTo() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(0.0, 0.0));
    builder.line_to(p(10.0, 10.0));
    builder.line_to(p(0.0, 20.0));
    builder.close();
    builder.move_to(p(500.0, 100.0));
    let path = builder.take_path();

    check_simple_triangle(&path, true, true);
}

#[test]
fn DegenerateSegmentsPath() {
    let o = p(0.0, 0.0);
    let mut builder = DlPathBuilder::new();
    builder.move_to(o);
    builder.line_to(o);
    builder.line_to(o);
    builder.quadratic_curve_to(o, o);
    builder.quadratic_curve_to(o, o);
    builder.conic_curve_to(o, o, 12.0);
    builder.conic_curve_to(o, o, 12.0);
    builder.cubic_curve_to(o, o, o);
    builder.cubic_curve_to(o, o, o);
    builder.close();
    let path = builder.take_path();

    assert_eq!(segments(&path), vec![BeginContour(o, true), EndContour(o, true)]);

    let (points, contours) = PathTessellator::count_fill_storage(&path, 1.0);
    assert_eq!(points, 1);
    assert_eq!(contours, 1);

    assert_eq!(vertices(&path), vec![Write(o), WriterEndContour]);
}

#[test]
fn QuadToLineToOptimization() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(0.0, 0.0));
    // CP == P1
    builder.quadratic_curve_to(p(0.0, 0.0), p(10.0, 10.0));
    // CP == P2
    builder.quadratic_curve_to(p(20.0, 10.0), p(20.0, 10.0));
    builder.close();
    let path = builder.take_path();

    assert_eq!(
        segments(&path),
        vec![
            BeginContour(p(0.0, 0.0), true),
            RecordLine(p(0.0, 0.0), p(10.0, 10.0)),
            RecordLine(p(10.0, 10.0), p(20.0, 10.0)),
            RecordLine(p(20.0, 10.0), p(0.0, 0.0)),
            EndContour(p(0.0, 0.0), true),
        ]
    );

    let (points, contours) = PathTessellator::count_fill_storage(&path, 1.0);
    assert_eq!(points, 4);
    assert_eq!(contours, 1);

    let mut expected = writes(&[p(0.0, 0.0), p(10.0, 10.0), p(20.0, 10.0), p(0.0, 0.0)]);
    expected.push(WriterEndContour);
    assert_eq!(vertices(&path), expected);
}

#[test]
fn ConicToLineToOptimization() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(0.0, 0.0));
    // CP == P1
    builder.conic_curve_to(p(0.0, 0.0), p(10.0, 10.0), 2.0);
    // CP == P2
    builder.conic_curve_to(p(20.0, 10.0), p(20.0, 10.0), 2.0);
    // weight == 0
    builder.conic_curve_to(p(20.0, 0.0), p(10.0, 0.0), 0.0);
    builder.close();
    let path = builder.take_path();

    assert_eq!(
        segments(&path),
        vec![
            BeginContour(p(0.0, 0.0), true),
            RecordLine(p(0.0, 0.0), p(10.0, 10.0)),
            RecordLine(p(10.0, 10.0), p(20.0, 10.0)),
            RecordLine(p(20.0, 10.0), p(10.0, 0.0)),
            RecordLine(p(10.0, 0.0), p(0.0, 0.0)),
            EndContour(p(0.0, 0.0), true),
        ]
    );

    let (points, contours) = PathTessellator::count_fill_storage(&path, 1.0);
    assert_eq!(points, 5);
    assert_eq!(contours, 1);

    let mut expected = writes(&[p(0.0, 0.0), p(10.0, 10.0), p(20.0, 10.0), p(10.0, 0.0), p(0.0, 0.0)]);
    expected.push(WriterEndContour);
    assert_eq!(vertices(&path), expected);
}

#[test]
fn ConicToQuadToOptimization() {
    // The conic below will simplify to this quad
    let quad = Quad { p1: p(0.0, 0.0), cp: p(10.0, 0.0), p2: p(0.0, 10.0) };

    let mut builder = DlPathBuilder::new();
    builder.move_to(quad.p1);
    // weight == 1
    builder.conic_curve_to(quad.cp, quad.p2, 1.0);
    builder.close();
    let path = builder.take_path();

    assert_eq!(
        segments(&path),
        vec![
            BeginContour(quad.p1, true),
            RecordQuad(quad.p1, quad.cp, quad.p2),
            RecordLine(quad.p2, quad.p1),
            EndContour(quad.p1, true),
        ]
    );

    let (points, contours) = PathTessellator::count_fill_storage(&path, 1.0);
    assert_eq!(points, 7);
    assert_eq!(contours, 1);

    let mut expected = vec![Write(quad.p1)];
    for i in 1..5 {
        expected.push(Write(quad.solve(i as Scalar / 5.0)));
    }
    expected.push(Write(quad.p2));
    expected.push(Write(quad.p1));
    expected.push(WriterEndContour);
    assert_eq!(vertices(&path), expected);
}

#[test]
fn SimplePathMultipleMoveTo() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(500.0, 100.0));
    builder.move_to(p(0.0, 0.0));
    builder.line_to(p(10.0, 10.0));
    builder.line_to(p(0.0, 20.0));
    builder.close();
    let path = builder.take_path();

    check_simple_triangle(&path, true, true);
}

/// ComplexPath and ComplexPathTrailingMoveTo.
fn check_complex_path(trailing_move_to: bool) {
    let quad = Quad { p1: p(10.0, 10.0), cp: p(20.0, 20.0), p2: p(20.0, 10.0) };
    let conic = Conic { p1: p(20.0, 10.0), cp: p(30.0, 20.0), p2: p(30.0, 10.0), weight: 2.0 };
    let cubic = Cubic { p1: p(30.0, 10.0), cp1: p(40.0, 20.0), cp2: p(40.0, 10.0), p2: p(42.0, 15.0) };

    let mut builder = DlPathBuilder::new();
    builder.move_to(p(0.0, 0.0));
    builder.line_to(p(10.0, 10.0));
    builder.quadratic_curve_to(quad.cp, quad.p2);
    builder.conic_curve_to(conic.cp, conic.p2, conic.weight);
    builder.cubic_curve_to(cubic.cp1, cubic.cp2, cubic.p2);
    builder.close();
    if trailing_move_to {
        builder.move_to(p(500.0, 100.0));
    }
    let path = builder.take_path();

    assert_eq!(
        segments(&path),
        vec![
            BeginContour(p(0.0, 0.0), true),
            RecordLine(p(0.0, 0.0), p(10.0, 10.0)),
            RecordQuad(quad.p1, quad.cp, quad.p2),
            RecordConic(conic.p1, conic.cp, conic.p2, conic.weight),
            RecordCubic(cubic.p1, cubic.cp1, cubic.cp2, cubic.p2),
            RecordLine(cubic.p2, p(0.0, 0.0)),
            EndContour(p(0.0, 0.0), true),
        ]
    );

    let (points, contours) = PathTessellator::count_fill_storage(&path, 1.0);
    assert_eq!(points, 25);
    assert_eq!(contours, 1);

    let mut expected = vec![Write(p(0.0, 0.0)), Write(p(10.0, 10.0))];
    for i in 1..5 {
        expected.push(Write(quad.solve(i as Scalar / 5.0)));
    }
    expected.push(Write(quad.p2));
    for i in 1..8 {
        expected.push(Write(conic.solve(i as Scalar / 8.0)));
    }
    expected.push(Write(conic.p2));
    for i in 1..9 {
        expected.push(Write(cubic.solve(i as Scalar / 9.0)));
    }
    expected.push(Write(cubic.p2));
    expected.push(Write(p(0.0, 0.0)));
    expected.push(WriterEndContour);
    assert_eq!(vertices(&path), expected);
}

#[test]
fn ComplexPath() {
    check_complex_path(false);
}

#[test]
fn ComplexPathTrailingMoveTo() {
    check_complex_path(true);
}

fn check_linear_point_count(path: &DlPath) {
    let (points, contours) = PathTessellator::count_fill_storage(path, 2.0);
    assert_eq!(points, 3);
    assert_eq!(contours, 1);
}

#[test]
fn LinearQuadToPointCount() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(316.3, 121.5));
    builder.quadratic_curve_to(p(316.4, 121.5), p(316.5, 121.5));
    builder.close();
    check_linear_point_count(&builder.take_path());
}

#[test]
fn LinearConicToPointCount() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(316.3, 121.5));
    builder.conic_curve_to(p(316.4, 121.5), p(316.5, 121.5), 2.0);
    builder.close();
    check_linear_point_count(&builder.take_path());
}

#[test]
fn LinearCubicToPointCount() {
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(316.3, 121.5));
    builder.cubic_curve_to(p(316.4, 121.5), p(316.5, 121.5), p(316.6, 121.5));
    builder.close();
    check_linear_point_count(&builder.take_path());
}
