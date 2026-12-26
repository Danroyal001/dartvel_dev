# skia_path: the SkPath subset the display list uses (partial)

**Not shipped.** Part of the Rust port in `experiments/` (see
`experiments/README.md`). Nothing outside `experiments/` depends on it.

Flutter's `DlPath` (`flutter/display_list/geometry/dl_path.h`) wraps Skia's
`SkPath`, and `DlPathBuilder` wraps `SkPathBuilder`, so no part of the
display list builder could be ported as a drop-in while Skia was out of
scope. This crate ports exactly the part of Skia those two classes reach, at
the revision flutter's `DEPS` pins (`skia_revision`
`ab9b798555a6cc38e7adeacb86ca6a99c5be5819`), file for file and in upstream's
evaluation order. It sits where `DEPS` checks Skia out
(`engine/src/flutter/third_party/skia`), in a `rust/` folder. Licence:
Skia's BSD-3-Clause, `LICENSE` here.

## What DlPath and DlPathBuilder use (inventory)

| Skia API | used by |
|---|---|
| `SkPath::Rect`, `Oval`, `Circle`, `RRect(rrect)`, `RRect(rect, rx, ry, dir)`, `Line`, `Polygon` | `DlPath::Make*` |
| `SkPathBuilder` `moveTo`, `lineTo`, `quadTo`, `conicTo`, `cubicTo`, `close`, `addRect`, `addOval`, `addCircle`, `addRRect`, `arcTo(oval, start, sweep, forceMoveTo)`, `addPath` (append, identity), `setFillType`, `snapshot`, `detach`, `SkPathBuilder(const SkPath&)` | `DlPathBuilder`, `DlPath::MakeArc`, `DlPath::operator+` |
| `SkPath::Iter(path, false)`: `next`, `isClosedContour`, `conicWeight` | `DlPath::Dispatch` |
| `isEmpty`, `getBounds`, `getFillType`/`setFillType`, `isVolatile`/`setIsVolatile`, `operator==` | `DlPath` queries |
| `isRect(rect, isClosed)`, `isOval`, `isRRect`, `isLine` | `DlPath::IsRect/IsOval/IsRoundRect/IsLine` |
| `isConvex` (lazily computed convexity) | `DlPath::IsConvex` |
| `contains(x, y)` (winding with line, quad, conic and cubic edges) | `DlPath::Contains` |
| `makeOffset` (translate transform, keeping the oval/round-rect tag) | `DlPath::WithOffset` |
| `SkRRect::setRectRadii`, `MakeRectXY`, `MakeOval`, type, `isValid` | `ToSkRRect`, `ToDlRoundRect`, round-rect paths |

`SkTextBlob` is not needed: the builder only stores it behind `DlText`, an
abstract interface (`dl_text.h`); `DlTextSkia` belongs to the Skia backend.

## Ported files

| Rust | Skia |
|---|---|
| `core/sk_path.rs` | `include/core/SkPath.h`, `src/core/SkPath.cpp` (factories, queries, `SkPath::Iter`, `makeTransform`) |
| `core/sk_path_builder.rs` | `include/core/SkPathBuilder.h`, `src/core/SkPathBuilder.cpp` (the verbs, shapes, `arcTo`, append-mode `addPath`, `snapshot`/`detach`) |
| `core/sk_path_data.rs` | `src/core/SkPathData.h/.cpp` |
| `core/sk_path_priv.rs` | `src/core/SkPathPriv.h/.cpp` (`IsRectContour`, convexity, `Contains`, round-rect deduction, transform helpers), `SkPathRaw`, `SkPathIter`, `SkPathEdgeIter` |
| `core/sk_path_raw_shapes.rs` | `src/core/SkPathRawShapes.h/.cpp`, `src/core/SkPathMakers.h` |
| `core/sk_path_types.rs` | `include/core/SkPathTypes.h`, `src/core/SkPathEnums.h` |
| `core/sk_rrect.rs` | `include/core/SkRRect.h`, `src/core/SkRRect.cpp` (construction, type, validity), `SkScaleToSides.h` |
| `core/sk_geometry.rs` | the parts of `src/core/SkGeometry.cpp` containment and arcs reach, `SkCubicClipper::ChopMonoAtY` |
| `core/sk_matrix.rs` | the parts of `SkMatrix` paths and `SkConic::BuildUnitArc` use, with upstream's lazy type mask |
| `core/sk_point.rs`, `sk_rect.rs`, `sk_scalar.rs` | `SkPoint`, `SkRect`, `SkScalar.h`, `SkFloatingPoint.h`, `SkFloatUtils.h` helpers |

Not ported: serialization, dumps, interpolation, perspective transforms and
clipping, tight bounds, generation IDs and their listeners, relative and SVG
arcs, path reversal, stroking, path ops, `ComputeFirstDirection`.

## Oracle and tests

From `experiments/flutter` (cargo through `~/heavy.sh` on the shared server):

```sh
SKIA_SRC=<skia checkout at ab9b7985> cargo test -p skia_path
```

- `tests/oracle.rs` compiles 37 unchanged Skia files (SkPath, SkPathBuilder,
  SkPathData, SkPathPriv, SkRRect, SkGeometry, SkMatrix and what they link
  against) with `oracle/skia_path_dump.cc`, runs it and `skia_path_dump` on
  the same scripts and compares stdout byte for byte (exit status and stderr
  too). Scripts: fixed rect contours and arcs from Skia's tests, then 64
  seeded scripts of 600 lines mixing every builder verb and shape, every
  `SkPath` factory, raw verb sequences (some invalid), offsets, fill types,
  volatility, equality and `contains` probes on corners and edges; every
  fourth script also feeds infinities, NaN, huge and subnormal values. Every
  path printed carries its verbs, points, weights and bounds as hex bits,
  `isRect`/`isOval`/`isRRect`/`isLine`, `isConvex`, and the full
  `SkPath::Iter` sequence with and without force-close.
- `tests/path_test.rs` ports the tests of this API from Skia's
  `tests/PathTest.cpp` (convexity, double-back convexity, `isLine`,
  `isRect`, `contains`, `operator==`, `Iter`, trivial rects, infinite
  transforms, inverted factory bounds, the empty iterator). Assertions that
  need `ComputeFirstDirection` or `SkParsePath` are left out where they occur.

`SKIA_SRC` defaults to the directory above this crate (where `DEPS` puts
Skia); `SKIA_ORACLE_CXX` defaults to `clang++`, always with `-stdlib=libc++`,
the standard library the engine and Skia build with (which `<cmath>`
overloads are in scope changes results: unqualified `pow(float, float)` is
float under libc++ and double under libstdc++). On this server libc++ is a
user-space copy, used through `~/.local/libcxx21/clang++`. A missing Skia or
compiler fails the test. The oracle is built for baseline x86-64 (no FMA), as
Rust never contracts multiplies and adds. The first comparison failed on the
sign of a zero bound (Rust's `f32::max` leaves a tie of -0 and +0
unspecified, `fmaxf` returns its first argument), fixed in `sk_rect.rs`. The crate forbids unsafe code.
