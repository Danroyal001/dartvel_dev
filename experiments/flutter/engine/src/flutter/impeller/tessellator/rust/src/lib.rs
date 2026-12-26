// Not an upstream file: the crate root of the Rust port of
// flutter/impeller/tessellator.
//
// Each module ports the file of the same name under `..` and names it in its
// first line; `*_unittests` modules port the upstream gtest files of the same
// name. `core` and `testing` are not ports (see their first lines and
// README.md).

#![forbid(unsafe_code)]
#![allow(non_upper_case_globals, non_snake_case, non_camel_case_types)]

pub mod core;
pub mod geometry_asserts;
pub mod path_tessellator;
pub mod tessellator;
pub mod testing;

#[cfg(test)]
mod path_tessellator_unittests;
#[cfg(test)]
mod tessellator_unittests;
