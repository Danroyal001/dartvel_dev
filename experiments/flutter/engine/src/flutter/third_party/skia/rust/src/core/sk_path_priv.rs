// skia src/core/SkPathPriv.h/.cpp, src/core/SkPathRaw.h/.cpp,
// include/core/SkPathIter.h + src/core/SkPathIter.cpp (SkPathIter) and
// SkPathEdgeIter (SkPathPriv.h, SkPath.cpp): what SkPath, SkPathData and
// SkPathBuilder use for the display list's operations.

use crate::core::sk_geometry::*;
use crate::core::sk_matrix::{K_MSCALE_X, K_MSCALE_Y, K_MSKEW_X, K_MSKEW_Y, SkMatrix};
use crate::core::sk_path_types::*;
use crate::core::sk_point::{SkPoint, SkPointPriv, SkVector};
use crate::core::sk_rect::SkRect;
use crate::core::sk_rrect::*;
use crate::core::sk_scalar::*;

/// `SkPathRaw`: borrowed path geometry plus its cached facts.
#[derive(Clone, Copy, Debug)]
pub struct SkPathRaw<'a> {
    pub points: &'a [SkPoint],
    pub verbs: &'a [SkPathVerb],
    pub conics: &'a [f32],
    pub bounds: SkRect,
    pub fill_type: SkPathFillType,
    pub convexity: SkPathConvexity,
    pub segment_mask: u8,
}

impl<'a> SkPathRaw<'a> {
    pub fn empty(&self) -> bool {
        self.verbs.is_empty()
    }
    pub fn iter(&self) -> SkPathIter<'a> {
        SkPathIter::new(self.points, self.verbs, self.conics)
    }
}

/// `SkPathIter::Rec`. A close carries two points (the last point and the
/// contour's start), as upstream's local storage does.
#[derive(Clone, Copy, Debug)]
pub struct SkPathIterRec {
    pub points: [SkPoint; 4],
    pub count: usize,
    pub conic_weight: f32,
    pub verb: SkPathVerb,
}

/// `SkPathIter`.
pub struct SkPathIter<'a> {
    p_index: usize,
    v_index: usize,
    c_index: usize,
    points: &'a [SkPoint],
    verbs: &'a [SkPathVerb],
    conics: &'a [f32],
    close_point_storage: [SkPoint; 2],
}

impl<'a> SkPathIter<'a> {
    pub fn new(pts: &'a [SkPoint], vbs: &'a [SkPathVerb], cns: &'a [f32]) -> SkPathIter<'a> {
        let mut verbs = vbs;
        if let Some(SkPathVerb::Move) = vbs.last() {
            verbs = &vbs[..vbs.len() - 1];
        }
        SkPathIter {
            p_index: 0,
            v_index: 0,
            c_index: 0,
            points: pts,
            verbs,
            conics: cns,
            close_point_storage: [SkPoint::default(); 2],
        }
    }

    pub fn next(&mut self) -> Option<SkPathIterRec> {
        if self.v_index >= self.verbs.len() {
            return None;
        }
        let mut rec = SkPathIterRec { points: [SkPoint::default(); 4], count: 0, conic_weight: -1.0, verb: SkPathVerb::Move };
        let v = self.verbs[self.v_index];
        self.v_index += 1;
        rec.verb = v;
        let n = match v {
            SkPathVerb::Move => {
                self.close_point_storage[1] = self.points[self.p_index];
                self.p_index += 1;
                rec.points[0] = self.close_point_storage[1];
                rec.count = 1;
                return Some(rec);
            }
            SkPathVerb::Line => 1,
            SkPathVerb::Quad => 2,
            SkPathVerb::Conic => {
                rec.conic_weight = self.conics[self.c_index];
                self.c_index += 1;
                2
            }
            SkPathVerb::Cubic => 3,
            SkPathVerb::Close => {
                self.close_point_storage[0] = self.points[self.p_index - 1];
                rec.points[0] = self.close_point_storage[0];
                rec.points[1] = self.close_point_storage[1];
                rec.count = 2;
                return Some(rec);
            }
        };
        let start = self.p_index - 1;
        self.p_index += n;
        rec.points[..n + 1].copy_from_slice(&self.points[start..start + n + 1]);
        rec.count = n + 1;
        Some(rec)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SkPathEdge {
    Line,
    Quad,
    Conic,
    Cubic,
}

/// `SkPathEdgeIter`: segments only, every contour auto-closed.
pub struct SkPathEdgeIter<'a> {
    verbs: &'a [SkPathVerb],
    v_index: usize,
    pts: &'a [SkPoint],
    p_index: usize,
    move_to_index: usize,
    conics: &'a [f32],
    c_index: isize,
    needs_close_line: bool,
    next_is_new_contour: bool,
}

pub struct SkPathEdgeResult {
    pub pts: [SkPoint; 4],
    pub edge: SkPathEdge,
    pub is_new_contour: bool,
}

impl<'a> SkPathEdgeIter<'a> {
    pub fn new(raw: &SkPathRaw<'a>) -> SkPathEdgeIter<'a> {
        SkPathEdgeIter {
            verbs: raw.verbs,
            v_index: 0,
            pts: raw.points,
            p_index: 0,
            move_to_index: 0,
            conics: raw.conics,
            c_index: -1,
            needs_close_line: false,
            next_is_new_contour: false,
        }
    }

    pub fn conic_weight(&self) -> f32 {
        self.conics[self.c_index as usize]
    }

    fn close_line(&mut self) -> SkPathEdgeResult {
        let mut pts = [SkPoint::default(); 4];
        pts[0] = self.pts[self.p_index - 1];
        pts[1] = self.pts[self.move_to_index];
        self.needs_close_line = false;
        self.next_is_new_contour = true;
        SkPathEdgeResult { pts, edge: SkPathEdge::Line, is_new_contour: false }
    }

    pub fn next(&mut self) -> Option<SkPathEdgeResult> {
        loop {
            if self.v_index == self.verbs.len() {
                return if self.needs_close_line { Some(self.close_line()) } else { None };
            }
            let verb = self.verbs[self.v_index];
            self.v_index += 1;
            match verb {
                SkPathVerb::Move => {
                    if self.needs_close_line {
                        let res = self.close_line();
                        self.move_to_index = self.p_index;
                        self.p_index += 1;
                        return Some(res);
                    }
                    self.move_to_index = self.p_index;
                    self.p_index += 1;
                    self.next_is_new_contour = true;
                }
                SkPathVerb::Close => {
                    if self.needs_close_line {
                        return Some(self.close_line());
                    }
                }
                _ => {
                    let v = verb as usize;
                    let pts_count = (v + 2) / 2;
                    let cws_count = (v & (v - 1)) / 2;
                    self.needs_close_line = true;
                    self.p_index += pts_count;
                    self.c_index += cws_count as isize;
                    let is_new_contour = self.next_is_new_contour;
                    self.next_is_new_contour = false;
                    let start = self.p_index - (pts_count + 1);
                    let mut pts = [SkPoint::default(); 4];
                    pts[..pts_count + 1].copy_from_slice(&self.pts[start..start + pts_count + 1]);
                    let edge = match verb {
                        SkPathVerb::Line => SkPathEdge::Line,
                        SkPathVerb::Quad => SkPathEdge::Quad,
                        SkPathVerb::Conic => SkPathEdge::Conic,
                        _ => SkPathEdge::Cubic,
                    };
                    return Some(SkPathEdgeResult { pts, edge, is_new_contour });
                }
            }
        }
    }
}

/// `SkPathPriv::RectContour`.
#[derive(Clone, Copy, Debug)]
pub struct RectContour {
    pub rect: SkRect,
    pub is_closed: bool,
    pub direction: SkPathDirection,
    pub points_consumed: usize,
    pub verbs_consumed: usize,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RRectAsEnum {
    Rect,
    Oval,
    RRect,
}

fn rect_make_dir(dx: f32, dy: f32) -> i32 {
    ((0.0 != dx) as i32) | (((dx > 0.0 || dy > 0.0) as i32) << 1)
}

fn trivial_rect(pts: &[SkPoint], vbs: &[SkPathVerb]) -> Option<RectContour> {
    const TRIVIAL: [SkPathVerb; 5] =
        [SkPathVerb::Move, SkPathVerb::Line, SkPathVerb::Line, SkPathVerb::Line, SkPathVerb::Close];
    if pts.len() != 4 || vbs != TRIVIAL {
        return None;
    }
    let v0 = pts[1] - pts[0];
    let v1 = pts[2] - pts[1];
    let v2 = pts[3] - pts[2];
    let v3 = pts[0] - pts[3];
    let aao = |a: &SkVector, b: &SkVector| -> bool {
        ((a.x == 0.0) ^ (b.x == 0.0)) & ((a.y == 0.0) ^ (b.y == 0.0))
    };
    if !(((v0.x == 0.0) ^ (v0.y == 0.0)) & aao(&v0, &v1) & aao(&v1, &v2) & aao(&v2, &v3)) {
        return None;
    }
    let rect = SkRect::make_ltrb(pts[0].x, pts[0].y, pts[2].x, pts[2].y).make_sorted();
    let dir = if SkPoint::cross_product(&v0, &v1) > 0.0 { SkPathDirection::CW } else { SkPathDirection::CCW };
    Some(RectContour { rect, is_closed: true, direction: dir, points_consumed: pts.len(), verbs_consumed: vbs.len() })
}

pub struct SkPathPriv;

impl SkPathPriv {
    pub fn simplify_rrect(rr: &SkRRect, start_index: u32) -> (RRectAsEnum, u32) {
        if rr.is_rect() || rr.is_empty() {
            return (RRectAsEnum::Rect, (start_index + 1) / 2);
        }
        if rr.is_oval() {
            return (RRectAsEnum::Oval, start_index / 2);
        }
        (RRectAsEnum::RRect, start_index)
    }

    pub fn compute_segment_mask(verbs: &[SkPathVerb]) -> u8 {
        let mut mask = 0u8;
        for v in verbs {
            mask |= match v {
                SkPathVerb::Line => K_LINE_SEGMENT_MASK,
                SkPathVerb::Quad => K_QUAD_SEGMENT_MASK,
                SkPathVerb::Conic => K_CONIC_SEGMENT_MASK,
                SkPathVerb::Cubic => K_CUBIC_SEGMENT_MASK,
                _ => 0,
            };
        }
        mask
    }

    pub fn trimmed_bounds(pts: &[SkPoint], vbs: &[SkPathVerb]) -> Option<SkRect> {
        let mut pts = pts;
        if vbs.len() > 1 && *vbs.last().unwrap() == SkPathVerb::Move {
            if !pts.last().unwrap().is_finite() {
                return None;
            }
            pts = &pts[..pts.len() - 1];
        }
        SkRect::bounds(pts)
    }

    pub fn find_last_move_to_index(verbs: &[SkPathVerb], pt_count: usize) -> i32 {
        if verbs.is_empty() {
            return -1;
        }
        let mut pt_index = pt_count as i32 - 1;
        for verb in verbs.iter().rev() {
            if *verb == SkPathVerb::Move {
                break;
            }
            pt_index -= verb.pts_in_verb() as i32;
        }
        pt_index
    }

    pub fn is_axis_aligned(pts: &[SkPoint]) -> bool {
        for i in 1..pts.len() {
            if pts[i - 1].x != pts[i].x && pts[i - 1].y != pts[i].y {
                return false;
            }
        }
        true
    }

    pub fn transform_convexity(matrix: &SkMatrix, pts: &[SkPoint], mut convexity: SkPathConvexity) -> SkPathConvexity {
        if matrix.is_identity() || pts.is_empty() {
            return convexity;
        }
        if convexity.is_convex() {
            if !matrix.is_scale_translate() || !SkPathPriv::is_axis_aligned(pts) {
                convexity = SkPathConvexity::Unknown;
            } else {
                let det2x2 = matrix.get(K_MSCALE_X) * matrix.get(K_MSCALE_Y) - matrix.get(K_MSKEW_X) * matrix.get(K_MSKEW_Y);
                if det2x2 < 0.0 {
                    convexity = convexity.opposite_convex_direction();
                } else if det2x2 > 0.0 {
                } else {
                    convexity = SkPathConvexity::ConvexDegenerate;
                }
            }
        }
        convexity
    }

    pub fn transform_dir_and_start(
        matrix: &SkMatrix,
        is_rrect: bool,
        dir: SkPathDirection,
        start: u32,
    ) -> (SkPathDirection, u32) {
        if matrix.is_identity() {
            return (dir, start);
        }
        let mut in_start = start;
        let mut is_ccw = dir == SkPathDirection::CCW;
        let mut rm = 0;
        if is_rrect {
            rm = in_start & 0b1;
            in_start /= 2;
        }
        let anti_diag;
        let top_neg;
        let same_sign;
        if matrix.get(K_MSCALE_X) != 0.0 {
            anti_diag = 0b00;
            if matrix.get(K_MSCALE_X) > 0.0 {
                top_neg = 0b00;
                same_sign = if matrix.get(K_MSCALE_Y) > 0.0 { 0b01 } else { 0b00 };
            } else {
                top_neg = 0b10;
                same_sign = if matrix.get(K_MSCALE_Y) > 0.0 { 0b00 } else { 0b01 };
            }
        } else {
            anti_diag = 0b01;
            if matrix.get(K_MSKEW_X) > 0.0 {
                top_neg = 0b00;
                same_sign = if matrix.get(K_MSKEW_Y) > 0.0 { 0b01 } else { 0b00 };
            } else {
                top_neg = 0b10;
                same_sign = if matrix.get(K_MSKEW_Y) > 0.0 { 0b00 } else { 0b01 };
            }
        }
        let mut start;
        if same_sign != anti_diag {
            start = (in_start + 4 - (top_neg | anti_diag)) % 4;
            if is_rrect {
                start = 2 * start + rm;
            }
        } else {
            is_ccw = !is_ccw;
            start = (6 + (top_neg | anti_diag) - in_start) % 4;
            if is_rrect {
                start = 2 * start + if rm != 0 { 0 } else { 1 };
            }
        }
        (if is_ccw { SkPathDirection::CCW } else { SkPathDirection::CW }, start)
    }

    pub fn deduce_rrect_from_contour(bounds: &SkRect, pts: &[SkPoint], vbs: &[SkPathVerb]) -> SkRRect {
        if bounds.is_empty() {
            return SkRRect::make_empty();
        }
        let mut radii = [SkVector::default(); 4];
        let mut pt_index = 0usize;
        for verb in vbs {
            match verb {
                SkPathVerb::Move => pt_index += 1,
                SkPathVerb::Line => pt_index += 1,
                SkPathVerb::Quad | SkPathVerb::Cubic => {}
                SkPathVerb::Conic => {
                    let v1_0 = pts[pt_index] - pts[pt_index - 1];
                    let v2_1 = pts[pt_index + 1] - pts[pt_index];
                    let mut dxdy = SkVector::default();
                    if v1_0.x != 0.0 {
                        dxdy.set(v1_0.x.abs(), v2_1.y.abs());
                    } else if v1_0.y == 0.0 {
                        dxdy.set(v2_1.x.abs(), v2_1.y.abs());
                    } else {
                        dxdy.set(v2_1.x.abs(), v1_0.y.abs());
                    }
                    let p = pts[pt_index];
                    let corner = if p.x == bounds.left {
                        if p.y == bounds.top { K_UPPER_LEFT_CORNER } else { K_LOWER_LEFT_CORNER }
                    } else if p.y == bounds.top {
                        K_UPPER_RIGHT_CORNER
                    } else {
                        K_LOWER_RIGHT_CORNER
                    };
                    radii[corner] = dxdy;
                    pt_index += 2;
                }
                SkPathVerb::Close => {}
            }
        }
        SkRRect::make_rect_radii(bounds, &radii)
    }

    pub fn is_rect_contour(pt_span: &[SkPoint], vb_span: &[SkPathVerb], segment_mask: u32, allow_partial: bool) -> Option<RectContour> {
        if segment_mask != K_LINE_SEGMENT_MASK as u32 || pt_span.len() < 4 || vb_span.len() < 4 {
            return None;
        }
        if let Some(rc) = trivial_rect(pt_span, vb_span) {
            return Some(rc);
        }
        let mut curr_verb = 0usize;
        let verb_cnt = vb_span.len();
        let mut corners = 0usize;
        let mut close_xy;
        let mut line_start = SkPoint::make(0.0, 0.0);
        let mut first_pt: Option<usize> = None;
        let mut last_pt: Option<usize> = None;
        let mut first_corner = SkPoint::default();
        let mut third_corner = SkPoint::default();
        let mut pts = 0usize; // index into pt_span
        let mut save_pts: Option<usize> = None;
        let mut directions: [i32; 5] = [-1; 5];
        let mut closed_or_moved = false;
        let mut auto_close = false;
        let mut insert_close = false;
        while curr_verb < verb_cnt && (!allow_partial || !auto_close) {
            let verb = if insert_close { SkPathVerb::Close } else { vb_span[curr_verb] };
            let mut skip_increment = false;
            match verb {
                SkPathVerb::Close | SkPathVerb::Line => {
                    if verb == SkPathVerb::Close {
                        save_pts = Some(pts);
                        auto_close = true;
                        insert_close = false;
                    }
                    'line: {
                        if SkPathVerb::Close != verb {
                            last_pt = Some(pts);
                        }
                        let line_end = if SkPathVerb::Close == verb {
                            pt_span[first_pt.unwrap()]
                        } else {
                            let p = pt_span[pts];
                            pts += 1;
                            p
                        };
                        let line_delta = line_end - line_start;
                        if line_delta.x != 0.0 && line_delta.y != 0.0 {
                            return None;
                        }
                        if !line_delta.is_finite() {
                            return None;
                        }
                        if line_start == line_end {
                            break 'line;
                        }
                        let next_direction = rect_make_dir(line_delta.x, line_delta.y);
                        if 0 == corners {
                            directions[0] = next_direction;
                            corners = 1;
                            closed_or_moved = false;
                            line_start = line_end;
                            break 'line;
                        }
                        if closed_or_moved {
                            return None;
                        }
                        if auto_close && next_direction == directions[0] {
                            break 'line;
                        }
                        closed_or_moved = auto_close;
                        if directions[corners - 1] == next_direction {
                            if 3 == corners && SkPathVerb::Line == verb {
                                third_corner = line_end;
                            }
                            line_start = line_end;
                            break 'line;
                        }
                        directions[corners] = next_direction;
                        corners += 1;
                        match corners {
                            2 => first_corner = line_start,
                            3 => {
                                if (directions[0] ^ directions[2]) != 2 {
                                    return None;
                                }
                                third_corner = line_end;
                            }
                            4 => {
                                if (directions[1] ^ directions[3]) != 2 {
                                    return None;
                                }
                            }
                            _ => return None,
                        }
                        line_start = line_end;
                    }
                }
                SkPathVerb::Quad | SkPathVerb::Conic | SkPathVerb::Cubic => return None,
                SkPathVerb::Move => {
                    if allow_partial && !auto_close && directions[0] >= 0 {
                        insert_close = true;
                        // `currVerb -= 1; goto addMissingClose;` skips the increment
                        curr_verb -= 1;
                        skip_increment = true;
                    } else {
                        if corners == 0 {
                            first_pt = Some(pts);
                        } else {
                            close_xy = pt_span[first_pt.unwrap()] - pt_span[last_pt.unwrap()];
                            if close_xy.x != 0.0 && close_xy.y != 0.0 {
                                return None;
                            }
                        }
                        line_start = pt_span[pts];
                        pts += 1;
                        closed_or_moved = true;
                    }
                }
            }
            if !skip_increment {
                curr_verb += 1;
            }
        }
        if !(3..=4).contains(&corners) {
            return None;
        }
        close_xy = pt_span[first_pt.unwrap()] - pt_span[last_pt.unwrap()];
        if close_xy.x != 0.0 && close_xy.y != 0.0 {
            return None;
        }
        let mut r = SkRect::default();
        r.set_points(first_corner, third_corner);
        Some(RectContour {
            rect: r,
            is_closed: auto_close,
            direction: if directions[0] == ((directions[1] + 1) & 3) { SkPathDirection::CW } else { SkPathDirection::CCW },
            points_consumed: save_pts.unwrap_or(0),
            verbs_consumed: curr_verb,
        })
    }

    pub fn compute_convexity(points: &[SkPoint], vbs: &[SkPathVerb], conic_weights: &[f32]) -> SkPathConvexity {
        // trim_trailing_moves
        let mut vb_count = vbs.len();
        while vb_count > 0 && vbs[vb_count - 1] == SkPathVerb::Move {
            vb_count -= 1;
        }
        let delta = vbs.len() - vb_count;
        let points = &points[..points.len() - delta];
        let vbs = &vbs[..vb_count];

        if vbs.is_empty() {
            return SkPathConvexity::ConvexDegenerate;
        }
        if Convexicator::is_concave_by_sign(points) {
            return SkPathConvexity::Concave;
        }
        let mut contour_count = 0;
        let mut needs_close = false;
        let mut state = Convexicator::default();
        let mut iter = SkPathIter::new(points, vbs, conic_weights);
        while let Some(rec) = iter.next() {
            let verb = rec.verb;
            let pts = &rec.points;
            if contour_count == 0 {
                if verb == SkPathVerb::Move {
                    state.set_move_pt(pts[0]);
                } else {
                    contour_count += 1;
                    needs_close = true;
                }
            }
            if contour_count == 1 {
                if verb == SkPathVerb::Close || verb == SkPathVerb::Move {
                    if !state.close() {
                        return SkPathConvexity::Concave;
                    }
                    needs_close = false;
                    contour_count += 1;
                } else {
                    let count = verb.pts_in_verb();
                    for pt in pts.iter().take(count + 1).skip(1) {
                        if !state.add_pt(*pt) {
                            return SkPathConvexity::Concave;
                        }
                    }
                }
            } else if verb != SkPathVerb::Move {
                return SkPathConvexity::Concave;
            }
        }
        if needs_close && !state.close() {
            return SkPathConvexity::Concave;
        }
        let first_dir = state.first_direction;
        if first_dir == SkPathFirstDirection::Unknown && state.reversals >= 3 {
            return SkPathConvexity::Concave;
        }
        SkPathConvexity::from_first_direction(first_dir)
    }

    /// `SkPathPriv::Contains`.
    pub fn contains(raw: &SkPathRaw, p: SkPoint) -> bool {
        let ft = raw.fill_type;
        let is_inverse = ft.is_inverse();
        if raw.empty() {
            return is_inverse;
        }
        let b = raw.bounds;
        if !(b.left <= p.x && p.x <= b.right && b.top <= p.y && p.y <= b.bottom) {
            return is_inverse;
        }
        let mut w = 0i32;
        let mut on_curve_count = 0i32;
        let mut iter = SkPathEdgeIter::new(raw);
        while let Some(rec) = iter.next() {
            w += match rec.edge {
                SkPathEdge::Line => winding_line(&rec.pts, p.x, p.y, &mut on_curve_count),
                SkPathEdge::Quad => winding_quad(&rec.pts, p.x, p.y, &mut on_curve_count),
                SkPathEdge::Conic => winding_conic(&rec.pts, p.x, p.y, iter.conic_weight(), &mut on_curve_count),
                SkPathEdge::Cubic => winding_cubic(&rec.pts, p.x, p.y, &mut on_curve_count),
            };
        }
        let even_odd_fill = ft == SkPathFillType::EvenOdd || ft == SkPathFillType::InverseEvenOdd;
        if even_odd_fill {
            w &= 1;
        }
        if w != 0 {
            return !is_inverse;
        }
        if on_curve_count <= 1 {
            return (on_curve_count != 0) ^ is_inverse;
        }
        if (on_curve_count & 1) != 0 || even_odd_fill {
            return ((on_curve_count & 1) != 0) ^ is_inverse;
        }
        let mut tangents: Vec<SkVector> = Vec::new();
        let mut iter = SkPathEdgeIter::new(raw);
        while let Some(rec) = iter.next() {
            let old_count = tangents.len();
            match rec.edge {
                SkPathEdge::Line => tangent_line(&rec.pts, p.x, p.y, &mut tangents),
                SkPathEdge::Quad => tangent_quad(&rec.pts, p.x, p.y, &mut tangents),
                SkPathEdge::Conic => tangent_conic(&rec.pts, p.x, p.y, iter.conic_weight(), &mut tangents),
                SkPathEdge::Cubic => tangent_cubic(&rec.pts, p.x, p.y, &mut tangents),
            }
            if tangents.len() > old_count {
                let last = tangents.len() - 1;
                let tangent = tangents[last];
                if sk_scalar_nearly_zero(SkPointPriv::length_sqd(&tangent)) {
                    tangents.remove(last);
                } else {
                    for index in 0..last {
                        let test = tangents[index];
                        if sk_scalar_nearly_zero(test.cross(&tangent))
                            && sk_scalar_sign_as_int(tangent.x * test.x) <= 0
                            && sk_scalar_sign_as_int(tangent.y * test.y) <= 0
                        {
                            tangents.remove(last);
                            // SkTDArray::removeShuffle(index): move the last element into index
                            let new_last = tangents.len() - 1;
                            tangents.swap(index, new_last);
                            tangents.pop();
                            break;
                        }
                    }
                }
            }
        }
        (!tangents.is_empty()) ^ is_inverse
    }
}

// ---- Convexicator ----

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum DirChange {
    Unknown,
    Left,
    Right,
    Straight,
    Backwards,
    Invalid,
}

struct Convexicator {
    first_pt: SkPoint,
    first_vec: SkVector,
    last_pt: SkPoint,
    last_vec: SkVector,
    expected_dir: DirChange,
    first_direction: SkPathFirstDirection,
    reversals: i32,
    is_finite: bool,
}

impl Default for Convexicator {
    fn default() -> Self {
        Convexicator {
            first_pt: SkPoint::default(),
            first_vec: SkVector::default(),
            last_pt: SkPoint::default(),
            last_vec: SkVector::default(),
            expected_dir: DirChange::Invalid,
            first_direction: SkPathFirstDirection::Unknown,
            reversals: 0,
            is_finite: true,
        }
    }
}

const K_VALUE_NEVER_RETURNED_BY_SIGN: i32 = 2;

impl Convexicator {
    fn set_move_pt(&mut self, pt: SkPoint) {
        self.first_pt = pt;
        self.last_pt = pt;
        self.expected_dir = DirChange::Invalid;
    }

    fn add_pt(&mut self, pt: SkPoint) -> bool {
        if self.last_pt == pt {
            return true;
        }
        if self.first_pt == self.last_pt && self.expected_dir == DirChange::Invalid && self.last_vec.equals(0.0, 0.0) {
            self.last_vec = pt - self.last_pt;
            self.first_vec = self.last_vec;
        } else if !self.add_vec(pt - self.last_pt) {
            return false;
        }
        self.last_pt = pt;
        true
    }

    fn is_concave_by_sign(points: &[SkPoint]) -> bool {
        let count = points.len();
        if count <= 3 {
            return false;
        }
        let sign = |x: f32| (x < 0.0) as i32;
        let mut curr_pt = points[0];
        let first_pt = curr_pt;
        let mut dxes = 0;
        let mut dyes = 0;
        let mut last_sx = K_VALUE_NEVER_RETURNED_BY_SIGN;
        let mut last_sy = K_VALUE_NEVER_RETURNED_BY_SIGN;
        let mut step = |p: SkPoint, curr_pt: &mut SkPoint| -> Option<bool> {
            let vec = p - *curr_pt;
            if !vec.is_zero() {
                if !vec.is_finite() {
                    return Some(true);
                }
                let sx = sign(vec.x);
                let sy = sign(vec.y);
                dxes += (sx != last_sx) as i32;
                dyes += (sy != last_sy) as i32;
                if dxes > 3 || dyes > 3 {
                    return Some(true);
                }
                last_sx = sx;
                last_sy = sy;
            }
            *curr_pt = p;
            None
        };
        // outer loop 0: points[1..count]
        for p in &points[1..] {
            if let Some(r) = step(*p, &mut curr_pt) {
                return r;
            }
        }
        // outer loop 1: one step back to the first point
        if let Some(r) = step(first_pt, &mut curr_pt) {
            return r;
        }
        false
    }

    fn close(&mut self) -> bool {
        let first_pt = self.first_pt;
        let first_vec = self.first_vec;
        self.add_pt(first_pt) && self.add_vec(first_vec)
    }

    fn direction_change(&self, cur_vec: &SkVector) -> DirChange {
        let cross = SkPoint::cross_product(&self.last_vec, cur_vec);
        if !sk_is_finite(&[cross]) {
            return DirChange::Unknown;
        }
        if cross == 0.0 {
            return if self.last_vec.dot(cur_vec) < 0.0 { DirChange::Backwards } else { DirChange::Straight };
        }
        if 1 == sk_scalar_sign_as_int(cross) { DirChange::Right } else { DirChange::Left }
    }

    fn add_vec(&mut self, cur_vec: SkVector) -> bool {
        let dir = self.direction_change(&cur_vec);
        match dir {
            DirChange::Left | DirChange::Right => {
                if DirChange::Invalid == self.expected_dir {
                    self.expected_dir = dir;
                    self.first_direction =
                        if DirChange::Right == dir { SkPathFirstDirection::CW } else { SkPathFirstDirection::CCW };
                } else if dir != self.expected_dir {
                    self.first_direction = SkPathFirstDirection::Unknown;
                    return false;
                }
                self.last_vec = cur_vec;
            }
            DirChange::Straight => {}
            DirChange::Backwards => {
                self.last_vec = cur_vec;
                self.reversals += 1;
                return self.reversals < 3;
            }
            DirChange::Unknown => {
                self.is_finite = false;
                return false;
            }
            DirChange::Invalid => panic!("Use of invalid direction change flag"),
        }
        true
    }
}

// ---- winding and tangents (SkPathPriv.cpp) ----

fn poly_eval3(a: f32, b: f32, c: f32, t: f32) -> f32 {
    (a * t + b) * t + c
}

fn poly_eval4(a: f32, b: f32, c: f32, d: f32, t: f32) -> f32 {
    ((a * t + b) * t + c) * t + d
}

fn between(a: f32, b: f32, c: f32) -> bool {
    (a - b) * (c - b) <= 0.0
}

fn eval_cubic_pts(c0: f32, c1: f32, c2: f32, c3: f32, t: f32) -> f32 {
    let a = c3 + 3.0 * (c1 - c2) - c0;
    let b = 3.0 * (c2 - c1 - c1 + c0);
    let c = 3.0 * (c1 - c0);
    let d = c0;
    poly_eval4(a, b, c, d, t)
}

fn find_minmax(pts: &[SkPoint]) -> (f32, f32) {
    let mut min = pts[0].x;
    let mut max = pts[0].x;
    for p in &pts[1..] {
        min = std_min(min, p.x);
        max = std_max(max, p.x);
    }
    (min, max)
}

fn check_on_curve(x: f32, y: f32, start: &SkPoint, end: &SkPoint) -> bool {
    if start.y == end.y {
        between(start.x, x, end.x) && x != end.x
    } else {
        x == start.x && y == start.y
    }
}

fn winding_mono_cubic(pts: &[SkPoint], x: f32, y: f32, on_curve_count: &mut i32) -> i32 {
    let mut y0 = pts[0].y;
    let mut y3 = pts[3].y;
    let mut dir = 1;
    if y0 > y3 {
        std::mem::swap(&mut y0, &mut y3);
        dir = -1;
    }
    if y < y0 || y > y3 {
        return 0;
    }
    if check_on_curve(x, y, &pts[0], &pts[3]) {
        *on_curve_count += 1;
        return 0;
    }
    if y == y3 {
        return 0;
    }
    let (min, max) = find_minmax(&pts[..4]);
    if x < min {
        return 0;
    }
    if x > max {
        return dir;
    }
    let mut t = 0.0;
    if !sk_cubic_clipper_chop_mono_at_y(pts, y, &mut t) {
        return 0;
    }
    let xt = eval_cubic_pts(pts[0].x, pts[1].x, pts[2].x, pts[3].x, t);
    if sk_scalar_nearly_equal(xt, x) && (x != pts[3].x || y != pts[3].y) {
        *on_curve_count += 1;
        return 0;
    }
    if xt < x { dir } else { 0 }
}

fn winding_cubic(pts: &[SkPoint], x: f32, y: f32, on_curve_count: &mut i32) -> i32 {
    let mut dst = [SkPoint::default(); 10];
    let n = sk_chop_cubic_at_y_extrema(&pts[..4], &mut dst);
    let mut w = 0;
    for i in 0..=n {
        w += winding_mono_cubic(&dst[i * 3..i * 3 + 4], x, y, on_curve_count);
    }
    w
}

fn conic_eval_numerator(src: [f32; 3], w: f32, t: f32) -> f64 {
    let src2w = src[1] * w;
    let c = src[0];
    let a = src[2] - 2.0 * src2w + c;
    let b = 2.0 * (src2w - c);
    poly_eval3(a, b, c, t) as f64
}

fn conic_eval_denominator(w: f32, t: f32) -> f64 {
    let b = 2.0 * (w - 1.0);
    let c = 1.0;
    let a = -b;
    poly_eval3(a, b, c, t) as f64
}

fn winding_mono_conic(conic: &SkConic, x: f32, y: f32, on_curve_count: &mut i32) -> i32 {
    let pts = &conic.pts;
    let mut y0 = pts[0].y;
    let mut y2 = pts[2].y;
    let mut dir: i32 = 1;
    if y0 > y2 {
        std::mem::swap(&mut y0, &mut y2);
        dir = -1;
    }
    if y < y0 || y > y2 {
        return 0;
    }
    if check_on_curve(x, y, &pts[0], &pts[2]) {
        *on_curve_count += 1;
        return 0;
    }
    if y == y2 {
        return 0;
    }
    let mut roots = [0.0f32; 2];
    let mut a = pts[2].y;
    let mut b = pts[1].y * conic.w - y * conic.w + y;
    let mut c = pts[0].y;
    a += c - 2.0 * b;
    b -= c;
    c -= y;
    let n = sk_find_unit_quad_roots(a, 2.0 * b, c, &mut roots);
    let xt = if 0 == n {
        pts[(1 - dir) as usize].x
    } else {
        let t = roots[0];
        (conic_eval_numerator([pts[0].x, pts[1].x, pts[2].x], conic.w, t) / conic_eval_denominator(conic.w, t)) as f32
    };
    if sk_scalar_nearly_equal(xt, x) && (x != pts[2].x || y != pts[2].y) {
        *on_curve_count += 1;
        return 0;
    }
    if xt < x { dir } else { 0 }
}

fn is_mono_quad(y0: f32, y1: f32, y2: f32) -> bool {
    if y0 == y1 {
        return true;
    }
    if y0 < y1 { y1 <= y2 } else { y1 >= y2 }
}

fn winding_conic(pts: &[SkPoint], x: f32, y: f32, weight: f32, on_curve_count: &mut i32) -> i32 {
    let conic = SkConic::new(pts, weight);
    let mut chopped = [SkConic::default(); 2];
    let is_mono = is_mono_quad(pts[0].y, pts[1].y, pts[2].y) || !conic.chop_at_y_extrema(&mut chopped);
    let mut w = winding_mono_conic(if is_mono { &conic } else { &chopped[0] }, x, y, on_curve_count);
    if !is_mono {
        w += winding_mono_conic(&chopped[1], x, y, on_curve_count);
    }
    w
}

fn winding_mono_quad(pts: &[SkPoint], x: f32, y: f32, on_curve_count: &mut i32) -> i32 {
    let mut y0 = pts[0].y;
    let mut y2 = pts[2].y;
    let mut dir: i32 = 1;
    if y0 > y2 {
        std::mem::swap(&mut y0, &mut y2);
        dir = -1;
    }
    if y < y0 || y > y2 {
        return 0;
    }
    if check_on_curve(x, y, &pts[0], &pts[2]) {
        *on_curve_count += 1;
        return 0;
    }
    if y == y2 {
        return 0;
    }
    let mut roots = [0.0f32; 2];
    let n = sk_find_unit_quad_roots(
        pts[0].y - 2.0 * pts[1].y + pts[2].y,
        2.0 * (pts[1].y - pts[0].y),
        pts[0].y - y,
        &mut roots,
    );
    let xt = if 0 == n {
        pts[(1 - dir) as usize].x
    } else {
        let t = roots[0];
        let c = pts[0].x;
        let a = pts[2].x - 2.0 * pts[1].x + c;
        let b = 2.0 * (pts[1].x - c);
        poly_eval3(a, b, c, t)
    };
    if sk_scalar_nearly_equal(xt, x) && (x != pts[2].x || y != pts[2].y) {
        *on_curve_count += 1;
        return 0;
    }
    if xt < x { dir } else { 0 }
}

fn winding_quad(pts: &[SkPoint], x: f32, y: f32, on_curve_count: &mut i32) -> i32 {
    let mut storage = [SkPoint::default(); 5];
    let mut n = 0;
    let span: &[SkPoint] = if !is_mono_quad(pts[0].y, pts[1].y, pts[2].y) {
        n = sk_chop_quad_at_y_extrema(&pts[..3], &mut storage);
        &storage
    } else {
        &pts[..3]
    };
    let mut w = winding_mono_quad(span, x, y, on_curve_count);
    if n > 0 {
        w += winding_mono_quad(&span[2..], x, y, on_curve_count);
    }
    w
}

fn winding_line(pts: &[SkPoint], x: f32, y: f32, on_curve_count: &mut i32) -> i32 {
    let x0 = pts[0].x;
    let mut y0 = pts[0].y;
    let x1 = pts[1].x;
    let mut y1 = pts[1].y;
    let dy = y1 - y0;
    let mut dir = 1;
    if y0 > y1 {
        std::mem::swap(&mut y0, &mut y1);
        dir = -1;
    }
    if y < y0 || y > y1 {
        return 0;
    }
    if check_on_curve(x, y, &pts[0], &pts[1]) {
        *on_curve_count += 1;
        return 0;
    }
    if y == y1 {
        return 0;
    }
    let cross = (x1 - x0) * (y - pts[0].y) - dy * (x - x0);
    if cross == 0.0 {
        if x != x1 || y != pts[1].y {
            *on_curve_count += 1;
        }
        dir = 0;
    } else if sk_scalar_sign_as_int(cross) == dir {
        dir = 0;
    }
    dir
}

fn tangent_cubic(pts: &[SkPoint], x: f32, y: f32, tangents: &mut Vec<SkVector>) {
    if !between(pts[0].y, y, pts[1].y) && !between(pts[1].y, y, pts[2].y) && !between(pts[2].y, y, pts[3].y) {
        return;
    }
    if !between(pts[0].x, x, pts[1].x) && !between(pts[1].x, x, pts[2].x) && !between(pts[2].x, x, pts[3].x) {
        return;
    }
    let mut dst = [SkPoint::default(); 10];
    let n = sk_chop_cubic_at_y_extrema(&pts[..4], &mut dst);
    for i in 0..=n {
        let c = &dst[i * 3..i * 3 + 4];
        let mut t = 0.0;
        if !sk_cubic_clipper_chop_mono_at_y(c, y, &mut t) {
            continue;
        }
        let xt = eval_cubic_pts(c[0].x, c[1].x, c[2].x, c[3].x, t);
        if !sk_scalar_nearly_equal(x, xt) {
            continue;
        }
        tangents.push(sk_eval_cubic_tangent_at(c, t));
    }
}

fn tangent_conic(pts: &[SkPoint], x: f32, y: f32, w: f32, tangents: &mut Vec<SkVector>) {
    if !between(pts[0].y, y, pts[1].y) && !between(pts[1].y, y, pts[2].y) {
        return;
    }
    if !between(pts[0].x, x, pts[1].x) && !between(pts[1].x, x, pts[2].x) {
        return;
    }
    let mut roots = [0.0f32; 2];
    let mut a = pts[2].y;
    let mut b = pts[1].y * w - y * w + y;
    let mut c = pts[0].y;
    a += c - 2.0 * b;
    b -= c;
    c -= y;
    let n = sk_find_unit_quad_roots(a, 2.0 * b, c, &mut roots);
    for &t in roots.iter().take(n) {
        let xt = (conic_eval_numerator([pts[0].x, pts[1].x, pts[2].x], w, t) / conic_eval_denominator(w, t)) as f32;
        if !sk_scalar_nearly_equal(x, xt) {
            continue;
        }
        let conic = SkConic::new(pts, w);
        tangents.push(conic.eval_tangent_at(t));
    }
}

fn tangent_quad(pts: &[SkPoint], x: f32, y: f32, tangents: &mut Vec<SkVector>) {
    if !between(pts[0].y, y, pts[1].y) && !between(pts[1].y, y, pts[2].y) {
        return;
    }
    if !between(pts[0].x, x, pts[1].x) && !between(pts[1].x, x, pts[2].x) {
        return;
    }
    let mut roots = [0.0f32; 2];
    let n = sk_find_unit_quad_roots(
        pts[0].y - 2.0 * pts[1].y + pts[2].y,
        2.0 * (pts[1].y - pts[0].y),
        pts[0].y - y,
        &mut roots,
    );
    for &t in roots.iter().take(n) {
        let c = pts[0].x;
        let a = pts[2].x - 2.0 * pts[1].x + c;
        let b = 2.0 * (pts[1].x - c);
        let xt = poly_eval3(a, b, c, t);
        if !sk_scalar_nearly_equal(x, xt) {
            continue;
        }
        tangents.push(sk_eval_quad_tangent_at(pts, t));
    }
}

fn tangent_line(pts: &[SkPoint], x: f32, y: f32, tangents: &mut Vec<SkVector>) {
    let y0 = pts[0].y;
    let y1 = pts[1].y;
    if !between(y0, y, y1) {
        return;
    }
    let x0 = pts[0].x;
    let x1 = pts[1].x;
    if !between(x0, x, x1) {
        return;
    }
    let dx = x1 - x0;
    let dy = y1 - y0;
    if !sk_scalar_nearly_equal((x - x0) * dy, dx * (y - y0)) {
        return;
    }
    tangents.push(SkVector::make(dx, dy));
}
