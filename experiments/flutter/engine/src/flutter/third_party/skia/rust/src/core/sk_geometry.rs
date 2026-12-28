// skia src/core/SkGeometry.h/.cpp and SkCubicClipper::ChopMonoAtY
// (src/core/SkCubicClipper.cpp): the functions SkPath's containment test and
// SkPathBuilder::arcTo reach. skvx float2 arithmetic is lane-wise float
// arithmetic, written here per coordinate in the same order.

use crate::core::sk_matrix::SkMatrix;
use crate::core::sk_path_types::SkPathDirection;
use crate::core::sk_point::{SkPoint, SkPointPriv, SkVector};
use crate::core::sk_scalar::*;

fn is_not_monotonic(a: f32, b: f32, c: f32) -> bool {
    let ab = a - b;
    let mut bc = b - c;
    if ab < 0.0 {
        bc = -bc;
    }
    ab == 0.0 || bc < 0.0
}

fn valid_unit_divide(mut numer: f32, mut denom: f32, ratio: &mut f32) -> usize {
    if numer < 0.0 {
        numer = -numer;
        denom = -denom;
    }
    if denom == 0.0 || numer == 0.0 || numer >= denom {
        return 0;
    }
    let r = numer / denom;
    if sk_is_nan(r) {
        return 0;
    }
    if r == 0.0 {
        return 0;
    }
    *ratio = r;
    1
}

/// `SkFindUnitQuadRoots`: writes 0, 1 or 2 roots in (0, 1) and returns the
/// count.
pub fn sk_find_unit_quad_roots(a: f32, b: f32, c: f32, roots: &mut [f32; 2]) -> usize {
    if a == 0.0 {
        let mut r = 0.0;
        let n = valid_unit_divide(-c, b, &mut r);
        if n == 1 {
            roots[0] = r;
        }
        return n;
    }
    let mut dr = b as f64 * b as f64 - 4.0 * a as f64 * c as f64;
    if dr < 0.0 {
        return 0;
    }
    dr = dr.sqrt();
    let big_r = dr as f32;
    if !sk_is_finite(&[big_r]) {
        return 0;
    }
    let q = if b < 0.0 { -(b - big_r) / 2.0 } else { -(b + big_r) / 2.0 };
    let mut n = 0usize;
    let mut tmp = 0.0;
    if valid_unit_divide(q, a, &mut tmp) == 1 {
        roots[n] = tmp;
        n += 1;
    }
    if valid_unit_divide(c, q, &mut tmp) == 1 {
        roots[n] = tmp;
        n += 1;
    }
    if n == 2 {
        if roots[0] > roots[1] {
            roots.swap(0, 1);
        } else if roots[0] == roots[1] {
            n -= 1;
        }
    }
    n
}

pub fn sk_eval_quad_tangent_at(src: &[SkPoint], t: f32) -> SkVector {
    if (t == 0.0 && src[0] == src[1]) || (t == 1.0 && src[1] == src[2]) {
        return src[2] - src[0];
    }
    let b = src[1] - src[0];
    let a = src[2] - src[1] - b;
    let tt = SkPoint::make(a.x * t + b.x, a.y * t + b.y);
    tt + tt
}

#[inline]
fn interp(v0: SkPoint, v1: SkPoint, t: f32) -> SkPoint {
    SkPoint::make(v0.x + (v1.x - v0.x) * t, v0.y + (v1.y - v0.y) * t)
}

pub fn sk_chop_quad_at(src: &[SkPoint], dst: &mut [SkPoint; 5], t: f32) {
    let (p0, p1, p2) = (src[0], src[1], src[2]);
    let p01 = interp(p0, p1, t);
    let p12 = interp(p1, p2, t);
    dst[0] = p0;
    dst[1] = p01;
    dst[2] = interp(p01, p12, t);
    dst[3] = p12;
    dst[4] = p2;
}

/// Returns 0 for one quad (in dst[0..3]) and 1 for two (dst[0..5]).
pub fn sk_chop_quad_at_y_extrema(src: &[SkPoint], dst: &mut [SkPoint; 5]) -> usize {
    let a = src[0].y;
    let mut b = src[1].y;
    let c = src[2].y;
    if is_not_monotonic(a, b, c) {
        let mut t_value = 0.0;
        if valid_unit_divide(a - b, a - b - b + c, &mut t_value) == 1 {
            sk_chop_quad_at(src, dst, t_value);
            // flatten_double_quad_extrema(&dst[0].fY): coords[2] = coords[6] = coords[4]
            dst[1].y = dst[2].y;
            dst[3].y = dst[2].y;
            return 1;
        }
        b = if (a - b).abs() < (b - c).abs() { a } else { c };
    }
    dst[0].set(src[0].x, a);
    dst[1].set(src[1].x, b);
    dst[2].set(src[2].x, c);
    0
}

fn eval_cubic_derivative(src: &[SkPoint], t: f32) -> SkVector {
    let (p0, p1, p2, p3) = (src[0], src[1], src[2], src[3]);
    let lane = |p0: f32, p1: f32, p2: f32, p3: f32| {
        let a = p3 + 3.0 * (p1 - p2) - p0;
        let inner = p2 - (p1 + p1) + p0;
        let b = inner + inner;
        let c = p1 - p0;
        (a * t + b) * t + c
    };
    SkPoint::make(lane(p0.x, p1.x, p2.x, p3.x), lane(p0.y, p1.y, p2.y, p3.y))
}

/// `SkEvalCubicAt(src, t, nullptr, &tangent, nullptr)`.
pub fn sk_eval_cubic_tangent_at(src: &[SkPoint], t: f32) -> SkVector {
    if (t == 0.0 && src[0] == src[1]) || (t == 1.0 && src[2] == src[3]) {
        let mut tangent = if t == 0.0 { src[2] - src[0] } else { src[3] - src[1] };
        if tangent.x == 0.0 && tangent.y == 0.0 {
            tangent = src[3] - src[0];
        }
        tangent
    } else {
        eval_cubic_derivative(src, t)
    }
}

pub fn sk_find_cubic_extrema(a: f32, b: f32, c: f32, d: f32, t_values: &mut [f32; 2]) -> usize {
    let big_a = d - a + 3.0 * (b - c);
    let big_b = 2.0 * (a - b - b + c);
    let big_c = b - a;
    sk_find_unit_quad_roots(big_a, big_b, big_c, t_values)
}

#[inline]
fn unchecked_mix(a: SkPoint, b: SkPoint, t: f32) -> SkPoint {
    SkPoint::make((b.x - a.x) * t + a.x, (b.y - a.y) * t + a.y)
}

pub fn sk_chop_cubic_at(src: &[SkPoint], dst: &mut [SkPoint], t: f32) {
    if t == 1.0 {
        dst[..4].copy_from_slice(&src[..4]);
        dst[4] = src[3];
        dst[5] = src[3];
        dst[6] = src[3];
        return;
    }
    let (p0, p1, p2, p3) = (src[0], src[1], src[2], src[3]);
    let ab = unchecked_mix(p0, p1, t);
    let bc = unchecked_mix(p1, p2, t);
    let cd = unchecked_mix(p2, p3, t);
    let abc = unchecked_mix(ab, bc, t);
    let bcd = unchecked_mix(bc, cd, t);
    let abcd = unchecked_mix(abc, bcd, t);
    dst[0] = p0;
    dst[1] = ab;
    dst[2] = abc;
    dst[3] = abcd;
    dst[4] = bcd;
    dst[5] = cd;
    dst[6] = p3;
}

/// The two-t `SkChopCubicAt(src, dst[10], t0, t1)`.
pub fn sk_chop_cubic_at2(src: &[SkPoint], dst: &mut [SkPoint], t0: f32, t1: f32) {
    if t1 == 1.0 {
        sk_chop_cubic_at(src, dst, t0);
        dst[7] = src[3];
        dst[8] = src[3];
        dst[9] = src[3];
        return;
    }
    let (p0, p1, p2, p3) = (src[0], src[1], src[2], src[3]);
    // lo lanes use t0, hi lanes t1
    let ab_lo = unchecked_mix(p0, p1, t0);
    let bc_lo = unchecked_mix(p1, p2, t0);
    let cd_lo = unchecked_mix(p2, p3, t0);
    let abc_lo = unchecked_mix(ab_lo, bc_lo, t0);
    let bcd_lo = unchecked_mix(bc_lo, cd_lo, t0);
    let abcd_lo = unchecked_mix(abc_lo, bcd_lo, t0);
    let ab_hi = unchecked_mix(p0, p1, t1);
    let bc_hi = unchecked_mix(p1, p2, t1);
    let cd_hi = unchecked_mix(p2, p3, t1);
    let abc_hi = unchecked_mix(ab_hi, bc_hi, t1);
    let bcd_hi = unchecked_mix(bc_hi, cd_hi, t1);
    let abcd_hi = unchecked_mix(abc_hi, bcd_hi, t1);
    // middle = unchecked_mix(abc, bcd, shuffle<2,3,0,1>(T))
    let middle_lo = unchecked_mix(abc_lo, bcd_lo, t1);
    let middle_hi = unchecked_mix(abc_hi, bcd_hi, t0);
    dst[0] = p0;
    dst[1] = ab_lo;
    dst[2] = abc_lo;
    dst[3] = abcd_lo;
    dst[4] = middle_lo;
    dst[5] = middle_hi;
    dst[6] = abcd_hi;
    dst[7] = bcd_hi;
    dst[8] = cd_hi;
    dst[9] = p3;
}

/// `SkTPin(x, 0, 1)` and `skvx::pin`: `max(0, min(x, 1))` with
/// `min(x, y) = y < x ? y : x` and `max(x, y) = x < y ? y : x`.
#[inline]
fn sk_tpin01(x: f32) -> f32 {
    let m = if 1.0 < x { 1.0 } else { x };
    if 0.0 < m { m } else { 0.0 }
}

/// `SkChopCubicAt(src, dst, tValues, tCount)` for the counts SkPath uses
/// (0, 1 or 2 sorted values).
pub fn sk_chop_cubic_at_values(src: &[SkPoint], dst: &mut [SkPoint], t_values: &[f32]) {
    let t_count = t_values.len();
    if t_count == 0 {
        dst[..4].copy_from_slice(&src[..4]);
        return;
    }
    let mut i = 0usize;
    let mut offset = 0usize;
    let mut source: Vec<SkPoint> = src[..4].to_vec();
    while i + 1 < t_count {
        let (mut ta, mut tb) = (t_values[i], t_values[i + 1]);
        if i != 0 {
            let last_t = t_values[i - 1];
            ta = sk_tpin01((ta - last_t) / (1.0 - last_t));
            tb = sk_tpin01((tb - last_t) / (1.0 - last_t));
        }
        sk_chop_cubic_at2(&source, &mut dst[offset..], ta, tb);
        offset += 6;
        source = dst[offset..offset + 4].to_vec();
        i += 2;
    }
    if i < t_count {
        let mut t = t_values[i];
        if i != 0 {
            let last_t = t_values[i - 1];
            t = sk_tpin01((t - last_t) / (1.0 - last_t));
        }
        sk_chop_cubic_at(&source, &mut dst[offset..], t);
    }
}

/// Returns the number of chops (0, 1 or 2); dst holds 1, 2 or 3 cubics.
pub fn sk_chop_cubic_at_y_extrema(src: &[SkPoint], dst: &mut [SkPoint; 10]) -> usize {
    let mut t_values = [0.0f32; 2];
    let roots = sk_find_cubic_extrema(src[0].y, src[1].y, src[2].y, src[3].y, &mut t_values);
    sk_chop_cubic_at_values(src, dst, &t_values[..roots]);
    if roots > 0 {
        // flatten_double_cubic_extrema(&dst[0].fY): coords[4] = coords[8] = coords[6]
        dst[2].y = dst[3].y;
        dst[4].y = dst[3].y;
        if roots == 2 {
            dst[5].y = dst[6].y;
            dst[7].y = dst[6].y;
        }
    }
    roots
}

/// `SkCubicClipper::ChopMonoAtY` (the bisection build; NEWTON_RAPHSON is
/// not defined upstream).
pub fn sk_cubic_clipper_chop_mono_at_y(pts: &[SkPoint], y: f32, t: &mut f32) -> bool {
    let ycrv = [pts[0].y - y, pts[1].y - y, pts[2].y - y, pts[3].y - y];
    let (mut t_neg, mut t_pos);
    if ycrv[0] < 0.0 {
        if ycrv[3] < 0.0 {
            return false;
        }
        t_neg = 0.0f32;
        t_pos = 1.0f32;
    } else if ycrv[0] > 0.0 {
        if ycrv[3] > 0.0 {
            return false;
        }
        t_neg = 1.0;
        t_pos = 0.0;
    } else {
        *t = 0.0;
        return true;
    }
    let tol = SK_SCALAR1 / 65536.0;
    loop {
        let t_mid = (t_pos + t_neg) / 2.0;
        let y01 = sk_scalar_interp(ycrv[0], ycrv[1], t_mid);
        let y12 = sk_scalar_interp(ycrv[1], ycrv[2], t_mid);
        let y23 = sk_scalar_interp(ycrv[2], ycrv[3], t_mid);
        let y012 = sk_scalar_interp(y01, y12, t_mid);
        let y123 = sk_scalar_interp(y12, y23, t_mid);
        let y0123 = sk_scalar_interp(y012, y123, t_mid);
        if y0123 == 0.0 {
            *t = t_mid;
            return true;
        }
        if y0123 < 0.0 {
            t_neg = t_mid;
        } else {
            t_pos = t_mid;
        }
        if (t_pos - t_neg).abs() <= tol {
            break;
        }
    }
    *t = (t_neg + t_pos) / 2.0;
    true
}

/// `SkConic`.
#[derive(Clone, Copy, Debug, Default)]
pub struct SkConic {
    pub pts: [SkPoint; 3],
    pub w: f32,
}

pub const K_MAX_CONICS_FOR_ARC: usize = 5;

impl SkConic {
    pub fn new(pts: &[SkPoint], w: f32) -> SkConic {
        let mut c = SkConic::default();
        c.set(pts[0], pts[1], pts[2], w);
        c
    }

    pub fn set(&mut self, p0: SkPoint, p1: SkPoint, p2: SkPoint, w: f32) {
        self.pts = [p0, p1, p2];
        self.w = if w > 0.0 && sk_is_finite(&[w]) { w } else { 1.0 };
    }

    /// Returns false if infinity or NaN is generated.
    pub fn chop_at(&self, t: f32, dst: &mut [SkConic; 2]) -> bool {
        // ratquad_mapTo3D
        let w = self.w;
        let tmp = [
            [self.pts[0].x * 1.0, self.pts[0].y * 1.0, 1.0],
            [self.pts[1].x * w, self.pts[1].y * w, w],
            [self.pts[2].x * 1.0, self.pts[2].y * 1.0, 1.0],
        ];
        let mut tmp2 = [[0.0f32; 3]; 3];
        for k in 0..3 {
            let ab = sk_scalar_interp(tmp[0][k], tmp[1][k], t);
            let bc = sk_scalar_interp(tmp[1][k], tmp[2][k], t);
            tmp2[0][k] = ab;
            tmp2[1][k] = sk_scalar_interp(ab, bc, t);
            tmp2[2][k] = bc;
        }
        let project_down = |p: &[f32; 3]| SkPoint::make(p[0] / p[2], p[1] / p[2]);
        dst[0].pts[0] = self.pts[0];
        dst[0].pts[1] = project_down(&tmp2[0]);
        dst[0].pts[2] = project_down(&tmp2[1]);
        dst[1].pts[0] = dst[0].pts[2];
        dst[1].pts[1] = project_down(&tmp2[2]);
        dst[1].pts[2] = self.pts[2];
        let root = tmp2[1][2].sqrt();
        dst[0].w = tmp2[0][2] / root;
        dst[1].w = tmp2[2][2] / root;
        let mut all = Vec::with_capacity(14);
        for c in dst.iter() {
            for p in &c.pts {
                all.push(p.x);
                all.push(p.y);
            }
            all.push(c.w);
        }
        // SkIsFinite(&dst[0].fPts[0].fX, 7 * 2) covers both conics' 7 floats
        sk_is_finite(&all)
    }

    pub fn eval_tangent_at(&self, t: f32) -> SkVector {
        if (t == 0.0 && self.pts[0] == self.pts[1]) || (t == 1.0 && self.pts[1] == self.pts[2]) {
            return self.pts[2] - self.pts[0];
        }
        let w = self.w;
        let lane = |p0: f32, p1: f32, p2: f32| {
            let p20 = p2 - p0;
            let p10 = p1 - p0;
            let c = w * p10;
            let a = w * p20 - p20;
            let b = p20 - c - c;
            (a * t + b) * t + c
        };
        SkPoint::make(
            lane(self.pts[0].x, self.pts[1].x, self.pts[2].x),
            lane(self.pts[0].y, self.pts[1].y, self.pts[2].y),
        )
    }

    fn find_y_extrema(&self, t: &mut f32) -> bool {
        // conic_deriv_coeff on the y coordinates
        let (s0, s2, s4) = (self.pts[0].y, self.pts[1].y, self.pts[2].y);
        let w = self.w;
        let p20 = s4 - s0;
        let p10 = s2 - s0;
        let w_p10 = w * p10;
        let coeff = [w * p20 - p20, p20 - 2.0 * w_p10, w_p10];
        let mut t_values = [0.0f32; 2];
        let roots = sk_find_unit_quad_roots(coeff[0], coeff[1], coeff[2], &mut t_values);
        if roots == 1 {
            *t = t_values[0];
            return true;
        }
        false
    }

    pub fn chop_at_y_extrema(&self, dst: &mut [SkConic; 2]) -> bool {
        let mut t = 0.0;
        if self.find_y_extrema(&mut t) {
            if !self.chop_at(t, dst) {
                return false;
            }
            let value = dst[0].pts[2].y;
            dst[0].pts[1].y = value;
            dst[1].pts[0].y = value;
            dst[1].pts[1].y = value;
            return true;
        }
        false
    }

    /// `SkConic::BuildUnitArc`.
    pub fn build_unit_arc(
        u_start: &SkVector,
        u_stop: &SkVector,
        dir: SkPathDirection,
        user_matrix: Option<&SkMatrix>,
        dst: &mut [SkConic; K_MAX_CONICS_FOR_ARC],
    ) -> usize {
        let x = SkPoint::dot_product(u_start, u_stop);
        let mut y = SkPoint::cross_product(u_start, u_stop);
        let abs_y = y.abs();
        if abs_y <= SK_SCALAR_NEARLY_ZERO
            && x > 0.0
            && ((y >= 0.0 && SkPathDirection::CW == dir) || (y <= 0.0 && SkPathDirection::CCW == dir))
        {
            return 0;
        }
        if dir == SkPathDirection::CCW {
            y = -y;
        }
        let mut quadrant = 0usize;
        if 0.0 == y {
            quadrant = 2;
        } else if 0.0 == x {
            quadrant = if y > 0.0 { 1 } else { 3 };
        } else {
            if y < 0.0 {
                quadrant += 2;
            }
            if (x < 0.0) != (y < 0.0) {
                quadrant += 1;
            }
        }
        const QUADRANT_PTS: [SkPoint; 8] = [
            SkPoint::make(1.0, 0.0),
            SkPoint::make(1.0, 1.0),
            SkPoint::make(0.0, 1.0),
            SkPoint::make(-1.0, 1.0),
            SkPoint::make(-1.0, 0.0),
            SkPoint::make(-1.0, -1.0),
            SkPoint::make(0.0, -1.0),
            SkPoint::make(1.0, -1.0),
        ];
        let quadrant_weight = SK_SCALAR_ROOT2_OVER2;
        let mut conic_count = quadrant;
        for i in 0..conic_count {
            dst[i].set(QUADRANT_PTS[i * 2], QUADRANT_PTS[i * 2 + 1], QUADRANT_PTS[i * 2 + 2], quadrant_weight);
        }
        let final_p = SkPoint::make(x, y);
        let last_q = QUADRANT_PTS[quadrant * 2];
        let dot = SkPoint::dot_product(&last_q, &final_p);
        if sk_is_nan(dot) {
            return 0;
        }
        if dot < 1.0 {
            let mut off_curve = SkPoint::make(last_q.x + x, last_q.y + y);
            let cos_theta_over2 = ((1.0 + dot) / 2.0).sqrt();
            off_curve.set_length(SK_SCALAR1 / cos_theta_over2);
            if !SkPointPriv::equals_within_tolerance(&last_q, &off_curve) {
                dst[conic_count].set(last_q, off_curve, final_p, cos_theta_over2);
                conic_count += 1;
            }
        }
        let mut matrix = SkMatrix::default();
        matrix.set_sin_cos(u_start.y, u_start.x);
        if dir == SkPathDirection::CCW {
            matrix.pre_scale(SK_SCALAR1, -SK_SCALAR1);
        }
        if let Some(m) = user_matrix {
            matrix.post_concat(m);
        }
        for c in dst.iter_mut().take(conic_count) {
            matrix.map_points_in_place(&mut c.pts);
        }
        conic_count
    }
}

/// `SkEvalQuadAt(src, t)` (SkQuadCoeff).
pub fn sk_eval_quad_at(src: &[SkPoint], t: f32) -> SkPoint {
    let lane = |p0: f32, p1: f32, p2: f32| {
        let c = p0;
        let b = (p1 - c) + (p1 - c);
        let a = p2 - (p1 + p1) + c;
        (a * t + b) * t + c
    };
    SkPoint::make(lane(src[0].x, src[1].x, src[2].x), lane(src[0].y, src[1].y, src[2].y))
}

/// `SkEvalCubicAt(src, t, &loc, nullptr, nullptr)` (SkCubicCoeff).
pub fn sk_eval_cubic_at(src: &[SkPoint], t: f32) -> SkPoint {
    let lane = |p0: f32, p1: f32, p2: f32, p3: f32| {
        let a = p3 + 3.0 * (p1 - p2) - p0;
        let b = 3.0 * (p2 - (p1 + p1) + p0);
        let c = 3.0 * (p1 - p0);
        let d = p0;
        ((a * t + b) * t + c) * t + d
    };
    SkPoint::make(lane(src[0].x, src[1].x, src[2].x, src[3].x), lane(src[0].y, src[1].y, src[2].y, src[3].y))
}

impl SkConic {
    /// `SkConic::evalAt(t)` (SkConicCoeff).
    pub fn eval_at(&self, t: f32) -> SkPoint {
        let w = self.w;
        let lane = |p0: f32, p1: f32, p2: f32| {
            let p1w = p1 * w;
            let numer_c = p0;
            let numer_a = p2 - (p1w + p1w) + p0;
            let numer_b = (p1w - p0) + (p1w - p0);
            let denom_c = 1.0f32;
            let denom_b = (w - denom_c) + (w - denom_c);
            let denom_a = 0.0 - denom_b;
            let numer = (numer_a * t + numer_b) * t + numer_c;
            let denom = (denom_a * t + denom_b) * t + denom_c;
            numer / denom
        };
        SkPoint::make(
            lane(self.pts[0].x, self.pts[1].x, self.pts[2].x),
            lane(self.pts[0].y, self.pts[1].y, self.pts[2].y),
        )
    }
}
