// flutter/impeller/entity/geometry/fill_path_geometry.h,
// fill_path_geometry.cc
//
// A filled path, convex or not, is the tessellator's convex fan or strip of
// its polyline; a path that is not known to be convex is drawn through the
// stencil with its fill rule (`GetResultMode`), which is how Impeller fills
// concave paths. `FillPathSourceGeometry`'s subclasses (`FillPathGeometry`,
// `FillPathFromSourceGeometry`, `FillDiffRoundRectGeometry`) become one
// struct generic over the `PathSource` they supply; `FillPathGeometry` takes
// any path source (upstream takes a DlPath, see stroke_path_geometry.rs).

use impeller_geometry::matrix::Matrix;
use impeller_geometry::path_source::{FillType, PathSource};
use impeller_geometry::rect::{IRect, Rect};
use impeller_geometry::round_rect::{DiffRoundRectPathSource, RoundRect};
use impeller_tessellator::core::{BufferView, IndexType, PrimitiveType, VertexBuffer};

use crate::geometry::{ContentContext, Entity, Geometry, GeometryResult, Mode};

pub struct FillPathSourceGeometry<P: PathSource> {
    inner_rect_: Option<Rect>,
    source_: P,
}

pub type FillPathGeometry<P> = FillPathSourceGeometry<P>;
pub type FillDiffRoundRectGeometry = FillPathSourceGeometry<DiffRoundRectPathSource>;

impl<P: PathSource> FillPathSourceGeometry<P> {
    /// `FillPathGeometry(path, inner_rect)`.
    pub fn new(path: P, inner_rect: Option<Rect>) -> Self {
        FillPathSourceGeometry { inner_rect_: inner_rect, source_: path }
    }

    /// `FillPathFromSourceGeometry(source)`.
    pub fn from_source(source: P) -> Self {
        FillPathSourceGeometry::new(source, None)
    }

    pub fn get_source(&self) -> &P {
        &self.source_
    }
}

impl FillDiffRoundRectGeometry {
    pub fn new_diff_round_rect(outer: &RoundRect, inner: &RoundRect) -> Self {
        FillPathSourceGeometry::new(DiffRoundRectPathSource::new(outer, inner), None)
    }
}

impl<P: PathSource> Geometry for FillPathSourceGeometry<P> {
    fn get_position_buffer(&self, renderer: &mut ContentContext, entity: &Entity) -> GeometryResult {
        let bounding_box = self.get_source().get_bounds();
        if bounding_box.is_empty() {
            return GeometryResult {
                type_: PrimitiveType::kTriangle,
                vertex_buffer: VertexBuffer {
                    vertex_buffer: BufferView::default(),
                    index_buffer: BufferView::default(),
                    vertex_count: 0,
                    index_type: IndexType::k16bit,
                },
                transform: entity.orthographic_transform * entity.transform,
                mode: Mode::kNormal,
            };
        }

        let supports_primitive_restart = renderer.supports_primitive_restart;
        let supports_triangle_fan = renderer.supports_triangle_fan && supports_primitive_restart;
        let vertex_buffer = renderer.tessellator.tessellate_convex(
            self.get_source(),
            &mut renderer.transients_data_buffer,
            &mut renderer.transients_indexes_buffer,
            entity.transform.get_max_basis_length_xy(),
            /*supports_primitive_restart=*/ supports_primitive_restart,
            /*supports_triangle_fan=*/ supports_triangle_fan,
        );

        GeometryResult {
            type_: if supports_triangle_fan { PrimitiveType::kTriangleFan } else { PrimitiveType::kTriangleStrip },
            vertex_buffer,
            transform: entity.shader_transform,
            mode: self.get_result_mode(),
        }
    }

    fn get_result_mode(&self) -> Mode {
        let source = self.get_source();
        let bounding_box = source.get_bounds();
        if source.is_convex() || bounding_box.is_empty() {
            return Mode::kNormal;
        }

        match source.get_fill_type() {
            FillType::kNonZero => Mode::kNonZero,
            FillType::kOdd => Mode::kEvenOdd,
        }
    }

    fn get_coverage(&self, transform: &Matrix) -> Option<Rect> {
        Some(self.get_source().get_bounds().transform_and_clip_bounds(transform))
    }

    fn covers_area(&self, transform: &Matrix, rect: &IRect) -> bool {
        let Some(inner_rect) = self.inner_rect_ else {
            return false;
        };
        if !transform.is_translation_scale_only() {
            return false;
        }
        let coverage = inner_rect.transform_bounds(transform);
        coverage.contains_rect_of(rect)
    }
}
