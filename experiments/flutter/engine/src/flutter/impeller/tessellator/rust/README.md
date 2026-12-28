# Impeller `tessellator` in Rust

A file-by-file Rust port of Impeller's tessellator,
`engine/src/flutter/impeller/tessellator`: turning a path into the polyline
and triangles the GPU draws. `PathTessellator` prunes a path's segments
(duplicate moves, empty contours, degenerate curves) and flattens its curves
with Wang's formula; `Tessellator` fills a path as a triangle strip or fan
(with or without primitive restart, 16- or 32-bit indices, which is also how
Impeller fills concave paths: the same triangles drawn through the stencil),
and generates the vertices of circles, stroked circles, ellipses, round
rects, round-capped lines and filled and stroked arcs. It builds on the
geometry port (`../../geometry/rust`), and the stroker that uses it is in
`../../entity/geometry/rust`.

Each file under `src/` ports the C++ file of the same name under `..` and
names it in its first line; `*_unittests.rs` port the gtest files of the same
name. Files that are not ports say so in their first line.

## What is ported

| Upstream | Port | Upstream tests | Rust tests |
|---|---|---|---|
| `path_tessellator.h`, `.cc` | `src/path_tessellator.rs` | 15 | 15 |
| `tessellator.h`, `.cc` | `src/tessellator.rs` | 13 | 13 (one ignored, below) |

28 upstream tests, all ported: 27 pass, and
`TessellatorBuilderReturnsCorrectResultStatus` is an ignored test because it
tests `TessellatorLibtess`. The oracle (below) compares the vertex and index
buffers byte for byte with upstream's.

**Not ported:** `tessellator_libtess.h`, `.cc` and `c/tessellator.h`, `.cc`
(269 + 138 lines), which hand the polyline to `third_party/libtess2`, a
third-party C library this port does not take on (as it does not take on
Skia). Impeller's own renderer does not use them: it fills every path,
convex or not, from `Tessellator::TessellateConvex` and the stencil. They
make up `libtessellator`, a host library the Flutter tool ships as a
build-time artifact (`HostArtifact.libtessellator`).
`tessellator_playground_unittests.cc` needs a GPU playground.

Not upstream files:

- `src/core.rs`: the part of `impeller/core` the tessellator hands its
  vertices to. `PrimitiveType`, `IndexType` and `VertexBuffer` keep
  upstream's values; `HostBuffer` and `BufferView` stand in for the
  renderer's GPU-visible allocator with one growing host block that keeps
  upstream's emplace contract (aligned offset, copy if given bytes).
- `src/testing.rs`: a stand-in for `flutter::DlPath` and `DlPathBuilder`,
  which wrap Skia's `SkPath` upstream and belong to the display_list port
  (another crate, in progress). It keeps the SkPath behaviour the
  tessellator can observe (injected moves after a close, collapsed moves,
  single closes, the builder's conic weight checks, closed-contour flags and
  dropped trailing moves). The oracle drives both sides through the same
  stand-in, written again in C++.
- `src/geometry_asserts.rs`: `NumberNear` and `PointNear` from
  `impeller/geometry/geometry_asserts.h`, copied from the geometry port (which
  keeps them test-only) for the ported tests here and in the stroker.

## The oracle

`../../entity/geometry/rust/tests/oracle.rs` builds upstream's
`tessellator.cc`, `path_tessellator.cc`, `stroke_path_geometry.cc` and
`fill_path_geometry.cc` with the geometry library, unchanged, and compares
what they print with the port, byte for byte; its README has the details.
For this crate its `fill` suite drives `PathToFilledSegments`,
`PathToStrokedSegments`, `CountFillStorage`, `PathToFilledVertices`,
`PathToTransformedFilledVertices`, `TessellateConvexInternal` and
`TessellateConvex` in all three modes with both index widths, on random
paths (lines, quads, conics, cubics, closes, repeated moves, degenerate
segments) and on every geometry path source, and its `circles` suite drives
every vertex generator, sharing one tessellator per seed so the cached trig
tables are reused as upstream reuses them.

## Running it

From `experiments/flutter`:

```sh
cargo test -p impeller_tessellator
```

## Porting conventions

As the geometry port's (names, generics, `#[inline]` where upstream defines
in a header). Specific to this crate:

- Virtual interfaces (`VertexWriter`, `SegmentReceiver`, `VertexGenerator`)
  are traits passed as `&mut dyn` / `&dyn`; the vertex callback
  `TessellatedVertexProc` is `&mut dyn FnMut(&Point)`.
- The templates over the index type are generic over `IndexValue` (`u16`,
  `u32`), and the writers write points and indices into the host buffer's
  bytes in the machine's order, as upstream writes through `Point*` and
  `IndexT*`.
- The tessellator's per-division trig cache is a `RefCell` of shared
  `Rc<Vec<Trig>>`s, so the generators and the stroker can hold the
  tessellator by shared reference while they use it (upstream hands out
  references into the cache from non-const methods).
- Mixed float/double arithmetic is spelled out: `Trig` holds doubles, so
  `trig * radius` widens the radius, and `kPiOver2 / divisions` divides in
  float before the quotient is widened, exactly as the C++ converts.

## Differences

- **Undefined behaviour upstream is defined here.** `ComputeQuadrantDivisions`
  converts `ceil(radius)` to `int`; for NaN or radii of 2^31 and more that is
  undefined (on x86-64 it gives INT_MIN and reads the table out of bounds).
  The port saturates, so NaN takes the first table entry and huge radii the
  acos formula. Curve subdivision counts converted to `size_t` saturate the
  same way. The oracle feeds neither.
- Bytes of a host buffer emplaced without data start as zero here; upstream
  leaves whatever the block held. Only bytes the tessellator writes are
  meaningful, and the oracle's C++ stand-in zero-fills too.
