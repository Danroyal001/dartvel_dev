// Port of flutter/display_list/dl_vertices_unittests.cc; all 26 TESTs, in
// order. The Make*/Build* tests share one data set and one set of checks
// upstream writes out per test; `check` holds those checks, and each test
// states which optional data it stores and which it expects back.
// TestEquals/TestNotEquals (testing/dl_test_equality.h) compare both ways
// with == and !=; upstream's extra Equals()/NotEquals() pointer helpers
// reduce to the same comparison for non-null values.
#![forbid(unsafe_code)]
use display_list::dl_color::DlColor;
use display_list::dl_vertices::{Builder, DlVertexMode, DlVertices, Flags};
use display_list::geometry::dl_geometry_types::{DlPoint, DlRect};

fn coords() -> [DlPoint; 3] {
    [DlPoint::new(2.0, 3.0), DlPoint::new(5.0, 6.0), DlPoint::new(15.0, 20.0)]
}
fn texture_coords() -> [DlPoint; 3] {
    [DlPoint::new(102.0, 103.0), DlPoint::new(105.0, 106.0), DlPoint::new(115.0, 120.0)]
}
fn colors() -> [DlColor; 3] {
    [DlColor::kRed(), DlColor::kCyan(), DlColor::kGreen()]
}
const INDICES: [u16; 6] = [2, 1, 0, 1, 2, 0];

fn test_equals(a: &DlVertices, b: &DlVertices) {
    assert!(a == b);
    assert!(b == a);
    assert!(!(a != b));
    assert!(!(b != a));
}

fn test_not_equals(a: &DlVertices, b: &DlVertices, label: &str) {
    assert!(!(a == b), "{label}");
    assert!(!(b == a), "{label}");
    assert!(a != b, "{label}");
    assert!(b != a, "{label}");
}

/// The checks every Make*/Build* test performs on its 3-vertex result.
fn check(vertices: &DlVertices, tex: bool, color: bool, indices: bool) {
    assert!(vertices.vertex_data().is_some());
    assert_eq!(vertices.texture_coordinate_data().is_some(), tex);
    assert_eq!(vertices.colors().is_some(), color);
    assert_eq!(vertices.indices().is_some(), indices);

    assert_eq!(vertices.GetBounds(), DlRect::make_ltrb(2.0, 3.0, 15.0, 20.0));
    assert_eq!(vertices.mode(), DlVertexMode::Triangles);
    assert_eq!(vertices.vertex_count(), 3);
    for i in 0..3 {
        assert_eq!(vertices.vertex_data().unwrap()[i], coords()[i]);
        if tex {
            assert_eq!(vertices.texture_coordinate_data().unwrap()[i], texture_coords()[i]);
        }
        if color {
            assert_eq!(vertices.colors().unwrap()[i], colors()[i]);
        }
    }
    if indices {
        assert_eq!(vertices.index_count(), 6);
        for i in 0..6 {
            assert_eq!(vertices.indices().unwrap()[i], INDICES[i]);
        }
    } else {
        assert_eq!(vertices.index_count(), 0);
    }
}

fn make(tex: bool, color: bool, index_count: i32, indices: bool) -> DlVertices {
    let (c, t, k) = (coords(), texture_coords(), colors());
    let vertices = DlVertices::make(
        DlVertexMode::Triangles,
        3,
        Some(&c),
        tex.then_some(&t[..]),
        color.then_some(&k[..]),
        index_count,
        indices.then_some(&INDICES[..]),
        None,
    );
    (*vertices.expect("vertices")).clone()
}

fn build(flags: Flags, index_count: i32) -> DlVertices {
    let mut builder = Builder::new(DlVertexMode::Triangles, 3, flags, index_count);
    builder.store_vertices(&coords());
    if flags.has_texture_coordinates() {
        builder.store_texture_coordinates(&texture_coords());
    }
    if flags.has_colors() {
        builder.store_colors(&colors());
    }
    if index_count > 0 {
        builder.store_indices(&INDICES);
    }
    (*builder.build().expect("vertices")).clone()
}

fn check_empty(vertices: &DlVertices) {
    assert_eq!(vertices.vertex_count(), 0);
    assert!(vertices.vertex_data().is_none());
    assert!(vertices.texture_coordinate_data().is_none());
    assert!(vertices.colors().is_none());
    assert_eq!(vertices.index_count(), 0);
    assert!(vertices.indices().is_none());
}

#[test]
fn make_with_zero_and_negative_vertices_and_indices() {
    let vertices1 = DlVertices::make(DlVertexMode::Triangles, 0, None, None, None, 0, None, None).unwrap();
    check_empty(&vertices1);
    let vertices2 = DlVertices::make(DlVertexMode::Triangles, -1, None, None, None, -1, None, None).unwrap();
    check_empty(&vertices2);
    test_equals(&vertices1, &vertices2);
}

#[test]
fn make_with_tex_and_color_and_indices() {
    check(&make(true, true, 6, true), true, true, true);
}

#[test]
fn make_with_tex_and_color() {
    check(&make(true, true, 6, false), true, true, false);
}

#[test]
fn make_with_tex_and_indices() {
    check(&make(true, false, 6, true), true, false, true);
}

#[test]
fn make_with_color_and_indices() {
    check(&make(false, true, 6, true), false, true, true);
}

#[test]
fn make_with_tex() {
    check(&make(true, false, 6, false), true, false, false);
}

#[test]
fn make_with_color() {
    check(&make(false, true, 6, false), false, true, false);
}

#[test]
fn make_with_indices() {
    check(&make(false, false, 6, true), false, false, true);
}

#[test]
fn make_with_no_optional_data() {
    check(&make(false, false, 6, false), false, false, false);
}

#[test]
fn make_with_indices_but_zero_index_count() {
    check(&make(false, false, 0, true), false, false, false);
}

#[test]
fn make_with_indices_but_negative_index_count() {
    check(&make(false, false, -5, true), false, false, false);
}

#[test]
fn builder_flags() {
    let mut flags = Flags::default();
    assert!(!flags.has_texture_coordinates());
    assert!(!flags.has_colors());

    flags |= Builder::K_HAS_TEXTURE_COORDINATES;
    assert!(flags.has_texture_coordinates());
    assert!(!flags.has_colors());

    flags |= Builder::K_HAS_COLORS;
    assert!(flags.has_texture_coordinates());
    assert!(flags.has_colors());

    flags = Flags::default();
    assert!(!flags.has_texture_coordinates());
    assert!(!flags.has_colors());

    flags |= Builder::K_HAS_COLORS;
    assert!(!flags.has_texture_coordinates());
    assert!(flags.has_colors());

    flags |= Builder::K_HAS_TEXTURE_COORDINATES;
    assert!(flags.has_texture_coordinates());
    assert!(flags.has_colors());

    assert!(!Builder::K_NONE.has_texture_coordinates());
    assert!(!Builder::K_NONE.has_colors());

    assert!(Builder::K_HAS_TEXTURE_COORDINATES.has_texture_coordinates());
    assert!(!Builder::K_HAS_TEXTURE_COORDINATES.has_colors());

    assert!(!Builder::K_HAS_COLORS.has_texture_coordinates());
    assert!(Builder::K_HAS_COLORS.has_colors());

    assert!((Builder::K_HAS_TEXTURE_COORDINATES | Builder::K_HAS_COLORS).has_texture_coordinates());
    assert!((Builder::K_HAS_TEXTURE_COORDINATES | Builder::K_HAS_COLORS).has_colors());
}

#[test]
fn build_with_zero_and_negative_vertices_and_indices() {
    let mut builder1 = Builder::new(DlVertexMode::Triangles, 0, Builder::K_NONE, 0);
    assert!(builder1.is_valid());
    let vertices1 = builder1.build().unwrap();
    check_empty(&vertices1);

    let mut builder2 = Builder::new(DlVertexMode::Triangles, -1, Builder::K_NONE, -1);
    assert!(builder2.is_valid());
    let vertices2 = builder2.build().unwrap();
    check_empty(&vertices2);

    test_equals(&vertices1, &vertices2);
}

#[test]
fn build_with_tex_and_color_and_indices() {
    let flags = Builder::K_HAS_TEXTURE_COORDINATES | Builder::K_HAS_COLORS;
    let vertices = build(flags, 6);
    check(&vertices, true, true, true);

    let vertices2 = build(flags, 6);
    test_equals(&vertices, &vertices2);

    let vertices3 = make(true, true, 6, true);
    test_equals(&vertices, &vertices3);
}

#[test]
fn build_with_tex_and_color() {
    check(&build(Builder::K_HAS_TEXTURE_COORDINATES | Builder::K_HAS_COLORS, 0), true, true, false);
}

#[test]
fn build_with_tex_and_indices() {
    check(&build(Builder::K_HAS_TEXTURE_COORDINATES, 6), true, false, true);
}

#[test]
fn build_with_color_and_indices() {
    check(&build(Builder::K_HAS_COLORS, 6), false, true, true);
}

#[test]
fn build_with_tex_using_points() {
    check(&build(Builder::K_HAS_TEXTURE_COORDINATES, 0), true, false, false);
}

#[test]
fn build_with_tex_using_floats() {
    let coords: [f32; 6] = [2.0, 3.0, 5.0, 6.0, 15.0, 20.0];
    let texture_coords: [f32; 6] = [102.0, 103.0, 105.0, 106.0, 115.0, 120.0];
    let mut builder = Builder::new(DlVertexMode::Triangles, 3, Builder::K_HAS_TEXTURE_COORDINATES, 0);
    builder.store_vertices_floats(&coords);
    builder.store_texture_coordinates_floats(&texture_coords);
    let vertices = builder.build().unwrap();

    assert!(vertices.vertex_data().is_some());
    assert!(vertices.texture_coordinate_data().is_some());
    assert!(vertices.colors().is_none());
    assert!(vertices.indices().is_none());

    assert_eq!(vertices.GetBounds(), DlRect::make_ltrb(2.0, 3.0, 15.0, 20.0));
    assert_eq!(vertices.mode(), DlVertexMode::Triangles);
    assert_eq!(vertices.vertex_count(), 3);
    for i in 0..3 {
        assert_eq!(vertices.vertex_data().unwrap()[i].x, coords[i * 2]);
        assert_eq!(vertices.vertex_data().unwrap()[i].y, coords[i * 2 + 1]);
        assert_eq!(vertices.texture_coordinate_data().unwrap()[i].x, texture_coords[i * 2]);
        assert_eq!(vertices.texture_coordinate_data().unwrap()[i].y, texture_coords[i * 2 + 1]);
    }
    assert_eq!(vertices.index_count(), 0);
}

#[test]
fn build_using_floats_same_as_points() {
    let vertices_points = build(Builder::K_HAS_TEXTURE_COORDINATES, 0);

    let coord_floats: [f32; 6] = [2.0, 3.0, 5.0, 6.0, 15.0, 20.0];
    let texture_coord_floats: [f32; 6] = [102.0, 103.0, 105.0, 106.0, 115.0, 120.0];
    let mut builder_floats = Builder::new(DlVertexMode::Triangles, 3, Builder::K_HAS_TEXTURE_COORDINATES, 0);
    builder_floats.store_vertices_floats(&coord_floats);
    builder_floats.store_texture_coordinates_floats(&texture_coord_floats);
    let vertices_floats = builder_floats.build().unwrap();

    test_equals(&vertices_points, &vertices_floats);
}

#[test]
fn build_with_color() {
    check(&build(Builder::K_HAS_COLORS, 0), false, true, false);
}

#[test]
fn build_with_indices() {
    check(&build(Builder::K_NONE, 6), false, false, true);
}

#[test]
fn build_with_no_optional_data() {
    check(&build(Builder::K_NONE, 0), false, false, false);
}

#[test]
fn build_with_negative_index_count() {
    check(&build(Builder::K_NONE, -5), false, false, false);
}

#[test]
fn test_equals_case() {
    let vertices1 = make(true, true, 6, true);
    let vertices2 = make(true, true, 6, true);
    test_equals(&vertices1, &vertices2);
}

#[test]
fn test_not_equals_case() {
    let coords = [
        DlPoint::new(2.0, 3.0),
        DlPoint::new(5.0, 6.0),
        DlPoint::new(15.0, 20.0),
        DlPoint::new(53.0, 62.0),
    ];
    let wrong_coords = [
        DlPoint::new(2.0, 3.0),
        DlPoint::new(5.0, 6.0),
        DlPoint::new(15.0, 20.0),
        DlPoint::new(57.0, 62.0),
    ];
    let texture_coords = [
        DlPoint::new(102.0, 103.0),
        DlPoint::new(105.0, 106.0),
        DlPoint::new(115.0, 120.0),
        DlPoint::new(153.0, 162.0),
    ];
    let wrong_texture_coords = [
        DlPoint::new(102.0, 103.0),
        DlPoint::new(105.0, 106.0),
        DlPoint::new(115.0, 121.0),
        DlPoint::new(153.0, 162.0),
    ];
    let colors = [DlColor::kRed(), DlColor::kCyan(), DlColor::kGreen(), DlColor::kMagenta()];
    let wrong_colors = [DlColor::kRed(), DlColor::kBlue(), DlColor::kGreen(), DlColor::kMagenta()];
    let indices: [u16; 9] = [2, 1, 0, 1, 2, 0, 1, 2, 3];
    let wrong_indices: [u16; 9] = [2, 1, 0, 1, 2, 0, 2, 3, 1];

    let make = |mode, count, c: &[DlPoint], t: &[DlPoint], k: &[DlColor], index_count, i: &[u16]| {
        DlVertices::make(mode, count, Some(c), Some(t), Some(k), index_count, Some(i), None).unwrap()
    };
    use DlVertexMode::{TriangleFan, Triangles};
    let vertices1 = make(Triangles, 4, &coords, &texture_coords, &colors, 9, &indices);

    let cases = [
        (make(TriangleFan, 4, &coords, &texture_coords, &colors, 9, &indices), "vertex mode differs"),
        (make(Triangles, 3, &coords, &texture_coords, &colors, 9, &indices), "vertex count differs"),
        (make(Triangles, 4, &wrong_coords, &texture_coords, &colors, 9, &indices), "vertex coordinates differ"),
        (make(Triangles, 4, &coords, &wrong_texture_coords, &colors, 9, &indices), "texture coordinates differ"),
        (make(Triangles, 4, &coords, &texture_coords, &wrong_colors, 9, &indices), "colors differ"),
        (make(Triangles, 4, &coords, &texture_coords, &colors, 6, &indices), "index count differs"),
        (make(Triangles, 4, &coords, &texture_coords, &colors, 9, &wrong_indices), "indices differ"),
    ];
    for (vertices2, label) in &cases {
        test_not_equals(&vertices1, vertices2, label);
    }
}
