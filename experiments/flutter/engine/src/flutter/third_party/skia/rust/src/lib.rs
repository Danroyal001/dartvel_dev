// Not an upstream file: crate root for the Rust port of the SkPath subset
// flutter/display_list uses; see README.md.
#![forbid(unsafe_code)]

pub mod core {
    pub mod sk_geometry;
    pub mod sk_matrix;
    pub mod sk_path;
    pub mod sk_path_builder;
    pub mod sk_path_data;
    pub mod sk_path_priv;
    pub mod sk_path_raw_shapes;
    pub mod sk_path_types;
    pub mod sk_point;
    pub mod sk_rect;
    pub mod sk_rrect;
    pub mod sk_scalar;
}

pub use crate::core::sk_matrix::SkMatrix;
pub use crate::core::sk_path::{SkPath, SkPathIterVerb, SkPathLegacyIter};
pub use crate::core::sk_path_builder::SkPathBuilder;
pub use crate::core::sk_path_types::{SkPathConvexity, SkPathDirection, SkPathFillType, SkPathVerb};
pub use crate::core::sk_point::{SkPoint, SkVector};
pub use crate::core::sk_rect::SkRect;
pub use crate::core::sk_rrect::{SkRRect, SkRRectType};
