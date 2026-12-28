// skia include/core/SkPathBuilder.h, src/core/SkPathBuilder.cpp: the
// mutable path the display list builds with. Relative verbs, SVG arcs,
// tangent arcs, reversal and perspective transforms are not ported.

use std::sync::Arc;

use crate::core::sk_geometry::{K_MAX_CONICS_FOR_ARC, SkConic};
use crate::core::sk_matrix::SkMatrix;
use crate::core::sk_path::SkPath;
use crate::core::sk_path_data::SkPathData;
use crate::core::sk_path_priv::{RRectAsEnum, SkPathPriv, SkPathRaw};
use crate::core::sk_path_raw_shapes::RawShape;
use crate::core::sk_path_types::*;
use crate::core::sk_point::{SkPoint, SkVector};
use crate::core::sk_rect::SkRect;
use crate::core::sk_rrect::SkRRect;
use crate::core::sk_scalar::*;

#[derive(Clone, Debug)]
pub struct SkPathBuilder {
    pts: Vec<SkPoint>,
    verbs: Vec<SkPathVerb>,
    conic_weights: Vec<f32>,
    fill_type: SkPathFillType,
    is_volatile: bool,
    convexity: SkPathConvexity,
    segment_mask: u8,
    last_move_index: i32,
    is_a_type: SkPathIsAType,
    is_a: SkPathIsAData,
}

impl Default for SkPathBuilder {
    fn default() -> SkPathBuilder {
        SkPathBuilder {
            pts: Vec::new(),
            verbs: Vec::new(),
            conic_weights: Vec::new(),
            fill_type: SkPathFillType::Winding,
            is_volatile: false,
            convexity: SkPathConvexity::Unknown,
            segment_mask: 0,
            last_move_index: -1,
            is_a_type: SkPathIsAType::General,
            is_a: SkPathIsAData::default(),
        }
    }
}

fn is_empty_or_moves(verbs: &[SkPathVerb]) -> bool {
    verbs.is_empty() || (verbs.len() == 1 && verbs[0] == SkPathVerb::Move)
}

fn arc_is_lone_point(oval: &SkRect, start_angle: f32, sweep_angle: f32, pt: &mut SkPoint) -> bool {
    if 0.0 == sweep_angle && (0.0 == start_angle || 360.0 == start_angle) {
        pt.set(oval.right, oval.center_y());
        return true;
    } else if 0.0 == oval.width() && 0.0 == oval.height() {
        pt.set(oval.right, oval.top);
        return true;
    }
    false
}

fn angles_to_unit_vectors(start_angle: f32, sweep_angle: f32) -> (SkVector, SkVector, SkPathDirection) {
    let start_rad = sk_degrees_to_radians(start_angle);
    let mut stop_rad = sk_degrees_to_radians(start_angle + sweep_angle);
    let start_v = SkVector::make(sk_scalar_cos_snap_to_zero(start_rad), sk_scalar_sin_snap_to_zero(start_rad));
    let mut stop_v = SkVector::make(sk_scalar_cos_snap_to_zero(stop_rad), sk_scalar_sin_snap_to_zero(stop_rad));
    if start_v == stop_v {
        let sw = sweep_angle.abs();
        if sw < 360.0 && sw > 359.0 {
            let delta_rad = sk_scalar_copy_sign(SK_SCALAR1 / 512.0, sweep_angle);
            loop {
                stop_rad -= delta_rad;
                stop_v.y = sk_scalar_sin_snap_to_zero(stop_rad);
                stop_v.x = sk_scalar_cos_snap_to_zero(stop_rad);
                if start_v != stop_v {
                    break;
                }
            }
        }
    }
    let dir = if sweep_angle > 0.0 { SkPathDirection::CW } else { SkPathDirection::CCW };
    (start_v, stop_v, dir)
}

fn build_arc_conics(
    oval: &SkRect,
    start: &SkVector,
    stop: &SkVector,
    dir: SkPathDirection,
    conics: &mut [SkConic; K_MAX_CONICS_FOR_ARC],
    single_pt: &mut SkPoint,
) -> usize {
    let mut matrix = SkMatrix::default();
    matrix.set_scale(oval.width() / 2.0, oval.height() / 2.0);
    matrix.post_translate(oval.center_x(), oval.center_y());
    let count = SkConic::build_unit_arc(start, stop, dir, Some(&matrix), conics);
    if 0 == count {
        *single_pt = matrix.map_point(*stop);
    }
    count
}

fn nearly_equal(a: &SkPoint, b: &SkPoint) -> bool {
    sk_scalar_nearly_equal(a.x, b.x) && sk_scalar_nearly_equal(a.y, b.y)
}

impl SkPathBuilder {
    pub fn new() -> SkPathBuilder {
        SkPathBuilder::default()
    }

    pub fn with_fill_type(ft: SkPathFillType) -> SkPathBuilder {
        SkPathBuilder { fill_type: ft, ..SkPathBuilder::default() }
    }

    /// `SkPathBuilder(const SkPath&)`.
    pub fn from_path(src: &SkPath) -> SkPathBuilder {
        let mut b = SkPathBuilder::default();
        b.assign_path(src);
        b
    }

    /// `operator=(const SkPath&)`.
    pub fn assign_path(&mut self, src: &SkPath) -> &mut Self {
        self.reset();
        self.fill_type = src.get_fill_type();
        self.is_volatile = src.is_volatile();
        if src.is_empty() {
            return self;
        }
        let data = src.path_data.clone();
        self.add_raw(&data.raw(src.get_fill_type(), true));
        self.last_move_index = SkPathPriv::find_last_move_to_index(&self.verbs, self.pts.len());
        self.is_a_type = data.is_a_type;
        self.is_a = data.is_a;
        self
    }

    pub fn reset(&mut self) -> &mut Self {
        *self = SkPathBuilder::default();
        self
    }

    pub fn fill_type(&self) -> SkPathFillType {
        self.fill_type
    }
    pub fn set_fill_type(&mut self, ft: SkPathFillType) -> &mut Self {
        self.fill_type = ft;
        self
    }
    pub fn set_is_volatile(&mut self, v: bool) -> &mut Self {
        self.is_volatile = v;
        self
    }
    pub fn points(&self) -> &[SkPoint] {
        &self.pts
    }
    pub fn verbs(&self) -> &[SkPathVerb] {
        &self.verbs
    }
    pub fn conic_weights(&self) -> &[f32] {
        &self.conic_weights
    }
    pub fn count_points(&self) -> usize {
        self.pts.len()
    }
    pub fn is_empty(&self) -> bool {
        self.verbs.is_empty()
    }
    pub fn get_last_pt(&self) -> Option<SkPoint> {
        self.pts.last().copied()
    }

    fn ensure_move(&mut self) {
        self.is_a_type = SkPathIsAType::General;
        if self.verbs.is_empty() {
            self.move_to(SkPoint::make(0.0, 0.0));
        } else if *self.verbs.last().unwrap() == SkPathVerb::Close {
            let p = self.pts[self.last_move_index as usize];
            self.move_to(p);
        }
    }

    pub fn move_to(&mut self, pt: SkPoint) -> &mut Self {
        if let Some(SkPathVerb::Move) = self.verbs.last() {
            *self.pts.last_mut().unwrap() = pt;
        } else {
            self.last_move_index = self.pts.len() as i32;
            self.pts.push(pt);
            self.verbs.push(SkPathVerb::Move);
            if self.is_a_type == SkPathIsAType::Oval || self.is_a_type == SkPathIsAType::RRect {
                self.is_a_type = SkPathIsAType::General;
            }
            self.convexity = SkPathConvexity::Unknown;
        }
        self
    }

    pub fn line_to(&mut self, pt: SkPoint) -> &mut Self {
        self.ensure_move();
        self.pts.push(pt);
        self.verbs.push(SkPathVerb::Line);
        self.segment_mask |= K_LINE_SEGMENT_MASK;
        self
    }

    pub fn quad_to(&mut self, pt1: SkPoint, pt2: SkPoint) -> &mut Self {
        self.ensure_move();
        self.pts.push(pt1);
        self.pts.push(pt2);
        self.verbs.push(SkPathVerb::Quad);
        self.segment_mask |= K_QUAD_SEGMENT_MASK;
        self
    }

    pub fn conic_to(&mut self, pt1: SkPoint, pt2: SkPoint, w: f32) -> &mut Self {
        self.ensure_move();
        if w <= 0.0 {
            return self.line_to(pt2);
        }
        self.pts.push(pt1);
        self.pts.push(pt2);
        if w == 1.0 {
            self.verbs.push(SkPathVerb::Quad);
            self.segment_mask |= K_QUAD_SEGMENT_MASK;
        } else if sk_is_finite(&[w]) {
            self.verbs.push(SkPathVerb::Conic);
            self.conic_weights.push(w);
            self.segment_mask |= K_CONIC_SEGMENT_MASK;
        } else {
            self.verbs.push(SkPathVerb::Line);
            self.verbs.push(SkPathVerb::Line);
            self.segment_mask |= K_LINE_SEGMENT_MASK;
        }
        self
    }

    pub fn cubic_to(&mut self, pt1: SkPoint, pt2: SkPoint, pt3: SkPoint) -> &mut Self {
        self.ensure_move();
        self.pts.push(pt1);
        self.pts.push(pt2);
        self.pts.push(pt3);
        self.verbs.push(SkPathVerb::Cubic);
        self.segment_mask |= K_CUBIC_SEGMENT_MASK;
        self
    }

    pub fn close(&mut self) -> &mut Self {
        if let Some(last) = self.verbs.last()
            && *last != SkPathVerb::Close
        {
            self.ensure_move();
            self.verbs.push(SkPathVerb::Close);
        }
        self
    }

    /// `SkPathPriv::Raw(const SkPathBuilder&, kNo)`.
    fn raw_no_resolve(&self) -> Option<SkPathRaw<'_>> {
        let bounds = SkPathPriv::trimmed_bounds(&self.pts, &self.verbs)?;
        Some(SkPathRaw {
            points: &self.pts,
            verbs: &self.verbs,
            conics: &self.conic_weights,
            bounds,
            fill_type: self.fill_type,
            convexity: self.convexity,
            segment_mask: self.segment_mask,
        })
    }

    /// `snapshot(nullptr)`.
    pub fn snapshot(&self) -> SkPath {
        let mx = SkMatrix::identity();
        let mut pdata: Option<Arc<SkPathData>> = None;
        let mut failed = false;
        if let Some(raw) = self.raw_no_resolve() {
            match SkPathData::make_transform_raw(&raw, &mx) {
                Ok(None) => pdata = Some(SkPathData::empty_singleton()),
                Ok(Some(mut pd)) => {
                    if self.is_a_type != SkPathIsAType::General && mx.rect_stays_rect() && !pd.bounds.is_empty() {
                        let (dir, start) = SkPathPriv::transform_dir_and_start(
                            &mx,
                            self.is_a_type == SkPathIsAType::RRect,
                            self.is_a.direction,
                            self.is_a.start_index as u32,
                        );
                        pd.setup_is_a(self.is_a_type, dir, start);
                    }
                    pdata = Some(Arc::new(pd));
                }
                Err(()) => failed = true,
            }
        } else {
            failed = true;
        }
        match (pdata, failed) {
            (Some(pd), false) => {
                // The empty singleton comes back for an empty builder; SkPathData
                // never tags it (its bounds are empty).
                SkPath::from_data(pd, self.fill_type, self.is_volatile)
            }
            _ => SkPath::make_null_check(None, self.fill_type, self.is_volatile),
        }
    }

    pub fn detach(&mut self) -> SkPath {
        let path = self.snapshot();
        self.reset();
        path
    }

    fn add_raw(&mut self, raw: &SkPathRaw) -> &mut Self {
        let mut iter = raw.iter();
        while let Some(rec) = iter.next() {
            let pts = rec.points;
            match rec.verb {
                SkPathVerb::Move => self.move_to(pts[0]),
                SkPathVerb::Line => self.line_to(pts[1]),
                SkPathVerb::Quad => self.quad_to(pts[1], pts[2]),
                SkPathVerb::Conic => self.conic_to(pts[1], pts[2], rec.conic_weight),
                SkPathVerb::Cubic => self.cubic_to(pts[1], pts[2], pts[3]),
                SkPathVerb::Close => self.close(),
            };
        }
        let has_trailing_move = |vbs: &[SkPathVerb]| matches!(vbs.last(), Some(SkPathVerb::Move));
        if has_trailing_move(raw.verbs) && !has_trailing_move(&self.verbs) {
            let p = *raw.points.last().unwrap();
            self.move_to(p);
        }
        self
    }

    fn add_raw_shape(&mut self, shape: &RawShape) {
        let raw = shape.raw();
        self.add_raw(&raw);
    }

    pub fn add_rect(&mut self, rect: &SkRect, dir: SkPathDirection, index: u32) -> &mut Self {
        let was_empty = is_empty_or_moves(&self.verbs);
        self.add_raw_shape(&RawShape::rect(rect, dir, index));
        if was_empty {
            self.convexity = SkPathConvexity::from_direction(dir);
        }
        self
    }

    pub fn add_oval(&mut self, oval: &SkRect, dir: SkPathDirection, index: u32) -> &mut Self {
        let was_empty = is_empty_or_moves(&self.verbs);
        self.add_raw_shape(&RawShape::oval(oval, dir, index));
        if was_empty {
            self.is_a_type = SkPathIsAType::Oval;
            self.is_a = SkPathIsAData { direction: dir, start_index: (index % 4) as u8 };
            self.convexity = SkPathConvexity::from_direction(dir);
        }
        self
    }

    pub fn add_rrect(&mut self, rrect: &SkRRect, dir: SkPathDirection, index: u32) -> &mut Self {
        let bounds = *rrect.get_bounds();
        let (as_type, new_index) = SkPathPriv::simplify_rrect(rrect, index);
        match as_type {
            RRectAsEnum::Rect => return self.add_rect(&bounds, dir, new_index),
            RRectAsEnum::Oval => return self.add_oval(&bounds, dir, new_index),
            RRectAsEnum::RRect => {}
        }
        let was_empty = is_empty_or_moves(&self.verbs);
        self.add_raw_shape(&RawShape::rrect(rrect, dir, index));
        if was_empty {
            self.is_a_type = SkPathIsAType::RRect;
            self.is_a = SkPathIsAData { direction: dir, start_index: (index % 8) as u8 };
            self.convexity = SkPathConvexity::from_direction(dir);
        }
        self
    }

    /// `addRRect(rrect)` with the default direction and start index 6 (CW).
    pub fn add_rrect_default(&mut self, rrect: &SkRRect) -> &mut Self {
        self.add_rrect(rrect, SkPathDirection::CW, 6)
    }

    pub fn add_circle(&mut self, center: SkPoint, r: f32, dir: SkPathDirection) -> &mut Self {
        if r >= 0.0 {
            self.add_oval(&SkRect::make_ltrb(center.x - r, center.y - r, center.x + r, center.y + r), dir, 1);
        }
        self
    }

    pub fn arc_to(&mut self, oval: &SkRect, start_angle: f32, sweep_angle: f32, force_move_to: bool) -> &mut Self {
        if oval.width() < 0.0 || oval.height() < 0.0 {
            return self;
        }
        let start_angle = sk_scalar_mod(start_angle, 360.0);
        let force_move_to = force_move_to || self.verbs.is_empty();
        let mut lone_pt = SkPoint::default();
        if arc_is_lone_point(oval, start_angle, sweep_angle, &mut lone_pt) {
            return if force_move_to { self.move_to(lone_pt) } else { self.line_to(lone_pt) };
        }
        let (start_v, stop_v, dir) = angles_to_unit_vectors(start_angle, sweep_angle);
        let add_pt = |this: &mut SkPathBuilder, pt: SkPoint| {
            if force_move_to {
                this.move_to(pt);
            } else if !nearly_equal(this.pts.last().unwrap(), &pt) {
                this.line_to(pt);
            }
        };
        if start_v == stop_v {
            let end_angle = sk_degrees_to_radians(start_angle + sweep_angle);
            let radius_x = oval.width() / 2.0;
            let radius_y = oval.height() / 2.0;
            let single_pt = SkPoint::make(
                oval.center_x() + radius_x * sk_scalar_cos(end_angle),
                oval.center_y() + radius_y * sk_scalar_sin(end_angle),
            );
            add_pt(self, single_pt);
            return self;
        }
        let mut conics = [SkConic::default(); K_MAX_CONICS_FOR_ARC];
        let mut single_pt = SkPoint::default();
        let count = build_arc_conics(oval, &start_v, &stop_v, dir, &mut conics, &mut single_pt);
        if count != 0 {
            let pt = conics[0].pts[0];
            add_pt(self, pt);
            for c in conics.iter().take(count) {
                self.conic_to(c.pts[1], c.pts[2], c.w);
            }
        } else {
            add_pt(self, single_pt);
        }
        self
    }

    /// `addPath(src)`: append mode, identity matrix.
    pub fn add_path(&mut self, src: &SkPath) -> &mut Self {
        if src.is_empty() {
            return self;
        }
        // kAppend with an identity matrix
        let can_replace_this = self.verbs.len() <= 1;
        if can_replace_this {
            let fill_type = self.fill_type;
            self.assign_path(src);
            self.fill_type = fill_type;
            return self;
        }
        self.convexity = SkPathConvexity::Unknown;
        if let Some(SkPathVerb::Move) = self.verbs.last() {
            self.verbs.pop();
            self.pts.pop();
        }
        let last_move_to_index = SkPathPriv::find_last_move_to_index(src.verbs(), src.points().len());
        self.last_move_index = last_move_to_index + self.count_points() as i32;
        // growForVerbsInPath
        self.segment_mask |= src.get_segment_masks() as u8;
        if !src.verbs().is_empty() {
            self.is_a_type = SkPathIsAType::General;
            self.verbs.extend_from_slice(src.verbs());
        }
        // identity mapPoints is a copy
        self.pts.extend_from_slice(src.points());
        self.conic_weights.extend_from_slice(src.conic_weights());
        self
    }

    /// `offset(dx, dy)`.
    pub fn offset(&mut self, dx: f32, dy: f32) -> &mut Self {
        for p in self.pts.iter_mut() {
            *p += SkPoint::make(dx, dy);
        }
        self
    }

    pub fn contains(&self, p: SkPoint) -> bool {
        match self.raw_no_resolve() {
            Some(raw) => SkPathPriv::contains(&raw, p),
            None => false,
        }
    }
}
