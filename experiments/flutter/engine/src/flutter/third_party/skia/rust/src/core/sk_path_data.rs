// skia src/core/SkPathData.h/.cpp: immutable path geometry with cached
// bounds, segment mask, lazily computed convexity and the oval/round-rect
// tag. Generation-ID listeners and unique IDs are not ported (nothing in
// the display list reads them).

use std::sync::atomic::{AtomicU8, Ordering};
use std::sync::{Arc, OnceLock};

use crate::core::sk_matrix::SkMatrix;
use crate::core::sk_path_priv::{SkPathPriv, SkPathRaw};
use crate::core::sk_path_raw_shapes::RawShape;
use crate::core::sk_path_types::*;
use crate::core::sk_point::SkPoint;
use crate::core::sk_rect::SkRect;
use crate::core::sk_rrect::SkRRect;
use crate::core::sk_scalar::sk_is_finite;

#[derive(Debug)]
pub struct SkPathData {
    pub(crate) points: Vec<SkPoint>,
    pub(crate) conics: Vec<f32>,
    pub(crate) verbs: Vec<SkPathVerb>,
    pub(crate) bounds: SkRect,
    convexity: AtomicU8,
    pub(crate) segment_mask: u8,
    pub(crate) is_a_type: SkPathIsAType,
    pub(crate) is_a: SkPathIsAData,
}

/// `SkPathRectInfo` / `SkPathOvalInfo` / `SkPathRRectInfo`.
#[derive(Clone, Copy, Debug)]
pub struct SkPathRectInfo {
    pub rect: SkRect,
    pub direction: SkPathDirection,
    pub start_index: u32,
}

#[derive(Clone, Copy, Debug)]
pub struct SkPathOvalInfo {
    pub bounds: SkRect,
    pub direction: SkPathDirection,
    pub start_index: u32,
}

#[derive(Clone, Copy, Debug)]
pub struct SkPathRRectInfo {
    pub rrect: SkRRect,
    pub direction: SkPathDirection,
    pub start_index: u32,
}

fn valid_path_data(pts: &[SkPoint], vbs: &[SkPathVerb], conics: &[f32]) -> bool {
    if vbs.is_empty() {
        return pts.is_empty() && conics.is_empty();
    }
    if vbs[0] != SkPathVerb::Move {
        return false;
    }
    let mut prev = SkPathVerb::Move;
    let mut point_count = 1usize;
    let mut conic_count = 0usize;
    for &curr in &vbs[1..] {
        if prev == SkPathVerb::Move && curr == SkPathVerb::Move {
            return false;
        }
        if prev == SkPathVerb::Close && curr != SkPathVerb::Move {
            return false;
        }
        point_count += curr.pts_in_verb();
        conic_count += (curr == SkPathVerb::Conic) as usize;
        prev = curr;
    }
    if pts.len() != point_count || conics.len() != conic_count {
        return false;
    }
    conics.iter().all(|&w| w >= 0.0 && sk_is_finite(&[w]))
}

impl SkPathData {
    fn alloc(pts: &[SkPoint], vbs: &[SkPathVerb], conics: &[f32]) -> SkPathData {
        SkPathData {
            points: pts.to_vec(),
            conics: conics.to_vec(),
            verbs: vbs.to_vec(),
            bounds: SkRect::make_empty(),
            convexity: AtomicU8::new(SkPathConvexity::Unknown as u8),
            segment_mask: 0,
            is_a_type: SkPathIsAType::General,
            is_a: SkPathIsAData::default(),
        }
    }

    fn finish_init(&mut self, bounds: Option<SkRect>, segment_mask: Option<u8>) -> bool {
        if self.points.is_empty() {
            self.bounds = SkRect::make_empty();
            self.segment_mask = 0;
            return true;
        }
        self.segment_mask = segment_mask.unwrap_or_else(|| SkPathPriv::compute_segment_mask(&self.verbs));
        match bounds {
            Some(b) => self.bounds = b.make_sorted(),
            None => match SkPathPriv::trimmed_bounds(&self.points, &self.verbs) {
                Some(r) => self.bounds = r,
                None => return false,
            },
        }
        true
    }

    pub(crate) fn make_no_check(
        pts: &[SkPoint],
        vbs: &[SkPathVerb],
        conics: &[f32],
        bounds: Option<SkRect>,
        segment_mask: Option<u8>,
    ) -> Option<SkPathData> {
        let mut path = Self::alloc(pts, vbs, conics);
        if path.finish_init(bounds, segment_mask) { Some(path) } else { None }
    }

    /// `SkPathData::Empty()`: a shared singleton.
    pub fn empty_singleton() -> Arc<SkPathData> {
        static EMPTY: OnceLock<Arc<SkPathData>> = OnceLock::new();
        EMPTY.get_or_init(|| Arc::new(Self::make_no_check(&[], &[], &[], None, None).unwrap())).clone()
    }

    pub fn make(pts: &[SkPoint], vbs: &[SkPathVerb], conics: &[f32]) -> Option<SkPathData> {
        if !valid_path_data(pts, vbs, conics) {
            return None;
        }
        Self::make_no_check(pts, vbs, conics, None, None)
    }

    /// `SkPathData::MakeTransform(raw, matrix)`. Returns `Err(())` for the
    /// nullptr result, `Ok(None)` for `Empty()`.
    pub fn make_transform_raw(src: &SkPathRaw, mx: &SkMatrix) -> Result<Option<SkPathData>, ()> {
        if src.empty() {
            return Ok(None);
        }
        if mx.has_perspective() {
            unimplemented!("SkPathData::MakeTransform with perspective is outside the ported subset");
        }
        let mut result = Self::alloc(src.points, src.verbs, src.conics);
        mx.map_points(&mut result.points, src.points);
        let mut transformed_bounds = None;
        if mx.rect_stays_rect() {
            let b = mx.map_rect(&src.bounds);
            if !b.is_finite() {
                return Err(());
            }
            transformed_bounds = Some(b);
        }
        if !result.finish_init(transformed_bounds, Some(src.segment_mask)) {
            return Err(());
        }
        result.set_convexity(SkPathPriv::transform_convexity(mx, src.points, src.convexity));
        Ok(Some(result))
    }

    pub fn rect(r: &SkRect, dir: SkPathDirection, index: u32) -> Option<SkPathData> {
        if !r.is_finite() {
            return None;
        }
        let raw = RawShape::rect(r, dir, index);
        Self::make_no_check(&raw.points, raw.verbs, raw.conics, Some(raw.bounds), Some(raw.segment_mask))
    }

    pub fn oval(r: &SkRect, dir: SkPathDirection, index: u32) -> Option<SkPathData> {
        if !r.is_finite() {
            return None;
        }
        let raw = RawShape::oval(r, dir, index);
        let mut path =
            Self::make_no_check(&raw.points, raw.verbs, raw.conics, Some(raw.bounds), Some(raw.segment_mask))?;
        path.setup_is_a(SkPathIsAType::Oval, dir, index);
        Some(path)
    }

    pub fn rrect(r: &SkRRect, dir: SkPathDirection, index: u32) -> Option<SkPathData> {
        if !r.is_valid() {
            return None;
        }
        let raw = RawShape::rrect(r, dir, index);
        let mut path = Self::make(&raw.points, raw.verbs, raw.conics)?;
        path.setup_is_a(SkPathIsAType::RRect, dir, index);
        Some(path)
    }

    /// `SkPathData::Polygon`. `Ok(None)` stands for `Empty()`.
    pub fn polygon(pts: &[SkPoint], is_closed: bool) -> Result<Option<SkPathData>, ()> {
        if pts.is_empty() || (pts.len() == 1 && !is_closed) {
            return Ok(None);
        }
        let mut verbs = vec![SkPathVerb::Line; pts.len() + is_closed as usize];
        verbs[0] = SkPathVerb::Move;
        if is_closed {
            *verbs.last_mut().unwrap() = SkPathVerb::Close;
        }
        let mut path = Self::alloc(pts, &verbs, &[]);
        if path.finish_init(None, Some(K_LINE_SEGMENT_MASK)) { Ok(Some(path)) } else { Err(()) }
    }

    pub(crate) fn setup_is_a(&mut self, t: SkPathIsAType, dir: SkPathDirection, index: u32) {
        self.set_convexity(SkPathConvexity::from_direction(dir));
        self.is_a_type = t;
        self.is_a = SkPathIsAData { direction: dir, start_index: index as u8 };
    }

    pub fn points(&self) -> &[SkPoint] {
        &self.points
    }
    pub fn verbs(&self) -> &[SkPathVerb] {
        &self.verbs
    }
    pub fn conics(&self) -> &[f32] {
        &self.conics
    }
    pub fn bounds(&self) -> &SkRect {
        &self.bounds
    }
    pub fn segment_mask(&self) -> u8 {
        self.segment_mask
    }
    pub fn empty(&self) -> bool {
        self.verbs.is_empty()
    }

    pub fn get_convexity_or_unknown(&self) -> SkPathConvexity {
        SkPathConvexity::from_u8(self.convexity.load(Ordering::Relaxed))
    }

    pub fn set_convexity(&self, c: SkPathConvexity) {
        self.convexity.store(c as u8, Ordering::Relaxed);
    }

    pub fn get_resolved_convexity(&self) -> SkPathConvexity {
        let mut c = self.get_convexity_or_unknown();
        if c == SkPathConvexity::Unknown {
            c = SkPathPriv::compute_convexity(&self.points, &self.verbs, &self.conics);
            self.set_convexity(c);
        }
        c
    }

    pub fn is_convex(&self) -> bool {
        self.get_resolved_convexity().is_convex()
    }

    pub fn raw(&self, ft: SkPathFillType, resolve: bool) -> SkPathRaw<'_> {
        SkPathRaw {
            points: &self.points,
            verbs: &self.verbs,
            conics: &self.conics,
            bounds: self.bounds,
            fill_type: ft,
            convexity: if resolve { self.get_resolved_convexity() } else { self.get_convexity_or_unknown() },
            segment_mask: self.segment_mask,
        }
    }

    pub fn as_line(&self) -> Option<[SkPoint; 2]> {
        if self.points.len() == 2 && self.verbs.len() == 2 && self.conics.is_empty() && self.verbs[1] == SkPathVerb::Line {
            return Some([self.points[0], self.points[1]]);
        }
        None
    }

    pub fn as_oval(&self) -> Option<SkPathOvalInfo> {
        if self.is_a_type == SkPathIsAType::Oval {
            return Some(SkPathOvalInfo {
                bounds: self.bounds,
                direction: self.is_a.direction,
                start_index: self.is_a.start_index as u32,
            });
        }
        None
    }

    pub fn as_rrect(&self) -> Option<SkPathRRectInfo> {
        if self.is_a_type == SkPathIsAType::RRect {
            return Some(SkPathRRectInfo {
                rrect: SkPathPriv::deduce_rrect_from_contour(&self.bounds, &self.points, &self.verbs),
                direction: self.is_a.direction,
                start_index: self.is_a.start_index as u32,
            });
        }
        None
    }

    pub fn contains(&self, p: SkPoint, ft: SkPathFillType) -> bool {
        SkPathPriv::contains(&self.raw(ft, false), p)
    }

    /// `makeTransform`: `Err(())` is upstream's nullptr; `Ok(None)` means
    /// "a ref to this same data" (identity) or `Empty()` (an empty source).
    pub fn make_transform(self: &Arc<Self>, mx: &SkMatrix) -> Option<Arc<SkPathData>> {
        if mx.is_identity() {
            return Some(self.clone());
        }
        let result = match Self::make_transform_raw(&self.raw(SkPathFillType::Winding, false), mx) {
            Err(()) => return None,
            Ok(None) => return Some(Self::empty_singleton()),
            Ok(Some(r)) => r,
        };
        let mut result = result;
        if self.is_a_type == SkPathIsAType::General {
            return Some(Arc::new(result));
        }
        let can_maintain =
            mx.rect_stays_rect() && SkPathPriv::is_axis_aligned(&self.points) && !result.bounds.is_empty();
        if !can_maintain {
            return Some(Arc::new(result));
        }
        let (dir, start) = SkPathPriv::transform_dir_and_start(
            mx,
            self.is_a_type == SkPathIsAType::RRect,
            self.is_a.direction,
            self.is_a.start_index as u32,
        );
        result.setup_is_a(self.is_a_type, dir, start);
        Some(Arc::new(result))
    }
}

impl PartialEq for SkPathData {
    fn eq(&self, other: &SkPathData) -> bool {
        std::ptr::eq(self, other)
            || (self.points == other.points && self.conics == other.conics && self.verbs == other.verbs)
    }
}
