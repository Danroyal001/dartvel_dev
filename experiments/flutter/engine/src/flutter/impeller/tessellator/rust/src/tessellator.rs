// flutter/impeller/tessellator/tessellator.h, tessellator.cc
//
// `VertexGenerator` is a trait; the vertex callback (`TessellatedVertexProc`,
// a `std::function<void(const Point&)>`) is `&mut dyn FnMut(&Point)`. The
// templates over the index type (`uint16_t`, `uint32_t`) are generic over
// `IndexValue`. Vertex and index data are written into `HostBuffer` bytes
// (`core.rs`) in the machine's byte order, as upstream writes them through a
// `Point*` and an `IndexT*`.
//
// The trig vectors upstream caches per division count in the tessellator
// (`precomputed_trigs_`) and hands out by reference are shared `Rc`s here.

use std::cell::RefCell;
use std::ops::Index;
use std::rc::Rc;

use impeller_geometry::arc::{Arc, Iteration};
use impeller_geometry::constants::{kEhCloseEnough, kPiOver2, kPiOver4};
use impeller_geometry::matrix::Matrix;
use impeller_geometry::path_source::PathSource;
use impeller_geometry::point::{Point, Vector2};
use impeller_geometry::rect::Rect;
use impeller_geometry::scalar::{Radians, Scalar};
use impeller_geometry::size::Size;
use impeller_geometry::stroke_parameters::Cap;
use impeller_geometry::trig::Trig;

use crate::core::{BufferView, HostBuffer, IndexType, PrimitiveType, VertexBuffer};
use crate::path_tessellator::{PathTessellator, VertexWriter};

const FILE: &str = "flutter/impeller/tessellator/tessellator.cc";
const HEADER: &str = "flutter/impeller/tessellator/tessellator.h";

/// The size of the point arena buffer stored on the tessellator.
pub const kPointArenaSize: usize = 4096;

const kPrecomputedDivisionCount: i32 = 1024;

#[rustfmt::skip]
static kPrecomputedDivisions: [i32; kPrecomputedDivisionCount as usize] = [
    1,  2,  3,  4,  4,  4,  5,  5,  5,  6,  6,  6,  7,  7,  7,  7,
    8,  8,  8,  8,  8,  9,  9,  9,  9,  9,  9, 10, 10, 10, 10, 10,
    10, 11, 11, 11, 11, 11, 11, 11, 12, 12, 12, 12, 12, 12, 12, 13,
    13, 13, 13, 13, 13, 13, 13, 14, 14, 14, 14, 14, 14, 14, 14, 14,
    15, 15, 15, 15, 15, 15, 15, 15, 15, 16, 16, 16, 16, 16, 16, 16,
    16, 16, 16, 16, 17, 17, 17, 17, 17, 17, 17, 17, 17, 17, 18, 18,
    18, 18, 18, 18, 18, 18, 18, 18, 18, 18, 19, 19, 19, 19, 19, 19,
    19, 19, 19, 19, 19, 19, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20,
    20, 20, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21,
    22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 23, 23, 23,
    23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 24, 24, 24, 24,
    24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 25, 25, 25, 25, 25,
    25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 26, 26, 26, 26, 26,
    26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 27, 27, 27, 27,
    27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 28, 28, 28,
    28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 29,
    29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29,
    29, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30,
    30, 30, 30, 30, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31,
    31, 31, 31, 31, 31, 31, 31, 31, 32, 32, 32, 32, 32, 32, 32, 32,
    32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 33, 33, 33,
    33, 33, 33, 33, 33, 33, 33, 33, 33, 33, 33, 33, 33, 33, 33, 33,
    33, 33, 34, 34, 34, 34, 34, 34, 34, 34, 34, 34, 34, 34, 34, 34,
    34, 34, 34, 34, 34, 34, 34, 35, 35, 35, 35, 35, 35, 35, 35, 35,
    35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 36, 36,
    36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36,
    36, 36, 36, 36, 36, 37, 37, 37, 37, 37, 37, 37, 37, 37, 37, 37,
    37, 37, 37, 37, 37, 37, 37, 37, 37, 37, 37, 37, 38, 38, 38, 38,
    38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38,
    38, 38, 38, 38, 38, 39, 39, 39, 39, 39, 39, 39, 39, 39, 39, 39,
    39, 39, 39, 39, 39, 39, 39, 39, 39, 39, 39, 39, 39, 39, 40, 40,
    40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40,
    40, 40, 40, 40, 40, 40, 40, 41, 41, 41, 41, 41, 41, 41, 41, 41,
    41, 41, 41, 41, 41, 41, 41, 41, 41, 41, 41, 41, 41, 41, 41, 41,
    41, 41, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42,
    42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 43, 43, 43, 43,
    43, 43, 43, 43, 43, 43, 43, 43, 43, 43, 43, 43, 43, 43, 43, 43,
    43, 43, 43, 43, 43, 43, 43, 43, 44, 44, 44, 44, 44, 44, 44, 44,
    44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44,
    44, 44, 44, 44, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45,
    45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45,
    45, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46,
    46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 47,
    47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47,
    47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 48, 48, 48,
    48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48,
    48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 49, 49, 49, 49,
    49, 49, 49, 49, 49, 49, 49, 49, 49, 49, 49, 49, 49, 49, 49, 49,
    49, 49, 49, 49, 49, 49, 49, 49, 49, 49, 49, 50, 50, 50, 50, 50,
    50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50,
    50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 51, 51, 51, 51, 51,
    51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51,
    51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 52, 52, 52, 52,
    52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 52,
    52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 52, 53, 53, 53,
    53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53,
    53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 53, 54,
    54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54,
    54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54,
    54, 54, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55,
    55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55, 55,
    55, 55, 55, 55, 55, 56, 56, 56, 56, 56, 56, 56, 56, 56, 56, 56,
    56, 56, 56, 56, 56, 56, 56, 56, 56, 56, 56, 56, 56, 56, 56, 56,
    56, 56, 56, 56, 56, 56, 56, 56, 56, 57, 57, 57, 57, 57, 57, 57,
];

/// `ComputeQuadrantDivisions`. Upstream converts `ceil(pixel_radius)` to
/// `int`, which is undefined for NaN and for radii of 2^31 and more (on
/// x86-64 the conversion gives INT_MIN and the table is read out of bounds);
/// here it saturates, so NaN takes the table's first entry and huge radii
/// the acos formula.
fn compute_quadrant_divisions(pixel_radius: Scalar) -> usize {
    if pixel_radius <= 0.0 {
        return 1;
    }
    let radius_index = pixel_radius.ceil() as i32;
    if radius_index < kPrecomputedDivisionCount {
        return kPrecomputedDivisions[radius_index as usize] as usize;
    }

    // For a circle with N divisions per quadrant, the maximum deviation of
    // the polgyon approximation from the true circle will be at the center
    // of the base of each triangular pie slice. We can compute that distance
    // by finding the midpoint of the line of the first slice and compare
    // its distance from the center of the circle to the radius. We will aim
    // to have the length of that bisector to be within |kCircleTolerance|
    // from the radius in pixels.
    //
    // (Upstream's derivation continues: N = ceil(kPi / 4 / acos(1 - k)) with
    // k = tolerance / radius, https://math.stackexchange.com/a/4132095.)
    let k: f64 = (Tessellator::kCircleTolerance / pixel_radius) as f64;
    (kPiOver4 as f64 / (1.0 - k).acos()).ceil() as usize
}

/// The index types `ConvexTessellatorImpl` and the vertex writers are
/// instantiated with.
pub trait IndexValue: Copy + Default + PartialEq + std::fmt::Debug + 'static {
    const SIZE: usize;
    /// `IndexTypeFor<IndexT>()`.
    const INDEX_TYPE: IndexType;
    /// `static_cast<IndexT>(-1)`, the primitive restart index.
    const RESTART: Self;
    /// The implicit `size_t` to `IndexT` conversion (keeps the low bits).
    fn from_size(value: usize) -> Self;
    fn write_ne(self, bytes: &mut [u8]);
}

impl IndexValue for u16 {
    const SIZE: usize = 2;
    const INDEX_TYPE: IndexType = IndexType::k16bit;
    const RESTART: u16 = u16::MAX;
    #[inline]
    fn from_size(value: usize) -> u16 {
        value as u16
    }
    #[inline]
    fn write_ne(self, bytes: &mut [u8]) {
        bytes[..2].copy_from_slice(&self.to_ne_bytes());
    }
}

impl IndexValue for u32 {
    const SIZE: usize = 4;
    const INDEX_TYPE: IndexType = IndexType::k32bit;
    const RESTART: u32 = u32::MAX;
    #[inline]
    fn from_size(value: usize) -> u32 {
        value as u32
    }
    #[inline]
    fn write_ne(self, bytes: &mut [u8]) {
        bytes[..4].copy_from_slice(&self.to_ne_bytes());
    }
}

/// `sizeof(Point)`, `alignof(Point)`.
const kPointSize: usize = 8;
const kPointAlign: usize = 4;

#[inline]
fn write_point(bytes: &mut [u8], index: usize, point: Point) {
    let at = index * kPointSize;
    bytes[at..at + 4].copy_from_slice(&point.x.to_ne_bytes());
    bytes[at + 4..at + 8].copy_from_slice(&point.y.to_ne_bytes());
}

#[inline]
fn write_index<IndexT: IndexValue>(bytes: &mut [u8], index: usize, value: IndexT) {
    value.write_ne(&mut bytes[index * IndexT::SIZE..]);
}

/// A vertex writer that generates a triangle fan and requires primitive
/// restart.
struct FanPathVertexWriter<'a, IndexT: IndexValue> {
    count_: usize,
    index_count_: usize,
    point_buffer_: &'a mut [u8],
    index_buffer_: &'a mut [u8],
    _index: std::marker::PhantomData<IndexT>,
}

impl<'a, IndexT: IndexValue> FanPathVertexWriter<'a, IndexT> {
    fn new(point_buffer: &'a mut [u8], index_buffer: &'a mut [u8]) -> Self {
        FanPathVertexWriter {
            count_: 0,
            index_count_: 0,
            point_buffer_: point_buffer,
            index_buffer_: index_buffer,
            _index: std::marker::PhantomData,
        }
    }
}

impl<IndexT: IndexValue> VertexWriter for FanPathVertexWriter<'_, IndexT> {
    fn end_contour(&mut self) {
        if self.count_ == 0 {
            return;
        }
        write_index(self.index_buffer_, self.index_count_, IndexT::RESTART);
        self.index_count_ += 1;
    }

    fn write(&mut self, point: Point) {
        write_index(self.index_buffer_, self.index_count_, IndexT::from_size(self.count_));
        self.index_count_ += 1;
        write_point(self.point_buffer_, self.count_, point);
        self.count_ += 1;
    }
}

/// A vertex writer that generates a triangle strip and requires
/// primitive restart.
struct StripPathVertexWriter<'a, IndexT: IndexValue> {
    count_: usize,
    index_count_: usize,
    contour_start_: usize,
    point_buffer_: &'a mut [u8],
    index_buffer_: &'a mut [u8],
    _index: std::marker::PhantomData<IndexT>,
}

impl<'a, IndexT: IndexValue> StripPathVertexWriter<'a, IndexT> {
    fn new(point_buffer: &'a mut [u8], index_buffer: &'a mut [u8]) -> Self {
        StripPathVertexWriter {
            count_: 0,
            index_count_: 0,
            contour_start_: 0,
            point_buffer_: point_buffer,
            index_buffer_: index_buffer,
            _index: std::marker::PhantomData,
        }
    }

    #[inline]
    fn push_index(&mut self, value: usize) {
        write_index(self.index_buffer_, self.index_count_, IndexT::from_size(value));
        self.index_count_ += 1;
    }
}

impl<IndexT: IndexValue> VertexWriter for StripPathVertexWriter<'_, IndexT> {
    fn end_contour(&mut self) {
        if self.count_ == 0 || self.contour_start_ == self.count_ - 1 {
            // Empty or first contour.
            return;
        }

        let start = self.contour_start_;
        let end = self.count_ - 1;

        self.push_index(start);

        let mut a = start + 1;
        let mut b = end;
        while a < b {
            self.push_index(a);
            self.push_index(b);
            a += 1;
            b -= 1;
        }
        if a == b {
            self.push_index(a);
        }

        self.contour_start_ = self.count_;
        write_index(self.index_buffer_, self.index_count_, IndexT::RESTART);
        self.index_count_ += 1;
    }

    fn write(&mut self, point: Point) {
        write_point(self.point_buffer_, self.count_, point);
        self.count_ += 1;
    }
}

/// A vertex writer that has no hardware requirements.
struct GLESPathVertexWriter<'a, IndexT: IndexValue> {
    previous_contour_odd_points_: bool,
    contour_start_: usize,
    points_: &'a mut Vec<Point>,
    indices_: &'a mut Vec<IndexT>,
}

impl<IndexT: IndexValue> GLESPathVertexWriter<'_, IndexT> {
    #[inline]
    fn push(&mut self, value: usize) {
        self.indices_.push(IndexT::from_size(value));
    }
}

impl<IndexT: IndexValue> VertexWriter for GLESPathVertexWriter<'_, IndexT> {
    fn end_contour(&mut self) {
        if self.points_.is_empty() || self.contour_start_ == self.points_.len() - 1 {
            // Empty or first contour.
            return;
        }

        let start = self.contour_start_;
        let mut end = self.points_.len() - 1;
        // All filled paths are drawn as if they are closed, but if
        // there is an explicit close then a lineTo to the origin
        // is inserted. This point isn't strictly necesary to
        // correctly render the shape and can be dropped.
        if self.points_[end] == self.points_[start] {
            end -= 1;
        }

        // Triangle strip break for subsequent contours
        if self.contour_start_ != 0 {
            let back = *self.indices_.last().unwrap();
            self.indices_.push(back);
            self.push(start);
            self.push(start);

            // If the contour has an odd number of points, insert an extra point when
            // bridging to the next contour to preserve the correct triangle winding
            // order.
            if self.previous_contour_odd_points_ {
                self.push(start);
            }
        } else {
            self.push(start);
        }

        let mut a = start + 1;
        let mut b = end;
        while a < b {
            self.push(a);
            self.push(b);
            a += 1;
            b -= 1;
        }
        if a == b {
            self.push(a);
            self.previous_contour_odd_points_ = false;
        } else {
            self.previous_contour_odd_points_ = true;
        }
        self.contour_start_ = self.points_.len();
    }

    fn write(&mut self, point: Point) {
        self.points_.push(point);
    }
}

fn do_tessellate_convex_internal<IndexT: IndexValue>(
    path: &dyn PathSource,
    point_buffer: &mut Vec<Point>,
    index_buffer: &mut Vec<IndexT>,
    tolerance: Scalar,
) {
    point_buffer.clear();
    index_buffer.clear();

    let mut writer = GLESPathVertexWriter {
        previous_contour_odd_points_: false,
        contour_start_: 0,
        points_: point_buffer,
        indices_: index_buffer,
    };

    PathTessellator::path_to_filled_vertices(path, &mut writer, tolerance);
}

fn point_bytes(points: &[Point]) -> Vec<u8> {
    let mut bytes = vec![0u8; points.len() * kPointSize];
    for (index, point) in points.iter().enumerate() {
        write_point(&mut bytes, index, *point);
    }
    bytes
}

fn index_bytes<IndexT: IndexValue>(indices: &[IndexT]) -> Vec<u8> {
    let mut bytes = vec![0u8; indices.len() * IndexT::SIZE];
    for (index, value) in indices.iter().enumerate() {
        write_index(&mut bytes, index, *value);
    }
    bytes
}

trait ConvexTessellator {
    fn tessellate_convex(
        &mut self,
        path: &dyn PathSource,
        data_host_buffer: &mut HostBuffer,
        indexes_host_buffer: &mut HostBuffer,
        tolerance: Scalar,
        supports_primitive_restart: bool,
        supports_triangle_fan: bool,
    ) -> VertexBuffer;
}

struct ConvexTessellatorImpl<IndexT: IndexValue> {
    point_buffer_: Vec<Point>,
    index_buffer_: Vec<IndexT>,
}

impl<IndexT: IndexValue> ConvexTessellatorImpl<IndexT> {
    fn new() -> Self {
        ConvexTessellatorImpl { point_buffer_: Vec::with_capacity(2048), index_buffer_: Vec::with_capacity(2048) }
    }
}

impl<IndexT: IndexValue> ConvexTessellator for ConvexTessellatorImpl<IndexT> {
    fn tessellate_convex(
        &mut self,
        path: &dyn PathSource,
        data_host_buffer: &mut HostBuffer,
        indexes_host_buffer: &mut HostBuffer,
        tolerance: Scalar,
        supports_primitive_restart: bool,
        supports_triangle_fan: bool,
    ) -> VertexBuffer {
        if supports_primitive_restart {
            // Primitive Restart.
            let (point_count, contour_count) = PathTessellator::count_fill_storage(path, tolerance);
            let point_buffer = data_host_buffer.emplace(None, kPointSize * point_count, kPointAlign);
            let index_buffer =
                indexes_host_buffer.emplace(None, IndexT::SIZE * (point_count + contour_count), IndexT::SIZE);

            let points_ptr = data_host_buffer.view_bytes_mut(&point_buffer);
            let indices_ptr = indexes_host_buffer.view_bytes_mut(&index_buffer);

            let index_count = if supports_triangle_fan {
                let mut writer = FanPathVertexWriter::<IndexT>::new(points_ptr, indices_ptr);
                PathTessellator::path_to_filled_vertices(path, &mut writer, tolerance);
                fml::fml_dcheck_at!(FILE, 362, "writer.GetPointCount() <= point_count", writer.count_ <= point_count);
                fml::fml_dcheck_at!(
                    FILE,
                    363,
                    "writer.GetIndexCount() <= (point_count + contour_count)",
                    writer.index_count_ <= point_count + contour_count
                );
                writer.index_count_
            } else {
                let mut writer = StripPathVertexWriter::<IndexT>::new(points_ptr, indices_ptr);
                PathTessellator::path_to_filled_vertices(path, &mut writer, tolerance);
                fml::fml_dcheck_at!(FILE, 362, "writer.GetPointCount() <= point_count", writer.count_ <= point_count);
                fml::fml_dcheck_at!(
                    FILE,
                    363,
                    "writer.GetIndexCount() <= (point_count + contour_count)",
                    writer.index_count_ <= point_count + contour_count
                );
                writer.index_count_
            };

            return VertexBuffer {
                vertex_buffer: point_buffer,
                index_buffer,
                vertex_count: index_count,
                index_type: IndexT::INDEX_TYPE,
            };
        }

        do_tessellate_convex_internal(path, &mut self.point_buffer_, &mut self.index_buffer_, tolerance);

        if self.point_buffer_.is_empty() {
            return VertexBuffer {
                vertex_buffer: BufferView::default(),
                index_buffer: BufferView::default(),
                vertex_count: 0,
                index_type: IndexT::INDEX_TYPE,
            };
        }

        let points = point_bytes(&self.point_buffer_);
        let vertex_buffer = data_host_buffer.emplace(Some(&points), points.len(), kPointAlign);

        let indices = index_bytes(&self.index_buffer_);
        let index_buffer = indexes_host_buffer.emplace(Some(&indices), indices.len(), IndexT::SIZE);

        VertexBuffer {
            vertex_buffer,
            index_buffer,
            vertex_count: self.index_buffer_.len(),
            index_type: IndexT::INDEX_TYPE,
        }
    }
}

/// Essentially just a vector of Trig objects, but supports storing a
/// reference to either a cached vector or a locally generated vector.
/// The constructor will fill the vector with quarter circular samples
/// for the indicated number of equal divisions if the vector is new.
///
/// A given instance of Trigs will always contain at least 2 entries
/// which is the minimum number of samples to traverse a quarter circle
/// in a single step. The first sample will always be (0, 1) and the last
/// sample will always be (1, 0).
#[derive(Clone, Debug)]
pub struct Trigs {
    trigs_: Rc<Vec<Trig>>,
}

impl Trigs {
    /// `explicit Trigs(Scalar pixel_radius)`.
    pub fn new(pixel_radius: Scalar) -> Trigs {
        Trigs::from_divisions(compute_quadrant_divisions(pixel_radius))
    }

    /// `explicit Trigs(size_t divisions)`: local storage.
    fn from_divisions(divisions: usize) -> Trigs {
        fml::fml_dcheck_at!(HEADER, 73, "divisions >= 1", divisions >= 1);
        let trigs = Trigs { trigs_: Rc::new(Trigs::init(divisions)) };
        fml::fml_dcheck_at!(HEADER, 75, "trigs_.size() == divisions + 1", trigs.size() == divisions + 1);
        trigs
    }

    #[inline]
    pub fn size(&self) -> usize {
        self.trigs_.len()
    }

    #[inline]
    pub fn iter(&self) -> std::slice::Iter<'_, Trig> {
        self.trigs_.iter()
    }

    #[inline]
    pub fn get_steps(&self) -> usize {
        self.trigs_.len().wrapping_sub(1)
    }

    /// Fill a vector with the indicated number of equal divisions of
    /// trigonometric values.
    fn init(divisions: usize) -> Vec<Trig> {
        let mut trigs = Vec::with_capacity(divisions + 1);

        // `kPiOver2 / divisions` divides in float; the quotient is widened.
        let angle_scale: f64 = (kPiOver2 / divisions as Scalar) as f64;

        trigs.push(Trig::new(1.0, 0.0));
        for i in 1..divisions {
            trigs.push(Trig::from_radians(Radians { radians: (i as f64 * angle_scale) as Scalar }));
        }
        trigs.push(Trig::new(0.0, 1.0));
        trigs
    }
}

impl Index<usize> for Trigs {
    type Output = Trig;
    #[inline]
    fn index(&self, index: usize) -> &Trig {
        &self.trigs_[index]
    }
}

impl<'a> IntoIterator for &'a Trigs {
    type Item = &'a Trig;
    type IntoIter = std::slice::Iter<'a, Trig>;
    fn into_iter(self) -> Self::IntoIter {
        self.trigs_.iter()
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Result {
    kSuccess,
    kInputError,
    kTessellationError,
}

/// `TessellatedVertexProc`: a callback function for a |VertexGenerator| to
/// deliver the vertices it computes as |Point| objects.
pub type TessellatedVertexProc<'a> = dyn FnMut(&Point) + 'a;

/// An object which produces a list of vertices as |Point|s that
/// tessellate a previously provided shape and delivers the vertices
/// through a |TessellatedVertexProc| callback.
///
/// The object can also provide advance information on how many
/// vertices it will generate.
pub trait VertexGenerator {
    /// Returns the |PrimitiveType| that describes the relationship
    /// among the list of vertices produced by the |GenerateVertices|
    /// method.
    fn get_triangle_type(&self) -> PrimitiveType;

    /// Returns the number of vertices that the generator plans to
    /// produce, if known (advisory only).
    fn get_vertex_count(&self) -> usize;

    /// Generate the vertices and deliver them in the necessary
    /// order (as required by the PrimitiveType) to the given
    /// callback function.
    fn generate_vertices(&self, proc_: &mut TessellatedVertexProc<'_>);
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct EllipticalData {
    /// Circles and Ellipses only use one of these points.
    /// RoundCapLines use both as the endpoints of the unexpanded line.
    /// A round rect can specify its interior rectangle by using the
    /// 2 points as opposing corners.
    pub reference_centers: [Point; 2],
    /// Circular shapes have the same value in radii.width and radii.height
    pub radii: Size,
    /// half_width is only used in cases where the generator will be
    /// generating 2 different outlines, such as StrokedCircle
    pub half_width: Scalar,
}

type GeneratorProc = fn(&Trigs, &EllipticalData, &mut TessellatedVertexProc<'_>);

/// The |VertexGenerator| implementation common to all shapes
/// that are based on a polygonal representation of an ellipse.
pub struct EllipticalVertexGenerator {
    impl_: GeneratorProc,
    trigs_: Trigs,
    data_: EllipticalData,
    vertices_per_trig_: usize,
}

impl EllipticalVertexGenerator {
    fn new(
        generator: GeneratorProc,
        trigs: Trigs,
        _triangle_type: PrimitiveType,
        vertices_per_trig: usize,
        data: EllipticalData,
    ) -> EllipticalVertexGenerator {
        EllipticalVertexGenerator { impl_: generator, trigs_: trigs, data_: data, vertices_per_trig_: vertices_per_trig }
    }
}

impl VertexGenerator for EllipticalVertexGenerator {
    fn get_triangle_type(&self) -> PrimitiveType {
        PrimitiveType::kTriangleStrip
    }

    fn get_vertex_count(&self) -> usize {
        self.trigs_.size() * self.vertices_per_trig_
    }

    fn generate_vertices(&self, proc_: &mut TessellatedVertexProc<'_>) {
        (self.impl_)(&self.trigs_, &self.data_, proc_);
    }
}

/// The |VertexGenerator| implementation for arcs, filled and stroked.
pub struct ArcVertexGenerator {
    iteration_: Iteration,
    trigs_: Trigs,
    oval_bounds_: Rect,

    // Used only in filled arcs.
    use_center_: bool,
    supports_triangle_fans_: bool,

    // Used only in stroked arcs. half_width_ is set to -1.0f for filled arcs.
    half_width_: Scalar,
    cap_: Cap,
    round_cap_trigs_: Option<Box<Trigs>>,
}

impl ArcVertexGenerator {
    pub fn make_filled(
        iteration: &Iteration,
        trigs: Trigs,
        oval_bounds: &Rect,
        use_center: bool,
        supports_triangle_fans: bool,
    ) -> ArcVertexGenerator {
        ArcVertexGenerator::new(iteration, trigs, oval_bounds, use_center, supports_triangle_fans, -1.0, Cap::kSquare, None)
    }

    pub fn make_stroked(
        iteration: &Iteration,
        trigs: Trigs,
        oval_bounds: &Rect,
        half_width: Scalar,
        cap: Cap,
        round_cap_trigs: Option<Box<Trigs>>,
    ) -> ArcVertexGenerator {
        ArcVertexGenerator::new(iteration, trigs, oval_bounds, false, false, half_width, cap, round_cap_trigs)
    }

    #[allow(clippy::too_many_arguments)]
    fn new(
        iteration: &Iteration,
        trigs: Trigs,
        oval_bounds: &Rect,
        use_center: bool,
        supports_triangle_fans: bool,
        half_width: Scalar,
        cap: Cap,
        round_cap_trigs: Option<Box<Trigs>>,
    ) -> ArcVertexGenerator {
        ArcVertexGenerator {
            iteration_: *iteration,
            trigs_: trigs,
            oval_bounds_: *oval_bounds,
            use_center_: use_center,
            supports_triangle_fans_: supports_triangle_fans,
            half_width_: half_width,
            cap_: cap,
            round_cap_trigs_: round_cap_trigs,
        }
    }
}

impl VertexGenerator for ArcVertexGenerator {
    fn get_triangle_type(&self) -> PrimitiveType {
        if self.half_width_ < 0.0 && self.supports_triangle_fans_ {
            PrimitiveType::kTriangleFan
        } else {
            PrimitiveType::kTriangleStrip
        }
    }

    fn get_vertex_count(&self) -> usize {
        let mut count = self.iteration_.get_point_count();
        if self.half_width_ > 0.0 {
            // Stroked arc
            fml::fml_dcheck_at!(FILE, 526, "!use_center_", !self.use_center_);
            count = count.wrapping_mul(2);
            if self.cap_ == Cap::kSquare {
                count = count.wrapping_add(4);
            } else if self.cap_ == Cap::kRound {
                fml::fml_dcheck_at!(FILE, 531, "round_cap_trigs_", self.round_cap_trigs_.is_some());
                // 4 vertices for each Trig in round_cap_trigs_: 2 vertices for each in
                // the start cap and 2 for each in the end cap. Subtract 4 because the cap
                // vertices elide the beginning and end vertices of the arc.
                let caps = self.round_cap_trigs_.as_ref().map_or(0, |trigs| trigs.size());
                count = count.wrapping_add(caps.wrapping_mul(4).wrapping_sub(4));
            }
        } else if self.supports_triangle_fans_ {
            // Filled arc using a triangle fan
            if self.use_center_ {
                count = count.wrapping_add(1);
            }
        } else {
            // Filled arc using a triangle strip
            count = count.wrapping_mul(2).wrapping_sub(1);
        }
        count
    }

    fn generate_vertices(&self, proc_: &mut TessellatedVertexProc<'_>) {
        if self.half_width_ > 0.0 {
            fml::fml_dcheck_at!(FILE, 554, "!use_center_", !self.use_center_);
            Tessellator::generate_stroked_arc(
                &self.trigs_,
                &self.iteration_,
                &self.oval_bounds_,
                self.half_width_,
                self.cap_,
                &self.round_cap_trigs_,
                proc_,
            );
        } else if self.supports_triangle_fans_ {
            Tessellator::generate_filled_arc_fan(&self.trigs_, &self.iteration_, &self.oval_bounds_, self.use_center_, proc_);
        } else {
            Tessellator::generate_filled_arc_strip(
                &self.trigs_,
                &self.iteration_,
                &self.oval_bounds_,
                self.use_center_,
                proc_,
            );
        }
    }
}

/// The number of division counts whose trig vectors a tessellator caches.
const kCachedTrigCount: usize = 300;

/// A utility that generates triangles of the specified fill type given a
/// polyline. This happens on the CPU.
///
/// Also contains functionality for optimized generation of circles and
/// ellipses.
///
/// This object is not thread safe, and its methods must not be called from
/// multiple threads.
pub struct Tessellator {
    /// Used for polyline generation.
    convex_tessellator_: Box<dyn ConvexTessellator>,

    /// Used for stroke path generation.
    stroke_points_: Vec<Point>,

    // Data for various Circle/EllipseGenerator classes, cached per
    // Tessellator instance which is usually the foreground life of an app
    // if not longer.
    // (A `RefCell`: upstream hands the cache out from methods any holder of the
    // tessellator calls; the stroker holds it while its arena is written.)
    precomputed_trigs_: RefCell<Vec<Option<Rc<Vec<Trig>>>>>,
}

impl Default for Tessellator {
    fn default() -> Tessellator {
        Tessellator::new(true)
    }
}

impl Tessellator {
    /// The pixel tolerance used by the algorighm to determine how many
    /// divisions to create for a circle.
    ///
    /// No point on the polygon of vertices should deviate from the true
    /// circle by more than this tolerance.
    pub const kCircleTolerance: Scalar = 0.1;

    pub fn new(supports_32bit_primitive_indices: bool) -> Tessellator {
        let convex_tessellator_: Box<dyn ConvexTessellator> = if supports_32bit_primitive_indices {
            Box::new(ConvexTessellatorImpl::<u32>::new())
        } else {
            Box::new(ConvexTessellatorImpl::<u16>::new())
        };
        Tessellator {
            convex_tessellator_,
            stroke_points_: vec![Point::default(); kPointArenaSize],
            precomputed_trigs_: RefCell::new(vec![None; kCachedTrigCount]),
        }
    }

    /// Given a convex path, create a triangle fan structure.
    ///
    /// `tolerance` is the tolerance value for conversion of the path to a
    /// polyline, often derived from the Matrix::GetMaxBasisLengthXY of the
    /// CTM applied to the path for rendering.
    pub fn tessellate_convex(
        &mut self,
        path: &dyn PathSource,
        data_host_buffer: &mut HostBuffer,
        indexes_host_buffer: &mut HostBuffer,
        tolerance: Scalar,
        supports_primitive_restart: bool,
        supports_triangle_fan: bool,
    ) -> VertexBuffer {
        self.convex_tessellator_.tessellate_convex(
            path,
            data_host_buffer,
            indexes_host_buffer,
            tolerance,
            supports_primitive_restart,
            supports_triangle_fan,
        )
    }

    /// Visible for testing.
    ///
    /// This method only exists for the ease of benchmarking without using
    /// the real allocator needed by the [host_buffer].
    pub fn tessellate_convex_internal(
        path: &dyn PathSource,
        point_buffer: &mut Vec<Point>,
        index_buffer: &mut Vec<u16>,
        tolerance: Scalar,
    ) {
        do_tessellate_convex_internal(path, point_buffer, index_buffer, tolerance);
    }

    /// Retrieve a pre-allocated arena of kPointArenaSize points.
    pub fn get_stroke_point_cache(&mut self) -> &mut Vec<Point> {
        &mut self.stroke_points_
    }

    /// Return a vector of Trig (cos, sin pairs) structs for a 90 degree
    /// circle quadrant of the specified pixel radius
    pub fn get_trigs_for_device_radius(&self, pixel_radius: Scalar) -> Trigs {
        self.get_trigs_for_divisions(compute_quadrant_divisions(pixel_radius))
    }

    fn get_trigs_for_divisions(&self, divisions: usize) -> Trigs {
        if divisions < kCachedTrigCount {
            fml::fml_dcheck_at!(HEADER, 66, "divisions >= 1", divisions >= 1);
            let mut cache = self.precomputed_trigs_.borrow_mut();
            let cached = cache[divisions].get_or_insert_with(|| Rc::new(Trigs::init(divisions)));
            Trigs { trigs_: Rc::clone(cached) }
        } else {
            Trigs::from_divisions(divisions)
        }
    }

    /// Create a |VertexGenerator| that can produce vertices for a filled
    /// circle of the given radius around the given center with enough
    /// polygon sub-divisions to provide reasonable fidelity when viewed
    /// under the given view transform.
    ///
    /// Note that the view transform is only used to choose the number of
    /// sample points to use per quarter circle and the returned points are
    /// not transformed by it, instead they are relative to the coordinate
    /// space of the center point.
    pub fn filled_circle(&self, view_transform: &Matrix, center: &Point, radius: Scalar) -> EllipticalVertexGenerator {
        let divisions = compute_quadrant_divisions(view_transform.get_max_basis_length_xy() * radius);
        EllipticalVertexGenerator::new(
            Tessellator::generate_filled_circle,
            self.get_trigs_for_divisions(divisions),
            PrimitiveType::kTriangleStrip,
            4,
            EllipticalData { reference_centers: [*center, *center], radii: Size::new(radius, radius), half_width: -1.0 },
        )
    }

    /// Create a |VertexGenerator| that can produce vertices for a stroked
    /// circle of the given radius and half_width around the given shared
    /// center. The outer edge of the stroked circle is generated at
    /// (radius + half_width) and the inner edge at (radius - half_width).
    pub fn stroked_circle(&self,
        view_transform: &Matrix,
        center: &Point,
        radius: Scalar,
        half_width: Scalar,
    ) -> EllipticalVertexGenerator {
        if half_width <= 0.0 {
            return self.filled_circle(view_transform, center, radius);
        }
        if half_width >= radius {
            // Identical to a filled circle whose radius reaches the outer edge of the
            // stroke.
            return self.filled_circle(view_transform, center, radius + half_width);
        }
        let divisions = compute_quadrant_divisions(view_transform.get_max_basis_length_xy() * (radius + half_width));
        EllipticalVertexGenerator::new(
            Tessellator::generate_stroked_circle,
            self.get_trigs_for_divisions(divisions),
            PrimitiveType::kTriangleStrip,
            8,
            EllipticalData { reference_centers: [*center, *center], radii: Size::new(radius, radius), half_width },
        )
    }

    /// Create a |VertexGenerator| that can produce vertices for a filled
    /// arc inscribed within the arc's oval bounds.
    pub fn filled_arc(&self, view_transform: &Matrix, arc: &Arc, supports_triangle_fans: bool) -> ArcVertexGenerator {
        let divisions =
            compute_quadrant_divisions(view_transform.get_max_basis_length_xy() * arc.get_oval_size().max_dimension());

        ArcVertexGenerator::make_filled(
            &arc.compute_iterations(divisions, true),
            self.get_trigs_for_divisions(divisions),
            arc.get_oval_bounds(),
            arc.include_center(),
            supports_triangle_fans,
        )
    }

    /// Create a |VertexGenerator| that can produce vertices for a stroked
    /// arc inscribed within the arc's oval bounds with the given stroke
    /// half_width. The arc may not include the center and its bounds must
    /// be a perfect circle (width == height).
    pub fn stroked_arc(&self, view_transform: &Matrix, arc: &Arc, cap: Cap, half_width: Scalar) -> ArcVertexGenerator {
        fml::fml_dcheck_at!(FILE, 588, "half_width > 0", half_width > 0.0);
        fml::fml_dcheck_at!(FILE, 589, "arc.IsPerfectCircle()", arc.is_perfect_circle());
        fml::fml_dcheck_at!(FILE, 590, "!arc.IncludeCenter()", !arc.include_center());
        let divisions = compute_quadrant_divisions(
            view_transform.get_max_basis_length_xy() * (arc.get_oval_size().max_dimension() + half_width),
        );

        let mut round_cap_trigs = None;
        if cap == Cap::kRound {
            round_cap_trigs =
                Some(Box::new(self.get_trigs_for_device_radius(view_transform.get_max_basis_length_xy() * half_width)));
        }

        ArcVertexGenerator::make_stroked(
            &arc.compute_iterations(divisions, true),
            self.get_trigs_for_divisions(divisions),
            arc.get_oval_bounds(),
            half_width,
            cap,
            round_cap_trigs,
        )
    }

    /// Create a |VertexGenerator| that can produce vertices for a line with
    /// round end caps of the given radius.
    pub fn round_cap_line(&self, view_transform: &Matrix, p0: &Point, p1: &Point, radius: Scalar) -> EllipticalVertexGenerator {
        let along = *p1 - *p0;
        let length = along.get_length();
        if length > kEhCloseEnough {
            let divisions = compute_quadrant_divisions(view_transform.get_max_basis_length_xy() * radius);
            EllipticalVertexGenerator::new(
                Tessellator::generate_round_cap_line,
                self.get_trigs_for_divisions(divisions),
                PrimitiveType::kTriangleStrip,
                4,
                EllipticalData { reference_centers: [*p0, *p1], radii: Size::new(radius, radius), half_width: -1.0 },
            )
        } else {
            self.filled_circle(view_transform, p0, radius)
        }
    }

    /// Create a |VertexGenerator| that can produce vertices for a filled
    /// ellipse inscribed within the given bounds.
    pub fn filled_ellipse(&self, view_transform: &Matrix, bounds: &Rect) -> EllipticalVertexGenerator {
        if bounds.is_square() {
            return self.filled_circle(view_transform, &bounds.get_center(), bounds.get_width() * 0.5);
        }
        let max_radius = bounds.get_size().max_dimension();
        let divisions = compute_quadrant_divisions(view_transform.get_max_basis_length_xy() * max_radius);
        let center = bounds.get_center();
        EllipticalVertexGenerator::new(
            Tessellator::generate_filled_ellipse,
            self.get_trigs_for_divisions(divisions),
            PrimitiveType::kTriangleStrip,
            4,
            EllipticalData { reference_centers: [center, center], radii: bounds.get_size() * 0.5, half_width: -1.0 },
        )
    }

    /// Create a |VertexGenerator| that can produce vertices for a filled
    /// round rect within the given bounds and corner radii.
    pub fn filled_round_rect(&self, view_transform: &Matrix, bounds: &Rect, radii: &Size) -> EllipticalVertexGenerator {
        if radii.width * 2.0 < bounds.get_width() || radii.height * 2.0 < bounds.get_height() {
            let max_radius = radii.max_dimension();
            let divisions = compute_quadrant_divisions(view_transform.get_max_basis_length_xy() * max_radius);
            let upper_left = bounds.get_left_top() + *radii;
            let lower_right = bounds.get_right_bottom() - *radii;
            EllipticalVertexGenerator::new(
                Tessellator::generate_filled_round_rect,
                self.get_trigs_for_divisions(divisions),
                PrimitiveType::kTriangleStrip,
                4,
                EllipticalData { reference_centers: [upper_left, lower_right], radii: *radii, half_width: -1.0 },
            )
        } else {
            self.filled_ellipse(view_transform, bounds)
        }
    }

    fn generate_filled_circle(trigs: &Trigs, data: &EllipticalData, proc_: &mut TessellatedVertexProc<'_>) {
        let center = data.reference_centers[0];
        let radius = data.radii.width;

        fml::fml_dcheck_at!(FILE, 703, "center == data.reference_centers[1]", center == data.reference_centers[1]);
        fml::fml_dcheck_at!(FILE, 704, "radius == data.radii.height", radius == data.radii.height);
        fml::fml_dcheck_at!(FILE, 705, "data.half_width < 0", data.half_width < 0.0);

        // Quadrant 1 connecting with Quadrant 4:
        for trig in trigs {
            let offset = *trig * radius as f64;
            proc_(&Point::new(center.x - offset.x, center.y + offset.y));
            proc_(&Point::new(center.x - offset.x, center.y - offset.y));
        }

        // The second half of the circle should be iterated in reverse, but
        // we can instead iterate forward and swap the x/y values of the
        // offset as the angles should be symmetric and thus should generate
        // symmetrically reversed trig vectors.
        // Quadrant 2 connecting with Quadrant 3:
        for trig in trigs {
            let offset = *trig * radius as f64;
            proc_(&Point::new(center.x + offset.y, center.y + offset.x));
            proc_(&Point::new(center.x + offset.y, center.y - offset.x));
        }
    }

    fn generate_stroked_circle(trigs: &Trigs, data: &EllipticalData, proc_: &mut TessellatedVertexProc<'_>) {
        let center = data.reference_centers[0];

        fml::fml_dcheck_at!(FILE, 730, "center == data.reference_centers[1]", center == data.reference_centers[1]);
        fml::fml_dcheck_at!(FILE, 731, "data.radii.IsSquare()", data.radii.is_square());
        fml::fml_dcheck_at!(
            FILE,
            732,
            "data.half_width > 0 && data.half_width < data.radii.width",
            data.half_width > 0.0 && data.half_width < data.radii.width
        );

        let outer_radius = data.radii.width + data.half_width;
        let inner_radius = data.radii.width - data.half_width;

        // Zig-zag back and forth between points on the outer circle and the
        // inner circle. Both circles are evaluated at the same number of
        // quadrant divisions so the points for a given division should match
        // 1 for 1 other than their applied radius.

        // Quadrant 1:
        for trig in trigs {
            let outer = *trig * outer_radius as f64;
            let inner = *trig * inner_radius as f64;
            proc_(&Point::new(center.x - outer.x, center.y - outer.y));
            proc_(&Point::new(center.x - inner.x, center.y - inner.y));
        }

        // The even quadrants of the circle should be iterated in reverse, but
        // we can instead iterate forward and swap the x/y values of the
        // offset as the angles should be symmetric and thus should generate
        // symmetrically reversed trig vectors.
        // Quadrant 2:
        for trig in trigs {
            let outer = *trig * outer_radius as f64;
            let inner = *trig * inner_radius as f64;
            proc_(&Point::new(center.x + outer.y, center.y - outer.x));
            proc_(&Point::new(center.x + inner.y, center.y - inner.x));
        }

        // Quadrant 3:
        for trig in trigs {
            let outer = *trig * outer_radius as f64;
            let inner = *trig * inner_radius as f64;
            proc_(&Point::new(center.x + outer.x, center.y + outer.y));
            proc_(&Point::new(center.x + inner.x, center.y + inner.y));
        }

        // Quadrant 4:
        for trig in trigs {
            let outer = *trig * outer_radius as f64;
            let inner = *trig * inner_radius as f64;
            proc_(&Point::new(center.x - outer.y, center.y + outer.x));
            proc_(&Point::new(center.x - inner.y, center.y + inner.x));
        }
    }

    fn generate_filled_arc_fan(
        trigs: &Trigs,
        iteration: &Iteration,
        oval_bounds: &Rect,
        use_center: bool,
        proc_: &mut TessellatedVertexProc<'_>,
    ) {
        let center = oval_bounds.get_center();
        let radii = oval_bounds.get_size() * 0.5;

        if use_center {
            proc_(&center);
        }
        proc_(&(center + iteration.start * radii));
        for i in 0..iteration.quadrant_count {
            let quadrant = iteration.quadrants[i];
            for j in quadrant.start_index..quadrant.end_index {
                proc_(&(center + trigs[j] * quadrant.axis * radii));
            }
        }
        proc_(&(center + iteration.end * radii));
    }

    fn generate_filled_arc_strip(
        trigs: &Trigs,
        iteration: &Iteration,
        oval_bounds: &Rect,
        use_center: bool,
        proc_: &mut TessellatedVertexProc<'_>,
    ) {
        let center = oval_bounds.get_center();
        let radii = oval_bounds.get_size() * 0.5;

        let origin = if use_center {
            center
        } else {
            let midpoint = (iteration.start + iteration.end) * 0.5f32;
            center + midpoint * radii
        };

        proc_(&(center + iteration.start * radii));
        for i in 0..iteration.quadrant_count {
            let quadrant = iteration.quadrants[i];
            for j in quadrant.start_index..quadrant.end_index {
                proc_(&origin);
                proc_(&(center + trigs[j] * quadrant.axis * radii));
            }
        }
        proc_(&origin);
        proc_(&(center + iteration.end * radii));
    }

    fn generate_stroked_arc(
        trigs: &Trigs,
        iteration: &Iteration,
        oval_bounds: &Rect,
        half_width: Scalar,
        cap: Cap,
        round_cap_trigs: &Option<Box<Trigs>>,
        proc_: &mut TessellatedVertexProc<'_>,
    ) {
        let center = oval_bounds.get_center();
        let base_radii = oval_bounds.get_size() * 0.5;

        // A stroke width wider than the radii would cross the center and
        // self-intersect. Clamp inner edge to center.
        let mut inner_radii = base_radii - Size::new(half_width, half_width);
        inner_radii = inner_radii.max(&Size::new(0.0, 0.0));

        let outer_radii = base_radii + Size::new(half_width, half_width);

        // Starting cap
        match cap {
            Cap::kButt => {
                proc_(&(center + iteration.start * inner_radii));
                proc_(&(center + iteration.start * outer_radii));
            }
            Cap::kRound => {
                fml::fml_dcheck_at!(FILE, 846, "round_cap_trigs", round_cap_trigs.is_some());
                Tessellator::generate_start_round_cap(
                    &(center + iteration.start * base_radii),
                    &(-iteration.start * half_width),
                    round_cap_trigs.as_deref().unwrap(),
                    proc_,
                );
            }
            Cap::kSquare => {
                let offset = Vector2::new(iteration.start.y, -iteration.start.x) * half_width;
                proc_(&(center + iteration.start * inner_radii + offset));
                proc_(&(center + iteration.start * outer_radii + offset));
                proc_(&(center + iteration.start * inner_radii));
                proc_(&(center + iteration.start * outer_radii));
            }
        }

        for i in 0..iteration.quadrant_count {
            let quadrant = iteration.quadrants[i];
            for j in quadrant.start_index..quadrant.end_index {
                proc_(&(center + trigs[j] * quadrant.axis * inner_radii));
                proc_(&(center + trigs[j] * quadrant.axis * outer_radii));
            }
        }

        // Ending cap
        match cap {
            Cap::kButt => {
                proc_(&(center + iteration.end * inner_radii));
                proc_(&(center + iteration.end * outer_radii));
            }
            Cap::kRound => {
                fml::fml_dcheck_at!(FILE, 873, "round_cap_trigs", round_cap_trigs.is_some());
                Tessellator::generate_end_round_cap(
                    &(center + iteration.end * base_radii),
                    &(-iteration.end * half_width),
                    round_cap_trigs.as_deref().unwrap(),
                    proc_,
                );
            }
            Cap::kSquare => {
                let offset = Vector2::new(-iteration.end.y, iteration.end.x) * half_width;
                proc_(&(center + iteration.end * inner_radii));
                proc_(&(center + iteration.end * outer_radii));
                proc_(&(center + iteration.end * inner_radii + offset));
                proc_(&(center + iteration.end * outer_radii + offset));
            }
        }
    }

    fn generate_round_cap_line(trigs: &Trigs, data: &EllipticalData, proc_: &mut TessellatedVertexProc<'_>) {
        let p0 = data.reference_centers[0];
        let p1 = data.reference_centers[1];
        let radius = data.radii.width;

        fml::fml_dcheck_at!(FILE, 897, "radius == data.radii.height", radius == data.radii.height);
        fml::fml_dcheck_at!(FILE, 898, "data.half_width < 0", data.half_width < 0.0);

        let mut along = p1 - p0;
        along *= radius / along.get_length();
        let across = Point::new(-along.y, along.x);

        Tessellator::generate_start_round_cap(&p0, &across, trigs, proc_);
        Tessellator::generate_end_round_cap(&p1, &across, trigs, proc_);
    }

    fn generate_filled_ellipse(trigs: &Trigs, data: &EllipticalData, proc_: &mut TessellatedVertexProc<'_>) {
        let center = data.reference_centers[0];
        let radii = data.radii;

        fml::fml_dcheck_at!(FILE, 915, "center == data.reference_centers[1]", center == data.reference_centers[1]);
        fml::fml_dcheck_at!(FILE, 916, "data.half_width < 0", data.half_width < 0.0);

        // Quadrant 1 connecting with Quadrant 4:
        for trig in trigs {
            let offset = *trig * radii;
            proc_(&Point::new(center.x - offset.x, center.y + offset.y));
            proc_(&Point::new(center.x - offset.x, center.y - offset.y));
        }

        // The second half of the circle should be iterated in reverse, but
        // we can instead iterate forward and swap the x/y values of the
        // offset as the angles should be symmetric and thus should generate
        // symmetrically reversed trig vectors.
        // Quadrant 2 connecting with Quadrant 2:
        for trig in trigs {
            let offset = Point::new((trig.sin * radii.width as f64) as Scalar, (trig.cos * radii.height as f64) as Scalar);
            proc_(&Point::new(center.x + offset.x, center.y + offset.y));
            proc_(&Point::new(center.x + offset.x, center.y - offset.y));
        }
    }

    fn generate_filled_round_rect(trigs: &Trigs, data: &EllipticalData, proc_: &mut TessellatedVertexProc<'_>) {
        let left = data.reference_centers[0].x;
        let top = data.reference_centers[0].y;
        let right = data.reference_centers[1].x;
        let bottom = data.reference_centers[1].y;
        let radii = data.radii;

        fml::fml_dcheck_at!(FILE, 945, "data.half_width < 0", data.half_width < 0.0);

        // Quadrant 1 connecting with Quadrant 4:
        for trig in trigs {
            let offset = *trig * radii;
            proc_(&Point::new(left - offset.x, bottom + offset.y));
            proc_(&Point::new(left - offset.x, top - offset.y));
        }

        // The second half of the round rect should be iterated in reverse, but
        // we can instead iterate forward and swap the x/y values of the
        // offset as the angles should be symmetric and thus should generate
        // symmetrically reversed trig vectors.
        // Quadrant 2 connecting with Quadrant 2:
        for trig in trigs {
            let offset = Point::new((trig.sin * radii.width as f64) as Scalar, (trig.cos * radii.height as f64) as Scalar);
            proc_(&Point::new(right + offset.x, bottom + offset.y));
            proc_(&Point::new(right + offset.x, top - offset.y));
        }
    }

    /// Generates vertices for the start round cap of a stroke.
    ///
    /// The perpendicular input points 90 degrees clockwise to the direction
    /// the stroke is traveling and is the length of half of the stroke
    /// width. The first generated vertex is the midpoint of the
    /// semicircle's curve; vertices progress in the stroke's direction of
    /// travel, ending with (p + perpendicular) and (p - perpendicular).
    pub fn generate_start_round_cap(
        p: &Point,
        perpendicular: &Vector2,
        trigs: &Trigs,
        proc_: &mut TessellatedVertexProc<'_>,
    ) {
        let along = Point::new(perpendicular.y, -perpendicular.x);

        for trig in trigs {
            let relative_along = along * trig.cos;
            let relative_across = *perpendicular * trig.sin;
            proc_(&(*p - relative_along + relative_across));
            proc_(&(*p - relative_along - relative_across));
        }
    }

    /// Generates vertices for the end round cap of a stroke.
    ///
    /// The generated vertices begin with (p + perpendicular) and
    /// (p - perpendicular), which form the semicircle's diameter, and end
    /// with the vertex at the midpoint of the semicircle's curve.
    pub fn generate_end_round_cap(
        p: &Point,
        perpendicular: &Vector2,
        trigs: &Trigs,
        proc_: &mut TessellatedVertexProc<'_>,
    ) {
        let along = Point::new(perpendicular.y, -perpendicular.x);

        // The ending round cap should be iterated in reverse, but
        // we can instead iterate forward and swap the sin/cos values as they
        // should be symmetric.
        for trig in trigs {
            let relative_along = along * trig.sin;
            let relative_across = *perpendicular * trig.cos;
            proc_(&(*p + relative_along + relative_across));
            proc_(&(*p + relative_along - relative_across));
        }
    }
}
