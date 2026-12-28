// flutter/display_list/geometry/dl_path.h, dl_path.cc, and the conversions
// they use from dl_geometry_conversions.h (ToSkRect, ToSkRRect,
// ToDlRoundRect). DlPath wraps the skia_path port of SkPath, as upstream
// wraps Skia's.
//
// Upstream's `std::shared_ptr<Data>` shares one SkPath and one render count
// between copies, and `WillRenderSkPath` flips the shared path's volatile
// flag through a const reference. Here the copies share an `Arc<Data>` whose
// count and flag are atomics, and `get_sk_path` hands out the (cheap,
// reference-counted) SkPath with the current flag.

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};

use impeller_geometry::path_source::{FillType, PathReceiver, PathSource};
use impeller_geometry::rounding_radii::RoundingRadii;
use impeller_geometry::size::Size;
use skia_path::core::sk_rrect::{K_LOWER_LEFT_CORNER, K_LOWER_RIGHT_CORNER, K_UPPER_LEFT_CORNER, K_UPPER_RIGHT_CORNER};
use skia_path::{SkPath, SkPathBuilder, SkPathDirection, SkPathFillType, SkPathIterVerb, SkPoint, SkRRect, SkRect, SkVector};

use crate::geometry::dl_geometry_types::*;
use crate::geometry::dl_path_builder::DlPathBuilder;

pub type DlPathFillType = FillType;

fn to_dl_fill_type(sk_type: SkPathFillType) -> DlPathFillType {
    match sk_type {
        SkPathFillType::EvenOdd => FillType::kOdd,
        SkPathFillType::Winding => FillType::kNonZero,
        SkPathFillType::InverseWinding | SkPathFillType::InverseEvenOdd => unreachable!("FML_UNREACHABLE"),
    }
}

pub(crate) fn to_sk_fill_type(dl_type: DlPathFillType) -> SkPathFillType {
    match dl_type {
        FillType::kOdd => SkPathFillType::EvenOdd,
        FillType::kNonZero => SkPathFillType::Winding,
    }
}

#[inline]
pub(crate) fn to_sk_rect(r: &DlRect) -> SkRect {
    SkRect::make_ltrb(r.get_left(), r.get_top(), r.get_right(), r.get_bottom())
}

#[inline]
pub(crate) fn to_dl_rect(r: &SkRect) -> DlRect {
    DlRect::make_ltrb(r.left, r.top, r.right, r.bottom)
}

#[inline]
pub(crate) fn to_sk_point(p: &DlPoint) -> SkPoint {
    SkPoint::make(p.x, p.y)
}

#[inline]
pub(crate) fn to_dl_point(p: &SkPoint) -> DlPoint {
    DlPoint { x: p.x, y: p.y }
}

/// `ToSkRRect`.
pub(crate) fn to_sk_rrect(round_rect: &DlRoundRect) -> SkRRect {
    let radii = round_rect.get_radii();
    let mut sk = [SkVector::default(); 4];
    sk[K_UPPER_LEFT_CORNER] = SkVector::make(radii.top_left.width, radii.top_left.height);
    sk[K_UPPER_RIGHT_CORNER] = SkVector::make(radii.top_right.width, radii.top_right.height);
    sk[K_LOWER_LEFT_CORNER] = SkVector::make(radii.bottom_left.width, radii.bottom_left.height);
    sk[K_LOWER_RIGHT_CORNER] = SkVector::make(radii.bottom_right.width, radii.bottom_right.height);
    SkRRect::make_rect_radii(&to_sk_rect(round_rect.get_bounds()), &sk)
}

/// `ToDlRoundRect`.
pub(crate) fn to_dl_round_rect(rrect: &SkRRect) -> DlRoundRect {
    let s = |v: SkVector| Size::new(v.x, v.y);
    DlRoundRect::make_rect_radii(
        &to_dl_rect(rrect.rect()),
        &RoundingRadii {
            top_left: s(rrect.radii(K_UPPER_LEFT_CORNER)),
            top_right: s(rrect.radii(K_UPPER_RIGHT_CORNER)),
            bottom_left: s(rrect.radii(K_LOWER_LEFT_CORNER)),
            bottom_right: s(rrect.radii(K_LOWER_RIGHT_CORNER)),
        },
    )
}

#[derive(Debug)]
struct Data {
    sk_path: SkPath,
    is_volatile: AtomicBool,
    render_count: AtomicU32,
}

impl Data {
    fn new(path: SkPath) -> Data {
        debug_assert!(!path.get_fill_type().is_inverse());
        let is_volatile = path.is_volatile();
        Data { sk_path: path, is_volatile: AtomicBool::new(is_volatile), render_count: AtomicU32::new(0) }
    }
}

#[derive(Clone, Debug)]
pub struct DlPath {
    data: Arc<Data>,
}

impl Default for DlPath {
    fn default() -> DlPath {
        DlPath::from_sk_path(SkPath::default())
    }
}

impl DlPath {
    pub const K_MAX_VOLATILE_USES: u32 = 2;

    /// `explicit DlPath(const SkPath&)`.
    pub fn from_sk_path(path: SkPath) -> DlPath {
        DlPath { data: Arc::new(Data::new(path)) }
    }

    pub fn make_rect(rect: &DlRect) -> DlPath {
        DlPath::from_sk_path(SkPath::rect(&to_sk_rect(rect)))
    }

    pub fn make_rect_ltrb(left: DlScalar, top: DlScalar, right: DlScalar, bottom: DlScalar) -> DlPath {
        DlPath::from_sk_path(SkPath::rect(&SkRect::make_ltrb(left, top, right, bottom)))
    }

    pub fn make_rect_xywh(x: DlScalar, y: DlScalar, width: DlScalar, height: DlScalar) -> DlPath {
        DlPath::from_sk_path(SkPath::rect(&SkRect::make_xywh(x, y, width, height)))
    }

    pub fn make_oval(bounds: &DlRect) -> DlPath {
        DlPath::from_sk_path(SkPath::oval(&to_sk_rect(bounds), SkPathDirection::CW))
    }

    pub fn make_oval_ltrb(left: DlScalar, top: DlScalar, right: DlScalar, bottom: DlScalar) -> DlPath {
        DlPath::from_sk_path(SkPath::oval(&SkRect::make_ltrb(left, top, right, bottom), SkPathDirection::CW))
    }

    pub fn make_circle(center: DlPoint, radius: DlScalar) -> DlPath {
        DlPath::from_sk_path(SkPath::circle(center.x, center.y, radius, SkPathDirection::CW))
    }

    pub fn make_round_rect(rrect: &DlRoundRect) -> DlPath {
        DlPath::from_sk_path(SkPath::rrect(&to_sk_rrect(rrect), SkPathDirection::CW))
    }

    pub fn make_round_rect_xy(rect: &DlRect, x_radius: DlScalar, y_radius: DlScalar, counter_clock_wise: bool) -> DlPath {
        DlPath::from_sk_path(SkPath::rrect_xy(
            &to_sk_rect(rect),
            x_radius,
            y_radius,
            if counter_clock_wise { SkPathDirection::CCW } else { SkPathDirection::CW },
        ))
    }

    pub fn make_round_superellipse(rse: &DlRoundSuperellipse) -> DlPath {
        DlPathBuilder::new().add_round_superellipse(rse).take_path()
    }

    pub fn make_line(a: DlPoint, b: DlPoint) -> DlPath {
        DlPath::from_sk_path(SkPath::line(to_sk_point(&a), to_sk_point(&b)))
    }

    pub fn make_poly(pts: &[DlPoint], close: bool, fill_type: DlPathFillType) -> DlPath {
        let sk: Vec<SkPoint> = pts.iter().map(to_sk_point).collect();
        DlPath::from_sk_path(SkPath::polygon(&sk, close, to_sk_fill_type(fill_type), false))
    }

    pub fn make_arc(bounds: &DlRect, start: DlDegrees, sweep: DlDegrees, use_center: bool) -> DlPath {
        let mut path = SkPathBuilder::new();
        if use_center {
            path.move_to(to_sk_point(&bounds.get_center()));
        }
        path.arc_to(&to_sk_rect(bounds), start.degrees, sweep.degrees, !use_center);
        if use_center {
            path.close();
        }
        DlPath::from_sk_path(path.detach())
    }

    /// `GetSkPath()`.
    pub fn get_sk_path(&self) -> SkPath {
        let mut p = self.data.sk_path.clone();
        p.set_is_volatile(self.data.is_volatile.load(Ordering::Relaxed));
        p
    }

    pub fn will_render_sk_path(&self) {
        let mut count = self.data.render_count.load(Ordering::Relaxed);
        if count <= Self::K_MAX_VOLATILE_USES {
            if count == Self::K_MAX_VOLATILE_USES {
                self.data.is_volatile.store(false, Ordering::Relaxed);
            }
            count += 1;
            self.data.render_count.store(count, Ordering::Relaxed);
        }
    }

    pub fn with_offset(&self, offset: DlPoint) -> DlPath {
        if offset.is_zero() {
            return self.clone();
        }
        if !offset.is_finite() {
            return DlPath::default();
        }
        DlPath::from_sk_path(self.get_sk_path().make_offset(offset.x, offset.y))
    }

    pub fn with_fill_type(&self, fill_type: DlPathFillType) -> DlPath {
        let sk_type = to_sk_fill_type(fill_type);
        if self.data.sk_path.get_fill_type() == sk_type {
            return self.clone();
        }
        let mut path = self.get_sk_path();
        path.set_fill_type(sk_type);
        DlPath::from_sk_path(path)
    }

    pub fn is_empty(&self) -> bool {
        self.data.sk_path.is_empty()
    }

    /// `IsRect(DlRect* rect, bool* is_closed)`.
    pub fn is_rect(&self, rect: Option<&mut DlRect>, is_closed: Option<&mut bool>) -> bool {
        match self.data.sk_path.is_rect() {
            Some((r, closed, _)) => {
                if let Some(out) = rect {
                    *out = to_dl_rect(&r);
                }
                if let Some(out) = is_closed {
                    *out = closed;
                }
                true
            }
            None => false,
        }
    }

    pub fn is_oval(&self, bounds: Option<&mut DlRect>) -> bool {
        match self.data.sk_path.is_oval() {
            Some(r) => {
                if let Some(out) = bounds {
                    *out = to_dl_rect(&r);
                }
                true
            }
            None => false,
        }
    }

    /// `IsLine(DlPoint* start, DlPoint* end)`.
    pub fn is_line(&self, start: &mut DlPoint, end: &mut DlPoint) -> bool {
        match self.data.sk_path.is_line() {
            Some(line) => {
                *start = to_dl_point(&line[0]);
                *end = to_dl_point(&line[1]);
                true
            }
            None => false,
        }
    }

    pub fn is_round_rect(&self, rrect: Option<&mut DlRoundRect>) -> bool {
        let found = self.data.sk_path.is_rrect();
        if let Some(out) = rrect {
            // Upstream converts its (default-constructed when not found) SkRRect.
            *out = to_dl_round_rect(&found.unwrap_or_default());
        }
        found.is_some()
    }

    pub fn contains(&self, point: DlPoint) -> bool {
        self.data.sk_path.contains(point.x, point.y)
    }

    pub fn is_volatile(&self) -> bool {
        self.data.is_volatile.load(Ordering::Relaxed)
    }

    /// `operator+`.
    pub fn concat(&self, other: &DlPath) -> DlPath {
        let mut path = SkPathBuilder::from_path(&self.get_sk_path());
        path.add_path(&other.get_sk_path());
        DlPath::from_sk_path(path.detach())
    }

    fn reduce_conic(receiver: &mut dyn PathReceiver, p1: &DlPoint, cp: &DlPoint, p2: &DlPoint, weight: DlScalar) {
        if p1 != cp {
            if cp != p2 {
                let scale = 1.0f32 / (1.0f32 + weight);
                let tp1 = *p1 * scale;
                let tcp = *cp * (weight * scale);
                let tp2 = *p2 * scale;
                let sub_cp1 = tp1 + tcp;
                let sub_cp2 = tcp + tp2;
                let sub_mid = (tp1 + tcp + tcp + tp2) * 0.5f32;
                receiver.quad_to(&sub_cp1, &sub_mid);
                receiver.quad_to(&sub_cp2, p2);
            } else {
                receiver.line_to(cp);
            }
        } else if cp != p2 {
            receiver.line_to(p2);
        }
    }
}

impl PartialEq for DlPath {
    /// `operator==`: compares the SkPaths (fill type and geometry).
    fn eq(&self, other: &DlPath) -> bool {
        self.data.sk_path == other.data.sk_path
    }
}

impl PathSource for DlPath {
    fn get_fill_type(&self) -> DlPathFillType {
        to_dl_fill_type(self.data.sk_path.get_fill_type())
    }

    fn get_bounds(&self) -> DlRect {
        to_dl_rect(self.data.sk_path.get_bounds())
    }

    fn is_convex(&self) -> bool {
        self.data.sk_path.is_convex()
    }

    fn dispatch(&self, receiver: &mut dyn PathReceiver) {
        let path = &self.data.sk_path;
        if path.is_empty() {
            return;
        }
        let mut iterator = path.iter(false);
        let mut points = [SkPoint::default(); 4];
        loop {
            let verb = iterator.next(&mut points);
            match verb {
                SkPathIterVerb::Move => {
                    let closed = iterator.is_closed_contour();
                    receiver.move_to(&to_dl_point(&points[0]), closed);
                }
                SkPathIterVerb::Line => receiver.line_to(&to_dl_point(&points[1])),
                SkPathIterVerb::Quad => receiver.quad_to(&to_dl_point(&points[1]), &to_dl_point(&points[2])),
                SkPathIterVerb::Conic => {
                    let w = iterator.conic_weight();
                    if !receiver.conic_to(&to_dl_point(&points[1]), &to_dl_point(&points[2]), w) {
                        DlPath::reduce_conic(
                            receiver,
                            &to_dl_point(&points[0]),
                            &to_dl_point(&points[1]),
                            &to_dl_point(&points[2]),
                            w,
                        );
                    }
                }
                SkPathIterVerb::Cubic => receiver.cubic_to(
                    &to_dl_point(&points[1]),
                    &to_dl_point(&points[2]),
                    &to_dl_point(&points[3]),
                ),
                SkPathIterVerb::Close => receiver.close(),
                SkPathIterVerb::Done => break,
            }
        }
    }
}

impl std::ops::Add for &DlPath {
    type Output = DlPath;
    fn add(self, other: &DlPath) -> DlPath {
        self.concat(other)
    }
}
