// Not an upstream file: the part of flutter/impeller/core that the
// tessellator and the stroke geometry hand their vertices to.
//
// `PrimitiveType` and `IndexType` are ported from impeller/core/formats.h and
// `VertexBuffer` from impeller/core/vertex_buffer.h, with upstream's values
// and order. `HostBuffer` and `BufferView` stand in for impeller/core's
// host_buffer.h and buffer_view.h, which allocate GPU-visible blocks through
// a renderer `Allocator` (not ported: the renderer is not part of this
// crate). They keep what the tessellator relies on: `emplace` reserves
// `length` bytes at the next offset aligned to `align` and copies `buffer`
// into them when there is one, and a view gives back exactly those bytes.
// Upstream leaves the bytes of an emplace without a buffer as whatever the
// block held; here they start as zero. Which block and offset a view lands
// in is the allocator's business, so only the bytes inside a view are
// compared with upstream (README.md, The oracle).

/// Decides how the index buffer is read (formats.h).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
#[repr(u8)]
pub enum IndexType {
    #[default]
    kUnknown,
    k16bit,
    k32bit,
    /// Does not use the index buffer.
    kNone,
}

/// Decides how backend draws pixels based on input vertices (formats.h).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
#[repr(u8)]
pub enum PrimitiveType {
    /// Draws a triangle for each separate set of three vertices.
    kTriangle,
    /// Draws a triangle for every adjacent three vertices.
    #[default]
    kTriangleStrip,
    /// Draws a line for each separate set of two vertices.
    kLine,
    /// Draws a continuous line that connect every input vertices.
    kLineStrip,
    /// Draws a point at each input vertex.
    kPoint,
    /// Draws a triangle for every two vertices, after the first.
    ///
    /// The first vertex acts as the hub for all triangles.
    kTriangleFan,
}

/// A range of bytes in a `HostBuffer`. The default view is upstream's empty
/// `BufferView{}` (no buffer).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct BufferView {
    pub valid: bool,
    pub offset: usize,
    pub length: usize,
}

impl BufferView {
    pub fn is_valid(&self) -> bool {
        self.valid
    }
}

/// vertex_buffer.h
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct VertexBuffer {
    pub vertex_buffer: BufferView,
    /// The index buffer binding used by the vertex shader stage.
    pub index_buffer: BufferView,
    /// The total count of vertices, either in the vertex_buffer if the
    /// index_type is IndexType::kNone or in the index_buffer otherwise.
    pub vertex_count: usize,
    /// The type of indices in the index buffer. The indices must be tightly
    /// packed in the index buffer.
    pub index_type: IndexType,
}

impl Default for VertexBuffer {
    fn default() -> VertexBuffer {
        VertexBuffer {
            vertex_buffer: BufferView::default(),
            index_buffer: BufferView::default(),
            vertex_count: 0,
            // vertex_buffer.h: `IndexType index_type = IndexType::kUnknown;`
            index_type: IndexType::kUnknown,
        }
    }
}

/// One growing block of host memory (see the file comment).
#[derive(Debug, Default)]
pub struct HostBuffer {
    data: Vec<u8>,
}

impl HostBuffer {
    pub fn new() -> HostBuffer {
        HostBuffer { data: Vec::new() }
    }

    /// `HostBuffer::Emplace(const void* buffer, size_t length, size_t align)`.
    pub fn emplace(&mut self, buffer: Option<&[u8]>, length: usize, align: usize) -> BufferView {
        let mut offset = self.data.len();
        if align != 0 && offset % align != 0 {
            offset += align - offset % align;
        }
        self.data.resize(offset + length, 0);
        if let Some(bytes) = buffer {
            self.data[offset..offset + length].copy_from_slice(&bytes[..length]);
        }
        BufferView { valid: true, offset, length }
    }

    /// The bytes of a view this buffer returned.
    pub fn view_bytes(&self, view: &BufferView) -> &[u8] {
        if !view.valid {
            return &[];
        }
        &self.data[view.offset..view.offset + view.length]
    }

    /// The bytes of a view this buffer returned, to fill in.
    pub fn view_bytes_mut(&mut self, view: &BufferView) -> &mut [u8] {
        if !view.valid {
            return &mut [];
        }
        &mut self.data[view.offset..view.offset + view.length]
    }

    /// Forget every allocation (upstream's `Reset` at the end of a frame).
    pub fn reset(&mut self) {
        self.data.clear();
    }
}
