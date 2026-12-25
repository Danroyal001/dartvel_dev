// flutter/impeller/entity/geometry/stroke_path_geometry.h,
// stroke_path_geometry.cc
//
// The class tree `StrokeSegmentsGeometry` > `StrokePathSourceGeometry` >
// {`StrokePathGeometry`, `StrokeDiffRoundRectGeometry`,
// `StrokeDashedLineGeometry`} and `ArcStrokeGeometry` becomes one struct,
// `StrokeSegmentsGeometry<S>`, generic over what upstream's subclasses
// supply: the segments to dispatch and their bounds (`StrokeSegmentsSource`).
// `StrokePathGeometry` takes any `PathSource` (upstream takes a DlPath,
// which is the display_list port's; see impeller_tessellator's `testing`).
//
// The stroker's receiver holds the tessellator (for the trig vectors of
// round joins, caps and arcs) while it writes into the tessellator's point
// arena. Upstream does both through one reference; here the arena is moved
// out of the tessellator for the duration of the stroke and moved back, so
// the same memory is reused across strokes as upstream reuses it.

use impeller_geometry::arc::Arc;
use impeller_geometry::constants::kSqrt2;
use impeller_geometry::cxx;
use impeller_geometry::dashed_line_path_source::DashedLinePathSource;
use impeller_geometry::matrix::Matrix;
use impeller_geometry::path_source::PathSource;
use impeller_geometry::point::{Point, Vector2};
use impeller_geometry::rect::Rect;
use impeller_geometry::round_rect::{DiffRoundRectPathSource, RoundRect};
use impeller_geometry::scalar::Scalar;
use impeller_geometry::separated_vector::SeparatedVector2;
use impeller_geometry::size::Size;
use impeller_geometry::stroke_parameters::{Cap, Join, StrokeParameters};
use impeller_tessellator::core::{BufferView, IndexType, PrimitiveType, VertexBuffer};
use impeller_tessellator::path_tessellator::{Conic, Cubic, Curve, PathTessellator, Quad, SegmentReceiver};
use impeller_tessellator::tessellator::{Tessellator, Trigs, kPointArenaSize};

use crate::geometry::{
    ContentContext, Entity, Geometry, GeometryResult, Mode, compute_stroke_alpha_coverage, kMinStrokeSize,
};

const FILE: &str = "flutter/impeller/entity/geometry/stroke_path_geometry.cc";

pub trait PathAndArcSegmentReceiver: SegmentReceiver {
    fn record_arc(&mut self, arc: &Arc, center: Point, radii: Size);
}

struct PositionWriter<'a> {
    points_: &'a mut Vec<Point>,
    oversized_: Vec<Point>,
    offset_: usize,
}

impl<'a> PositionWriter<'a> {
    fn new(points: &'a mut Vec<Point>) -> PositionWriter<'a> {
        fml::fml_dcheck_at!(FILE, 25, "points_.size() == kPointArenaSize", points.len() == kPointArenaSize);
        PositionWriter { points_: points, oversized_: Vec::new(), offset_: 0 }
    }

    #[inline]
    fn append_vertex(&mut self, point: Point) {
        if self.offset_ >= kPointArenaSize {
            self.oversized_.push(point);
        } else {
            self.points_[self.offset_] = point;
            self.offset_ += 1;
        }
    }

    /// Return the number of points used in the arena, followed by the
    /// number of points allocated in the overized buffer.
    fn get_used_size(&self) -> (usize, usize) {
        (self.offset_, self.oversized_.len())
    }

    fn has_oversized_buffer(&self) -> bool {
        !self.oversized_.is_empty()
    }

    fn get_oversized_buffer(&self) -> &Vec<Point> {
        &self.oversized_
    }
}

/// StrokePathSegmentReceiver converts path segments (fed by PathTessellator)
/// into a vertex strip that covers the outline of the stroked version of the
/// path and feeds those vertices, expressed in the form of a vertex strip
/// into the supplied PositionWriter.
///
/// Every path segment is represented by a box with two starting vertices
/// perpendicular to its start point and two vertices perpendicular to its
/// end point, all perpendiculars of length (stroke_width * 0.5). Joins
/// connect the ending perpendiculars of one segment's box to the starting
/// perpendiculars of the next (and are elided when those lie closer than
/// kJoinPixelThreshold); unclosed contours get caps; contours are linked by
/// an infinitely thin thread (the last point of one contour twice, then the
/// first point of the next twice); curves are a series of line segments
/// whose first and last perpendiculars come from the curve itself, joined
/// to each other with round joins only where the direction changes faster
/// than one sample of a round join. Perpendiculars are SeparatedVector2
/// values pointing 90 degrees to the right of the path direction, whose dot
/// product is the cosine of the angle the path turns by. (Upstream's class
/// comment explains each of these steps at length.)
///
/// @see PathTessellator::PathToStrokedSegments
struct StrokePathSegmentReceiver<'t, 'w, 'a> {
    tessellator_: &'t Tessellator,
    vtx_builder_: &'w mut PositionWriter<'a>,
    half_stroke_width_: Scalar,
    maximum_join_cosine_: Scalar,
    minimum_miter_cosine_: Scalar,
    join_: Join,
    cap_: Cap,
    scale_: Scalar,
    trigs_: Trigs,

    origin_perpendicular_: SeparatedVector2,
    origin_point_: Point,
    last_perpendicular_: SeparatedVector2,
    last_point_: Point,
    has_prior_contour_: bool,
    has_prior_segment_: bool,
    contour_needs_cap_: bool,
}

/// Half of the allowed distance between the ends of the perpendiculars.
const kJoinPixelThreshold: Scalar = 0.25;

impl<'t, 'w, 'a> StrokePathSegmentReceiver<'t, 'w, 'a> {
    fn new(
        tessellator: &'t Tessellator,
        vtx_builder: &'w mut PositionWriter<'a>,
        stroke: &StrokeParameters,
        scale: Scalar,
    ) -> Self {
        let half_stroke_width = stroke.width * 0.5f32;
        let receiver = StrokePathSegmentReceiver {
            tessellator_: tessellator,
            vtx_builder_: vtx_builder,
            half_stroke_width_: half_stroke_width,
            maximum_join_cosine_: Self::compute_maximum_join_cosine(scale, half_stroke_width),
            minimum_miter_cosine_: Self::compute_minimum_miter_cosine(stroke.miter_limit),
            join_: stroke.join,
            cap_: stroke.cap,
            scale_: scale,
            trigs_: Self::make_trigs(tessellator, scale, half_stroke_width),
            origin_perpendicular_: SeparatedVector2::default(),
            origin_point_: Point::default(),
            last_perpendicular_: SeparatedVector2::default(),
            last_point_: Point::default(),
            has_prior_contour_: false,
            has_prior_segment_: false,
            contour_needs_cap_: false,
        };
        // Trigs ensures that it always contains at least 2 entries.
        fml::fml_dcheck_at!(FILE, 140, "trigs_.size() >= 2", receiver.trigs_.size() >= 2);
        fml::fml_dcheck_at!(FILE, 141, "trigs_[0].cos == 1.0f", receiver.trigs_[0].cos == 1.0);
        fml::fml_dcheck_at!(FILE, 142, "trigs_[0].sin == 0.0f", receiver.trigs_[0].sin == 0.0);
        let last = receiver.trigs_[receiver.trigs_.size() - 1];
        fml::fml_dcheck_at!(FILE, 143, "trigs_.end()[-1].cos == 0.0f", last.cos == 0.0);
        fml::fml_dcheck_at!(FILE, 144, "trigs_.end()[-1].sin == 1.0f", last.sin == 1.0);
        receiver
    }

    // Utility implementation of |SegmentReceiver| Record<Curve> methods
    #[inline]
    fn record_curve<C: Curve>(&mut self, curve: &C) {
        let start_direction = curve.get_start_direction();
        let end_direction = curve.get_end_direction();

        // The Prune receiver should have eliminated any empty curves, so any
        // curve we see should have both start and end direction.
        fml::fml_dcheck_at!(
            FILE,
            203,
            "start_direction.has_value() && end_direction.has_value()",
            start_direction.is_some() && end_direction.is_some()
        );

        // In order to keep the compiler/lint happy we check for values anyway.
        if let (Some(start_direction), Some(end_direction)) = (start_direction, end_direction) {
            // We now know the curve cannot be degenerate.
            let start_perpendicular = self.perpendicular_from_unit_direction(-start_direction);
            let end_perpendicular = self.perpendicular_from_unit_direction(end_direction);

            // We join the previous segment to this one with a normal join
            // The join will append the perpendicular at the start of this
            // curve as well.
            self.handle_previous_join(start_perpendicular);

            // We use the scale suggested by the transform basis, adjusted for
            // the magnification of the curve features by a wide pen, but never
            // reduced below the natural transform scale.
            let stroke_scale = self.scale_ * cxx::max(1.0f32, self.half_stroke_width_);
            let count = curve.subdivision_count(stroke_scale).ceil();

            let mut prev = curve.p1();
            let mut prev_perpendicular = start_perpendicular;

            // Handle all intermediate curve points up to but not including the end.
            let mut i: i32 = 1;
            while (i as Scalar) < count {
                let cur = curve.solve(i as Scalar / count);
                let cur_perpendicular = self.perpendicular_from_points(prev, cur);
                self.record_curve_segment(&prev_perpendicular, cur, &cur_perpendicular);
                prev = cur;
                prev_perpendicular = cur_perpendicular;
                i += 1;
            }

            self.record_curve_segment(&prev_perpendicular, curve.p2(), &end_perpendicular);

            self.last_perpendicular_ = end_perpendicular;
            self.last_point_ = curve.p2();
        }
    }

    fn record_curve_segment(
        &mut self,
        prev_perpendicular: &SeparatedVector2,
        cur: Point,
        cur_perpendicular: &SeparatedVector2,
    ) {
        if (prev_perpendicular.get_alignment(cur_perpendicular) as f64) < self.trigs_[1].cos {
            // We only connect 2 curved segments if their change in direction
            // is faster than a single sample of a round join. We always use a
            // round join here because this is about smoothness of curves rather
            // than a decoration for specific segments of the path.
            self.append_vertices_separated(cur, *prev_perpendicular);
            self.add_join(Join::kRound, cur, *prev_perpendicular, *cur_perpendicular);
        }
        self.append_vertices_separated(cur, *cur_perpendicular);
    }

    fn make_trigs(tessellator: &Tessellator, scale: Scalar, half_stroke_width: Scalar) -> Trigs {
        tessellator.get_trigs_for_device_radius(scale * half_stroke_width)
    }

    /// Determine the cosine of the angle where the ends of 2 vectors that
    /// are each as long as half of the stroke width, differ by less than the
    /// kJoinPixelThreshold.
    ///
    /// Any angle between 2 segments in the path for which the cosine of
    /// that angle is greater than this return value, do not need any kind of
    /// join geometry.
    fn compute_maximum_join_cosine(scale: Scalar, half_stroke_width: Scalar) -> Scalar {
        // The bisector of the two perpendiculars, a perpendicular as the
        // hypotenuse and kJoinPixelThreshold make a right triangle; the cosine
        // between the perpendiculars is that of double the bisected angle.
        let hypotenuse = scale * half_stroke_width;
        if hypotenuse <= kJoinPixelThreshold {
            // The line geometry is too small to register the docorations. Return
            // a cosine value small enough to never qualify to add join decorations.
            return -1.1;
        }
        let bisector = (hypotenuse * hypotenuse - kJoinPixelThreshold * kJoinPixelThreshold).sqrt();
        let half_cosine = bisector / hypotenuse;
        2.0f32 * half_cosine * half_cosine - 1.0
    }

    /// Determine the cosine of the angle between 2 segments on the path
    /// where the miter limit will be exceeded if their outer stroked outlines
    /// are joined at their intersection.
    fn compute_minimum_miter_cosine(miter_limit: Scalar) -> Scalar {
        if miter_limit <= 1.0f32 {
            // Miter limits less than 1.0 are impossible to meet since the miter
            // join will always be at least as long as half the line width, so they
            // essentially eliminate all miters. We return a degenerate cosine
            // value so that the join routine never adds a miter.
            return 1.1;
        }
        // The near bisected angle of the miter's diamond has a cosine of
        // (1 / miter_limit).
        let half_cosine = 1.0 / miter_limit;
        2.0f32 * half_cosine * half_cosine - 1.0
    }

    #[inline]
    fn perpendicular_from_points(&self, from: Point, to: Point) -> SeparatedVector2 {
        self.perpendicular_from_unit_direction((to - from).normalize())
    }

    #[inline]
    fn perpendicular_from_unit_direction(&self, direction: Vector2) -> SeparatedVector2 {
        SeparatedVector2::new(Vector2::new(-direction.y, direction.x), self.half_stroke_width_)
    }

    #[inline]
    fn append_vertices(&mut self, curve_point: Point, offset: Vector2) {
        self.vtx_builder_.append_vertex(curve_point + offset);
        self.vtx_builder_.append_vertex(curve_point - offset);
    }

    #[inline]
    fn append_vertices_separated(&mut self, curve_point: Point, perpendicular: SeparatedVector2) {
        self.append_vertices(curve_point, perpendicular.get_vector())
    }

    #[inline]
    fn handle_previous_join(&mut self, new_perpendicular: SeparatedVector2) {
        fml::fml_dcheck_at!(FILE, 467, "has_prior_contour_", self.has_prior_contour_);
        if self.has_prior_segment_ {
            self.add_join(self.join_, self.last_point_, self.last_perpendicular_, new_perpendicular);
        } else {
            self.has_prior_segment_ = true;
            let perpendicular_vector = new_perpendicular.get_vector();
            if self.contour_needs_cap_ {
                self.add_cap(self.cap_, self.last_point_, perpendicular_vector, true);
            }
            // Start the new segment's "box" at the shared "last_point_" with
            // the new perpendicular vector.
            self.append_vertices(self.last_point_, perpendicular_vector);
            self.origin_perpendicular_ = new_perpendicular;
        }
    }

    /// Adds a cap to an endpoint of a contour. The location points to the
    /// centerline of the stroke. The perpendicular points clockwise to the
    /// direction the path is traveling and is the length of half of the
    /// stroke width.
    ///
    /// If contour_start is true, then the cap is being added prior to the
    /// first segment at the beginning of a contour and the caller will add
    /// the two points that start the segment's "box" when this returns. If
    /// it is false, the cap is being added after the last segment, whose
    /// closing perpendiculars the caller has already added.
    fn add_cap(&mut self, cap: Cap, path_point: Point, perpendicular: Vector2, contour_start: bool) {
        match cap {
            Cap::kButt => {}
            Cap::kRound => {
                let along = Point::new(perpendicular.y, -perpendicular.x);
                if contour_start {
                    // Start with a single point at the far end of the round cap.
                    self.vtx_builder_.append_vertex(path_point - along);

                    // Iterate from the last non-quadrant value in the trigs vector
                    // (trigs.back() == (1, 0)) down to, but not including, the first
                    // entry (which is (0, 1)).
                    let mut i = self.trigs_.size() - 2;
                    while i > 0 {
                        let center = path_point - along * self.trigs_[i].sin;
                        let offset = perpendicular * self.trigs_[i].cos;

                        self.append_vertices(center, offset);
                        i -= 1;
                    }
                } else {
                    // Iterate from the first non-quadrant value in the trigs vector
                    // (trigs[0] == (0, 1)) up to, but not including, the last entry
                    // (which is (0, 1)).
                    let end = self.trigs_.size() - 1;
                    for i in 1..end {
                        let center = path_point + along * self.trigs_[i].sin;
                        let offset = perpendicular * self.trigs_[i].cos;

                        self.append_vertices(center, offset);
                    }

                    // End with a single point at the far end of the round cap.
                    self.vtx_builder_.append_vertex(path_point + along);
                }
            }
            Cap::kSquare => {
                let along = Point::new(perpendicular.y, -perpendicular.x);
                let square_center = if contour_start { path_point - along } else { path_point + along };
                self.append_vertices(square_center, perpendicular);
            }
        }
    }

    fn add_join(
        &mut self,
        join: Join,
        path_point: Point,
        old_perpendicular: SeparatedVector2,
        new_perpendicular: SeparatedVector2,
    ) {
        let cosine = old_perpendicular.get_alignment(&new_perpendicular);
        if cosine >= self.maximum_join_cosine_ {
            // If the perpendiculars are closer than a pixel to each other, then
            // no need to add any further points, we don't even need to start
            // the new segment's "box", we can just let it connect back to the
            // prior segment's "box end" directly.
            return;
        }
        // All cases of this switch will fall through into the code that starts
        // the new segment's "box" down below which is good enough to bevel join
        // the segments should they individually decide that they don't need any
        // other decorations to bridge the gap.
        match join {
            Join::kBevel => {
                // Just fall through to the bevel operation after the switch.
            }

            Join::kMiter => {
                if cosine >= self.minimum_miter_cosine_ {
                    let miter_vector =
                        (old_perpendicular.get_vector() + new_perpendicular.get_vector()) / (cosine + 1.0);
                    if old_perpendicular.cross(&new_perpendicular) < 0.0 {
                        self.vtx_builder_.append_vertex(path_point + miter_vector);
                    } else {
                        self.vtx_builder_.append_vertex(path_point - miter_vector);
                    }
                }
                // Else just fall through to bevel operation after the switch.
            }

            Join::kRound => self.add_round_join(path_point, old_perpendicular, new_perpendicular, cosine),
        }
        // All joins need a final segment that is perpendicular to the shared
        // path point along the new perpendicular direction, and this also
        // provides a bevel join for all cases that decided no further
        // decoration was warranted.
        self.append_vertices_separated(path_point, new_perpendicular);
    }

    /// The `Join::kRound` case of `AddJoin`.
    fn add_round_join(
        &mut self,
        path_point: Point,
        old_perpendicular: SeparatedVector2,
        new_perpendicular: SeparatedVector2,
        cosine: Scalar,
    ) {
        if cosine as f64 >= self.trigs_[1].cos {
            // If rotating by the first (non-quadrant) entry in trigs takes
            // us too far then we don't need to fill in anything. Just fall
            // through to the bevel operation after the switch.
            return;
        }
        if (cosine as f64) < -self.trigs_[1].cos {
            // This is closer to a 180 degree turn than the last trigs entry
            // can distinguish. Since we are going to generate all of the
            // sample points of the entire round join anyway, it is faster to
            // generate them using a round cap operation. Additionally, it
            // avoids math issues in the code below that stem from the
            // calculations being performed on a pair of vectors that are
            // nearly opposite each other.
            self.add_cap(Cap::kRound, path_point, old_perpendicular.get_vector(), false);
            // The bevel operation following the switch statement will set
            // us up to start drawing the following segment.
            return;
        }
        // We want to set up the from and to vectors to facilitate a
        // clockwise angular fill from one to the other.
        let from_vector;
        let to_vector;
        let begin_end_crossed;
        let turning = old_perpendicular.cross(&new_perpendicular);
        if turning > 0.0 {
            // Clockwise path turn, since our prependicular vectors point to
            // the right of the path we need to fill in the "back side" of the
            // turn, so we fill from -old to -new perpendicular which also
            // has a clockwise turn.
            from_vector = -old_perpendicular.get_vector();
            to_vector = -new_perpendicular.get_vector();
            // Despite the fact that we are using the negative vectors, they
            // are in the right "order" so we can connect directly from the
            // prior segment's "box" and directly to the following segment's.
            begin_end_crossed = false;
        } else {
            // Countercockwise path turn, we need to reverse the order of the
            // perpendiculars to achieve a clockwise angular fill, and since
            // both vectors are pointing to the right, the vectors themselves
            // are "turning outside" the widened path.
            from_vector = new_perpendicular.get_vector();
            to_vector = old_perpendicular.get_vector();
            // We are reversing the direction of traversal with respect to
            // the old segment's and new segment's boxes so we should append
            // extra segments to cross back and forth.
            begin_end_crossed = true;
        }
        fml::fml_dcheck_at!(FILE, 638, "from_vector.Cross(to_vector) > 0", from_vector.cross(&to_vector) > 0.0);

        if begin_end_crossed {
            self.vtx_builder_.append_vertex(path_point + from_vector);
        }

        // We only need to trace back to the common center point on every
        // other circular vertex we add. This generates a "corrugated"
        // path that visits the center once for every pair of edge vertices.
        let mut visit_center = false;

        // The sum of the vectors points in the direction halfway between
        // them.
        let middle_vector = from_vector + to_vector;

        // Iterate through trigs until we reach a full quadrant's rotation
        // or until we pass the halfway point (middle_vector). The end
        // variable will be updated in the first loop if we stop short of a
        // full quadrant.
        let mut end = self.trigs_.size() - 1;
        for i in 1..end {
            let p = self.trigs_[i] * from_vector;
            if p.cross(&middle_vector) <= 0.0 {
                // We've traversed far enough to pass the halfway vector, stop
                // here and drop out to traverse backwards from the to_vector.
                // Record the stopping point in the end variable as we will use
                // it to backtrack in the next loop.
                end = i;
                break;
            }
            if visit_center {
                self.vtx_builder_.append_vertex(path_point);
                visit_center = false;
            } else {
                visit_center = true;
            }
            self.vtx_builder_.append_vertex(path_point + p);
        }

        // The end variable points to the last trigs entry we decided not to
        // use, so a pre-decrement here moves us onto the trigs we actually
        // want to use (stopping before we use 0 which is the no rotation
        // vector).
        loop {
            end -= 1;
            if end == 0 {
                break;
            }
            let p = -self.trigs_[end] * to_vector;
            if visit_center {
                self.vtx_builder_.append_vertex(path_point);
                visit_center = false;
            } else {
                visit_center = true;
            }
            self.vtx_builder_.append_vertex(path_point + p);
        }

        if begin_end_crossed {
            self.vtx_builder_.append_vertex(path_point + to_vector);
        }
    }
}

impl SegmentReceiver for StrokePathSegmentReceiver<'_, '_, '_> {
    fn begin_contour(&mut self, origin: Point, will_be_closed: bool) {
        if self.has_prior_contour_ {
            // We only append these extra points if we have had a prior contour.
            self.vtx_builder_.append_vertex(self.last_point_);
            self.vtx_builder_.append_vertex(self.last_point_);
            self.vtx_builder_.append_vertex(origin);
            self.vtx_builder_.append_vertex(origin);
        }
        self.has_prior_contour_ = true;
        self.has_prior_segment_ = false;
        self.contour_needs_cap_ = !will_be_closed;
        self.last_point_ = origin;
        self.origin_point_ = origin;
    }

    fn record_line(&mut self, p1: Point, p2: Point) {
        if p2 != p1 {
            let current_perpendicular = self.perpendicular_from_points(p1, p2);

            self.handle_previous_join(current_perpendicular);
            self.append_vertices_separated(p2, current_perpendicular);

            self.last_perpendicular_ = current_perpendicular;
            self.last_point_ = p2;
        }
    }

    fn record_quad(&mut self, p1: Point, cp: Point, p2: Point) {
        self.record_curve(&Quad { p1, cp, p2 });
    }

    fn record_conic(&mut self, p1: Point, cp: Point, p2: Point, weight: Scalar) {
        self.record_curve(&Conic { p1, cp, p2, weight });
    }

    fn record_cubic(&mut self, p1: Point, cp1: Point, cp2: Point, p2: Point) {
        self.record_curve(&Cubic { p1, cp1, cp2, p2 });
    }

    fn end_contour(&mut self, origin: Point, with_close: bool) {
        fml::fml_dcheck_at!(FILE, 256, "origin == origin_point_", origin == self.origin_point_);
        if !self.has_prior_segment_ {
            // Empty contour, fill in an axis aligned "cap box" at the origin.
            fml::fml_dcheck_at!(FILE, 259, "last_point_ == origin", self.last_point_ == origin);
            // kButt wouldn't fill anything so it defers to kSquare by convention.
            let cap = if self.cap_ == Cap::kButt { Cap::kSquare } else { self.cap_ };
            let perpendicular = Vector2::new(-self.half_stroke_width_, 0.0);
            self.add_cap(cap, origin, perpendicular, true);
            if cap == Cap::kRound {
                // Only round caps need the perpendicular between them to connect.
                self.append_vertices(origin, perpendicular);
            }
            self.add_cap(cap, origin, perpendicular, false);
        } else if with_close {
            // Closed contour, join back to origin.
            fml::fml_dcheck_at!(FILE, 271, "origin == origin_point_", origin == self.origin_point_);
            fml::fml_dcheck_at!(FILE, 272, "last_point_ == origin", self.last_point_ == origin);
            self.add_join(self.join_, origin, self.last_perpendicular_, self.origin_perpendicular_);

            self.last_perpendicular_ = self.origin_perpendicular_;
            self.last_point_ = origin;
        } else {
            self.add_cap(self.cap_, self.last_point_, self.last_perpendicular_.get_vector(), false);
        }
        self.has_prior_segment_ = false;
    }
}

impl PathAndArcSegmentReceiver for StrokePathSegmentReceiver<'_, '_, '_> {
    fn record_arc(&mut self, arc: &Arc, center: Point, radii: Size) {
        let trigs = self.tessellator_.get_trigs_for_device_radius(self.scale_ * radii.max_dimension());
        let iterator = arc.compute_iterations(trigs.get_steps(), false);

        let mut prev_perpendicular =
            self.perpendicular_from_unit_direction(Vector2::new(-iterator.start.y, iterator.start.x));
        self.handle_previous_join(prev_perpendicular);

        for i in 0..iterator.quadrant_count {
            let quadrant = iterator.quadrants[i];
            for j in quadrant.start_index..quadrant.end_index {
                let direction = trigs[j] * quadrant.axis;
                let cur = center + direction * radii;
                let cur_perpendicular = self.perpendicular_from_unit_direction(Vector2::new(-direction.y, direction.x));
                self.record_curve_segment(&prev_perpendicular, cur, &cur_perpendicular);
                prev_perpendicular = cur_perpendicular;
            }
        }

        let end_perpendicular = self.perpendicular_from_unit_direction(Vector2::new(-iterator.end.y, iterator.end.x));
        let end = center + iterator.end * radii;
        self.record_curve_segment(&prev_perpendicular, end, &end_perpendicular);

        self.last_perpendicular_ = end_perpendicular;
        self.last_point_ = end;
    }
}

/// What upstream's subclasses of `StrokeSegmentsGeometry` supply.
pub trait StrokeSegmentsSource {
    /// Dispatch the path segments to the StrokePathSegmentReceiver for the
    /// provided transform scale.
    fn dispatch(&self, receiver: &mut dyn PathAndArcSegmentReceiver, tessellator: &Tessellator, scale: Scalar);

    /// The bounds of the segments themselves (the coverage is these, padded
    /// for the stroke).
    fn segment_bounds(&self) -> Rect;
}

/// `StrokePathSourceGeometry`: the segments of a `PathSource`.
pub struct StrokePathSource<P: PathSource> {
    pub source: P,
}

impl<P: PathSource> StrokeSegmentsSource for StrokePathSource<P> {
    fn dispatch(&self, receiver: &mut dyn PathAndArcSegmentReceiver, _tessellator: &Tessellator, _scale: Scalar) {
        PathTessellator::path_to_stroked_segments(&self.source, receiver);
    }

    fn segment_bounds(&self) -> Rect {
        self.source.get_bounds()
    }
}

/// `ArcStrokeGeometry`'s segments.
pub struct ArcStrokeSource {
    pub arc: Arc,
}

impl StrokeSegmentsSource for ArcStrokeSource {
    fn dispatch(&self, receiver: &mut dyn PathAndArcSegmentReceiver, tessellator: &Tessellator, scale: Scalar) {
        let center = self.arc.get_oval_center();
        let radii = self.arc.get_oval_size() * 0.5;

        let trigs = tessellator.get_trigs_for_device_radius(scale * radii.max_dimension());
        let iterator = self.arc.compute_iterations(trigs.get_steps(), /*simplify_360=*/ false);
        let start = center + iterator.start * radii;
        let include_center = self.arc.include_center();

        receiver.begin_contour(start, include_center);
        receiver.record_arc(&self.arc, center, radii);
        if include_center {
            let end = center + iterator.end * radii;
            receiver.record_line(end, center);
            receiver.record_line(center, start);
        }
        receiver.end_contour(start, include_center);
    }

    fn segment_bounds(&self) -> Rect {
        self.arc.get_tight_arc_bounds()
    }
}

pub struct StrokeSegmentsGeometry<S: StrokeSegmentsSource> {
    stroke_: StrokeParameters,
    source_: S,
}

pub type StrokePathGeometry<P> = StrokeSegmentsGeometry<StrokePathSource<P>>;
pub type StrokeDiffRoundRectGeometry = StrokeSegmentsGeometry<StrokePathSource<DiffRoundRectPathSource>>;
pub type StrokeDashedLineGeometry = StrokeSegmentsGeometry<StrokePathSource<DashedLinePathSource>>;
pub type ArcStrokeGeometry = StrokeSegmentsGeometry<ArcStrokeSource>;

impl<P: PathSource> StrokeSegmentsGeometry<StrokePathSource<P>> {
    pub fn new_path(path: P, parameters: &StrokeParameters) -> Self {
        StrokeSegmentsGeometry { stroke_: *parameters, source_: StrokePathSource { source: path } }
    }

    pub fn get_source(&self) -> &P {
        &self.source_.source
    }
}

impl StrokeDiffRoundRectGeometry {
    pub fn new_diff_round_rect(outer: &RoundRect, inner: &RoundRect, parameters: &StrokeParameters) -> Self {
        StrokeSegmentsGeometry::new_path(DiffRoundRectPathSource::new(outer, inner), parameters)
    }
}

impl StrokeDashedLineGeometry {
    pub fn new_dashed_line(
        p0: Point,
        p1: Point,
        on_length: Scalar,
        off_length: Scalar,
        parameters: &StrokeParameters,
    ) -> Self {
        StrokeSegmentsGeometry::new_path(DashedLinePathSource::new(p0, p1, on_length, off_length), parameters)
    }
}

impl ArcStrokeGeometry {
    pub fn new_arc(arc: &Arc, parameters: &StrokeParameters) -> Self {
        StrokeSegmentsGeometry { stroke_: *parameters, source_: ArcStrokeSource { arc: *arc } }
    }
}

/// The bytes of `points` as `Point`s in memory (two floats each).
fn point_bytes(points: &[Point]) -> Vec<u8> {
    let mut bytes = Vec::with_capacity(points.len() * 8);
    for point in points {
        bytes.extend_from_slice(&point.x.to_ne_bytes());
        bytes.extend_from_slice(&point.y.to_ne_bytes());
    }
    bytes
}

impl<S: StrokeSegmentsSource> StrokeSegmentsGeometry<S> {
    pub fn get_stroke_width(&self) -> Scalar {
        self.stroke_.width
    }

    pub fn get_miter_limit(&self) -> Scalar {
        self.stroke_.miter_limit
    }

    pub fn get_stroke_cap(&self) -> Cap {
        self.stroke_.cap
    }

    pub fn get_stroke_join(&self) -> Join {
        self.stroke_.join
    }

    /// Private upstream, for benchmarking and debugging (the unit tests
    /// reach it through `ImpellerEntityUnitTestAccessor`).
    pub fn generate_solid_stroke_vertices(
        tessellator: &Tessellator,
        source: &dyn PathSource,
        stroke: &StrokeParameters,
        scale: Scalar,
    ) -> Vec<Point> {
        let mut points = vec![Point::default(); 4096];
        let (arena, extra) = {
            let mut vtx_builder = PositionWriter::new(&mut points);
            {
                let mut receiver = StrokePathSegmentReceiver::new(tessellator, &mut vtx_builder, stroke, scale);
                PathTessellator::path_to_stroked_segments(source, &mut receiver);
            }
            vtx_builder.get_used_size()
        };
        fml::fml_dcheck_at!(FILE, 735, "extra == 0u", extra == 0);
        points.truncate(arena);
        points
    }

    /// Provide the stroke-padded bounds for the provided bounds of the
    /// segments themselves.
    pub fn get_stroke_coverage(&self, transform: &Matrix, path_bounds: &Rect) -> Option<Rect> {
        if path_bounds.is_empty() {
            return None;
        }

        let mut max_radius: Scalar = 0.5;
        if self.stroke_.cap == Cap::kSquare {
            max_radius *= kSqrt2;
        }
        if self.stroke_.join == Join::kMiter {
            max_radius = cxx::max(max_radius, self.stroke_.miter_limit * 0.5f32);
        }
        let max_basis = transform.get_max_basis_length_xy();
        if max_basis == 0.0 {
            return None;
        }
        // Use the most conervative coverage setting.
        let min_size = kMinStrokeSize / max_basis;
        max_radius *= cxx::max(self.stroke_.width, min_size);
        Some(path_bounds.expand(max_radius).transform_bounds(transform))
    }
}

impl<S: StrokeSegmentsSource> Geometry for StrokeSegmentsGeometry<S> {
    fn get_position_buffer(&self, renderer: &mut ContentContext, entity: &Entity) -> GeometryResult {
        if self.stroke_.width < 0.0 {
            return GeometryResult::default();
        }
        let max_basis = entity.transform.get_max_basis_length_xy();
        if max_basis == 0.0 {
            return GeometryResult::default();
        }

        let min_size = kMinStrokeSize / max_basis;
        let mut adjusted_stroke = self.stroke_;
        adjusted_stroke.width = cxx::max(self.stroke_.width, min_size);

        let scale = entity.transform.get_max_basis_length_xy();

        // The arena leaves the tessellator while the receiver holds it (see
        // the file comment) and goes back afterwards.
        let mut arena = std::mem::take(renderer.tessellator.get_stroke_point_cache());
        let ((arena_length, oversized_length), oversized) = {
            let mut position_writer = PositionWriter::new(&mut arena);
            {
                let tessellator = &renderer.tessellator;
                let mut receiver =
                    StrokePathSegmentReceiver::new(tessellator, &mut position_writer, &adjusted_stroke, scale);
                self.source_.dispatch(&mut receiver, tessellator, scale);
            }
            let used = position_writer.get_used_size();
            let oversized = if position_writer.has_oversized_buffer() {
                Some(position_writer.get_oversized_buffer().clone())
            } else {
                None
            };
            (used, oversized)
        };

        let data_host_buffer = &mut renderer.transients_data_buffer;
        let buffer_view: BufferView = match &oversized {
            None => {
                let bytes = point_bytes(&arena[..arena_length]);
                data_host_buffer.emplace(Some(&bytes), arena_length * 8, 4)
            }
            Some(oversized_data) => {
                let view = data_host_buffer.emplace(None, (arena_length + oversized_length) * 8, 4);
                let contents = data_host_buffer.view_bytes_mut(&view);
                contents[..arena_length * 8].copy_from_slice(&point_bytes(&arena[..arena_length]));
                contents[arena_length * 8..].copy_from_slice(&point_bytes(oversized_data));
                view
            }
        };
        *renderer.tessellator.get_stroke_point_cache() = arena;

        GeometryResult {
            type_: PrimitiveType::kTriangleStrip,
            vertex_buffer: VertexBuffer {
                vertex_buffer: buffer_view,
                index_buffer: BufferView::default(),
                vertex_count: arena_length + oversized_length,
                index_type: IndexType::kNone,
            },
            transform: entity.shader_transform,
            mode: Mode::kPreventOverdraw,
        }
    }

    fn get_result_mode(&self) -> Mode {
        Mode::kPreventOverdraw
    }

    fn get_coverage(&self, transform: &Matrix) -> Option<Rect> {
        self.get_stroke_coverage(transform, &self.source_.segment_bounds())
    }

    fn compute_alpha_coverage(&self, transform: &Matrix) -> Scalar {
        compute_stroke_alpha_coverage(transform, self.stroke_.width)
    }
}
