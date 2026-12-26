// skia src/core/SkPathRawShapes.h/.cpp and src/core/SkPathMakers.h: the
// point sequences of rect, oval and round-rect contours.

use crate::core::sk_path_priv::SkPathRaw;
use crate::core::sk_path_types::*;
use crate::core::sk_point::SkPoint;
use crate::core::sk_rect::SkRect;
use crate::core::sk_rrect::*;
use crate::core::sk_scalar::SK_SCALAR_ROOT2_OVER2;

const RECT_VERBS: [SkPathVerb; 5] =
    [SkPathVerb::Move, SkPathVerb::Line, SkPathVerb::Line, SkPathVerb::Line, SkPathVerb::Close];
const OVAL_VERBS: [SkPathVerb; 6] = [
    SkPathVerb::Move,
    SkPathVerb::Conic,
    SkPathVerb::Conic,
    SkPathVerb::Conic,
    SkPathVerb::Conic,
    SkPathVerb::Close,
];
const RRECT_VERBS_LINE_START: [SkPathVerb; 10] = [
    SkPathVerb::Move,
    SkPathVerb::Line,
    SkPathVerb::Conic,
    SkPathVerb::Line,
    SkPathVerb::Conic,
    SkPathVerb::Line,
    SkPathVerb::Conic,
    SkPathVerb::Line,
    SkPathVerb::Conic,
    SkPathVerb::Close,
];
const RRECT_VERBS_CONIC_START: [SkPathVerb; 9] = [
    SkPathVerb::Move,
    SkPathVerb::Conic,
    SkPathVerb::Line,
    SkPathVerb::Conic,
    SkPathVerb::Line,
    SkPathVerb::Conic,
    SkPathVerb::Line,
    SkPathVerb::Conic,
    SkPathVerb::Close,
];
const FOUR_QUARTER_CIRCLE_CONICS: [f32; 4] =
    [SK_SCALAR_ROOT2_OVER2, SK_SCALAR_ROOT2_OVER2, SK_SCALAR_ROOT2_OVER2, SK_SCALAR_ROOT2_OVER2];

/// `SkPath_PointIterator<N>`.
struct PointIterator<const N: usize> {
    pts: [SkPoint; N],
    current: usize,
    advance: usize,
}

impl<const N: usize> PointIterator<N> {
    fn new(pts: [SkPoint; N], dir: SkPathDirection, start_index: u32) -> Self {
        PointIterator { pts, current: start_index as usize % N, advance: if dir == SkPathDirection::CW { 1 } else { N - 1 } }
    }
    fn current(&self) -> SkPoint {
        self.pts[self.current]
    }
    fn next(&mut self) -> SkPoint {
        self.current = (self.current + self.advance) % N;
        self.current()
    }
}

fn rect_iter(r: &SkRect, dir: SkPathDirection, start: u32) -> PointIterator<4> {
    PointIterator::new(
        [
            SkPoint::make(r.left, r.top),
            SkPoint::make(r.right, r.top),
            SkPoint::make(r.right, r.bottom),
            SkPoint::make(r.left, r.bottom),
        ],
        dir,
        start,
    )
}

fn oval_iter(r: &SkRect, dir: SkPathDirection, start: u32) -> PointIterator<4> {
    let cx = r.center_x();
    let cy = r.center_y();
    PointIterator::new(
        [SkPoint::make(cx, r.top), SkPoint::make(r.right, cy), SkPoint::make(cx, r.bottom), SkPoint::make(r.left, cy)],
        dir,
        start,
    )
}

fn rrect_iter(rr: &SkRRect, dir: SkPathDirection, start: u32) -> PointIterator<8> {
    let b = rr.get_bounds();
    let (l, t, r, bo) = (b.left, b.top, b.right, b.bottom);
    PointIterator::new(
        [
            SkPoint::make(l + rr.radii(K_UPPER_LEFT_CORNER).x, t),
            SkPoint::make(r - rr.radii(K_UPPER_RIGHT_CORNER).x, t),
            SkPoint::make(r, t + rr.radii(K_UPPER_RIGHT_CORNER).y),
            SkPoint::make(r, bo - rr.radii(K_LOWER_RIGHT_CORNER).y),
            SkPoint::make(r - rr.radii(K_LOWER_RIGHT_CORNER).x, bo),
            SkPoint::make(l + rr.radii(K_LOWER_LEFT_CORNER).x, bo),
            SkPoint::make(l, bo - rr.radii(K_LOWER_LEFT_CORNER).y),
            SkPoint::make(l, t + rr.radii(K_UPPER_LEFT_CORNER).y),
        ],
        dir,
        start,
    )
}

/// An owned `SkPathRawShapes::*`.
#[derive(Clone, Debug)]
pub struct RawShape {
    pub points: Vec<SkPoint>,
    pub verbs: &'static [SkPathVerb],
    pub conics: &'static [f32],
    pub bounds: SkRect,
    pub convexity: SkPathConvexity,
    pub segment_mask: u8,
}

impl RawShape {
    pub fn raw(&self) -> SkPathRaw<'_> {
        SkPathRaw {
            points: &self.points,
            verbs: self.verbs,
            conics: self.conics,
            bounds: self.bounds,
            fill_type: SkPathFillType::Winding,
            convexity: self.convexity,
            segment_mask: self.segment_mask,
        }
    }

    pub fn rect(r: &SkRect, dir: SkPathDirection, index: u32) -> RawShape {
        let mut it = rect_iter(r, dir, index);
        let p0 = it.current();
        let p1 = it.next();
        let p2 = it.next();
        let p3 = it.next();
        RawShape {
            points: vec![p0, p1, p2, p3],
            verbs: &RECT_VERBS,
            conics: &[],
            bounds: *r,
            convexity: SkPathConvexity::from_direction(dir),
            segment_mask: K_LINE_SEGMENT_MASK,
        }
    }

    pub fn oval(r: &SkRect, dir: SkPathDirection, index: u32) -> RawShape {
        let mut oi = oval_iter(r, dir, index);
        let mut ri = rect_iter(r, dir, index + if dir == SkPathDirection::CW { 0 } else { 1 });
        let mut pts = vec![SkPoint::default(); 9];
        pts[0] = oi.current();
        for i in 0..4 {
            pts[i * 2 + 1] = ri.next();
            pts[i * 2 + 2] = oi.next();
        }
        RawShape {
            points: pts,
            verbs: &OVAL_VERBS,
            conics: &FOUR_QUARTER_CIRCLE_CONICS,
            bounds: *r,
            convexity: SkPathConvexity::from_direction(dir),
            segment_mask: K_CONIC_SEGMENT_MASK,
        }
    }

    fn rrect_proper(rrect: &SkRRect, dir: SkPathDirection, index: u32) -> RawShape {
        let starts_with_conic = (index & 1 != 0) == (dir == SkPathDirection::CW);
        let npoints = 13 - starts_with_conic as usize;
        let bounds = *rrect.get_bounds();
        let mut ri = rrect_iter(rrect, dir, index);
        let rect_start_index = index / 2 + if dir == SkPathDirection::CW { 0 } else { 1 };
        let mut ci = rect_iter(&bounds, dir, rect_start_index);
        let mut s = vec![SkPoint::default(); 13];
        s[0] = ri.current();
        if starts_with_conic {
            for i in 0..3 {
                s[i * 3 + 1] = ci.next();
                s[i * 3 + 2] = ri.next();
                s[i * 3 + 3] = ri.next();
            }
            s[10] = ci.next();
            s[11] = ri.next();
        } else {
            for i in 0..4 {
                s[i * 3 + 1] = ri.next();
                s[i * 3 + 2] = ci.next();
                s[i * 3 + 3] = ri.next();
            }
        }
        s.truncate(npoints);
        RawShape {
            points: s,
            verbs: if starts_with_conic { &RRECT_VERBS_CONIC_START } else { &RRECT_VERBS_LINE_START },
            conics: &FOUR_QUARTER_CIRCLE_CONICS,
            bounds,
            convexity: SkPathConvexity::from_direction(dir),
            segment_mask: K_LINE_SEGMENT_MASK | K_CONIC_SEGMENT_MASK,
        }
    }

    pub fn rrect(rrect: &SkRRect, dir: SkPathDirection, index: u32) -> RawShape {
        let bounds = *rrect.get_bounds();
        if rrect.is_rect() || rrect.is_empty() {
            RawShape::rect(&bounds, dir, (index + 1) / 2)
        } else if rrect.is_oval() {
            RawShape::oval(&bounds, dir, index / 2)
        } else {
            RawShape::rrect_proper(rrect, dir, index)
        }
    }
}
