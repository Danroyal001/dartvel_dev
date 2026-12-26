// flutter/impeller/tessellator/tessellator_unittests.cc
//
// TessellatorBuilderReturnsCorrectResultStatus tests TessellatorLibtess,
// which drives third_party/libtess2 (not ported, see README.md); it is kept
// as an ignored test so the count stays honest.

use crate::core::PrimitiveType;
use crate::expect_point_near;
use crate::tessellator::*;
use crate::testing::{DlPath, DlPathBuilder};
use impeller_geometry::arc::Arc;
use impeller_geometry::constants::{kEhCloseEnough, kPi, kPiOver2};
use impeller_geometry::matrix::Matrix;
use impeller_geometry::point::{Point, Vector2};
use impeller_geometry::rect::Rect;
use impeller_geometry::scalar::{Degrees, Radians, Scalar};
use impeller_geometry::size::Size;
use impeller_geometry::stroke_parameters::Cap;
use impeller_geometry::vector::Vector3;

fn p(x: Scalar, y: Scalar) -> Point {
    Point::new(x, y)
}

fn scale(s: Scalar) -> Matrix {
    Matrix::make_scale(Vector3::new(s, s, 0.0))
}

fn collect(generator: &dyn VertexGenerator) -> Vec<Point> {
    let mut vertices = Vec::new();
    generator.generate_vertices(&mut |point: &Point| vertices.push(*point));
    vertices
}

fn expect_near(a: f64, b: f64, abs_error: f64) {
    assert!((a - b).abs() <= abs_error, "expected |{a} - {b}| <= {abs_error}");
}

#[test]
#[ignore = "TessellatorLibtess needs third_party/libtess2, which is not ported"]
fn TessellatorBuilderReturnsCorrectResultStatus() {}

#[test]
fn TessellateConvex() {
    {
        let mut points = Vec::new();
        let mut indices: Vec<u16> = Vec::new();
        // Sanity check simple rectangle.
        Tessellator::tessellate_convex_internal(
            &DlPath::make_rect(&Rect::make_ltrb(0.0, 0.0, 10.0, 10.0)),
            &mut points,
            &mut indices,
            1.0,
        );

        // Note: the origin point is repeated but not referenced in the indices
        // below
        let expected = vec![p(0.0, 0.0), p(10.0, 0.0), p(10.0, 10.0), p(0.0, 10.0), p(0.0, 0.0)];
        let expected_indices: Vec<u16> = vec![0, 1, 3, 2];
        assert_eq!(points, expected);
        assert_eq!(indices, expected_indices);
    }

    {
        let mut points = Vec::new();
        let mut indices: Vec<u16> = Vec::new();
        let mut builder = DlPathBuilder::new();
        builder.add_rect(&Rect::make_ltrb(0.0, 0.0, 10.0, 10.0)).add_rect(&Rect::make_ltrb(20.0, 20.0, 30.0, 30.0));
        Tessellator::tessellate_convex_internal(&builder.take_path(), &mut points, &mut indices, 1.0);

        let expected = vec![
            p(0.0, 0.0),
            p(10.0, 0.0),
            p(10.0, 10.0),
            p(0.0, 10.0),
            p(0.0, 0.0),
            p(20.0, 20.0),
            p(30.0, 20.0),
            p(30.0, 30.0),
            p(20.0, 30.0),
            p(20.0, 20.0),
        ];
        let expected_indices: Vec<u16> = vec![0, 1, 3, 2, 2, 5, 5, 6, 8, 7];
        assert_eq!(points, expected);
        assert_eq!(indices, expected_indices);
    }
}

// Filled Paths without an explicit close should still be closed implicitly
#[test]
fn TessellateConvexUnclosedPath() {
    let mut points = Vec::new();
    let mut indices: Vec<u16> = Vec::new();

    // Create a rectangle that lacks an explicit close.
    let mut builder = DlPathBuilder::new();
    builder.line_to(p(100.0, 0.0)).line_to(p(100.0, 100.0)).line_to(p(0.0, 100.0));
    let path = builder.take_path();
    Tessellator::tessellate_convex_internal(&path, &mut points, &mut indices, 1.0);

    let expected = vec![p(0.0, 0.0), p(100.0, 0.0), p(100.0, 100.0), p(0.0, 100.0), p(0.0, 0.0)];
    let expected_indices: Vec<u16> = vec![0, 1, 3, 2];
    assert_eq!(points, expected);
    assert_eq!(indices, expected_indices);
}

#[test]
fn CircleVertexCounts() {
    let tessellator = Tessellator::default();

    let test = |transform: &Matrix, radius: Scalar| {
        let generator = tessellator.filled_circle(transform, &Point::default(), radius);
        let quadrant_divisions = generator.get_vertex_count() / 4;

        // Confirm the approximation error is within the currently accepted
        // |kCircleTolerance| value advertised by |CircleTessellator|.
        // (With an additional 1% tolerance for floating point rounding.)
        let angle: f64 = (kPiOver2 / quadrant_divisions as Scalar) as f64;
        let first = p(radius, 0.0);
        let next = p((angle.cos() * radius as f64) as Scalar, (angle.sin() * radius as f64) as Scalar);
        let midpoint = (first + next) * 0.5f64;
        assert!(
            midpoint.get_length() as f64 >= radius as f64 - Tessellator::kCircleTolerance as f64 * 1.01,
            "radius = {radius}, divisions = {quadrant_divisions}"
        );
    };

    let identity = Matrix::default();
    test(&identity, 0.0);
    test(&identity, 0.9);
    test(&identity, 1.0);
    test(&identity, 1.9);
    test(&Matrix::make_scale2(Vector2::new(2.0, 2.0)), 0.95);
    test(&identity, 2.0);
    test(&Matrix::make_scale2(Vector2::new(2.0, 2.0)), 1.0);
    test(&identity, 11.9);
    test(&identity, 12.0);
    test(&identity, 35.9);
    let mut i = 36;
    while i < 10000 {
        test(&identity, i as Scalar);
        i += 4;
    }
}

#[test]
fn StrokedCircleVertexCounts() {
    let tessellator = Tessellator::default();

    // The outer edge of a stroked circle sits at |radius| + |half_width|, so it
    // must be divided at least as finely as a filled circle of that radius to be
    // within |kCircleTolerance|.
    let test = |transform: &Matrix, radius: Scalar, half_width: Scalar, label: &str| {
        assert!(half_width < radius, "{label}");
        let stroked = tessellator.stroked_circle(transform, &Point::default(), radius, half_width);
        let filled = tessellator.filled_circle(transform, &Point::default(), radius + half_width);

        assert!(stroked.get_vertex_count() / 8 >= filled.get_vertex_count() / 4, "{label}");
    };

    test(&Matrix::default(), 2.0, 1.0, "small radius");
    test(&Matrix::default(), 100.0, 10.0, "large radius");
    test(&Matrix::make_scale(Vector3::new(500.0, 500.0, 0.0)), 2.0, 1.0, "small radius, scaled up");
    test(&Matrix::make_scale(Vector3::new(500.0, 500.0, 0.0)), 100.0, 10.0, "large radius, scaled up");
    test(&Matrix::make_scale(Vector3::new(0.002, 0.002, 0.0)), 1000.0, 10.0, "large radius, scaled down");
}

/// `double angle = kPiOver2 * i / (quadrant_count - 1);` (float times
/// size_t is float, then divided by size_t in float, then widened).
fn quadrant_angle(i: usize, quadrant_count: usize) -> f64 {
    ((kPiOver2 * i as Scalar) / (quadrant_count - 1) as Scalar) as f64
}

#[test]
fn FilledCircleTessellationVertices() {
    let tessellator = Tessellator::default();

    let test = |transform: &Matrix, center: Point, radius: Scalar| {
        let generator = tessellator.filled_circle(transform, &center, radius);
        assert_eq!(generator.get_triangle_type(), PrimitiveType::kTriangleStrip);

        let vertex_count = generator.get_vertex_count();
        let vertices = collect(&generator);
        assert_eq!(vertices.len(), vertex_count);
        assert_eq!(vertex_count % 4, 0);

        let quadrant_count = vertex_count / 4;
        for i in 0..quadrant_count {
            let angle = quadrant_angle(i, quadrant_count);
            let degrees = angle * 180.0 / kPi as f64;
            let rsin = angle.sin() * radius as f64;
            // Note that cos(radians(90 degrees)) isn't exactly 0.0 like it should be
            let rcos = if i == quadrant_count - 1 { 0.0 } else { angle.cos() * radius as f64 };
            let (cx, cy) = (center.x as f64, center.y as f64);
            let pt = |x: f64, y: f64| Point::new(x as Scalar, y as Scalar);
            expect_point_near!(vertices[i * 2], pt(cx - rcos, cy + rsin), "vertex {i}, angle = {degrees}");
            expect_point_near!(vertices[i * 2 + 1], pt(cx - rcos, cy - rsin), "vertex {i}, angle = {degrees}");
            expect_point_near!(vertices[vertex_count - i * 2 - 1], pt(cx + rcos, cy - rsin), "vertex {i}");
            expect_point_near!(vertices[vertex_count - i * 2 - 2], pt(cx + rcos, cy + rsin), "vertex {i}");
        }
    };

    test(&Matrix::default(), Point::default(), 2.0);
    test(&Matrix::default(), p(10.0, 10.0), 2.0);
    test(&scale(500.0), Point::default(), 2.0);
    test(&scale(0.002), Point::default(), 1000.0);
}

#[test]
fn StrokedCircleTessellationVertices() {
    let tessellator = Tessellator::default();

    let test = |transform: &Matrix, center: Point, radius: Scalar, half_width: Scalar| {
        assert!(radius > half_width);
        let generator = tessellator.stroked_circle(transform, &center, radius, half_width);
        assert_eq!(generator.get_triangle_type(), PrimitiveType::kTriangleStrip);

        let vertex_count = generator.get_vertex_count();
        let vertices = collect(&generator);
        assert_eq!(vertices.len(), vertex_count);
        assert_eq!(vertex_count % 4, 0);

        let quadrant_count = vertex_count / 8;
        let (cx, cy) = (center.x as f64, center.y as f64);
        let pt = |x: f64, y: f64| Point::new(x as Scalar, y as Scalar);

        // Test outer points first, then the inner ones.
        for (edge_radius, offset) in [((radius + half_width) as f64, 0usize), ((radius - half_width) as f64, 1)] {
            for i in 0..quadrant_count {
                let angle = quadrant_angle(i, quadrant_count);
                let rsin = angle.sin() * edge_radius;
                // Note that cos(radians(90 degrees)) isn't exactly 0.0 like it should be
                let rcos = if i == quadrant_count - 1 { 0.0 } else { angle.cos() * edge_radius };
                expect_point_near!(vertices[i * 2 + offset], pt(cx - rcos, cy - rsin), "vertex {i}");
                expect_point_near!(vertices[quadrant_count * 2 + i * 2 + offset], pt(cx + rsin, cy - rcos), "vertex {i}");
                expect_point_near!(vertices[quadrant_count * 4 + i * 2 + offset], pt(cx + rcos, cy + rsin), "vertex {i}");
                expect_point_near!(vertices[quadrant_count * 6 + i * 2 + offset], pt(cx - rsin, cy + rcos), "vertex {i}");
            }
        }
    };

    test(&Matrix::default(), Point::default(), 2.0, 1.0);
    test(&Matrix::default(), Point::default(), 2.0, 0.5);
    test(&Matrix::default(), p(10.0, 10.0), 2.0, 1.0);
    test(&scale(500.0), Point::default(), 2.0, 1.0);
    test(&scale(0.002), Point::default(), 1000.0, 10.0);
}

#[test]
fn StrokedCircleWideStrokeTessellationVertices() {
    let tessellator = Tessellator::default();

    // A stroke at least as wide as the radius fills the circle. Verify it
    // tessellates as a filled circle out to the outer edge of the stroke.
    let test = |transform: &Matrix, center: Point, radius: Scalar, half_width: Scalar, label: &str| {
        assert!(half_width >= radius, "{label}");
        let generator = tessellator.stroked_circle(transform, &center, radius, half_width);
        let filled = tessellator.filled_circle(transform, &center, radius + half_width);

        assert_eq!(generator.get_triangle_type(), filled.get_triangle_type(), "{label}");
        assert_eq!(generator.get_vertex_count(), filled.get_vertex_count(), "{label}");

        let vertices = collect(&generator);
        let filled_vertices = collect(&filled);

        assert_eq!(vertices.len(), generator.get_vertex_count(), "{label}");
        assert_eq!(vertices.len(), filled_vertices.len(), "{label}");
        for i in 0..vertices.len() {
            expect_point_near!(vertices[i], filled_vertices[i], "{label}, vertex {i}");
        }
    };

    test(&Matrix::default(), Point::default(), 2.0, 2.0, "half width == radius");
    test(&Matrix::default(), Point::default(), 2.0, 4.0, "half width > radius");
    test(&Matrix::default(), p(10.0, 10.0), 2.0, 2.0, "offset center");
    test(&scale(500.0), Point::default(), 2.0, 2.0, "scaled up");
    test(&scale(0.002), Point::default(), 1000.0, 1000.0, "scaled down");
}

fn arc(x: Scalar, y: Scalar, start: Scalar, sweep: Scalar, include_center: bool) -> Arc {
    Arc::new(
        &Rect::make_xywh(x, y, 100.0, 100.0),
        Degrees { degrees: start },
        Degrees { degrees: sweep },
        include_center,
    )
}

#[test]
fn FilledArcStripTessellationVertices() {
    let tessellator = Tessellator::default();

    let test = |transform: &Matrix, arc: &Arc| {
        let generator = tessellator.filled_arc(transform, arc, false);
        assert_eq!(generator.get_triangle_type(), PrimitiveType::kTriangleStrip);

        let vertex_count = generator.get_vertex_count();
        let vertices = collect(&generator);
        assert_eq!(vertices.len(), vertex_count);

        let center = arc.get_oval_bounds().get_center();
        // `arc.GetOvalSize().width * 0.5` is a double.
        let radius: f64 = arc.get_oval_size().width as f64 * 0.5;
        let (cx, cy) = (center.x as f64, center.y as f64);
        let pt = |x: f64, y: f64| Point::new(x as Scalar, y as Scalar);

        // Test position of first point
        let start = Radians::from(arc.get_start()).radians;
        expect_point_near!(vertices[0], pt(cx + start.cos() as f64 * radius, cy + start.sin() as f64 * radius));

        // Test position of last point
        let last_angle = Radians::from(Degrees { degrees: arc.get_start().degrees + arc.get_sweep().degrees }).radians;
        expect_point_near!(
            vertices[vertex_count - 1],
            pt(cx + last_angle.cos() as f64 * radius, cy + last_angle.sin() as f64 * radius)
        );

        // Test odd-indexed points. These are all the origin.
        let origin = if arc.include_center() { center } else { (vertices[0] + vertices[vertex_count - 1]) * 0.5f32 };
        let mut i = 1;
        while i < vertex_count {
            expect_point_near!(vertices[i], origin);
            i += 2;
        }

        // Test even-indexed points. These are points on the outer edge of the arc.
        let mut previous_outer_point = vertices[0];
        let outer_increment_distance = (vertices[4] - vertices[2]).get_length();
        let mut i = 2;
        while i < vertex_count {
            // Each is |radius| from the center.
            expect_near((vertices[i] - center).get_length() as f64, radius, kEhCloseEnough as f64);

            // Each is within |outer_increment_distance| from the previous
            if i == 2 || i == vertex_count - 1 {
                // The very first and last points may be closer than
                // |outer_increment_distance| to their adjacent outer points
                assert!(
                    (vertices[i] - previous_outer_point).get_length() <= outer_increment_distance + kEhCloseEnough
                );
            } else {
                // Other outer points are |outer_increment_distance| apart
                expect_near(
                    (vertices[i] - previous_outer_point).get_length() as f64,
                    outer_increment_distance as f64,
                    kEhCloseEnough as f64,
                );
            }

            previous_outer_point = vertices[i];
            i += 2;
        }
    };

    let identity = Matrix::default();
    test(&identity, &arc(0.0, 0.0, 0.0, 90.0, false));
    test(&identity, &arc(0.0, 0.0, 0.0, 90.0, true));

    test(&identity, &arc(0.0, 0.0, 0.0, -270.0, false));
    test(&identity, &arc(0.0, 0.0, 0.0, -270.0, true));

    test(&identity, &arc(0.0, 0.0, 94.0, 322.0, false));
    test(&identity, &arc(0.0, 0.0, 94.0, 322.0, true));
}

#[test]
fn StrokedArcWideStrokeTessellationVertices() {
    let tessellator = Tessellator::default();

    // A stroke width wider than the radii would cross the center. Verify the
    // inner edge stops there rather than folding through and self-intersecting.
    let test = |transform: &Matrix, arc: &Arc, half_width: Scalar, label: &str| {
        let radius = arc.get_oval_size().width * 0.5;
        assert!(half_width >= radius, "{label}");
        let generator = tessellator.stroked_arc(transform, arc, Cap::kButt, half_width);

        let vertices = collect(&generator);
        assert_eq!(vertices.len(), generator.get_vertex_count(), "{label}");
        assert_eq!(vertices.len() % 2, 0, "{label}");

        let center = arc.get_oval_bounds().get_center();
        let mut i = 0;
        while i < vertices.len() {
            expect_point_near!(vertices[i], center, "{label}, inner vertex {i}");
            expect_near(
                (vertices[i + 1] - center).get_length() as f64,
                (radius + half_width) as f64,
                kEhCloseEnough as f64,
            );
            i += 2;
        }
    };

    test(&Matrix::default(), &arc(0.0, 0.0, 0.0, 90.0, false), 50.0, "half width == radius");
    test(&Matrix::default(), &arc(0.0, 0.0, 0.0, 90.0, false), 75.0, "half width > radius");
    test(&Matrix::default(), &arc(10.0, 20.0, 94.0, 322.0, false), 60.0, "offset oval, oblique sweep");
}

#[test]
fn RoundCapLineTessellationVertices() {
    let tessellator = Tessellator::default();

    let test = |transform: &Matrix, p0: Point, p1: Point, radius: Scalar| {
        let generator = tessellator.round_cap_line(transform, &p0, &p1, radius);
        assert_eq!(generator.get_triangle_type(), PrimitiveType::kTriangleStrip);

        let vertex_count = generator.get_vertex_count();
        let vertices = collect(&generator);
        assert_eq!(vertices.len(), vertex_count);
        assert_eq!(vertex_count % 4, 0);

        let mut along = p1 - p0;
        let length = along.get_length();
        if length > 0.0 {
            along *= radius / length;
        } else {
            along = p(radius, 0.0);
        }
        let across = p(-along.y, along.x);

        let quadrant_count = vertex_count / 4;
        for i in 0..quadrant_count {
            let angle = quadrant_angle(i, quadrant_count);
            // Note that cos(radians(90 degrees)) isn't exactly 0.0 like it should be
            let relative_along = along * (if i == quadrant_count - 1 { 0.0 } else { angle.cos() });
            let relative_across = across * angle.sin();
            expect_point_near!(vertices[i * 2], p0 - relative_along + relative_across, "vertex {i}");
            expect_point_near!(vertices[i * 2 + 1], p0 - relative_along - relative_across, "vertex {i}");
            expect_point_near!(vertices[vertex_count - i * 2 - 1], p1 + relative_along - relative_across, "vertex {i}");
            expect_point_near!(vertices[vertex_count - i * 2 - 2], p1 + relative_along + relative_across, "vertex {i}");
        }
    };

    // Empty line should actually use the circle generator, but its
    // results should match the same math as the round cap generator.
    test(&Matrix::default(), p(0.0, 0.0), p(0.0, 0.0), 10.0);

    for transform in [Matrix::default(), scale(500.0), scale(0.002)] {
        test(&transform, p(0.0, 0.0), p(10.0, 0.0), 2.0);
        test(&transform, p(10.0, 0.0), p(0.0, 0.0), 2.0);
        test(&transform, p(0.0, 0.0), p(10.0, 10.0), 2.0);
    }
}

#[test]
fn FilledEllipseTessellationVertices() {
    let tessellator = Tessellator::default();

    let test = |transform: &Matrix, bounds: Rect| {
        let center = bounds.get_center();
        let half_size = bounds.get_size() * 0.5;

        let generator = tessellator.filled_ellipse(transform, &bounds);
        assert_eq!(generator.get_triangle_type(), PrimitiveType::kTriangleStrip);

        let vertex_count = generator.get_vertex_count();
        let vertices = collect(&generator);
        assert_eq!(vertices.len(), vertex_count);
        assert_eq!(vertex_count % 4, 0);

        let (cx, cy) = (center.x as f64, center.y as f64);
        let pt = |x: f64, y: f64| Point::new(x as Scalar, y as Scalar);
        let quadrant_count = vertex_count / 4;
        for i in 0..quadrant_count {
            let angle = quadrant_angle(i, quadrant_count);
            // Note that cos(radians(90 degrees)) isn't exactly 0.0 like it should be
            let rcos = if i == quadrant_count - 1 { 0.0 } else { angle.cos() * half_size.width as f64 };
            let rsin = angle.sin() * half_size.height as f64;
            expect_point_near!(vertices[i * 2], pt(cx - rcos, cy + rsin), "vertex {i}, bounds = {bounds:?}");
            expect_point_near!(vertices[i * 2 + 1], pt(cx - rcos, cy - rsin), "vertex {i}");
            expect_point_near!(vertices[vertex_count - i * 2 - 1], pt(cx + rcos, cy - rsin), "vertex {i}");
            expect_point_near!(vertices[vertex_count - i * 2 - 2], pt(cx + rcos, cy + rsin), "vertex {i}");
        }
    };

    // Square bounds should actually use the circle generator, but its
    // results should match the same math as the ellipse generator.
    test(&Matrix::default(), Rect::make_xywh(0.0, 0.0, 2.0, 2.0));

    test(&Matrix::default(), Rect::make_xywh(0.0, 0.0, 2.0, 3.0));
    test(&Matrix::default(), Rect::make_xywh(0.0, 0.0, 3.0, 2.0));
    test(&Matrix::default(), Rect::make_xywh(5.0, 10.0, 2.0, 3.0));
    test(&Matrix::default(), Rect::make_xywh(16.0, 7.0, 3.0, 2.0));
    test(&scale(500.0), Rect::make_xywh(5.0, 10.0, 3.0, 2.0));
    test(&scale(500.0), Rect::make_xywh(5.0, 10.0, 2.0, 3.0));
    test(&scale(0.002), Rect::make_xywh(5000.0, 10000.0, 3000.0, 2000.0));
    test(&scale(0.002), Rect::make_xywh(5000.0, 10000.0, 2000.0, 3000.0));
}

#[test]
fn FilledRoundRectTessellationVertices() {
    let tessellator = Tessellator::default();

    let test = |transform: &Matrix, bounds: Rect, radii: Size| {
        assert!(radii.width * 2.0 <= bounds.get_width());
        assert!(radii.height * 2.0 <= bounds.get_height());

        let middle_left = bounds.get_x() + radii.width;
        let middle_top = bounds.get_y() + radii.height;
        let middle_right = bounds.get_x() + bounds.get_width() - radii.width;
        let middle_bottom = bounds.get_y() + bounds.get_height() - radii.height;

        let generator = tessellator.filled_round_rect(transform, &bounds, &radii);
        assert_eq!(generator.get_triangle_type(), PrimitiveType::kTriangleStrip);

        let vertex_count = generator.get_vertex_count();
        let vertices = collect(&generator);
        assert_eq!(vertices.len(), vertex_count);
        assert_eq!(vertex_count % 4, 0);

        let pt = |x: f64, y: f64| Point::new(x as Scalar, y as Scalar);
        let (ml, mt, mr, mb) = (middle_left as f64, middle_top as f64, middle_right as f64, middle_bottom as f64);
        let quadrant_count = vertex_count / 4;
        for i in 0..quadrant_count {
            let angle = quadrant_angle(i, quadrant_count);
            // Note that cos(radians(90 degrees)) isn't exactly 0.0 like it should be
            let rcos = if i == quadrant_count - 1 { 0.0 } else { angle.cos() * radii.width as f64 };
            let rsin = angle.sin() * radii.height as f64;
            expect_point_near!(vertices[i * 2], pt(ml - rcos, mb + rsin), "vertex {i}, bounds = {bounds:?}");
            expect_point_near!(vertices[i * 2 + 1], pt(ml - rcos, mt - rsin), "vertex {i}");
            expect_point_near!(vertices[vertex_count - i * 2 - 1], pt(mr + rcos, mt - rsin), "vertex {i}");
            expect_point_near!(vertices[vertex_count - i * 2 - 2], pt(mr + rcos, mb + rsin), "vertex {i}");
        }
    };

    // Both radii spanning the bounds should actually use the circle/ellipse
    // generator, but their results should match the same math as the round
    // rect generator.
    test(&Matrix::default(), Rect::make_xywh(0.0, 0.0, 20.0, 20.0), Size::new(10.0, 10.0));

    // One radius spanning the bounds, but not the other will not match the
    // round rect math if the generator transfers to circle/ellipse
    test(&Matrix::default(), Rect::make_xywh(0.0, 0.0, 20.0, 20.0), Size::new(10.0, 5.0));
    test(&Matrix::default(), Rect::make_xywh(0.0, 0.0, 20.0, 20.0), Size::new(5.0, 10.0));

    test(&Matrix::default(), Rect::make_xywh(0.0, 0.0, 20.0, 30.0), Size::new(2.0, 2.0));
    test(&Matrix::default(), Rect::make_xywh(0.0, 0.0, 30.0, 20.0), Size::new(2.0, 2.0));
    test(&Matrix::default(), Rect::make_xywh(5.0, 10.0, 20.0, 30.0), Size::new(2.0, 3.0));
    test(&Matrix::default(), Rect::make_xywh(16.0, 7.0, 30.0, 20.0), Size::new(2.0, 3.0));
    test(&scale(500.0), Rect::make_xywh(5.0, 10.0, 30.0, 20.0), Size::new(2.0, 3.0));
    test(&scale(500.0), Rect::make_xywh(5.0, 10.0, 20.0, 30.0), Size::new(2.0, 3.0));
    test(&scale(0.002), Rect::make_xywh(5000.0, 10000.0, 3000.0, 2000.0), Size::new(50.0, 70.0));
    test(&scale(0.002), Rect::make_xywh(5000.0, 10000.0, 2000.0, 3000.0), Size::new(50.0, 70.0));
}

#[test]
fn EarlyReturnEmptyConvexShape() {
    // This path is not technically empty (it has a size in one dimension), but
    // it contains only move commands and no actual path segment definitions.
    let mut builder = DlPathBuilder::new();
    builder.move_to(p(0.0, 0.0));
    builder.move_to(p(10.0, 10.0));

    let mut points = Vec::new();
    let mut indices: Vec<u16> = Vec::new();
    Tessellator::tessellate_convex_internal(&builder.take_path(), &mut points, &mut indices, 3.0);

    assert!(points.is_empty());
    assert!(indices.is_empty());
}
