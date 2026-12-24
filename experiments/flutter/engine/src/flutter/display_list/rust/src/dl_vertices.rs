// Port of flutter/display_list/dl_vertices.h and dl_vertices.cc.
//
// Upstream stores the vertex, texture coordinate, color and index arrays in
// one allocation after the object and finds them by offset (an offset of 0
// meaning "absent"). Here each array is its own `Option<Vec<_>>`, present
// exactly when upstream's offset would be non-zero; `size()` still reports
// upstream's byte count.
use std::sync::Arc;

use crate::dl_accumulation_rect::AccumulationRect;
use crate::dl_color::DlColor;
use crate::geometry::dl_geometry_types::{DlPoint, DlRect};

/// Defines the way in which the vertices of a DlVertices object are
/// separated into triangles into which to render.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[repr(i32)]
pub enum DlVertexMode {
    /// The vertices are taken 3 at a time to form a triangle.
    Triangles = 0,
    /// The vertices are taken in overlapping triplets to form triangles,
    /// with each triplet sharing 2 of its vertices with the preceding and
    /// following triplets.
    TriangleStrip = 1,
    /// The first vertex is taken as a central pivot and the remaining
    /// vertices are used in pairs with it to form triangles.
    TriangleFan = 2,
}

/// Upstream `sizeof(DlVertices)`, `sizeof(DlPoint)`, `sizeof(DlColor)` on
/// 64-bit (checked against clang).
const SIZEOF_DL_VERTICES: usize = 64;
const SIZEOF_DL_POINT: usize = 8;
const SIZEOF_DL_COLOR: usize = 20;

/// Flags passed to the Builder constructor to indicate that additional
/// per-vertex information will be specified.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Flags {
    pub mask: u32,
}

impl Flags {
    pub fn has_texture_coordinates(&self) -> bool {
        self.mask & 1 != 0
    }
    pub fn has_colors(&self) -> bool {
        self.mask & 2 != 0
    }
}

impl std::ops::BitOr for Flags {
    type Output = Flags;
    fn bitor(self, rhs: Flags) -> Flags {
        Flags { mask: self.mask | rhs.mask }
    }
}

impl std::ops::BitOrAssign for Flags {
    fn bitor_assign(&mut self, rhs: Flags) {
        self.mask |= rhs.mask;
    }
}

fn bytes_needed(vertex_count: i32, flags: Flags, index_count: i32) -> usize {
    // Upstream accumulates in an `int`.
    let mut needed = SIZEOF_DL_VERTICES as i32;
    needed = needed.wrapping_add(vertex_count.wrapping_mul(SIZEOF_DL_POINT as i32));
    if flags.has_texture_coordinates() {
        needed = needed.wrapping_add(vertex_count.wrapping_mul(SIZEOF_DL_POINT as i32));
    }
    if flags.has_colors() {
        needed = needed.wrapping_add(vertex_count.wrapping_mul(SIZEOF_DL_COLOR as i32));
    }
    if index_count > 0 {
        needed = needed.wrapping_add(index_count.wrapping_mul(2));
    }
    needed as usize
}

fn compute_bounds(points: Option<&[DlPoint]>, count: i32) -> DlRect {
    let mut accumulator = AccumulationRect::default();
    if let Some(points) = points {
        for point in &points[..count as usize] {
            accumulator.accumulate_point(*point);
        }
    }
    accumulator.get_bounds()
}

/// Holds all of the data (vertices, colors, indices) that describe a mesh
/// to render.
#[derive(Clone, Debug)]
pub struct DlVertices {
    mode: DlVertexMode,
    vertex_count: i32,
    vertices: Option<Vec<DlPoint>>,
    texture_coordinates: Option<Vec<DlPoint>>,
    colors: Option<Vec<DlColor>>,
    index_count: i32,
    indices: Option<Vec<u16>>,
    bounds: DlRect,
}

/// A utility class to build up a DlVertices object one set of data at a
/// time.
pub struct Builder {
    vertices: Option<DlVertices>,
    needs_vertices: bool,
    needs_texture_coords: bool,
    needs_colors: bool,
    needs_indices: bool,
    needs_bounds: bool,
}

impl Builder {
    pub const K_NONE: Flags = Flags { mask: 0 };
    pub const K_HAS_TEXTURE_COORDINATES: Flags = Flags { mask: 1 };
    pub const K_HAS_COLORS: Flags = Flags { mask: 2 };

    /// Constructs a Builder and prepares room for the required and optional
    /// data. Vertices are always required. Optional texture coordinates and
    /// optional colors are reserved depending on the `Flags`. Optional
    /// indices will be reserved if the index_count is positive (>0).
    pub fn new(mode: DlVertexMode, vertex_count: i32, flags: Flags, index_count: i32) -> Self {
        let vertex_count = vertex_count.max(0);
        let index_count = index_count.max(0);
        let present = |count: i32, wanted: bool| count > 0 && wanted;
        let vertices = DlVertices {
            mode,
            vertex_count,
            vertices: present(vertex_count, true).then(|| vec![DlPoint::default(); vertex_count as usize]),
            texture_coordinates: present(vertex_count, flags.has_texture_coordinates())
                .then(|| vec![DlPoint::default(); vertex_count as usize]),
            colors: present(vertex_count, flags.has_colors())
                .then(|| vec![zero_color(); vertex_count as usize]),
            index_count,
            indices: present(index_count, true).then(|| vec![0u16; index_count as usize]),
            // Upstream leaves bounds_ uninitialized until store_bounds or
            // build; it is always set before the object is returned.
            bounds: DlRect::default(),
        };
        Builder {
            vertices: Some(vertices),
            needs_vertices: true,
            needs_texture_coords: flags.has_texture_coordinates(),
            needs_colors: flags.has_colors(),
            needs_indices: index_count > 0,
            needs_bounds: true,
        }
    }

    /// Returns true iff the underlying object was successfully allocated.
    pub fn is_valid(&self) -> bool {
        self.vertices.is_some()
    }

    fn target(&mut self) -> &mut DlVertices {
        self.vertices.as_mut().expect("builder already built")
    }

    /// Copies the indicated list of points as vertices. `vertices` must hold
    /// at least `vertex_count` points.
    pub fn store_vertices(&mut self, vertices: &[DlPoint]) {
        debug_assert!(self.needs_vertices);
        let target = self.target();
        let count = target.vertex_count as usize;
        if let Some(dst) = target.vertices.as_mut() {
            dst.copy_from_slice(&vertices[..count]);
        }
        self.needs_vertices = false;
    }

    /// Copies the indicated list of float pairs as vertices.
    pub fn store_vertices_floats(&mut self, coordinates: &[f32]) {
        debug_assert!(self.needs_vertices);
        let target = self.target();
        if let Some(dst) = target.vertices.as_mut() {
            store_points(dst, coordinates);
        }
        self.needs_vertices = false;
    }

    /// Copies the indicated list of points as texture coordinates.
    pub fn store_texture_coordinates(&mut self, points: &[DlPoint]) {
        debug_assert!(self.needs_texture_coords);
        let target = self.target();
        let count = target.vertex_count as usize;
        if let Some(dst) = target.texture_coordinates.as_mut() {
            dst.copy_from_slice(&points[..count]);
        }
        self.needs_texture_coords = false;
    }

    /// Copies the indicated list of float pairs as texture coordinates.
    pub fn store_texture_coordinates_floats(&mut self, coordinates: &[f32]) {
        debug_assert!(self.needs_texture_coords);
        let target = self.target();
        if let Some(dst) = target.texture_coordinates.as_mut() {
            store_points(dst, coordinates);
        }
        self.needs_texture_coords = false;
    }

    /// Copies the indicated list of colors as vertex colors.
    pub fn store_colors(&mut self, colors: &[DlColor]) {
        debug_assert!(self.needs_colors);
        let target = self.target();
        let count = target.vertex_count as usize;
        if let Some(dst) = target.colors.as_mut() {
            dst.copy_from_slice(&colors[..count]);
        }
        self.needs_colors = false;
    }

    /// Copies the indicated list of 32-bit ARGB values as vertex colors.
    pub fn store_colors_argb(&mut self, colors: &[u32]) {
        debug_assert!(self.needs_colors);
        let target = self.target();
        if let Some(dst) = target.colors.as_mut() {
            for (dst, argb) in dst.iter_mut().zip(colors) {
                *dst = DlColor::from_argb(*argb);
            }
        }
        self.needs_colors = false;
    }

    /// Copies the indicated list of 16-bit indices as vertex indices.
    pub fn store_indices(&mut self, indices: &[u16]) {
        debug_assert!(self.needs_indices);
        let target = self.target();
        let count = target.index_count as usize;
        if let Some(dst) = target.indices.as_mut() {
            dst.copy_from_slice(&indices[..count]);
        }
        self.needs_indices = false;
    }

    /// Overwrite the internal bounds with a precomputed bounding rect.
    pub fn store_bounds(&mut self, bounds: DlRect) {
        self.target().bounds = bounds;
        self.needs_bounds = false;
    }

    /// Finalizes and the constructed DlVertices object. May return None if
    /// the builder was already built (upstream moves its pointer out).
    pub fn build(&mut self) -> Option<Arc<DlVertices>> {
        let mut vertices = self.vertices.take()?;
        if vertices.vertex_count <= 0 {
            // We set this to true in the constructor to make sure that they
            // call store_vertices() only once, but if there are no vertices
            // then we will not object to them never having stored any
            // vertices
            self.needs_vertices = false;
        }
        debug_assert!(!self.needs_vertices);
        debug_assert!(!self.needs_texture_coords);
        debug_assert!(!self.needs_colors);
        debug_assert!(!self.needs_indices);

        if self.needs_bounds {
            vertices.bounds = compute_bounds(vertices.vertices.as_deref(), vertices.vertex_count);
        }
        Some(Arc::new(vertices))
    }
}

/// Upstream zero-fills the color array with memset: all components 0.0 and
/// color space 0 (sRGB).
fn zero_color() -> DlColor {
    DlColor::ARGB(0.0, 0.0, 0.0, 0.0)
}

fn store_points(dst: &mut [DlPoint], src: &[f32]) {
    for (i, point) in dst.iter_mut().enumerate() {
        *point = DlPoint::new(src[i * 2], src[i * 2 + 1]);
    }
}

impl DlVertices {
    /// Constructs a DlVector with compact inline storage for all of its
    /// required and optional lists of data.
    ///
    /// Vertices are always required. Optional texture coordinates and
    /// optional colors are stored if the arguments are non-null. Optional
    /// indices will be stored iff the array argument is non-null and the
    /// index_count is positive (>0).
    #[allow(clippy::too_many_arguments)]
    pub fn make(
        mode: DlVertexMode,
        vertex_count: i32,
        vertices: Option<&[DlPoint]>,
        texture_coordinates: Option<&[DlPoint]>,
        colors: Option<&[DlColor]>,
        index_count: i32,
        indices: Option<&[u16]>,
        bounds: Option<&DlRect>,
    ) -> Option<Arc<DlVertices>> {
        let (mut vertex_count, mut texture_coordinates, mut colors) = (vertex_count, texture_coordinates, colors);
        if vertices.is_none() || vertex_count <= 0 {
            vertex_count = 0;
            texture_coordinates = None;
            colors = None;
        }
        let (mut index_count, mut indices) = (index_count, indices);
        if indices.is_none() || index_count <= 0 {
            index_count = 0;
            indices = None;
        }

        let mut flags = Flags::default();
        if texture_coordinates.is_some() {
            flags |= Builder::K_HAS_TEXTURE_COORDINATES;
        }
        if colors.is_some() {
            flags |= Builder::K_HAS_COLORS;
        }
        let mut builder = Builder::new(mode, vertex_count, flags, index_count);

        builder.store_vertices(vertices.unwrap_or(&[]));
        if let Some(texture_coordinates) = texture_coordinates {
            builder.store_texture_coordinates(texture_coordinates);
        }
        if let Some(colors) = colors {
            builder.store_colors(colors);
        }
        if let Some(indices) = indices {
            builder.store_indices(indices);
        }
        if let Some(bounds) = bounds {
            builder.store_bounds(*bounds);
        }

        builder.build()
    }

    /// Returns the size of the object including all of the inlined data.
    pub fn size(&self) -> usize {
        let mut flags = Flags::default();
        if self.texture_coordinates.is_some() {
            flags |= Builder::K_HAS_TEXTURE_COORDINATES;
        }
        if self.colors.is_some() {
            flags |= Builder::K_HAS_COLORS;
        }
        bytes_needed(self.vertex_count, flags, self.index_count)
    }

    /// Returns the bounds of the vertices.
    #[allow(non_snake_case)]
    pub fn GetBounds(&self) -> DlRect {
        self.bounds
    }

    /// Returns the vertex mode that defines how the vertices (or the indices)
    /// are turned into triangles.
    pub fn mode(&self) -> DlVertexMode {
        self.mode
    }

    /// Returns the number of vertices, which also applies to the number of
    /// texture coordinate and colors if they are provided.
    pub fn vertex_count(&self) -> i32 {
        self.vertex_count
    }

    /// Returns the vertices, or None when there are none (upstream's null
    /// pointer).
    pub fn vertex_data(&self) -> Option<&[DlPoint]> {
        self.vertices.as_deref()
    }

    pub fn texture_coordinate_data(&self) -> Option<&[DlPoint]> {
        self.texture_coordinates.as_deref()
    }

    pub fn colors(&self) -> Option<&[DlColor]> {
        self.colors.as_deref()
    }

    /// Returns the number of indices, which will be 0 if the indices are not
    /// supplied.
    pub fn index_count(&self) -> i32 {
        self.index_count
    }

    pub fn indices(&self) -> Option<&[u16]> {
        self.indices.as_deref()
    }
}

impl PartialEq for DlVertices {
    fn eq(&self, other: &DlVertices) -> bool {
        fn lists_equal<T: PartialEq>(a: Option<&[T]>, b: Option<&[T]>, count: i32) -> bool {
            match (a, b) {
                (Some(a), Some(b)) => (0..count as usize).all(|i| a[i] == b[i]),
                (a, b) => a.is_none() && b.is_none(),
            }
        }
        self.mode == other.mode
            && self.vertex_count == other.vertex_count
            && lists_equal(self.vertex_data(), other.vertex_data(), self.vertex_count)
            && lists_equal(
                self.texture_coordinate_data(),
                other.texture_coordinate_data(),
                self.vertex_count,
            )
            && lists_equal(self.colors(), other.colors(), self.vertex_count)
            && self.index_count == other.index_count
            && lists_equal(self.indices(), other.indices(), self.index_count)
    }
}
