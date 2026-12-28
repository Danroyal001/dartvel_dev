// flutter/impeller/tessellator/path_tessellator.h, path_tessellator.cc
//
// Upstream's virtual `VertexWriter` and `SegmentReceiver` are traits passed
// as `&mut dyn`; the static members of `PathTessellator` are associated
// functions.

use impeller_geometry::matrix::Matrix;
use impeller_geometry::path_source::{PathReceiver, PathSource, PathTransformer};
use impeller_geometry::point::{Point, Vector2};
use impeller_geometry::scalar::Scalar;
use impeller_geometry::wangs_formula::{
    compute_conic_subdivisions, compute_cubic_subdivisions, compute_quadradic_subdivisions,
};

const FILE: &str = "flutter/impeller/tessellator/path_tessellator.cc";

/// An interface for generating a multi contour polyline as a triangle
/// strip.
pub trait VertexWriter {
    fn write(&mut self, point: Point);
    fn end_contour(&mut self);
}

/// An interface for receiving pruned path segments.
pub trait SegmentReceiver {
    /// Every set of path segments will be surrounded by a Begin/EndContour
    /// pair with the same origin point.
    fn begin_contour(&mut self, origin: Point, will_be_closed: bool);

    /// Guaranteed to be non-degenerate except in the single case of stroking
    /// where we have a MoveTo followed by any number of degenerate (single
    /// point, going nowhere) path segments.
    /// p1 will always be the last recorded point.
    fn record_line(&mut self, p1: Point, p2: Point);

    /// Guaranteed to be non-degenerate (not a line).
    /// p1 will always be the last recorded point.
    fn record_quad(&mut self, p1: Point, cp: Point, p2: Point);

    /// Guaranteed to be non-degenerate (not a quad or line)
    /// p1 will always be the last recorded point.
    fn record_conic(&mut self, p1: Point, cp: Point, p2: Point, weight: Scalar);

    /// Guaranteed to be trivially non-degenerate (not all 4 points the same).
    /// p1 will always be the last recorded point.
    fn record_cubic(&mut self, p1: Point, cp1: Point, cp2: Point, p2: Point);

    /// Every set of path segments will be surrounded by a Begin/EndContour
    /// pair with the same origin point.
    /// The boolean indicates if the path was closed as the result of an
    /// explicit PathReceiver::Close invocation which tells a stroking
    /// sub-class whether to use end caps or a "join to first segment".
    /// Contours which are closed by a MoveTo will supply "false".
    fn end_contour(&mut self, origin: Point, with_close: bool);
}

/// The curve types `RecordCurve` in the stroker is generic over.
pub trait Curve {
    fn p1(&self) -> Point;
    fn p2(&self) -> Point;
    fn last(&self) -> Point {
        self.p2()
    }
    fn solve(&self, t: Scalar) -> Point;
    fn subdivision_count(&self, scale: Scalar) -> Scalar;
    fn get_start_direction(&self) -> Option<Vector2>;
    fn get_end_direction(&self) -> Option<Vector2>;
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Quad {
    pub p1: Point,
    pub cp: Point,
    pub p2: Point,
}

impl Curve for Quad {
    #[inline]
    fn p1(&self) -> Point {
        self.p1
    }
    #[inline]
    fn p2(&self) -> Point {
        self.p2
    }

    #[inline]
    fn solve(&self, t: Scalar) -> Point {
        let u = 1.0f32 - t;
        // `2 * cp` is `cp * 2` (an int scale, exact in float).
        self.p1 * u * u + self.cp * 2.0f32 * u * t + self.p2 * t * t
    }

    #[inline]
    fn subdivision_count(&self, scale: Scalar) -> Scalar {
        compute_quadradic_subdivisions(scale, self.p1, self.cp, self.p2)
    }

    #[inline]
    fn get_start_direction(&self) -> Option<Vector2> {
        if self.p1 != self.cp {
            return Some((self.p1 - self.cp).normalize());
        }
        if self.p1 != self.p2 {
            return Some((self.p1 - self.p2).normalize());
        }
        None
    }

    #[inline]
    fn get_end_direction(&self) -> Option<Vector2> {
        if self.p2 != self.cp {
            return Some((self.p2 - self.cp).normalize());
        }
        if self.p2 != self.p1 {
            return Some((self.p2 - self.p1).normalize());
        }
        None
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Conic {
    pub p1: Point,
    pub cp: Point,
    pub p2: Point,
    pub weight: Scalar,
}

impl Curve for Conic {
    #[inline]
    fn p1(&self) -> Point {
        self.p1
    }
    #[inline]
    fn p2(&self) -> Point {
        self.p2
    }

    #[inline]
    fn solve(&self, t: Scalar) -> Point {
        let u = 1.0f32 - t;
        let coeff_1 = u * u;
        let coeff_c = 2.0f32 * u * t * self.weight;
        let coeff_2 = t * t;

        (self.p1 * coeff_1 + self.cp * coeff_c + self.p2 * coeff_2) / (coeff_1 + coeff_c + coeff_2)
    }

    #[inline]
    fn subdivision_count(&self, scale: Scalar) -> Scalar {
        compute_conic_subdivisions(scale, self.p1, self.cp, self.p2, self.weight)
    }

    #[inline]
    fn get_start_direction(&self) -> Option<Vector2> {
        if self.p1 != self.cp {
            return Some((self.p1 - self.cp).normalize());
        }
        if self.p1 != self.p2 {
            return Some((self.p1 - self.p2).normalize());
        }
        None
    }

    #[inline]
    fn get_end_direction(&self) -> Option<Vector2> {
        if self.p2 != self.cp {
            return Some((self.p2 - self.cp).normalize());
        }
        if self.p2 != self.p1 {
            return Some((self.p2 - self.p1).normalize());
        }
        None
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Cubic {
    pub p1: Point,
    pub cp1: Point,
    pub cp2: Point,
    pub p2: Point,
}

impl Curve for Cubic {
    #[inline]
    fn p1(&self) -> Point {
        self.p1
    }
    #[inline]
    fn p2(&self) -> Point {
        self.p2
    }

    #[inline]
    fn solve(&self, t: Scalar) -> Point {
        let u = 1.0f32 - t;
        self.p1 * u * u * u
            + self.cp1 * 3.0f32 * u * u * t
            + self.cp2 * 3.0f32 * u * t * t
            + self.p2 * t * t * t
    }

    #[inline]
    fn subdivision_count(&self, scale: Scalar) -> Scalar {
        compute_cubic_subdivisions(scale, self.p1, self.cp1, self.cp2, self.p2)
    }

    #[inline]
    fn get_start_direction(&self) -> Option<Vector2> {
        if self.p1 != self.cp1 {
            return Some((self.p1 - self.cp1).normalize());
        }
        if self.p1 != self.cp2 {
            return Some((self.p1 - self.cp2).normalize());
        }
        if self.p1 != self.p2 {
            return Some((self.p1 - self.p2).normalize());
        }
        None
    }

    #[inline]
    fn get_end_direction(&self) -> Option<Vector2> {
        if self.p2 != self.cp2 {
            return Some((self.p2 - self.cp2).normalize());
        }
        if self.p2 != self.cp1 {
            return Some((self.p2 - self.cp1).normalize());
        }
        if self.p2 != self.p1 {
            return Some((self.p2 - self.p1).normalize());
        }
        None
    }
}

/// `static_cast<size_t>(float)`. Upstream leaves NaN and values out of
/// range undefined; this saturates (NaN to 0).
#[inline]
fn to_size_t(value: Scalar) -> usize {
    value as usize
}

/// Base class for all utility path receivers in this file. It prunes
/// empty contours and degenerate path segments so that all path
/// tessellator receivers will operate on the same data.
///
/// Some simplifications and guarantees that it implements:
///   - remove duplicate MoveTo operations
///   - ensure Begin/EndContour on every sub-path
///   - ensure a single degenerate line for empty stroked sub-paths
///   - ensure line back to origin for filled sub-paths
///   - trivial Quad to Line
///   - trivial Conic to Quad
///   - trivial Conic to Line
///
/// Some of these simplifications could be implemented in the Path object
/// if we controlled the entire process from end to end.
struct PathPruner<'a> {
    receiver_: &'a mut dyn SegmentReceiver,
    is_stroking_: bool,
    contour_has_segments_: bool,
    contour_has_points_: bool,
    contour_will_be_closed_: bool,
    contour_origin_: Point,
    current_point_: Point,
}

impl<'a> PathPruner<'a> {
    fn new(receiver: &'a mut dyn SegmentReceiver, is_stroking: bool) -> PathPruner<'a> {
        PathPruner {
            receiver_: receiver,
            is_stroking_: is_stroking,
            contour_has_segments_: false,
            contour_has_points_: false,
            contour_will_be_closed_: false,
            contour_origin_: Point::default(),
            current_point_: Point::default(),
        }
    }

    fn path_end(&mut self) {
        if !self.is_stroking_ && self.current_point_ != self.contour_origin_ {
            fml::fml_dcheck_at!(FILE, 158, "contour_has_segments_", self.contour_has_segments_);
            fml::fml_dcheck_at!(FILE, 159, "contour_has_points_", self.contour_has_points_);
            self.receiver_.record_line(self.current_point_, self.contour_origin_);
        }
        if self.contour_has_segments_ {
            self.receiver_.end_contour(self.contour_origin_, false);
        }
    }

    #[inline]
    fn segment_encountered(&mut self) {
        if !self.contour_has_segments_ {
            self.receiver_.begin_contour(self.contour_origin_, self.contour_will_be_closed_);
            self.contour_has_segments_ = true;
        }
    }
}

impl PathReceiver for PathPruner<'_> {
    fn move_to(&mut self, p2: &Point, will_be_closed: bool) {
        if self.is_stroking_ {
            if self.contour_has_segments_ && !self.contour_has_points_ {
                // If we had actual path segments, but none of them went anywhere
                // (i.e. they never generated any points) then we have to record a
                // 0-length line so that stroker can draw "cap boxes"
                self.receiver_.record_line(self.contour_origin_, self.contour_origin_);
            }
        } else if self.current_point_ != self.contour_origin_ {
            // We help fill operations out by manually connecting back to the
            // contour origin - basically all fill operations implicitly close
            // their contours. If the current point is not at the contour
            // origin then we must have encountered both segments and points.
            fml::fml_dcheck_at!(FILE, 57, "contour_has_segments_", self.contour_has_segments_);
            fml::fml_dcheck_at!(FILE, 58, "contour_has_points_", self.contour_has_points_);
            self.receiver_.record_line(self.current_point_, self.contour_origin_);
        }
        if self.contour_has_segments_ {
            // contour_has_segments_ implies we have called BeginContour at some
            // point in time, so we need to end it as we've "moved on".
            self.receiver_.end_contour(self.contour_origin_, false);
        }
        self.contour_origin_ = *p2;
        self.current_point_ = *p2;
        self.contour_has_segments_ = false;
        self.contour_has_points_ = false;
        self.contour_will_be_closed_ = will_be_closed;
        // We will not record a BeginContour for this potential new contour
        // until we get an actual segment within the contour.
        // See SegmentEncountered()
    }

    fn line_to(&mut self, p2: &Point) {
        self.segment_encountered();
        if *p2 != self.current_point_ {
            self.receiver_.record_line(self.current_point_, *p2);
            self.current_point_ = *p2;
            self.contour_has_points_ = true;
        }
    }

    fn quad_to(&mut self, cp: &Point, p2: &Point) {
        if *cp == self.current_point_ || *p2 == *cp {
            // If all 3 are the same, LineTo will handle that for us
            self.line_to(p2);
        } else {
            self.segment_encountered();
            self.receiver_.record_quad(self.current_point_, *cp, *p2);
            self.current_point_ = *p2;
            self.contour_has_points_ = true;
        }
    }

    fn conic_to(&mut self, cp: &Point, p2: &Point, weight: Scalar) -> bool {
        if weight == 1.0f32 {
            self.quad_to(cp, p2);
        } else if *cp == self.current_point_ || *p2 == *cp || weight == 0.0f32 {
            self.line_to(p2);
        } else {
            self.segment_encountered();
            self.receiver_.record_conic(self.current_point_, *cp, *p2, weight);
            self.current_point_ = *p2;
            self.contour_has_points_ = true;
        }
        true
    }

    fn cubic_to(&mut self, cp1: &Point, cp2: &Point, p2: &Point) {
        self.segment_encountered();
        if *cp1 != self.current_point_ || *cp2 != self.current_point_ || *p2 != self.current_point_ {
            // We could check if 3 of the 4 points are equal and simplify to a
            // LineTo, but that quantity of compares is overkill for the unlikely
            // case that it will happen. Checking for simplifying to a QuadTo
            // would involve computing the intersection point of the control
            // polygon edges which is too expensive to be worth the benefit.
            self.receiver_.record_cubic(self.current_point_, *cp1, *cp2, *p2);
            self.current_point_ = *p2;
            self.contour_has_points_ = true;
        }
    }

    fn close(&mut self) {
        // Even a {MoveTo(); Close();} sequence generates a "cap box" at the
        // contour origin location, so we always consider this an "encountered"
        // segment.
        self.segment_encountered();
        if self.is_stroking_ {
            if !self.contour_has_points_ {
                fml::fml_dcheck_at!(FILE, 133, "contour_has_segments_", self.contour_has_segments_);
                self.receiver_.record_line(self.current_point_, self.contour_origin_);
                self.contour_has_points_ = true;
            }
        } else if self.current_point_ != self.contour_origin_ {
            fml::fml_dcheck_at!(FILE, 139, "contour_has_segments_", self.contour_has_segments_);
            fml::fml_dcheck_at!(FILE, 140, "contour_has_points_", self.contour_has_points_);
            self.receiver_.record_line(self.current_point_, self.contour_origin_);
        }
        self.receiver_.end_contour(self.contour_origin_, true);
        // The following mirrors the actions of MoveTo - we remain open to
        // recording a new contour from this origin point as if we had had
        // a MoveTo, but we perform no other processing that a MoveTo implies.
        self.current_point_ = self.contour_origin_;
        self.contour_has_segments_ = false;
        self.contour_has_points_ = false;
        // We will not record a BeginContour for this potential new contour
        // until we get an actual segment within the contour.
        // See SegmentEncountered()
    }
}

struct StorageCounter {
    point_count_: usize,
    contour_count_: usize,
    scale_: Scalar,
}

impl StorageCounter {
    fn new(scale: Scalar) -> StorageCounter {
        StorageCounter { point_count_: 0, contour_count_: 0, scale_: scale }
    }
}

impl SegmentReceiver for StorageCounter {
    fn begin_contour(&mut self, _origin: Point, _will_be_closed: bool) {
        // This is a new contour
        self.contour_count_ = self.contour_count_.wrapping_add(1);

        // This contour will have an implicit "from" point that will be
        // be delivered with the corresponding Segment methods below.
        self.point_count_ = self.point_count_.wrapping_add(1);
    }

    fn record_line(&mut self, _p1: Point, _p2: Point) {
        self.point_count_ = self.point_count_.wrapping_add(1);
    }

    fn record_quad(&mut self, p1: Point, cp: Point, p2: Point) {
        let count = to_size_t(compute_quadradic_subdivisions(self.scale_, p1, cp, p2).ceil());
        self.point_count_ = self.point_count_.wrapping_add(count.max(1));
    }

    fn record_conic(&mut self, p1: Point, cp: Point, p2: Point, weight: Scalar) {
        let count = to_size_t(compute_conic_subdivisions(self.scale_, p1, cp, p2, weight).ceil());
        self.point_count_ = self.point_count_.wrapping_add(count.max(1));
    }

    fn record_cubic(&mut self, p1: Point, cp1: Point, cp2: Point, p2: Point) {
        let count = to_size_t(compute_cubic_subdivisions(self.scale_, p1, cp1, cp2, p2).ceil());
        self.point_count_ = self.point_count_.wrapping_add(count.max(1));
    }

    fn end_contour(&mut self, _origin: Point, _with_close: bool) {
        // If the close operation would have resulted in an additional line
        // segment then the pruner will call RecordLine independently.
        // We count contours in the BeginContour method
    }
}

struct PathFillWriter<'a> {
    writer_: &'a mut dyn VertexWriter,
    scale_: Scalar,
}

impl PathFillWriter<'_> {
    /// The loop the three curve methods share:
    /// `for (size_t i = 1; i < count; i++) Write(curve.Solve(i / count));`
    /// where `i < count` and `i / count` convert `i` to float.
    #[inline]
    fn write_curve<C: Curve>(&mut self, curve: &C, count: Scalar) {
        let mut i: usize = 1;
        while (i as Scalar) < count {
            self.writer_.write(curve.solve(i as Scalar / count));
            i += 1;
        }
        self.writer_.write(curve.p2());
    }
}

impl SegmentReceiver for PathFillWriter<'_> {
    fn begin_contour(&mut self, origin: Point, _will_be_closed: bool) {
        self.writer_.write(origin);
    }

    fn record_line(&mut self, _p1: Point, p2: Point) {
        self.writer_.write(p2);
    }

    fn record_quad(&mut self, p1: Point, cp: Point, p2: Point) {
        let quad = Quad { p1, cp, p2 };
        let count = compute_quadradic_subdivisions(self.scale_, p1, cp, p2).ceil();
        self.write_curve(&quad, count);
    }

    fn record_conic(&mut self, p1: Point, cp: Point, p2: Point, weight: Scalar) {
        let conic = Conic { p1, cp, p2, weight };
        let count = compute_conic_subdivisions(self.scale_, p1, cp, p2, weight).ceil();
        self.write_curve(&conic, count);
    }

    fn record_cubic(&mut self, p1: Point, cp1: Point, cp2: Point, p2: Point) {
        let cubic = Cubic { p1, cp1, cp2, p2 };
        let count = compute_cubic_subdivisions(self.scale_, p1, cp1, cp2, p2).ceil();
        self.write_curve(&cubic, count);
    }

    fn end_contour(&mut self, _origin: Point, _with_close: bool) {
        self.writer_.end_contour();
    }
}

pub struct PathTessellator;

impl PathTessellator {
    pub fn path_to_filled_segments(source: &dyn PathSource, receiver: &mut dyn SegmentReceiver) {
        let mut pruner = PathPruner::new(receiver, false);
        source.dispatch(&mut pruner);
        pruner.path_end();
    }

    pub fn path_to_stroked_segments(source: &dyn PathSource, receiver: &mut dyn SegmentReceiver) {
        let mut pruner = PathPruner::new(receiver, true);
        source.dispatch(&mut pruner);
        pruner.path_end();
    }

    pub fn count_fill_storage(source: &dyn PathSource, scale: Scalar) -> (usize, usize) {
        let mut counter = StorageCounter::new(scale);
        {
            let mut pruner = PathPruner::new(&mut counter, false);
            source.dispatch(&mut pruner);
            pruner.path_end();
        }
        (counter.point_count_, counter.contour_count_)
    }

    pub fn path_to_filled_vertices(source: &dyn PathSource, writer: &mut dyn VertexWriter, scale: Scalar) {
        let mut path_writer = PathFillWriter { writer_: writer, scale_: scale };
        let mut pruner = PathPruner::new(&mut path_writer, false);
        source.dispatch(&mut pruner);
        pruner.path_end();
    }

    pub fn path_to_transformed_filled_vertices(
        source: &dyn PathSource,
        writer: &mut dyn VertexWriter,
        matrix: &Matrix,
    ) {
        let mut path_writer = PathFillWriter { writer_: writer, scale_: matrix.get_max_basis_length_xy() };
        let mut pruner = PathPruner::new(&mut path_writer, false);
        {
            let mut transformer = PathTransformer::new(&mut pruner, matrix);
            source.dispatch(&mut transformer);
        }
        pruner.path_end();
    }
}
