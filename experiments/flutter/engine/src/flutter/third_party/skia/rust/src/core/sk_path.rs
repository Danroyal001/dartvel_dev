// skia include/core/SkPath.h, src/core/SkPath.cpp: the immutable path
// (shared `SkPathData` plus fill type and volatility), its factories, the
// queries the display list makes and `SkPath::Iter`. Serialization, dumps,
// interpolation, perspective clipping and generation IDs are not ported.

use std::sync::{Arc, OnceLock};

use crate::core::sk_matrix::SkMatrix;
use crate::core::sk_path_data::*;
use crate::core::sk_path_priv::{SkPathPriv, SkPathRaw};
use crate::core::sk_path_types::*;
use crate::core::sk_point::SkPoint;
use crate::core::sk_rect::SkRect;
use crate::core::sk_rrect::SkRRect;

#[derive(Clone, Debug)]
pub struct SkPath {
    pub(crate) path_data: Arc<SkPathData>,
    fill_type: SkPathFillType,
    is_volatile: bool,
}

impl Default for SkPath {
    fn default() -> SkPath {
        SkPath::new(SkPathFillType::Winding)
    }
}

/// The legacy `SkPath::Verb` values `SkPath::Iter::next` returns.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SkPathIterVerb {
    Move,
    Line,
    Quad,
    Conic,
    Cubic,
    Close,
    Done,
}

impl From<SkPathVerb> for SkPathIterVerb {
    fn from(v: SkPathVerb) -> Self {
        match v {
            SkPathVerb::Move => SkPathIterVerb::Move,
            SkPathVerb::Line => SkPathIterVerb::Line,
            SkPathVerb::Quad => SkPathIterVerb::Quad,
            SkPathVerb::Conic => SkPathIterVerb::Conic,
            SkPathVerb::Cubic => SkPathIterVerb::Cubic,
            SkPathVerb::Close => SkPathIterVerb::Close,
        }
    }
}

impl SkPath {
    pub fn new(ft: SkPathFillType) -> SkPath {
        SkPath { path_data: SkPathData::empty_singleton(), fill_type: ft, is_volatile: false }
    }

    pub(crate) fn from_data(pd: Arc<SkPathData>, ft: SkPathFillType, is_volatile: bool) -> SkPath {
        SkPath { path_data: pd, fill_type: ft, is_volatile }
    }

    /// The singleton SkPath uses to mark its data as in error (invalid
    /// input or non-finite coordinates); distinct from the empty singleton.
    fn error_singleton() -> Arc<SkPathData> {
        static ERROR: OnceLock<Arc<SkPathData>> = OnceLock::new();
        ERROR.get_or_init(|| Arc::new(SkPathData::make_no_check(&[], &[], &[], None, None).unwrap())).clone()
    }

    pub(crate) fn make_null_check(pdata: Option<SkPathData>, ft: SkPathFillType, is_volatile: bool) -> SkPath {
        match pdata {
            Some(pd) => SkPath::from_data(Arc::new(pd), ft, is_volatile),
            None => SkPath::from_data(Self::error_singleton(), ft, is_volatile),
        }
    }

    pub fn raw_path(pts: &[SkPoint], vbs: &[SkPathVerb], ws: &[f32], ft: SkPathFillType, is_volatile: bool) -> SkPath {
        Self::make_null_check(SkPathData::make(pts, vbs, ws), ft, is_volatile)
    }

    pub fn rect_with(r: &SkRect, ft: SkPathFillType, dir: SkPathDirection, start_index: u32) -> SkPath {
        Self::make_null_check(SkPathData::rect(r, dir, start_index & 3), ft, false)
    }

    pub fn rect(r: &SkRect) -> SkPath {
        Self::rect_with(r, SkPathFillType::Winding, SkPathDirection::CW, 0)
    }

    pub fn oval_with(r: &SkRect, dir: SkPathDirection, start_index: u32) -> SkPath {
        Self::make_null_check(SkPathData::oval(r, dir, start_index & 3), SkPathFillType::Winding, false)
    }

    pub fn oval(r: &SkRect, dir: SkPathDirection) -> SkPath {
        Self::oval_with(r, dir, 1)
    }

    pub fn circle(x: f32, y: f32, r: f32, dir: SkPathDirection) -> SkPath {
        if r >= 0.0 {
            Self::oval(&SkRect::make_ltrb(x - r, y - r, x + r, y + r), dir)
        } else {
            SkPath::default()
        }
    }

    pub fn rrect_with(rr: &SkRRect, dir: SkPathDirection, start_index: u32) -> SkPath {
        let start_index = start_index & 7;
        let bounds = *rr.get_bounds();
        let (as_type, new_index) = SkPathPriv::simplify_rrect(rr, start_index);
        match as_type {
            crate::core::sk_path_priv::RRectAsEnum::Rect => {
                return Self::rect_with(&bounds, SkPathFillType::Winding, dir, new_index);
            }
            crate::core::sk_path_priv::RRectAsEnum::Oval => return Self::oval_with(&bounds, dir, new_index),
            crate::core::sk_path_priv::RRectAsEnum::RRect => {}
        }
        Self::make_null_check(SkPathData::rrect(rr, dir, new_index), SkPathFillType::Winding, false)
    }

    pub fn rrect(rr: &SkRRect, dir: SkPathDirection) -> SkPath {
        Self::rrect_with(rr, dir, if dir == SkPathDirection::CW { 6 } else { 7 })
    }

    pub fn rrect_xy(r: &SkRect, rx: f32, ry: f32, dir: SkPathDirection) -> SkPath {
        Self::rrect(&SkRRect::make_rect_xy(r, rx, ry), dir)
    }

    pub fn polygon(pts: &[SkPoint], is_closed: bool, ft: SkPathFillType, is_volatile: bool) -> SkPath {
        match SkPathData::polygon(pts, is_closed) {
            Ok(None) => SkPath::from_data(SkPathData::empty_singleton(), ft, is_volatile),
            Ok(Some(pd)) => SkPath::from_data(Arc::new(pd), ft, is_volatile),
            Err(()) => SkPath::from_data(Self::error_singleton(), ft, is_volatile),
        }
    }

    pub fn line(a: SkPoint, b: SkPoint) -> SkPath {
        Self::polygon(&[a, b], false, SkPathFillType::Winding, false)
    }

    pub fn get_fill_type(&self) -> SkPathFillType {
        self.fill_type
    }
    pub fn set_fill_type(&mut self, ft: SkPathFillType) {
        self.fill_type = ft;
    }
    pub fn make_fill_type(&self, ft: SkPathFillType) -> SkPath {
        let mut copy = self.clone();
        copy.set_fill_type(ft);
        copy
    }
    pub fn is_inverse_fill_type(&self) -> bool {
        self.fill_type.is_inverse()
    }
    pub fn is_volatile(&self) -> bool {
        self.is_volatile
    }
    pub fn set_is_volatile(&mut self, v: bool) -> &mut Self {
        self.is_volatile = v;
        self
    }
    pub fn make_is_volatile(&self, v: bool) -> SkPath {
        let mut copy = self.clone();
        copy.is_volatile = v;
        copy
    }

    pub fn snapshot(&self) -> SkPath {
        self.clone()
    }

    pub fn get_bounds(&self) -> &SkRect {
        self.path_data.bounds()
    }
    pub fn get_segment_masks(&self) -> u32 {
        self.path_data.segment_mask() as u32
    }
    pub fn is_finite(&self) -> bool {
        !Arc::ptr_eq(&self.path_data, &Self::error_singleton())
    }
    pub fn is_valid(&self) -> bool {
        self.is_finite()
    }
    pub fn points(&self) -> &[SkPoint] {
        self.path_data.points()
    }
    pub fn verbs(&self) -> &[SkPathVerb] {
        self.path_data.verbs()
    }
    pub fn conic_weights(&self) -> &[f32] {
        self.path_data.conics()
    }
    pub fn count_points(&self) -> usize {
        self.points().len()
    }
    pub fn count_verbs(&self) -> usize {
        self.verbs().len()
    }
    pub fn get_last_pt(&self) -> Option<SkPoint> {
        self.points().last().copied()
    }

    pub fn is_empty(&self) -> bool {
        self.verbs().is_empty()
    }

    pub fn is_last_contour_closed(&self) -> bool {
        matches!(self.verbs().last(), Some(SkPathVerb::Close))
    }

    pub fn is_line(&self) -> Option<[SkPoint; 2]> {
        let verbs = self.verbs();
        if verbs.len() == 2 && verbs[1] == SkPathVerb::Line {
            let pts = self.points();
            return Some([pts[0], pts[1]]);
        }
        None
    }

    pub fn get_convexity(&self) -> SkPathConvexity {
        let c = self.path_data.get_convexity_or_unknown();
        if c == SkPathConvexity::Unknown { self.compute_convexity() } else { c }
    }

    fn compute_convexity(&self) -> SkPathConvexity {
        let c = self.path_data.get_convexity_or_unknown();
        if c != SkPathConvexity::Unknown {
            return c;
        }
        let mut convexity = SkPathConvexity::Concave;
        if self.is_finite() {
            convexity = SkPathPriv::compute_convexity(self.points(), self.verbs(), self.conic_weights());
        }
        self.path_data.set_convexity(convexity);
        convexity
    }

    pub fn is_convex(&self) -> bool {
        self.get_convexity().is_convex()
    }

    /// `isRect(rect, isClosed, direction)`.
    pub fn is_rect(&self) -> Option<(SkRect, bool, SkPathDirection)> {
        SkPathPriv::is_rect_contour(self.points(), self.verbs(), self.get_segment_masks(), false)
            .map(|rc| (rc.rect, rc.is_closed, rc.direction))
    }

    pub fn is_oval(&self) -> Option<SkRect> {
        self.path_data.as_oval().map(|info| info.bounds)
    }

    pub fn is_rrect(&self) -> Option<SkRRect> {
        self.path_data.as_rrect().map(|info| info.rrect)
    }

    pub fn get_oval_info(&self) -> Option<SkPathOvalInfo> {
        self.path_data.as_oval()
    }

    pub fn get_rrect_info(&self) -> Option<SkPathRRectInfo> {
        self.path_data.as_rrect()
    }

    pub fn raw(&self, resolve: bool) -> SkPathRaw<'_> {
        self.path_data.raw(self.fill_type, resolve)
    }

    pub fn contains(&self, x: f32, y: f32) -> bool {
        SkPathPriv::contains(&self.raw(false), SkPoint::make(x, y))
    }

    pub fn try_make_transform(&self, matrix: &SkMatrix) -> Option<SkPath> {
        self.path_data.make_transform(matrix).map(|pd| SkPath::from_data(pd, self.fill_type, self.is_volatile))
    }

    pub fn make_transform(&self, matrix: &SkMatrix) -> SkPath {
        if !self.is_finite() {
            return self.clone();
        }
        if let Some(p) = self.try_make_transform(matrix) {
            return p;
        }
        SkPath::from_data(Self::error_singleton(), self.fill_type, false)
    }

    pub fn make_offset(&self, dx: f32, dy: f32) -> SkPath {
        self.make_transform(&SkMatrix::translate(dx, dy))
    }

    pub fn iter(&self, force_close: bool) -> SkPathLegacyIter<'_> {
        SkPathLegacyIter::new(self, force_close)
    }
}

impl PartialEq for SkPath {
    fn eq(&self, other: &SkPath) -> bool {
        std::ptr::eq(self, other) || (self.fill_type == other.fill_type && *self.path_data == *other.path_data)
    }
}

/// `SkPath::Iter`.
pub struct SkPathLegacyIter<'a> {
    pts: &'a [SkPoint],
    p_index: usize,
    verbs: &'a [SkPathVerb],
    v_index: usize,
    conics: &'a [f32],
    // fConicWeights starts one behind
    c_index: isize,
    move_to: SkPoint,
    last_pt: SkPoint,
    force_close: bool,
    need_close: bool,
    close_line: bool,
}

impl<'a> SkPathLegacyIter<'a> {
    pub fn new(path: &'a SkPath, force_close: bool) -> SkPathLegacyIter<'a> {
        SkPathLegacyIter {
            pts: path.points(),
            p_index: 0,
            verbs: path.verbs(),
            v_index: 0,
            conics: path.conic_weights(),
            c_index: -1,
            move_to: SkPoint::make(0.0, 0.0),
            last_pt: SkPoint::make(0.0, 0.0),
            force_close,
            need_close: false,
            close_line: false,
        }
    }

    pub fn conic_weight(&self) -> f32 {
        self.conics[self.c_index as usize]
    }

    pub fn is_close_line(&self) -> bool {
        self.close_line
    }

    pub fn is_closed_contour(&self) -> bool {
        if self.verbs.is_empty() || self.v_index == self.verbs.len() {
            return false;
        }
        if self.force_close {
            return true;
        }
        let mut i = self.v_index;
        if SkPathVerb::Move == self.verbs[i] {
            i += 1;
        }
        while i < self.verbs.len() {
            let v = self.verbs[i];
            i += 1;
            if SkPathVerb::Move == v {
                break;
            }
            if SkPathVerb::Close == v {
                return true;
            }
        }
        false
    }

    fn auto_close(&mut self, pts: &mut [SkPoint; 4]) -> SkPathVerb {
        if self.last_pt != self.move_to {
            if self.last_pt.x.is_nan() || self.last_pt.y.is_nan() || self.move_to.x.is_nan() || self.move_to.y.is_nan() {
                return SkPathVerb::Close;
            }
            pts[0] = self.last_pt;
            pts[1] = self.move_to;
            self.last_pt = self.move_to;
            self.close_line = true;
            return SkPathVerb::Line;
        }
        pts[0] = self.move_to;
        SkPathVerb::Close
    }

    pub fn next(&mut self, pts: &mut [SkPoint; 4]) -> SkPathIterVerb {
        if self.v_index == self.verbs.len() {
            if self.need_close {
                if SkPathVerb::Line == self.auto_close(pts) {
                    return SkPathIterVerb::Line;
                }
                self.need_close = false;
                return SkPathIterVerb::Close;
            }
            return SkPathIterVerb::Done;
        }
        let mut verb = self.verbs[self.v_index];
        self.v_index += 1;
        let src = self.p_index;
        let mut new_src = src;
        match verb {
            SkPathVerb::Move => {
                if self.need_close {
                    self.v_index -= 1;
                    let v = self.auto_close(pts);
                    if v == SkPathVerb::Close {
                        self.need_close = false;
                    }
                    return v.into();
                }
                if self.v_index == self.verbs.len() {
                    return SkPathIterVerb::Done;
                }
                self.move_to = self.pts[src];
                pts[0] = self.pts[src];
                new_src += 1;
                self.last_pt = self.move_to;
                self.need_close = self.force_close;
            }
            SkPathVerb::Line => {
                pts[0] = self.last_pt;
                pts[1] = self.pts[src];
                self.last_pt = self.pts[src];
                self.close_line = false;
                new_src += 1;
            }
            SkPathVerb::Conic | SkPathVerb::Quad => {
                if verb == SkPathVerb::Conic {
                    self.c_index += 1;
                }
                pts[0] = self.last_pt;
                pts[1] = self.pts[src];
                pts[2] = self.pts[src + 1];
                self.last_pt = self.pts[src + 1];
                new_src += 2;
            }
            SkPathVerb::Cubic => {
                pts[0] = self.last_pt;
                pts[1] = self.pts[src];
                pts[2] = self.pts[src + 1];
                pts[3] = self.pts[src + 2];
                self.last_pt = self.pts[src + 2];
                new_src += 3;
            }
            SkPathVerb::Close => {
                verb = self.auto_close(pts);
                if verb == SkPathVerb::Line {
                    self.v_index -= 1;
                } else {
                    self.need_close = false;
                }
                self.last_pt = self.move_to;
            }
        }
        self.p_index = new_src;
        verb.into()
    }
}
