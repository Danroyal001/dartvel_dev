// flutter/impeller/geometry/geometry_asserts.h: `NumberNear` and
// `PointNear`, the two helpers the ported tessellator and stroke tests use.
//
// The geometry crate ports the whole header, but only for its own tests
// (`#[cfg(test)]`); these two are copied from that port so the crates that
// build on geometry can use them without changing it.

use impeller_geometry::point::Point;

/// `std::nexttowardf(x, y)`.
fn nexttowardf(x: f32, y: f64) -> f32 {
    if x.is_nan() || y.is_nan() {
        return (x as f64 + y) as f32;
    }
    if x as f64 == y {
        return y as f32;
    }
    if x == 0.0 {
        let tiny = f32::from_bits(1);
        return if y > 0.0 { tiny } else { -tiny };
    }
    let bits = x.to_bits();
    let up = (y > x as f64) == (x > 0.0);
    f32::from_bits(if up { bits + 1 } else { bits - 1 })
}

pub fn number_near(a: f64, b: f64) -> bool {
    if a == b {
        return true;
    }
    if a.is_nan() || b.is_nan() {
        return false;
    }

    // Up to 32 units of least precision, with a minimum step near 0.
    const kImpellerTestingMaxULP: f32 = 32.0;
    const kMinimumULPStep: f32 = 1.0 / (1 << 24) as f32;

    let adjust_step = |v: f32| -> f32 { if v.abs() < kMinimumULPStep { kMinimumULPStep.copysign(v) } else { v } };

    let step_ab = adjust_step((a - nexttowardf(a as f32, b) as f64) as f32);
    let step_ba = adjust_step((b - nexttowardf(b as f32, a) as f64) as f32);

    let ab_ulps = ((a - b) / step_ab as f64) as f32;
    let ba_ulps = ((b - a) / step_ba as f64) as f32;
    assert!(ab_ulps >= 0.0 && ba_ulps >= 0.0, "Check failed: ab_ulps >= 0 && ba_ulps >= 0");

    impeller_geometry::cxx::min(ab_ulps, ba_ulps) < kImpellerTestingMaxULP
}

pub fn point_near(a: Point, b: Point) -> bool {
    number_near(a.x as f64, b.x as f64) && number_near(a.y as f64, b.y as f64)
}

/// `EXPECT_POINT_NEAR(a, b)`.
#[macro_export]
macro_rules! expect_point_near {
    ($a:expr, $b:expr $(,)?) => {
        $crate::expect_point_near!($a, $b, "")
    };
    ($a:expr, $b:expr, $($msg:tt)+) => {{
        let (a, b) = ($a, $b);
        assert!($crate::geometry_asserts::point_near(a, b), "Points are not equal ({:?} {:?}). {}", a, b, format!($($msg)+));
    }};
}
