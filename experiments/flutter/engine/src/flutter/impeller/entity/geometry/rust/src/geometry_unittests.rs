// flutter/impeller/entity/geometry/geometry_unittests.cc: the tests of the
// stroke and fill path geometry (the stroke vertex tests, alpha coverage,
// the fill path's CoversArea and GeometryResult's defaults).
//
// The file's other tests exercise geometry classes this crate does not port
// (rect, round rect, line, circle, arc and uber SDF geometry); see README.md.

use crate::fill_path_geometry::FillPathGeometry;
use crate::geometry::*;
use crate::stroke_path_geometry::StrokePathGeometry;
use impeller_geometry::matrix::Matrix;
use impeller_geometry::path_source::PathSource;
use impeller_geometry::point::{Point, Vector2};
use impeller_geometry::rect::{IRect, Rect};
use impeller_geometry::scalar::{Degrees, Radians, Scalar};
use impeller_geometry::stroke_parameters::{Cap, Join, StrokeParameters};
use impeller_tessellator::core::PrimitiveType;
use impeller_tessellator::tessellator::Tessellator;
use impeller_tessellator::testing::{DlPath, DlPathBuilder};

/// `ImpellerEntityUnitTestAccessor::GenerateSolidStrokeVertices`.
fn generate_solid_stroke_vertices(path: &dyn PathSource, stroke: StrokeParameters, scale: Scalar) -> Vec<Point> {
    // We could create a single Tessellator instance for the whole suite,
    // but we don't really need performance for unit tests.
    let tessellator = Tessellator::default();
    StrokePathGeometry::<DlPath>::generate_solid_stroke_vertices(&tessellator, path, &stroke, scale)
}

fn p(x: Scalar, y: Scalar) -> Point {
    Point::new(x, y)
}

fn stroke(width: Scalar, cap: Cap, join: Join, miter_limit: Scalar) -> StrokeParameters {
    StrokeParameters { width, cap, join, miter_limit }
}

fn expect_near(a: f64, b: f64, abs_error: f64) {
    assert!((a - b).abs() <= abs_error, "expected |{a} - {b}| <= {abs_error}");
}

#[test]
fn FillPathGeometryCoversArea() {
    let mut builder = DlPathBuilder::new();
    builder.add_rect(&Rect::make_ltrb(0.0, 0.0, 100.0, 100.0));
    let path = builder.take_path();
    let geometry = make_fill_path(path, /* inner rect */ Some(Rect::make_ltrb(0.0, 0.0, 100.0, 100.0)));
    let identity = Matrix::default();
    assert!(geometry.covers_area(&identity, &IRect::make_ltrb(0, 0, 100, 100)));
    assert!(!geometry.covers_area(&identity, &IRect::make_ltrb(-1, 0, 100, 100)));
    assert!(geometry.covers_area(&identity, &IRect::make_ltrb(1, 1, 100, 100)));
    assert!(geometry.covers_area(&identity, &IRect::default()));
}

#[test]
fn FillPathGeometryCoversAreaNoInnerRect() {
    let mut builder = DlPathBuilder::new();
    builder.add_rect(&Rect::make_ltrb(0.0, 0.0, 100.0, 100.0));
    let path = builder.take_path();
    let geometry: FillPathGeometry<DlPath> = make_fill_path(path, None);
    let identity = Matrix::default();
    assert!(!geometry.covers_area(&identity, &IRect::make_ltrb(0, 0, 100, 100)));
    assert!(!geometry.covers_area(&identity, &IRect::make_ltrb(-1, 0, 100, 100)));
    assert!(!geometry.covers_area(&identity, &IRect::make_ltrb(1, 1, 100, 100)));
    assert!(!geometry.covers_area(&identity, &IRect::default()));
}

#[test]
fn GeometryResultHasReasonableDefaults() {
    let result = GeometryResult::default();
    assert_eq!(result.type_, PrimitiveType::kTriangleStrip);
    assert_eq!(result.transform, Matrix::default());
    assert_eq!(result.mode, Mode::kNormal);
}

#[test]
fn AlphaCoverageStrokePaths() {
    let matrix = Matrix::make_scale2(Vector2::new(3.0, 3.0));
    let coverage = |width: Scalar| {
        let parameters = StrokeParameters { width, ..StrokeParameters::default() };
        make_stroke_path(DlPath::default(), &parameters).compute_alpha_coverage(&matrix)
    };
    assert_eq!(coverage(0.5), 1.0);
    expect_near(coverage(0.1) as f64, 0.6, 0.05);
    expect_near(coverage(0.05) as f64, 0.3, 0.05);
    expect_near(coverage(0.01) as f64, 0.1, 0.1);
    expect_near(coverage(0.0000005) as f64, 1e-05, 0.001);
    assert_eq!(coverage(0.0), 1.0);
    assert_eq!(coverage(40.0), 1.0);
}

/// The two separate segments (20, 20) -> (30, 20) and (120, 20) -> (130, 20)
/// of the three SimpleTwoLine tests.
fn two_separate_lines() -> DlPath {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(p(20.0, 20.0));
    path_builder.line_to(p(30.0, 20.0));
    path_builder.move_to(p(120.0, 20.0));
    path_builder.line_to(p(130.0, 20.0));
    path_builder.take_path()
}

#[test]
fn SimpleTwoLineStrokeVerticesButtCap() {
    let points = generate_solid_stroke_vertices(&two_separate_lines(), stroke(10.0, Cap::kButt, Join::kBevel, 4.0), 1.0);

    let expected = vec![
        // The points for the first segment (20, 20) -> (30, 20)
        p(20.0, 25.0),
        p(20.0, 15.0),
        p(30.0, 25.0),
        p(30.0, 15.0),
        // The glue points that allow us to "pick up the pen" between segments
        p(30.0, 20.0),
        p(30.0, 20.0),
        p(120.0, 20.0),
        p(120.0, 20.0),
        // The points for the second segment (120, 20) -> (130, 20)
        p(120.0, 25.0),
        p(120.0, 15.0),
        p(130.0, 25.0),
        p(130.0, 15.0),
    ];

    assert_eq!(points, expected);
}

#[test]
fn SimpleTwoLineStrokeVerticesRoundCap() {
    let points =
        generate_solid_stroke_vertices(&two_separate_lines(), stroke(10.0, Cap::kRound, Join::kBevel, 4.0), 1.0);

    let count = points.len();
    assert_eq!(count & 0x1, 0x0); // Should always be even

    // For a scale factor of 1.0 and a stroke width of 10.0 we currently
    // generate 40 total points for the 2 line segments based on the number
    // of quadrant circle divisions for a radius of 5.0
    //
    // If the number of points changes because of a change in the way we
    // compute circle divisions, we need to recompute the circular offsets
    assert_eq!(points.len(), 40);

    // Compute the indicated circular end cap offset based on the current
    // step out of 4 divisions [1, 2, 3] (not 0 or 4) based on whether this
    // is the left or right side of the path and whether this is a backwards
    // (starting) cap or a forwards (ending) cap.
    let offset = |step: i32, left: bool, backwards: bool| -> Point {
        let angle = Radians { radians: kPiOver2() * (step as Scalar / 4.0f32) };
        let along = p(5.0, 0.0) * angle.radians.cos();
        let across = p(0.0, 5.0) * angle.radians.sin();
        let center = if backwards { -along } else { along };
        if left { center + across } else { center - across }
    };

    // The points for the first segment (20, 20) -> (30, 20)
    assert_eq!(points[0], p(15.0, 20.0));
    assert_eq!(points[1], p(20.0, 20.0) + offset(1, true, true));
    assert_eq!(points[2], p(20.0, 20.0) + offset(1, false, true));
    assert_eq!(points[3], p(20.0, 20.0) + offset(2, true, true));
    assert_eq!(points[4], p(20.0, 20.0) + offset(2, false, true));
    assert_eq!(points[5], p(20.0, 20.0) + offset(3, true, true));
    assert_eq!(points[6], p(20.0, 20.0) + offset(3, false, true));
    assert_eq!(points[7], p(20.0, 25.0));
    assert_eq!(points[8], p(20.0, 15.0));
    assert_eq!(points[9], p(30.0, 25.0));
    assert_eq!(points[10], p(30.0, 15.0));
    assert_eq!(points[11], p(30.0, 20.0) + offset(3, true, false));
    assert_eq!(points[12], p(30.0, 20.0) + offset(3, false, false));
    assert_eq!(points[13], p(30.0, 20.0) + offset(2, true, false));
    assert_eq!(points[14], p(30.0, 20.0) + offset(2, false, false));
    assert_eq!(points[15], p(30.0, 20.0) + offset(1, true, false));
    assert_eq!(points[16], p(30.0, 20.0) + offset(1, false, false));
    assert_eq!(points[17], p(35.0, 20.0));

    // The glue points that allow us to "pick up the pen" between segments
    assert_eq!(points[18], p(30.0, 20.0));
    assert_eq!(points[19], p(30.0, 20.0));
    assert_eq!(points[20], p(120.0, 20.0));
    assert_eq!(points[21], p(120.0, 20.0));

    // The points for the second segment (120, 20) -> (130, 20)
    assert_eq!(points[22], p(115.0, 20.0));
    assert_eq!(points[23], p(120.0, 20.0) + offset(1, true, true));
    assert_eq!(points[24], p(120.0, 20.0) + offset(1, false, true));
    assert_eq!(points[25], p(120.0, 20.0) + offset(2, true, true));
    assert_eq!(points[26], p(120.0, 20.0) + offset(2, false, true));
    assert_eq!(points[27], p(120.0, 20.0) + offset(3, true, true));
    assert_eq!(points[28], p(120.0, 20.0) + offset(3, false, true));
    assert_eq!(points[29], p(120.0, 25.0));
    assert_eq!(points[30], p(120.0, 15.0));
    assert_eq!(points[31], p(130.0, 25.0));
    assert_eq!(points[32], p(130.0, 15.0));
    assert_eq!(points[33], p(130.0, 20.0) + offset(3, true, false));
    assert_eq!(points[34], p(130.0, 20.0) + offset(3, false, false));
    assert_eq!(points[35], p(130.0, 20.0) + offset(2, true, false));
    assert_eq!(points[36], p(130.0, 20.0) + offset(2, false, false));
    assert_eq!(points[37], p(130.0, 20.0) + offset(1, true, false));
    assert_eq!(points[38], p(130.0, 20.0) + offset(1, false, false));
    assert_eq!(points[39], p(135.0, 20.0));
}

fn kPiOver2() -> Scalar {
    impeller_geometry::constants::kPiOver2
}

#[test]
fn SimpleTwoLineStrokeVerticesSquareCap() {
    let points =
        generate_solid_stroke_vertices(&two_separate_lines(), stroke(10.0, Cap::kSquare, Join::kBevel, 4.0), 1.0);

    let expected = vec![
        // The points for the first segment (20, 20) -> (30, 20)
        p(15.0, 25.0),
        p(15.0, 15.0),
        p(20.0, 25.0),
        p(20.0, 15.0),
        p(30.0, 25.0),
        p(30.0, 15.0),
        p(35.0, 25.0),
        p(35.0, 15.0),
        // The glue points that allow us to "pick up the pen" between segments
        p(30.0, 20.0),
        p(30.0, 20.0),
        p(120.0, 20.0),
        p(120.0, 20.0),
        // The points for the second segment (120, 20) -> (130, 20)
        p(115.0, 25.0),
        p(115.0, 15.0),
        p(120.0, 25.0),
        p(120.0, 15.0),
        p(130.0, 25.0),
        p(130.0, 15.0),
        p(135.0, 25.0),
        p(135.0, 15.0),
    ];

    assert_eq!(points, expected);
}

fn turn(end: Point) -> DlPath {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(p(20.0, 20.0));
    path_builder.line_to(p(30.0, 20.0));
    path_builder.line_to(end);
    path_builder.take_path()
}

#[test]
fn TwoLineSegmentsRightTurnStrokeVerticesBevelJoin() {
    let points = generate_solid_stroke_vertices(&turn(p(30.0, 30.0)), stroke(10.0, Cap::kButt, Join::kBevel, 4.0), 1.0);

    let expected = vec![
        // The points for the first segment (20, 20) -> (30, 20)
        p(20.0, 25.0),
        p(20.0, 15.0),
        p(30.0, 25.0),
        p(30.0, 15.0),
        // The points for the second segment (30, 20) -> (30, 30)
        p(25.0, 20.0),
        p(35.0, 20.0),
        p(25.0, 30.0),
        p(35.0, 30.0),
    ];

    assert_eq!(points, expected);
}

#[test]
fn TwoLineSegmentsLeftTurnStrokeVerticesBevelJoin() {
    let points = generate_solid_stroke_vertices(&turn(p(30.0, 10.0)), stroke(10.0, Cap::kButt, Join::kBevel, 4.0), 1.0);

    let expected = vec![
        // The points for the first segment (20, 20) -> (30, 20)
        p(20.0, 25.0),
        p(20.0, 15.0),
        p(30.0, 25.0),
        p(30.0, 15.0),
        // The points for the second segment (30, 20) -> (30, 10)
        p(35.0, 20.0),
        p(25.0, 20.0),
        p(35.0, 10.0),
        p(25.0, 10.0),
    ];

    assert_eq!(points, expected);
}

#[test]
fn TwoLineSegmentsInDifferentContoursAreNotJoined() {
    let mut path_builder = DlPathBuilder::new();
    // First contour with a single line.
    path_builder.move_to(p(20.0, 20.0));
    path_builder.line_to(p(30.0, 20.0));
    // Starts a new contour with a MoveTo command. The start of the new contour is
    // specified to be the same as the end of the previous contour.
    path_builder.move_to(p(30.0, 20.0));
    // Add a line in the second contour.
    path_builder.line_to(p(30.0, 30.0));
    let path = path_builder.take_path();

    let points = generate_solid_stroke_vertices(&path, stroke(10.0, Cap::kButt, Join::kBevel, 4.0), 1.0);

    let expected = vec![
        // The points for the first segment (20, 20) -> (30, 20)
        p(20.0, 25.0),
        p(20.0, 15.0),
        p(30.0, 25.0),
        p(30.0, 15.0),
        // The glue points that allow us to "pick up the pen" between segments.
        // This prevents segments in different contours from being unintentionally
        // joined with a bevel.
        p(30.0, 20.0),
        p(30.0, 20.0),
        p(30.0, 20.0),
        p(30.0, 20.0),
        // The points for the second segment (30, 20) -> (30, 30)
        p(25.0, 20.0),
        p(35.0, 20.0),
        p(25.0, 30.0),
        p(35.0, 30.0),
    ];

    assert_eq!(points, expected);
}

#[test]
fn TwoLineSegmentsRightTurnStrokeVerticesMiterJoin() {
    let points = generate_solid_stroke_vertices(&turn(p(30.0, 30.0)), stroke(10.0, Cap::kButt, Join::kMiter, 4.0), 1.0);

    let expected = vec![
        // The points for the first segment (20, 20) -> (30, 20)
        p(20.0, 25.0),
        p(20.0, 15.0),
        p(30.0, 25.0),
        p(30.0, 15.0),
        // And one point makes a Miter
        p(35.0, 15.0),
        // The points for the second segment (120, 20) -> (130, 20)
        p(25.0, 20.0),
        p(35.0, 20.0),
        p(25.0, 30.0),
        p(35.0, 30.0),
    ];

    assert_eq!(points, expected);
}

#[test]
fn TwoLineSegmentsLeftTurnStrokeVerticesMiterJoin() {
    let points = generate_solid_stroke_vertices(&turn(p(30.0, 10.0)), stroke(10.0, Cap::kButt, Join::kMiter, 4.0), 1.0);

    let expected = vec![
        // The points for the first segment (20, 20) -> (30, 20)
        p(20.0, 25.0),
        p(20.0, 15.0),
        p(30.0, 25.0),
        p(30.0, 15.0),
        // And one point makes a Miter
        p(35.0, 25.0),
        // The points for the second segment (120, 20) -> (130, 20)
        p(35.0, 20.0),
        p(25.0, 20.0),
        p(35.0, 10.0),
        p(25.0, 10.0),
    ];

    assert_eq!(points, expected);
}

/// The square-capped tiny curve the three Tiny*GeneratesCaps tests expect.
fn tiny_curve_expected() -> Vec<Point> {
    vec![
        // The points for the opening square cap
        p(18.0, 22.0),
        p(18.0, 18.0),
        // The points for the start of the curve
        p(20.0, 22.0),
        p(20.0, 18.0),
        // The points for the end of the curve
        p(20.25, 22.0),
        p(20.25, 18.0),
        // The points for the closing square cap
        p(22.25, 22.0),
        p(22.25, 18.0),
    ]
}

#[test]
fn TinyQuadGeneratesCaps() {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(p(20.0, 20.0));
    path_builder.quadratic_curve_to(p(20.125, 20.0), p(20.250, 20.0));
    let path = path_builder.take_path();

    let points = generate_solid_stroke_vertices(&path, stroke(4.0, Cap::kSquare, Join::kBevel, 4.0), 1.0);
    assert_eq!(points, tiny_curve_expected());
}

#[test]
fn TinyConicGeneratesCaps() {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(p(20.0, 20.0));
    path_builder.conic_curve_to(p(20.125, 20.0), p(20.250, 20.0), 0.6);
    let path = path_builder.take_path();

    let points = generate_solid_stroke_vertices(&path, stroke(4.0, Cap::kSquare, Join::kBevel, 4.0), 1.0);
    assert_eq!(points, tiny_curve_expected());
}

#[test]
fn TinyCubicGeneratesCaps() {
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(p(20.0, 20.0));
    path_builder.cubic_curve_to(p(20.0625, 20.0), p(20.125, 20.0), p(20.250, 20.0));
    let path = path_builder.take_path();

    let points = generate_solid_stroke_vertices(&path, stroke(4.0, Cap::kSquare, Join::kBevel, 4.0), 1.0);
    assert_eq!(points, tiny_curve_expected());
}

#[test]
fn TwoLineSegmentsMiterLimit() {
    // degrees is the angle that the line deviates from "straight ahead"
    let mut degrees = 10;
    while degrees < 180 {
        // Start with a width of 2 since line widths of 1 usually decide
        // that they don't need join geometry at a scale of 1.0
        for width in 2..=10 {
            let d = Degrees { degrees: degrees as Scalar };
            let r = Radians::from(d);
            let pixel_delta = p(r.radians.cos(), r.radians.sin());

            if pixel_delta.get_distance(&p(1.0, 0.0)) * (width as Scalar) < 1.0f32 {
                // Some combinations of angle and width result in a join that is
                // less than a pixel in size. We don't care about compliance on
                // such a small join delta (and, in fact, the implementation may
                // decide to elide those small joins).
                continue;
            }

            // Miter limits are based on angle between the vectors/segments
            let between = Degrees { degrees: (180 - degrees) as Scalar };
            let r_between = Radians::from(between);
            let limit: Scalar = 1.0f32 / (r_between.radians / 2.0f32).sin();

            let mut path_builder = DlPathBuilder::new();
            path_builder.move_to(p(20.0, 20.0));
            path_builder.line_to(p(30.0, 20.0));
            path_builder.line_to(p(30.0, 20.0) + pixel_delta * 10.0f32);
            let path = path_builder.take_path();

            // Miter limit too small (99% of required) to allow a miter
            let points1 =
                generate_solid_stroke_vertices(&path, stroke(width as Scalar, Cap::kButt, Join::kMiter, limit * 0.99f32), 1.0);
            assert_eq!(points1.len(), 8, "degrees: {degrees}, width: {width}, {:?}", points1[4]);

            // Miter limit large enough (101% of required) to allow a miter
            let points2 =
                generate_solid_stroke_vertices(&path, stroke(width as Scalar, Cap::kButt, Join::kMiter, limit * 1.01f32), 1.0);
            assert_eq!(points2.len(), 9, "degrees: {degrees}, width: {width}");
            assert!(
                points2[4].get_distance(&p(30.0, 20.0)) <= width as Scalar * limit * 1.05f32,
                "degrees: {degrees}, width: {width}, {:?}",
                points2[4]
            );
        }
        degrees += 10;
    }
}

#[test]
fn TwoLineSegments180DegreeJoins() {
    // First, create a path that doubles back on itself.
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(p(10.0, 10.0));
    path_builder.line_to(p(100.0, 10.0));
    path_builder.line_to(p(10.0, 10.0));
    let path = path_builder.take_path();

    let points_bevel = generate_solid_stroke_vertices(&path, stroke(20.0, Cap::kButt, Join::kBevel, 4.0), 1.0);
    // Generates no join - because it is a bevel join
    assert_eq!(points_bevel.len(), 8);

    let points_miter = generate_solid_stroke_vertices(&path, stroke(20.0, Cap::kButt, Join::kMiter, 400.0), 1.0);
    // Generates no join - even with a very large miter limit
    assert_eq!(points_miter.len(), 8);

    let points_round = generate_solid_stroke_vertices(&path, stroke(20.0, Cap::kButt, Join::kRound, 4.0), 1.0);
    // Generates lots of join points - to round off the 180 degree bend
    assert_eq!(points_round.len(), 19);
}

/// The three joins of the Tight*180DegreeJoins tests on `path` each give
/// more points than the smooth reference curve.
fn check_tight_joins(path: &DlPath, reference_count: usize) {
    let points_bevel = generate_solid_stroke_vertices(path, stroke(20.0, Cap::kButt, Join::kBevel, 4.0), 1.0);
    // Generates round join because it is in the middle of a curved segment
    assert!(points_bevel.len() > reference_count);

    let points_miter = generate_solid_stroke_vertices(path, stroke(20.0, Cap::kButt, Join::kMiter, 400.0), 1.0);
    // Generates round join because it is in the middle of a curved segment
    assert!(points_miter.len() > reference_count);

    let points_round = generate_solid_stroke_vertices(path, stroke(20.0, Cap::kButt, Join::kRound, 4.0), 1.0);
    // Generates round join because it is in the middle of a curved segment
    assert!(points_round.len() > reference_count);
}

#[test]
fn TightQuadratic180DegreeJoins() {
    // First, create a mild quadratic that helps us verify how many points
    // should normally be on a quad with 2 legs of length 90.
    let mut path_builder_refrence = DlPathBuilder::new();
    path_builder_refrence.move_to(p(10.0, 10.0));
    path_builder_refrence.quadratic_curve_to(p(100.0, 10.0), p(100.0, 100.0));
    let path_reference = path_builder_refrence.take_path();

    let points_bevel_reference =
        generate_solid_stroke_vertices(&path_reference, stroke(20.0, Cap::kButt, Join::kBevel, 4.0), 1.0);
    // Generates no joins because the curve is smooth
    assert_eq!(points_bevel_reference.len(), 74);

    // Now create a path that doubles back on itself with a quadratic.
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(p(10.0, 10.0));
    path_builder.quadratic_curve_to(p(100.0, 10.0), p(10.0, 10.0));
    check_tight_joins(&path_builder.take_path(), points_bevel_reference.len());
}

#[test]
fn TightConic180DegreeJoins() {
    // First, create a mild conic that helps us verify how many points
    // should normally be on a quad with 2 legs of length 90.
    let mut path_builder_refrence = DlPathBuilder::new();
    path_builder_refrence.move_to(p(10.0, 10.0));
    path_builder_refrence.conic_curve_to(p(100.0, 10.0), p(100.0, 100.0), 0.9);
    let path_reference = path_builder_refrence.take_path();

    let points_bevel_reference =
        generate_solid_stroke_vertices(&path_reference, stroke(20.0, Cap::kButt, Join::kBevel, 4.0), 1.0);
    // Generates no joins because the curve is smooth
    assert_eq!(points_bevel_reference.len(), 78);

    // Now create a path that doubles back on itself with a conic.
    // (Upstream builds it with QuadraticCurveTo, as here.)
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(p(10.0, 10.0));
    path_builder.quadratic_curve_to(p(100.0, 10.0), p(10.0, 10.0));
    check_tight_joins(&path_builder.take_path(), points_bevel_reference.len());
}

#[test]
fn TightCubic180DegreeJoins() {
    // First, create a mild cubic that helps us verify how many points
    // should normally be on a quad with 3 legs of length ~50.
    let mut path_builder_reference = DlPathBuilder::new();
    path_builder_reference.move_to(p(10.0, 10.0));
    path_builder_reference.cubic_curve_to(p(60.0, 10.0), p(100.0, 40.0), p(100.0, 90.0));
    let path_reference = path_builder_reference.take_path();

    let points_reference =
        generate_solid_stroke_vertices(&path_reference, stroke(20.0, Cap::kButt, Join::kBevel, 4.0), 1.0);
    // Generates no joins because the curve is smooth
    assert_eq!(points_reference.len(), 76);

    // Now create a path that doubles back on itself with a cubic.
    let mut path_builder = DlPathBuilder::new();
    path_builder.move_to(p(10.0, 10.0));
    path_builder.cubic_curve_to(p(60.0, 10.0), p(100.0, 40.0), p(60.0, 10.0));
    check_tight_joins(&path_builder.take_path(), points_reference.len());
}
