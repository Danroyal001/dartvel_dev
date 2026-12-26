// skia include/core/SkPoint.h, src/core/SkPoint.cpp, src/core/SkPointPriv.h
// (the parts SkPath uses).

use std::ops::{Add, AddAssign, Neg, Sub};

use crate::core::sk_scalar::*;

/// `SkPoint` (and `SkVector`, the same type upstream). `==` is float
/// equality per coordinate, so -0 equals +0 and NaN equals nothing.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct SkPoint {
    pub x: f32,
    pub y: f32,
}

pub type SkVector = SkPoint;

impl SkPoint {
    #[inline]
    pub const fn make(x: f32, y: f32) -> SkPoint {
        SkPoint { x, y }
    }

    #[inline]
    pub fn set(&mut self, x: f32, y: f32) {
        self.x = x;
        self.y = y;
    }

    #[inline]
    pub fn is_finite(&self) -> bool {
        sk_is_finite(&[self.x, self.y])
    }

    #[inline]
    pub fn is_zero(&self) -> bool {
        (0.0 == self.x) & (0.0 == self.y)
    }

    #[inline]
    pub fn equals(&self, x: f32, y: f32) -> bool {
        self.x == x && self.y == y
    }

    #[inline]
    pub fn dot_product(a: &SkVector, b: &SkVector) -> f32 {
        a.x * b.x + a.y * b.y
    }

    #[inline]
    pub fn cross_product(a: &SkVector, b: &SkVector) -> f32 {
        a.x * b.y - a.y * b.x
    }

    #[inline]
    pub fn dot(&self, v: &SkVector) -> f32 {
        Self::dot_product(self, v)
    }

    #[inline]
    pub fn cross(&self, v: &SkVector) -> f32 {
        Self::cross_product(self, v)
    }

    /// `SkPoint::setLength(float)`: `set_point_length<false>` in double.
    pub fn set_length(&mut self, length: f32) -> bool {
        let (mut x, mut y) = (self.x, self.y);
        let xx = x as f64;
        let yy = y as f64;
        let dmag = (xx * xx + yy * yy).sqrt();
        let dscale = length as f64 / dmag;
        x = (x as f64 * dscale) as f32;
        y = (y as f64 * dscale) as f32;
        if !sk_is_finite(&[x, y]) || (x == 0.0 && y == 0.0) {
            self.set(0.0, 0.0);
            return false;
        }
        self.set(x, y);
        true
    }
}

impl Add for SkPoint {
    type Output = SkPoint;
    #[inline]
    fn add(self, o: SkPoint) -> SkPoint {
        SkPoint { x: self.x + o.x, y: self.y + o.y }
    }
}

impl AddAssign for SkPoint {
    #[inline]
    fn add_assign(&mut self, o: SkPoint) {
        self.x += o.x;
        self.y += o.y;
    }
}

impl Sub for SkPoint {
    type Output = SkPoint;
    #[inline]
    fn sub(self, o: SkPoint) -> SkPoint {
        SkPoint { x: self.x - o.x, y: self.y - o.y }
    }
}

impl Neg for SkPoint {
    type Output = SkPoint;
    #[inline]
    fn neg(self) -> SkPoint {
        SkPoint { x: -self.x, y: -self.y }
    }
}

/// `SkPointPriv`.
pub struct SkPointPriv;

impl SkPointPriv {
    #[inline]
    pub fn can_normalize(dx: f32, dy: f32) -> bool {
        sk_is_finite(&[dx, dy]) && (dx != 0.0 || dy != 0.0)
    }

    #[inline]
    pub fn equals_within_tolerance(p1: &SkPoint, p2: &SkPoint) -> bool {
        !Self::can_normalize(p1.x - p2.x, p1.y - p2.y)
    }

    #[inline]
    pub fn length_sqd(pt: &SkPoint) -> f32 {
        SkPoint::dot_product(pt, pt)
    }
}
