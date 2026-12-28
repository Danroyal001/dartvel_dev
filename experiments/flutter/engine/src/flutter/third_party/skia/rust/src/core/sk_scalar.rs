// skia include/core/SkScalar.h, include/private/SkFloatingPoint.h,
// src/core/SkFloatBits.h, src/utils/SkFloatUtils.h (the parts SkPath uses).
//
// Every helper keeps the C++ evaluation order: Rust never contracts a
// multiply and an add, and the C++ oracle is built for baseline x86-64, which
// has no FMA, so the two compute the same bits.

pub type SkScalar = f32;

pub const SK_SCALAR1: f32 = 1.0;
pub const SK_SCALAR_HALF: f32 = 0.5;
pub const SK_SCALAR_PI: f32 = 3.14159265;
pub const SK_SCALAR_ROOT2_OVER2: f32 = 0.707106781;
pub const SK_SCALAR_NEARLY_ZERO: f32 = SK_SCALAR1 / (1 << 12) as f32;
pub const SK_SCALAR_SIN_COS_NEARLY_ZERO: f32 = SK_SCALAR1 / (1 << 16) as f32;
pub const SK_SCALAR_MAX: f32 = 3.402823466e+38;

/// `std::min(a, b)`: `(b < a) ? b : a`, which keeps `a` on ties and NaN.
#[inline]
pub fn std_min(a: f32, b: f32) -> f32 {
    if b < a { b } else { a }
}

/// `std::max(a, b)`: `(a < b) ? b : a`.
#[inline]
pub fn std_max(a: f32, b: f32) -> f32 {
    if a < b { b } else { a }
}

#[inline]
pub fn sk_is_nan(x: f32) -> bool {
    x != x
}

/// `SkIsFinite(x, values...)`: `x - x` times every value is 0 or NaN.
#[inline]
pub fn sk_is_finite(values: &[f32]) -> bool {
    let mut prod = values[0] - values[0];
    for v in &values[1..] {
        prod *= *v;
    }
    prod == prod
}

#[inline]
pub fn sk_is_finite_f64(values: &[f64]) -> bool {
    let mut prod = values[0] - values[0];
    for v in &values[1..] {
        prod *= *v;
    }
    prod == prod
}

/// `sk_float_midpoint`: computed in double to avoid overflow.
#[inline]
pub fn sk_float_midpoint(a: f32, b: f32) -> f32 {
    (0.5 * (a as f64 + b as f64)) as f32
}

#[inline]
pub fn sk_scalar_nearly_zero(x: f32) -> bool {
    sk_scalar_nearly_zero_tol(x, SK_SCALAR_NEARLY_ZERO)
}

#[inline]
pub fn sk_scalar_nearly_zero_tol(x: f32, tolerance: f32) -> bool {
    x.abs() <= tolerance
}

#[inline]
pub fn sk_scalar_nearly_equal(x: f32, y: f32) -> bool {
    (x - y).abs() <= SK_SCALAR_NEARLY_ZERO
}

#[inline]
pub fn sk_scalar_sign_as_int(x: f32) -> i32 {
    if x < 0.0 {
        -1
    } else {
        (x > 0.0) as i32
    }
}

#[inline]
pub fn sk_degrees_to_radians(degrees: f32) -> f32 {
    degrees * (SK_SCALAR_PI / 180.0)
}

/// `SkScalarSin`: `(float)std::sin(float)`, i.e. libm's `sinf`.
#[inline]
pub fn sk_scalar_sin(radians: f32) -> f32 {
    radians.sin()
}

#[inline]
pub fn sk_scalar_cos(radians: f32) -> f32 {
    radians.cos()
}

#[inline]
pub fn sk_scalar_sin_snap_to_zero(radians: f32) -> f32 {
    let v = sk_scalar_sin(radians);
    if sk_scalar_nearly_zero_tol(v, SK_SCALAR_SIN_COS_NEARLY_ZERO) { 0.0 } else { v }
}

#[inline]
pub fn sk_scalar_cos_snap_to_zero(radians: f32) -> f32 {
    let v = sk_scalar_cos(radians);
    if sk_scalar_nearly_zero_tol(v, SK_SCALAR_SIN_COS_NEARLY_ZERO) { 0.0 } else { v }
}

/// `SkScalarMod`: `std::fmod`, which Rust's `%` on floats is.
#[inline]
pub fn sk_scalar_mod(x: f32, y: f32) -> f32 {
    x % y
}

/// `SkScalarInterp(A, B, t)`: `A + (B - A) * t`.
#[inline]
pub fn sk_scalar_interp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

/// `SkScalarCopySign`.
#[inline]
pub fn sk_scalar_copy_sign(x: f32, y: f32) -> f32 {
    x.copysign(y)
}

/// `SkFloatAs2sCompliment`: the bits as a signed integer that orders like
/// the float, with -0 and +0 both 0.
#[inline]
pub fn sk_float_as_2s_compliment(x: f32) -> i32 {
    let bits = x.to_bits() as i32;
    if bits < 0 {
        // sign-magnitude to 2's complement
        (bits & 0x7FFF_FFFF).wrapping_neg()
    } else {
        bits
    }
}

/// `nextafterf(x, 0.0f)` for the finite, non-negative values
/// `SkScaleToSides` passes, generalised to any sign.
pub fn nextafterf_toward_zero(x: f32) -> f32 {
    if x.is_nan() || x == 0.0 {
        return x;
    }
    f32::from_bits(x.to_bits() - 1)
}

/// `SkFloatingPoint<float, 4>(a).AlmostEquals(SkFloatingPoint<float, 4>(b))`.
pub fn sk_float_almost_equals_ulps4(a: f32, b: f32) -> bool {
    fn is_nan(bits: u32) -> bool {
        (bits & 0x7F80_0000) == 0x7F80_0000 && (bits & 0x007F_FFFF) != 0
    }
    fn biased(sam: u32) -> u32 {
        if sam & 0x8000_0000 != 0 { (!sam).wrapping_add(1) } else { 0x8000_0000 | sam }
    }
    let (ab, bb) = (a.to_bits(), b.to_bits());
    if is_nan(ab) || is_nan(bb) {
        return false;
    }
    let (b1, b2) = (biased(ab), biased(bb));
    let dist = if b1 >= b2 { b1 - b2 } else { b2 - b1 };
    dist <= 4
}
