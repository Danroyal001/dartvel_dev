// skia include/core/SkRRect.h, src/core/SkRRect.cpp, src/core/SkScaleToSides.h:
// construction, classification and validity (what SkPath and the display
// list's conversions use). Containment, transforms, insets and
// serialization are not ported.

use crate::core::sk_point::SkVector;
use crate::core::sk_rect::{SkRect, SkRectPriv};
use crate::core::sk_scalar::*;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
#[repr(i32)]
pub enum SkRRectType {
    Empty,
    Rect,
    Oval,
    Simple,
    NinePatch,
    Complex,
}

pub const K_UPPER_LEFT_CORNER: usize = 0;
pub const K_UPPER_RIGHT_CORNER: usize = 1;
pub const K_LOWER_RIGHT_CORNER: usize = 2;
pub const K_LOWER_LEFT_CORNER: usize = 3;

#[derive(Clone, Copy, Debug)]
pub struct SkRRect {
    rect: SkRect,
    radii: [SkVector; 4],
    rrect_type: SkRRectType,
}

impl Default for SkRRect {
    fn default() -> SkRRect {
        SkRRect { rect: SkRect::make_empty(), radii: [SkVector::default(); 4], rrect_type: SkRRectType::Empty }
    }
}

fn clamp_to_zero(radii: &mut [SkVector; 4]) -> bool {
    let mut all_corners_square = true;
    for r in radii.iter_mut() {
        if r.x <= 0.0 || r.y <= 0.0 {
            r.x = 0.0;
            r.y = 0.0;
        } else {
            all_corners_square = false;
        }
    }
    all_corners_square
}

fn radii_are_nine_patch(radii: &[SkVector; 4]) -> bool {
    radii[K_UPPER_LEFT_CORNER].x == radii[K_LOWER_LEFT_CORNER].x
        && radii[K_UPPER_LEFT_CORNER].y == radii[K_UPPER_RIGHT_CORNER].y
        && radii[K_UPPER_RIGHT_CORNER].x == radii[K_LOWER_RIGHT_CORNER].x
        && radii[K_LOWER_LEFT_CORNER].y == radii[K_LOWER_RIGHT_CORNER].y
}

fn compute_min_scale(rad1: f64, rad2: f64, limit: f64, cur_min: f64) -> f64 {
    if (rad1 + rad2) > limit {
        // std::min(curMin, limit / (rad1 + rad2))
        let v = limit / (rad1 + rad2);
        return if v < cur_min { v } else { cur_min };
    }
    cur_min
}

fn flush_to_zero(a: &mut f32, b: &mut f32) {
    if *a + *b == *a {
        *b = 0.0;
    } else if *a + *b == *b {
        *a = 0.0;
    }
}

/// `SkScaleToSides::AdjustRadii`.
fn adjust_radii(limit: f64, scale: f64, a: &mut f32, b: &mut f32) {
    *a = (*a as f64 * scale) as f32;
    *b = (*b as f64 * scale) as f32;
    if (*a + *b) as f64 > limit {
        let a_is_min = !(*a > *b);
        let new_min_radius = if a_is_min { *a } else { *b };
        let mut new_max_radius = (limit - new_min_radius as f64) as f32;
        while (new_max_radius + new_min_radius) as f64 > limit {
            new_max_radius = nextafterf_toward_zero(new_max_radius);
        }
        if a_is_min {
            *b = new_max_radius;
        } else {
            *a = new_max_radius;
        }
    }
}

fn are_radii_predicates_valid(radius_from_min: f32, radius_from_max: f32, min_coord: f32, max_coord: f32) -> bool {
    if min_coord > max_coord || radius_from_min < 0.0 || radius_from_max < 0.0 {
        return false;
    }
    let limit = max_coord - min_coord;
    let sum = radius_from_min + radius_from_max;
    let pt_from_min = min_coord + radius_from_min;
    let pt_from_max = max_coord - radius_from_max;
    let sum_valid = sum <= limit || sk_scalar_nearly_equal(sum, limit) || sk_float_almost_equals_ulps4(sum, limit);
    let pts_valid = pt_from_min <= pt_from_max
        || sk_scalar_nearly_equal(pt_from_min, pt_from_max)
        || sk_float_almost_equals_ulps4(pt_from_min, pt_from_max);
    if !sum_valid || !pts_valid {
        return false;
    }
    min_coord <= pt_from_max && pt_from_min <= max_coord
}

/// `SkRRectPriv::AreRectAndRadiiValid`.
pub fn are_rect_and_radii_valid(rect: &SkRect, radii: &[SkVector; 4]) -> bool {
    if !rect.is_finite() || !rect.is_sorted() {
        return false;
    }
    are_radii_predicates_valid(radii[K_UPPER_LEFT_CORNER].x, radii[K_UPPER_RIGHT_CORNER].x, rect.left, rect.right)
        && are_radii_predicates_valid(radii[K_LOWER_LEFT_CORNER].x, radii[K_LOWER_RIGHT_CORNER].x, rect.left, rect.right)
        && are_radii_predicates_valid(radii[K_UPPER_LEFT_CORNER].y, radii[K_LOWER_LEFT_CORNER].y, rect.top, rect.bottom)
        && are_radii_predicates_valid(radii[K_UPPER_RIGHT_CORNER].y, radii[K_LOWER_RIGHT_CORNER].y, rect.top, rect.bottom)
}

impl SkRRect {
    pub fn make_empty() -> SkRRect {
        SkRRect::default()
    }

    pub fn make_rect(r: &SkRect) -> SkRRect {
        let mut rr = SkRRect::default();
        rr.set_rect(r);
        rr
    }

    pub fn make_oval(oval: &SkRect) -> SkRRect {
        let mut rr = SkRRect::default();
        rr.set_oval(oval);
        rr
    }

    pub fn make_rect_xy(rect: &SkRect, x_rad: f32, y_rad: f32) -> SkRRect {
        let mut rr = SkRRect::default();
        rr.set_rect_xy(rect, x_rad, y_rad);
        rr
    }

    pub fn make_rect_radii(rect: &SkRect, radii: &[SkVector; 4]) -> SkRRect {
        let mut rr = SkRRect::default();
        rr.set_rect_radii(rect, radii);
        rr
    }

    #[inline]
    pub fn get_type(&self) -> SkRRectType {
        self.rrect_type
    }
    #[inline]
    pub fn is_empty(&self) -> bool {
        self.rrect_type == SkRRectType::Empty
    }
    #[inline]
    pub fn is_rect(&self) -> bool {
        self.rrect_type == SkRRectType::Rect
    }
    #[inline]
    pub fn is_oval(&self) -> bool {
        self.rrect_type == SkRRectType::Oval
    }
    #[inline]
    pub fn rect(&self) -> &SkRect {
        &self.rect
    }
    #[inline]
    pub fn get_bounds(&self) -> &SkRect {
        &self.rect
    }
    #[inline]
    pub fn radii(&self, corner: usize) -> SkVector {
        self.radii[corner]
    }
    #[inline]
    pub fn radii_array(&self) -> &[SkVector; 4] {
        &self.radii
    }

    fn initialize_rect(&mut self, rect: &SkRect) -> bool {
        if !rect.is_finite() {
            *self = SkRRect::default();
            return false;
        }
        self.rect = rect.make_sorted();
        if self.rect.is_empty() {
            self.radii = [SkVector::default(); 4];
            self.rrect_type = SkRRectType::Empty;
            return false;
        }
        true
    }

    pub fn set_rect(&mut self, rect: &SkRect) {
        if !self.initialize_rect(rect) {
            return;
        }
        self.radii = [SkVector::default(); 4];
        self.rrect_type = SkRRectType::Rect;
    }

    pub fn set_oval(&mut self, oval: &SkRect) {
        if !self.initialize_rect(oval) {
            return;
        }
        let x_rad = SkRectPriv::half_width(&self.rect);
        let y_rad = SkRectPriv::half_height(&self.rect);
        if x_rad == 0.0 || y_rad == 0.0 {
            self.radii = [SkVector::default(); 4];
            self.rrect_type = SkRRectType::Rect;
        } else {
            for r in self.radii.iter_mut() {
                r.set(x_rad, y_rad);
            }
            self.rrect_type = SkRRectType::Oval;
        }
    }

    pub fn set_rect_xy(&mut self, rect: &SkRect, mut x_rad: f32, mut y_rad: f32) {
        if !self.initialize_rect(rect) {
            return;
        }
        if !sk_is_finite(&[x_rad, y_rad]) {
            x_rad = 0.0;
            y_rad = 0.0;
        }
        if self.rect.width() < x_rad + x_rad || self.rect.height() < y_rad + y_rad {
            let scale = std_min(self.rect.width() / (x_rad + x_rad), self.rect.height() / (y_rad + y_rad));
            x_rad *= scale;
            y_rad *= scale;
        }
        if x_rad <= 0.0 || y_rad <= 0.0 {
            self.set_rect(rect);
            return;
        }
        for r in self.radii.iter_mut() {
            r.set(x_rad, y_rad);
        }
        self.rrect_type = SkRRectType::Simple;
        if x_rad >= (self.rect.width() / 2.0) && y_rad >= (self.rect.height() / 2.0) {
            self.rrect_type = SkRRectType::Oval;
            let x_rad = SkRectPriv::half_width(&self.rect);
            let y_rad = SkRectPriv::half_height(&self.rect);
            for r in self.radii.iter_mut() {
                r.set(x_rad, y_rad);
            }
        }
    }

    pub fn set_rect_radii(&mut self, rect: &SkRect, radii: &[SkVector; 4]) {
        if !self.initialize_rect(rect) {
            return;
        }
        let flat = [
            radii[0].x, radii[0].y, radii[1].x, radii[1].y, radii[2].x, radii[2].y, radii[3].x, radii[3].y,
        ];
        if !sk_is_finite(&flat) {
            self.set_rect(rect);
            return;
        }
        self.radii = *radii;
        if clamp_to_zero(&mut self.radii) {
            self.set_rect(rect);
            return;
        }
        self.scale_radii();
        if !self.is_valid() {
            self.set_rect(rect);
        }
    }

    fn scale_radii(&mut self) -> bool {
        let mut scale = 1.0f64;
        let width = self.rect.right as f64 - self.rect.left as f64;
        let height = self.rect.bottom as f64 - self.rect.top as f64;
        let r = &mut self.radii;
        scale = compute_min_scale(r[0].x as f64, r[1].x as f64, width, scale);
        scale = compute_min_scale(r[1].y as f64, r[2].y as f64, height, scale);
        scale = compute_min_scale(r[2].x as f64, r[3].x as f64, width, scale);
        scale = compute_min_scale(r[3].y as f64, r[0].y as f64, height, scale);

        let (mut a, mut b);
        a = r[0].x; b = r[1].x; flush_to_zero(&mut a, &mut b); r[0].x = a; r[1].x = b;
        a = r[1].y; b = r[2].y; flush_to_zero(&mut a, &mut b); r[1].y = a; r[2].y = b;
        a = r[2].x; b = r[3].x; flush_to_zero(&mut a, &mut b); r[2].x = a; r[3].x = b;
        a = r[3].y; b = r[0].y; flush_to_zero(&mut a, &mut b); r[3].y = a; r[0].y = b;

        if scale < 1.0 {
            a = r[0].x; b = r[1].x; adjust_radii(width, scale, &mut a, &mut b); r[0].x = a; r[1].x = b;
            a = r[1].y; b = r[2].y; adjust_radii(height, scale, &mut a, &mut b); r[1].y = a; r[2].y = b;
            a = r[2].x; b = r[3].x; adjust_radii(width, scale, &mut a, &mut b); r[2].x = a; r[3].x = b;
            a = r[3].y; b = r[0].y; adjust_radii(height, scale, &mut a, &mut b); r[3].y = a; r[0].y = b;
        }
        clamp_to_zero(r);
        self.compute_type();
        scale < 1.0
    }

    fn compute_type(&mut self) {
        if self.rect.is_empty() {
            self.rrect_type = SkRRectType::Empty;
            return;
        }
        let r = &self.radii;
        let mut all_radii_equal = true;
        let mut all_corners_square = 0.0 == r[0].x || 0.0 == r[0].y;
        for i in 1..4 {
            if 0.0 != r[i].x && 0.0 != r[i].y {
                all_corners_square = false;
            }
            if r[i].x != r[i - 1].x || r[i].y != r[i - 1].y {
                all_radii_equal = false;
            }
        }
        if all_corners_square {
            self.rrect_type = SkRRectType::Rect;
            return;
        }
        if all_radii_equal {
            if r[0].x >= (self.rect.width() / 2.0) && r[0].y >= (self.rect.height() / 2.0) {
                self.rrect_type = SkRRectType::Oval;
                let (hw, hh) = (SkRectPriv::half_width(&self.rect), SkRectPriv::half_height(&self.rect));
                for v in self.radii.iter_mut() {
                    v.set(hw, hh);
                }
            } else {
                self.rrect_type = SkRRectType::Simple;
            }
            return;
        }
        self.rrect_type = if radii_are_nine_patch(r) { SkRRectType::NinePatch } else { SkRRectType::Complex };
        if !self.is_valid() {
            let rect = self.rect;
            self.set_rect(&rect);
        }
    }

    pub fn is_valid(&self) -> bool {
        if !are_rect_and_radii_valid(&self.rect, &self.radii) {
            return false;
        }
        let r = &self.radii;
        let mut all_radii_zero = 0.0 == r[0].x && 0.0 == r[0].y;
        let mut all_corners_square = 0.0 == r[0].x || 0.0 == r[0].y;
        let mut all_radii_same = true;
        for i in 1..4 {
            if 0.0 != r[i].x || 0.0 != r[i].y {
                all_radii_zero = false;
            }
            if r[i].x != r[i - 1].x || r[i].y != r[i - 1].y {
                all_radii_same = false;
            }
            if 0.0 != r[i].x && 0.0 != r[i].y {
                all_corners_square = false;
            }
        }
        let patches_of_nine = radii_are_nine_patch(r);
        let empty = self.rect.is_empty();
        match self.rrect_type {
            SkRRectType::Empty => empty && all_radii_zero && all_radii_same && all_corners_square,
            SkRRectType::Rect => !empty && all_radii_zero && all_radii_same && all_corners_square,
            SkRRectType::Oval => {
                if empty || all_radii_zero || !all_radii_same || all_corners_square {
                    return false;
                }
                let dw = SkRectPriv::half_width(&self.rect);
                let dh = SkRectPriv::half_height(&self.rect);
                for v in r {
                    let x_matches = sk_scalar_nearly_equal(v.x, dw) || sk_float_almost_equals_ulps4(v.x, dw);
                    let y_matches = sk_scalar_nearly_equal(v.y, dh) || sk_float_almost_equals_ulps4(v.y, dh);
                    if !x_matches || !y_matches {
                        return false;
                    }
                }
                true
            }
            SkRRectType::Simple => !(empty || all_radii_zero || !all_radii_same || all_corners_square),
            SkRRectType::NinePatch => {
                !(empty || all_radii_zero || all_radii_same || all_corners_square || !patches_of_nine)
            }
            SkRRectType::Complex => {
                !(empty || all_radii_zero || all_radii_same || all_corners_square || patches_of_nine)
            }
        }
    }
}
