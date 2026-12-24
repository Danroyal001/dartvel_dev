// flutter/impeller/entity/geometry/geometry.h, geometry.cc: the parts the
// stroke and fill path geometry use (`kMinStrokeSize`, `GeometryResult`,
// `ComputeStrokeAlphaCoverage` and the `Geometry` interface).
//
// `GetPositionBuffer` takes a `ContentContext`, an `Entity` and a
// `RenderPass` upstream. Those belong to the renderer, which is not ported;
// `ContentContext` and `Entity` here carry exactly what the path geometry
// reads from the three: the tessellator, the two transient host buffers and
// the device's primitive-restart and triangle-fan support (from the
// renderer), and the entity's transform with the shader and orthographic
// transforms the pass would compute for it.

use impeller_geometry::matrix::Matrix;
use impeller_geometry::rect::{IRect, Rect};
use impeller_geometry::scalar::Scalar;
use impeller_tessellator::core::{HostBuffer, IndexType, PrimitiveType, VertexBuffer};
use impeller_tessellator::tessellator::Tessellator;

pub const kMinStrokeSize: Scalar = 1.0;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Mode {
    /// The geometry has no overlapping triangles.
    #[default]
    kNormal,
    /// The geometry may have overlapping triangles. The geometry should be
    /// stenciled with the NonZero fill rule.
    kNonZero,
    /// The geometry may have overlapping triangles. The geometry should be
    /// stenciled with the EvenOdd fill rule.
    kEvenOdd,
    /// The geometry may have overlapping triangles, but they should not
    /// overdraw or cancel each other out. This is a special case for stroke
    /// geometry.
    kPreventOverdraw,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct GeometryResult {
    pub type_: PrimitiveType,
    pub vertex_buffer: VertexBuffer,
    pub transform: Matrix,
    pub mode: Mode,
}

impl Default for GeometryResult {
    fn default() -> GeometryResult {
        GeometryResult {
            type_: PrimitiveType::kTriangleStrip,
            vertex_buffer: VertexBuffer::default(),
            transform: Matrix::default(),
            mode: Mode::kNormal,
        }
    }
}

/// What `GetPositionBuffer` reads from upstream's `ContentContext`.
pub struct ContentContext {
    pub tessellator: Tessellator,
    pub transients_data_buffer: HostBuffer,
    pub transients_indexes_buffer: HostBuffer,
    pub supports_primitive_restart: bool,
    pub supports_triangle_fan: bool,
}

impl ContentContext {
    pub fn new(supports_32bit_primitive_indices: bool) -> ContentContext {
        ContentContext {
            tessellator: Tessellator::new(supports_32bit_primitive_indices),
            transients_data_buffer: HostBuffer::new(),
            transients_indexes_buffer: HostBuffer::new(),
            supports_primitive_restart: false,
            supports_triangle_fan: false,
        }
    }
}

/// What `GetPositionBuffer` reads from upstream's `Entity` and `RenderPass`.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Entity {
    /// `entity.GetTransform()`.
    pub transform: Matrix,
    /// `entity.GetShaderTransform(pass)`.
    pub shader_transform: Matrix,
    /// `pass.GetOrthographicTransform()`.
    pub orthographic_transform: Matrix,
}

pub trait Geometry {
    fn get_position_buffer(&self, renderer: &mut ContentContext, entity: &Entity) -> GeometryResult;

    fn get_result_mode(&self) -> Mode {
        Mode::kNormal
    }

    /// The coverage rectangle of this geometry, transformed by the
    /// `transform` argument.
    fn get_coverage(&self, transform: &Matrix) -> Option<Rect>;

    /// Determines if this geometry, transformed by the given `transform`,
    /// will completely cover all of the pixels within the given integer
    /// `rect` (conservatively: `false` when it cannot be proven).
    fn covers_area(&self, _transform: &Matrix, _rect: &IRect) -> bool {
        false
    }

    fn compute_alpha_coverage(&self, _transform: &Matrix) -> Scalar {
        1.0
    }
}

/// `kEmptyResult`.
pub fn empty_result() -> GeometryResult {
    GeometryResult {
        vertex_buffer: VertexBuffer { index_type: IndexType::kNone, ..VertexBuffer::default() },
        ..GeometryResult::default()
    }
}

/// Compute an alpha value to simulate lower coverage of fractional pixel
/// strokes.
pub fn compute_stroke_alpha_coverage(transform: &Matrix, stroke_width: Scalar) -> Scalar {
    let scaled_stroke_width = transform.get_max_basis_length_xy() * stroke_width;
    if scaled_stroke_width == 0.0 || scaled_stroke_width >= kMinStrokeSize {
        return 1.0;
    }
    // This scalling is eyeballed from Skia.
    impeller_geometry::cxx::clamp(scaled_stroke_width * 2.0f32, 0.0f32, 1.0f32)
}

/// `Geometry::MakeFillPath`.
pub fn make_fill_path<P: impeller_geometry::path_source::PathSource>(
    path: P,
    inner_rect: Option<Rect>,
) -> crate::fill_path_geometry::FillPathGeometry<P> {
    crate::fill_path_geometry::FillPathGeometry::new(path, inner_rect)
}

/// `Geometry::MakeStrokePath`.
pub fn make_stroke_path<P: impeller_geometry::path_source::PathSource>(
    path: P,
    stroke: &impeller_geometry::stroke_parameters::StrokeParameters,
) -> crate::stroke_path_geometry::StrokePathGeometry<P> {
    // Skia behaves like this.
    let mut parameters = *stroke;
    if parameters.miter_limit < 0.0 {
        parameters.miter_limit = 4.0;
    }
    crate::stroke_path_geometry::StrokePathGeometry::new_path(path, &parameters)
}
