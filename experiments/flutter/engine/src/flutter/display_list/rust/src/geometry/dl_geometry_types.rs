// Port of flutter/display_list/geometry/dl_geometry_types.h: the display
// list's names for Impeller geometry types (Skia conversions are not ported;
// Skia is out of scope for the port).
pub use impeller_geometry::matrix::Matrix as DlMatrix;
pub use impeller_geometry::point::{IPoint32 as DlIPoint, Point as DlPoint, Quad as DlQuad, Vector2 as DlVector2};
pub use impeller_geometry::rect::{IRect32 as DlIRect, Rect as DlRect};
pub use impeller_geometry::round_rect::RoundRect as DlRoundRect;
pub use impeller_geometry::round_superellipse::RoundSuperellipse as DlRoundSuperellipse;
pub use impeller_geometry::rounding_radii::RoundingRadii as DlRoundingRadii;
pub use impeller_geometry::rstransform::RSTransform as DlRSTransform;
pub use impeller_geometry::scalar::{Degrees as DlDegrees, Radians as DlRadians, Scalar as DlScalar};
pub use impeller_geometry::size::{ISize32 as DlISize, Size as DlSize};
pub use impeller_geometry::vector::Vector3 as DlVector3;

pub const K_EH_CLOSE_ENOUGH: DlScalar = impeller_geometry::constants::kEhCloseEnough;
pub const K_PI: DlScalar = impeller_geometry::constants::kPi;

pub fn dl_scalar_nearly_zero(x: DlScalar) -> bool {
    impeller_geometry::scalar::scalar_nearly_zero(x)
}

pub fn dl_scalar_nearly_zero_tol(x: DlScalar, tolerance: DlScalar) -> bool {
    impeller_geometry::scalar::scalar_nearly_zero_tol(x, tolerance)
}

pub fn dl_scalar_nearly_equal(x: DlScalar, y: DlScalar) -> bool {
    impeller_geometry::scalar::scalar_nearly_equal(x, y)
}

pub fn dl_scalar_nearly_equal_tol(x: DlScalar, y: DlScalar, tolerance: DlScalar) -> bool {
    impeller_geometry::scalar::scalar_nearly_equal_tol(x, y, tolerance)
}
