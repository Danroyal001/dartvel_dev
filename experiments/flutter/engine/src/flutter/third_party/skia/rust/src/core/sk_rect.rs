// skia include/core/SkRect.h, src/core/SkRect.cpp (the parts SkPath uses).

use crate::core::sk_point::SkPoint;
use crate::core::sk_scalar::*;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct SkRect {
    pub left: f32,
    pub top: f32,
    pub right: f32,
    pub bottom: f32,
}

impl SkRect {
    #[inline]
    pub const fn make_empty() -> SkRect {
        SkRect { left: 0.0, top: 0.0, right: 0.0, bottom: 0.0 }
    }

    #[inline]
    pub const fn make_ltrb(left: f32, top: f32, right: f32, bottom: f32) -> SkRect {
        SkRect { left, top, right, bottom }
    }

    #[inline]
    pub fn make_xywh(x: f32, y: f32, w: f32, h: f32) -> SkRect {
        SkRect { left: x, top: y, right: x + w, bottom: y + h }
    }

    #[inline]
    pub fn set_ltrb(&mut self, left: f32, top: f32, right: f32, bottom: f32) {
        *self = SkRect { left, top, right, bottom };
    }

    /// `set(const SkPoint& p0, const SkPoint& p1)`.
    #[inline]
    pub fn set_points(&mut self, p0: SkPoint, p1: SkPoint) {
        self.left = std_min(p0.x, p1.x);
        self.right = std_max(p0.x, p1.x);
        self.top = std_min(p0.y, p1.y);
        self.bottom = std_max(p0.y, p1.y);
    }

    #[inline]
    pub fn is_empty(&self) -> bool {
        !(self.left < self.right && self.top < self.bottom)
    }

    #[inline]
    pub fn is_sorted(&self) -> bool {
        self.left <= self.right && self.top <= self.bottom
    }

    #[inline]
    pub fn is_finite(&self) -> bool {
        sk_is_finite(&[self.left, self.top, self.right, self.bottom])
    }

    #[inline]
    pub fn width(&self) -> f32 {
        self.right - self.left
    }

    #[inline]
    pub fn height(&self) -> f32 {
        self.bottom - self.top
    }

    #[inline]
    pub fn center_x(&self) -> f32 {
        sk_float_midpoint(self.left, self.right)
    }

    #[inline]
    pub fn center_y(&self) -> f32 {
        sk_float_midpoint(self.top, self.bottom)
    }

    #[inline]
    pub fn make_sorted(&self) -> SkRect {
        SkRect::make_ltrb(
            std_min(self.left, self.right),
            std_min(self.top, self.bottom),
            std_max(self.left, self.right),
            std_max(self.top, self.bottom),
        )
    }

    /// `SkRect::Bounds`: the 64-bit variant (`std::fminf`/`fmaxf`, and a
    /// product that turns NaN when any coordinate is infinite or NaN).
    pub fn bounds(points: &[SkPoint]) -> Option<SkRect> {
        if points.is_empty() {
            return Some(SkRect::make_empty());
        }
        let (mut l, mut t, mut r, mut b) = (points[0].x, points[0].y, points[0].x, points[0].y);
        let (mut nx, mut ny) = (0.0f32, 0.0f32);
        for p in points {
            l = fminf(p.x, l);
            t = fminf(p.y, t);
            r = fmaxf(p.x, r);
            b = fmaxf(p.y, b);
            nx *= p.x;
            ny *= p.y;
        }
        if nx == 0.0 && ny == 0.0 {
            return Some(SkRect::make_ltrb(l, t, r, b));
        }
        None
    }
}

/// `SkRectPriv::HalfWidth` / `HalfHeight`.
pub struct SkRectPriv;

impl SkRectPriv {
    #[inline]
    pub fn half_width(r: &SkRect) -> f32 {
        sk_float_midpoint(-r.left, r.right)
    }

    #[inline]
    pub fn half_height(r: &SkRect) -> f32 {
        sk_float_midpoint(-r.top, r.bottom)
    }
}

/// `std::fminf` as glibc computes it: the first argument on ties, so
/// `fminf(+0, -0)` is +0, and the other argument when one is NaN. Rust's
/// `f32::min` leaves the sign of a zero tie unspecified.
#[inline]
pub fn fminf(x: f32, y: f32) -> f32 {
    if x <= y {
        x
    } else if x > y {
        y
    } else if y.is_nan() {
        x
    } else {
        y
    }
}

/// `std::fmaxf` as glibc computes it (see `fminf`).
#[inline]
pub fn fmaxf(x: f32, y: f32) -> f32 {
    if x >= y {
        x
    } else if x < y {
        y
    } else if y.is_nan() {
        x
    } else {
        y
    }
}
