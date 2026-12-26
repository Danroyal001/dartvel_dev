// skia include/core/SkMatrix.h, src/core/SkMatrix.cpp: the subset SkPath,
// SkPathBuilder and SkConic::BuildUnitArc use. The type mask is cached
// lazily as upstream does (`kUnknown_Mask`, `kOnlyPerspectiveValid_Mask`),
// because which code path a concat or a point map takes depends on it.

use std::cell::Cell;

use crate::core::sk_point::SkPoint;
use crate::core::sk_rect::SkRect;
use crate::core::sk_scalar::*;

pub const K_MSCALE_X: usize = 0;
pub const K_MSKEW_X: usize = 1;
pub const K_MTRANS_X: usize = 2;
pub const K_MSKEW_Y: usize = 3;
pub const K_MSCALE_Y: usize = 4;
pub const K_MTRANS_Y: usize = 5;
pub const K_MPERSP0: usize = 6;
pub const K_MPERSP1: usize = 7;
pub const K_MPERSP2: usize = 8;

pub const K_IDENTITY_MASK: u8 = 0;
pub const K_TRANSLATE_MASK: u8 = 0x01;
pub const K_SCALE_MASK: u8 = 0x02;
pub const K_AFFINE_MASK: u8 = 0x04;
pub const K_PERSPECTIVE_MASK: u8 = 0x08;
const K_RECT_STAYS_RECT_MASK: u8 = 0x10;
const K_RECT_STAYS_RECT_SHIFT: u32 = 4;
const K_ONLY_PERSPECTIVE_VALID_MASK: u8 = 0x40;
const K_UNKNOWN_MASK: u8 = 0x80;
const K_ORABLE_MASKS: u8 = K_TRANSLATE_MASK | K_SCALE_MASK | K_AFFINE_MASK | K_PERSPECTIVE_MASK;
const K_SCALAR1_INT: i32 = 0x3f800000;

#[derive(Clone, Debug)]
pub struct SkMatrix {
    mat: [f32; 9],
    type_mask: Cell<u8>,
}

impl Default for SkMatrix {
    fn default() -> SkMatrix {
        SkMatrix::new(1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, K_IDENTITY_MASK | K_RECT_STAYS_RECT_MASK)
    }
}

impl SkMatrix {
    #[allow(clippy::too_many_arguments)]
    const fn new(
        sx: f32, kx: f32, tx: f32, ky: f32, sy: f32, ty: f32, p0: f32, p1: f32, p2: f32, mask: u8,
    ) -> SkMatrix {
        SkMatrix { mat: [sx, kx, tx, ky, sy, ty, p0, p1, p2], type_mask: Cell::new(mask) }
    }

    /// `SkMatrix::I()`.
    pub fn identity() -> SkMatrix {
        SkMatrix::default()
    }

    /// `SkMatrix::Scale(sx, sy)`.
    pub fn scale(sx: f32, sy: f32) -> SkMatrix {
        let mut m = SkMatrix::default();
        m.set_scale(sx, sy);
        m
    }

    pub fn translate(dx: f32, dy: f32) -> SkMatrix {
        let mut m = SkMatrix::default();
        m.set_translate(dx, dy);
        m
    }

    #[inline]
    pub fn get(&self, index: usize) -> f32 {
        self.mat[index]
    }

    pub fn set_translate(&mut self, dx: f32, dy: f32) -> &mut Self {
        *self = SkMatrix::new(
            1.0, 0.0, dx, 0.0, 1.0, dy, 0.0, 0.0, 1.0,
            if dx != 0.0 || dy != 0.0 {
                K_TRANSLATE_MASK | K_RECT_STAYS_RECT_MASK
            } else {
                K_IDENTITY_MASK | K_RECT_STAYS_RECT_MASK
            },
        );
        self
    }

    /// `SkMatrix::ScaleTranslate`.
    pub fn scale_translate(sx: f32, sy: f32, tx: f32, ty: f32) -> SkMatrix {
        let mut mask = 0u8;
        if sx != 1.0 || sy != 1.0 {
            mask |= K_SCALE_MASK;
        }
        if tx != 0.0 || ty != 0.0 {
            mask |= K_TRANSLATE_MASK;
        }
        if sx != 0.0 && sy != 0.0 {
            mask |= K_RECT_STAYS_RECT_MASK;
        }
        SkMatrix::new(sx, 0.0, tx, 0.0, sy, ty, 0.0, 0.0, 1.0, mask)
    }

    pub fn set_scale_translate(&mut self, sx: f32, sy: f32, tx: f32, ty: f32) {
        *self = SkMatrix::scale_translate(sx, sy, tx, ty);
    }

    pub fn set_scale(&mut self, sx: f32, sy: f32) -> &mut Self {
        let rect_mask = if sx == 0.0 || sy == 0.0 { 0 } else { K_RECT_STAYS_RECT_MASK };
        *self = SkMatrix::new(
            sx, 0.0, 0.0, 0.0, sy, 0.0, 0.0, 0.0, 1.0,
            if sx == 1.0 && sy == 1.0 { K_IDENTITY_MASK | rect_mask } else { K_SCALE_MASK | rect_mask },
        );
        self
    }

    pub fn set_sin_cos(&mut self, sin_v: f32, cos_v: f32) -> &mut Self {
        self.mat[K_MSCALE_X] = cos_v;
        self.mat[K_MSKEW_X] = -sin_v;
        self.mat[K_MTRANS_X] = 0.0;
        self.mat[K_MSKEW_Y] = sin_v;
        self.mat[K_MSCALE_Y] = cos_v;
        self.mat[K_MTRANS_Y] = 0.0;
        self.mat[K_MPERSP0] = 0.0;
        self.mat[K_MPERSP1] = 0.0;
        self.mat[K_MPERSP2] = 1.0;
        self.type_mask.set(K_UNKNOWN_MASK | K_ONLY_PERSPECTIVE_VALID_MASK);
        self
    }

    pub fn pre_scale(&mut self, sx: f32, sy: f32) -> &mut Self {
        if 1.0 == sx && 1.0 == sy {
            return self;
        }
        self.mat[K_MSCALE_X] *= sx;
        self.mat[K_MSKEW_Y] *= sx;
        self.mat[K_MPERSP0] *= sx;
        self.mat[K_MSKEW_X] *= sy;
        self.mat[K_MSCALE_Y] *= sy;
        self.mat[K_MPERSP1] *= sy;
        self.type_mask.set(K_UNKNOWN_MASK | K_ONLY_PERSPECTIVE_VALID_MASK);
        self
    }

    pub fn post_translate(&mut self, dx: f32, dy: f32) -> &mut Self {
        if self.has_perspective() {
            let m = SkMatrix::translate(dx, dy);
            self.post_concat(&m);
        } else {
            self.mat[K_MTRANS_X] += dx;
            self.mat[K_MTRANS_Y] += dy;
            self.update_translate_mask();
        }
        self
    }

    fn update_translate_mask(&mut self) {
        let mut mask = self.type_mask.get();
        if (self.mat[K_MTRANS_X] != 0.0) | (self.mat[K_MTRANS_Y] != 0.0) {
            mask |= K_TRANSLATE_MASK;
        } else {
            mask &= !K_TRANSLATE_MASK;
        }
        self.type_mask.set(mask);
    }

    fn compute_perspective_type_mask(&self) -> u8 {
        if self.mat[K_MPERSP0] != 0.0 || self.mat[K_MPERSP1] != 0.0 || self.mat[K_MPERSP2] != 1.0 {
            return K_ORABLE_MASKS;
        }
        K_ONLY_PERSPECTIVE_VALID_MASK | K_UNKNOWN_MASK
    }

    fn compute_type_mask(&self) -> u8 {
        let m = &self.mat;
        if m[K_MPERSP0] != 0.0 || m[K_MPERSP1] != 0.0 || m[K_MPERSP2] != 1.0 {
            return K_ORABLE_MASKS;
        }
        let mut mask: i32 = 0;
        if m[K_MTRANS_X] != 0.0 || m[K_MTRANS_Y] != 0.0 {
            mask |= K_TRANSLATE_MASK as i32;
        }
        let mut m00 = sk_float_as_2s_compliment(m[K_MSCALE_X]);
        let mut m01 = sk_float_as_2s_compliment(m[K_MSKEW_X]);
        let mut m10 = sk_float_as_2s_compliment(m[K_MSKEW_Y]);
        let mut m11 = sk_float_as_2s_compliment(m[K_MSCALE_Y]);
        if (m01 | m10) != 0 {
            mask |= (K_AFFINE_MASK | K_SCALE_MASK) as i32;
            m01 = (m01 != 0) as i32;
            m10 = (m10 != 0) as i32;
            let dp0 = (0 == (m00 | m11)) as i32;
            let ds1 = m01 & m10;
            mask |= (dp0 & ds1) << K_RECT_STAYS_RECT_SHIFT;
        } else {
            if ((m00 ^ K_SCALAR1_INT) | (m11 ^ K_SCALAR1_INT)) != 0 {
                mask |= K_SCALE_MASK as i32;
            }
            m00 = (m00 != 0) as i32;
            m11 = (m11 != 0) as i32;
            mask |= (m00 & m11) << K_RECT_STAYS_RECT_SHIFT;
        }
        mask as u8
    }

    pub fn get_type(&self) -> u8 {
        if self.type_mask.get() & K_UNKNOWN_MASK != 0 {
            self.type_mask.set(self.compute_type_mask());
        }
        self.type_mask.get() & 0xF
    }

    fn get_perspective_type_mask_only(&self) -> u8 {
        let tm = self.type_mask.get();
        if (tm & K_UNKNOWN_MASK != 0) && (tm & K_ONLY_PERSPECTIVE_VALID_MASK == 0) {
            self.type_mask.set(self.compute_perspective_type_mask());
        }
        self.type_mask.get() & 0xF
    }

    #[inline]
    pub fn is_identity(&self) -> bool {
        self.get_type() == 0
    }

    #[inline]
    pub fn is_scale_translate(&self) -> bool {
        self.get_type() & !(K_SCALE_MASK | K_TRANSLATE_MASK) == 0
    }

    pub fn rect_stays_rect(&self) -> bool {
        if self.type_mask.get() & K_UNKNOWN_MASK != 0 {
            self.type_mask.set(self.compute_type_mask());
        }
        self.type_mask.get() & K_RECT_STAYS_RECT_MASK != 0
    }

    #[inline]
    pub fn has_perspective(&self) -> bool {
        self.get_perspective_type_mask_only() & K_PERSPECTIVE_MASK != 0
    }

    fn is_trivially_identity(&self) -> bool {
        let tm = self.type_mask.get();
        if tm & K_UNKNOWN_MASK != 0 {
            return false;
        }
        (tm & 0xF) == 0
    }

    /// `SkMatrix::setConcat(a, b)`.
    pub fn set_concat(&mut self, a: &SkMatrix, b: &SkMatrix) -> &mut Self {
        let a_type = a.get_type();
        let b_type = b.get_type();
        if a.is_trivially_identity() {
            *self = b.clone();
        } else if b.is_trivially_identity() {
            *self = a.clone();
        } else if 0 == ((a_type | b_type) & (K_AFFINE_MASK | K_PERSPECTIVE_MASK)) {
            let (am, bm) = (&a.mat, &b.mat);
            self.set_scale_translate(
                am[K_MSCALE_X] * bm[K_MSCALE_X],
                am[K_MSCALE_Y] * bm[K_MSCALE_Y],
                am[K_MSCALE_X] * bm[K_MTRANS_X] + am[K_MTRANS_X],
                am[K_MSCALE_Y] * bm[K_MTRANS_Y] + am[K_MTRANS_Y],
            );
        } else {
            let (am, bm) = (&a.mat, &b.mat);
            let mut tmp = [0.0f32; 9];
            let mask;
            if (a_type | b_type) & K_PERSPECTIVE_MASK != 0 {
                let rowcol3 = |r: usize, c: usize| am[r] * bm[c] + am[r + 1] * bm[c + 3] + am[r + 2] * bm[c + 6];
                tmp[K_MSCALE_X] = rowcol3(0, 0);
                tmp[K_MSKEW_X] = rowcol3(0, 1);
                tmp[K_MTRANS_X] = rowcol3(0, 2);
                tmp[K_MSKEW_Y] = rowcol3(3, 0);
                tmp[K_MSCALE_Y] = rowcol3(3, 1);
                tmp[K_MTRANS_Y] = rowcol3(3, 2);
                tmp[K_MPERSP0] = rowcol3(6, 0);
                tmp[K_MPERSP1] = rowcol3(6, 1);
                tmp[K_MPERSP2] = rowcol3(6, 2);
                mask = K_UNKNOWN_MASK;
            } else {
                let muladdmul = |a: f32, b: f32, c: f32, d: f32| (a as f64 * b as f64 + c as f64 * d as f64) as f32;
                tmp[K_MSCALE_X] = muladdmul(am[K_MSCALE_X], bm[K_MSCALE_X], am[K_MSKEW_X], bm[K_MSKEW_Y]);
                tmp[K_MSKEW_X] = muladdmul(am[K_MSCALE_X], bm[K_MSKEW_X], am[K_MSKEW_X], bm[K_MSCALE_Y]);
                tmp[K_MTRANS_X] = muladdmul(am[K_MSCALE_X], bm[K_MTRANS_X], am[K_MSKEW_X], bm[K_MTRANS_Y])
                    + am[K_MTRANS_X];
                tmp[K_MSKEW_Y] = muladdmul(am[K_MSKEW_Y], bm[K_MSCALE_X], am[K_MSCALE_Y], bm[K_MSKEW_Y]);
                tmp[K_MSCALE_Y] = muladdmul(am[K_MSKEW_Y], bm[K_MSKEW_X], am[K_MSCALE_Y], bm[K_MSCALE_Y]);
                tmp[K_MTRANS_Y] = muladdmul(am[K_MSKEW_Y], bm[K_MTRANS_X], am[K_MSCALE_Y], bm[K_MTRANS_Y])
                    + am[K_MTRANS_Y];
                tmp[K_MPERSP0] = 0.0;
                tmp[K_MPERSP1] = 0.0;
                tmp[K_MPERSP2] = 1.0;
                mask = K_UNKNOWN_MASK | K_ONLY_PERSPECTIVE_VALID_MASK;
            }
            *self = SkMatrix { mat: tmp, type_mask: Cell::new(mask) };
        }
        self
    }

    pub fn post_concat(&mut self, mat: &SkMatrix) -> &mut Self {
        if !mat.is_identity() {
            let this = self.clone();
            self.set_concat(mat, &this);
        }
        self
    }

    /// `mapPoints(dst, src)` through `getMapPtsProc()`.
    pub fn map_points(&self, dst: &mut [SkPoint], src: &[SkPoint]) {
        let count = dst.len().min(src.len());
        let m = &self.mat;
        match self.get_type() {
            0 => dst[..count].copy_from_slice(&src[..count]),
            1 => {
                let (tx, ty) = (m[K_MTRANS_X], m[K_MTRANS_Y]);
                for i in 0..count {
                    dst[i] = SkPoint::make(src[i].x + tx, src[i].y + ty);
                }
            }
            2 | 3 => {
                let (tx, ty, sx, sy) = (m[K_MTRANS_X], m[K_MTRANS_Y], m[K_MSCALE_X], m[K_MSCALE_Y]);
                for i in 0..count {
                    dst[i] = SkPoint::make(src[i].x * sx + tx, src[i].y * sy + ty);
                }
            }
            4..=7 => {
                let (tx, ty, sx, sy) = (m[K_MTRANS_X], m[K_MTRANS_Y], m[K_MSCALE_X], m[K_MSCALE_Y]);
                let (kx, ky) = (m[K_MSKEW_X], m[K_MSKEW_Y]);
                for i in 0..count {
                    let (x, y) = (src[i].x, src[i].y);
                    dst[i] = SkPoint::make(x * sx + y * kx + tx, y * sy + x * ky + ty);
                }
            }
            _ => {
                for i in 0..count {
                    let (sx, sy) = (src[i].x, src[i].y);
                    let x = (sx * m[K_MSCALE_X] + sy * m[K_MSKEW_X]) + m[K_MTRANS_X];
                    let y = (sx * m[K_MSKEW_Y] + sy * m[K_MSCALE_Y]) + m[K_MTRANS_Y];
                    let mut z = (sx * m[K_MPERSP0] + sy * m[K_MPERSP1]) + m[K_MPERSP2];
                    if z != 0.0 {
                        z = 1.0 / z;
                    }
                    dst[i] = SkPoint::make(x * z, y * z);
                }
            }
        }
    }

    pub fn map_points_in_place(&self, pts: &mut [SkPoint]) {
        let src = pts.to_vec();
        self.map_points(pts, &src);
    }

    /// `mapPoint`, affine case only (no caller here passes perspective).
    pub fn map_point(&self, p: SkPoint) -> SkPoint {
        let m = &self.mat;
        debug_assert!(!self.has_perspective());
        SkPoint::make((p.x * m[0] + p.y * m[1]) + m[2], (p.x * m[3] + p.y * m[4]) + m[5])
    }

    /// `mapRect` for the translate and scale-translate cases SkPathData
    /// reaches (it only asks when `rectStaysRect()`; with no perspective
    /// or skew that is scale-translate).
    pub fn map_rect(&self, src: &SkRect) -> SkRect {
        let m = &self.mat;
        let ltrb = if self.get_type() <= K_TRANSLATE_MASK {
            let (tx, ty) = (m[K_MTRANS_X], m[K_MTRANS_Y]);
            [src.left + tx, src.top + ty, src.right + tx, src.bottom + ty]
        } else if self.is_scale_translate() {
            let (sx, sy, tx, ty) = (m[K_MSCALE_X], m[K_MSCALE_Y], m[K_MTRANS_X], m[K_MTRANS_Y]);
            [src.left * sx + tx, src.top * sy + ty, src.right * sx + tx, src.bottom * sy + ty]
        } else {
            unimplemented!("SkMatrix::mapRect with skew or perspective is outside the ported subset")
        };
        // sort_as_rect: skvx::min(x, y) is `y < x ? y : x` per lane and
        // skvx::max(x, y) is `x < y ? y : x`; the result is
        // (min[2], min[3], max[0], max[1]) of min/max(ltrb, rblt).
        let rblt = [ltrb[2], ltrb[3], ltrb[0], ltrb[1]];
        let vmin = |x: f32, y: f32| if y < x { y } else { x };
        let vmax = |x: f32, y: f32| if x < y { y } else { x };
        SkRect::make_ltrb(vmin(ltrb[2], rblt[2]), vmin(ltrb[3], rblt[3]), vmax(ltrb[0], rblt[0]), vmax(ltrb[1], rblt[1]))
    }
}
