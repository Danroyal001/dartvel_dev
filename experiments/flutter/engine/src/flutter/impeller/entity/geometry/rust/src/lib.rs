// Not an upstream file: the crate root of the Rust port of the stroke and
// fill path geometry in flutter/impeller/entity/geometry.
//
// Each module ports the file of the same name under `..` (only the parts
// that turn a path into vertices; see README.md) and names it in its first
// line; `geometry_unittests` ports the matching tests of the upstream gtest
// file of that name.

#![forbid(unsafe_code)]
#![allow(non_upper_case_globals, non_snake_case, non_camel_case_types)]

pub mod fill_path_geometry;
pub mod geometry;
pub mod stroke_path_geometry;

#[cfg(test)]
mod geometry_unittests;
