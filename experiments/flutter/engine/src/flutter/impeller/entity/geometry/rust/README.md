# Impeller stroke and fill path geometry in Rust

A Rust port of the part of `engine/src/flutter/impeller/entity/geometry` that
turns paths into vertices: stroke generation (`stroke_path_geometry`) and the
filled path geometry (`fill_path_geometry`), with what they need of
`geometry.h`/`.cc`. It builds on the tessellator port
(`../../../tessellator/rust`) and the geometry port.

Each file under `src/` ports the C++ file of the same name under `..` and
names it in its first line. Files that are not ports say so in their first
line.

## What is ported

| Upstream | Port | Upstream tests | Rust tests |
|---|---|---|---|
| `stroke_path_geometry.h`, `.cc` | `src/stroke_path_geometry.rs` | 17 in `geometry_unittests.cc` | 17 |
| `fill_path_geometry.h`, `.cc` | `src/fill_path_geometry.rs` | 2 in `geometry_unittests.cc` | 2 |
| `geometry.h`, `.cc` (`kMinStrokeSize`, `GeometryResult`, `ComputeStrokeAlphaCoverage`, `MakeFillPath`, `MakeStrokePath`, the `Geometry` interface) | `src/geometry.rs` | 1 (`GeometryResultHasReasonableDefaults`) | 1 |

`src/geometry_unittests.rs` ports the 20 tests of `geometry_unittests.cc`
that test these files: every stroke-vertex test (caps, joins, miter limits,
contours, tiny and doubling-back curves), `AlphaCoverageStrokePaths`, the fill
path's `CoversArea` tests and `GeometryResultHasReasonableDefaults`. The
file's other tests exercise the rect, round rect, line, circle, arc and uber
SDF geometry, which are not ported.

The stroker is all of `stroke_path_geometry.cc`: the segment receiver that
builds the triangle strip (caps, bevel, miter and round joins, curve
flattening scaled for the pen, arcs, contour threads), the position writer
with its 4096-point arena and overflow, `GetPositionBuffer`, coverage and
alpha coverage, and the four geometries (`StrokePathGeometry`,
`ArcStrokeGeometry`, `StrokeDiffRoundRectGeometry`,
`StrokeDashedLineGeometry`).

`GetPositionBuffer` takes a `ContentContext`, an `Entity` and a `RenderPass`
upstream; the renderer is not ported, so `geometry.rs` has stand-ins that
carry exactly what the path geometry reads from them (the tessellator, the
transient host buffers, the device's primitive restart and triangle fan
support, the entity's transform and the pass's shader and orthographic
transforms).

## The oracle

The upstream C++ is the oracle. `oracle/tessellation_dump.cc` links
upstream's `tessellator.cc`, `path_tessellator.cc`,
`stroke_path_geometry.cc` and `fill_path_geometry.cc`, unchanged, with every
non-test source of `impeller/geometry` and fml's logging, and prints what
they compute; `src/bin/tessellation_dump.rs` is the same program over the
port. The headers of the renderer, entity layer and display list those
files include are replaced by the stand-ins in `oracle/shim` (put first on
the include path), which declare only what the three files use and match
the port's stand-ins. Both drivers draw every input from the same splitmix64
stream, each draw its own statement, and print every float as its bit
pattern and every vertex and index buffer as its bytes, so equality is byte
for byte.

| Suite | What it drives |
|---|---|
| `fill` | `PathTessellator` (filled and stroked segments, fill storage counts, filled and transformed vertices) and `Tessellator::TessellateConvexInternal` / `TessellateConvex` (no restart, strip with restart, fan with restart; 16- and 32-bit indices) |
| `circles` | every vertex generator: filled and stroked circles, round-cap lines (and dots), ellipses, round rects, filled arcs as strips and fans, stroked arcs with each cap |
| `stroke` | `GenerateSolidStrokeVertices` on every input, and `GetPositionBuffer`, `GetCoverage` and `ComputeAlphaCoverage` of the path, diff round rect, dashed line and arc stroke geometries, every cap, join and miter limit, one tessellator and arena per seed |
| `fillgeom` | the fill geometries' `GetPositionBuffer` (16/32-bit, restart and fan on and off), `GetResultMode`, `GetCoverage` and `CoversArea` |

Inputs are random paths built from lines, quads, conics (weights 0, ½, 1/√2,
1, 2 and random), cubics, closes and repeated moves, with repeated and
nearly repeated points so the pruning and degenerate-curve paths run, and
every geometry path source (rects, ellipses, round rects, diff round rects,
dashed lines), under identity, scaled, rotated and translated transforms.
Coordinates are finite and bounded: upstream loops forever on an infinite
subdivision count and leaves NaN counts undefined.

The upstream source is not on `main` (see `experiments/README.md`). Point
the test at an upstream checkout of the pinned commit:

```sh
# from experiments/flutter
TESSELLATION_ORACLE_ENGINE_SRC=<flutter checkout at c3f5b027df2b>/engine/src \
TESSELLATION_ORACLE_CXX=<clang++ with libc++> \
cargo test --release -p impeller_entity_geometry
```

`TESSELLATION_ORACLE_SEED_BASE`, `_SEEDS` (default 8), `_CASES` (default
300), `_SUITES` and `_WORK` pick another corpus. The C++ is built with the
geometry oracle's flags (`-std=c++20 -O2 -march=x86-64 -ffp-contract=on
-fwrapv -DNDEBUG -stdlib=libc++`). It is a release-only test, as the
geometry oracle is.

## Porting conventions

- Upstream's class trees become one struct generic over what the
  subclasses supply: `StrokeSegmentsGeometry<S: StrokeSegmentsSource>` (the
  segments to dispatch and their bounds) and `FillPathSourceGeometry<P:
  PathSource>`. The path geometries take any `PathSource`; upstream takes a
  `flutter::DlPath`, which is the display_list port's (the tests use the
  tessellator crate's stand-in).
- Upstream's stroker holds the tessellator (for trig tables) while it
  writes into the tessellator's point arena. Here the arena is moved out of
  the tessellator for the duration of `GetPositionBuffer` and moved back, so
  the same memory is reused across strokes, and the receiver holds the
  tessellator by shared reference.
- `GenerateSolidStrokeVertices` (private upstream, reached by the tests
  through a friend class) is public.

## Differences

None in the computed vertices. As upstream, `GenerateSolidStrokeVertices`
keeps only the first 4096 points of a stroke in release builds (it
`FML_DCHECK`s that there are no more); `GetPositionBuffer` keeps them all.
