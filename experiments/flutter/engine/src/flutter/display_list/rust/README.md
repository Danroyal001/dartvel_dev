# Display list Rust port (partial)

This is an experimental, incomplete port beside Flutter's
`engine/src/flutter/display_list`. It is a Cargo workspace member at
`experiments/flutter`. Nothing under `packages/` depends on it.

## Implemented and checked

- `dl_types.h`: clip, point and source-rectangle-constraint enums.
- `dl_sampling_options.h`: filter and image-sampling enums.
- `dl_tile_mode.h`: tiling enum.
- `utils/dl_accumulation_rect.h/.cc`: finite point accumulation, rectangle and
  accumulator accumulation, bounds, reset and conservative overlap detection.
  Geometry uses the existing `impeller_geometry` crate's `Rect` and `Point`.
- `geometry/dl_geometry_types.h`: the display list names for Impeller types
  (`DlRect`, `DlIRect`, `DlPoint`, ...), re-exported from `impeller_geometry`.
  The Skia conversions (`dl_geometry_conversions.h`) are not ported.
- `geometry/dl_region.h/.cc` (`DlRegion`): building from rectangles, union,
  intersection, `getRects` with and without debanding, rectangle and region
  intersection tests, including both binary-search paths.
- `geometry/dl_rtree.h/.cc` (`DlRTree`): construction with ids and an id
  predicate, search, ids and bounds per result, `searchAndConsolidateRects`,
  `region()`, `region(query)`, `bytes_used()` (upstream's 64-bit sizes).
- `dl_color.h/.cc` (`DlColor`): every constructor, getter, named color,
  `with*`, `modulateOpacity`, `argb`, `isClose`, and the color space
  conversions (sRGB, extended sRGB, Display P3 in linear light).
- `dl_storage.h/.cc` (`DisplayListStorage`): page-rounded power-of-two
  growth, trim, reset and move.
- `dl_vertices.h/.cc` (`DlVertices` and its `Builder`): `Make`, the builder
  with points or floats, colors as `DlColor` or ARGB, indices, stored or
  computed bounds, `size()` and equality.

Methods retain upstream semantics, including exclusive upper edges, degenerate
point bounds, rejecting non-finite points but accepting infinite rectangle
edges, and not copying a merged accumulator's overlap flag. The enums use
32-bit representations, matching the C++ oracle's layout on Linux x64.

## Oracle and tests

From `experiments/flutter`:

```sh
cargo test -p display_list
cargo test --release -p display_list
```

The oracle requires `clang++-18` and libc++ 18 headers/runtime. If those are
installed outside PATH, explicitly select a compiler wrapper:

```sh
DL_ORACLE_CXX=/path/to/clang18-libcxx18-wrapper cargo test --release -p display_list
DL_ORACLE_SEED_BASE=1001 DL_ORACLE_CXX=/path/to/wrapper cargo test --release -p display_list --test oracle
```

The compiler receives `-std=c++20 -O2 -march=x86-64 -ffp-contract=on -fwrapv
-DNDEBUG -stdlib=libc++ -fno-exceptions -fno-rtti`. The harness builds unchanged
upstream `utils/dl_accumulation_rect.cc` and fml logging, links them to
`oracle/foundation_dump.cc`, and compares stdout byte-for-byte against
`display_list_dump` on identical input. It checks exit status and stderr too;
an unavailable compiler or failed build fails the test, with no silent skip.
Each invocation recompiles the reference so edits cannot leave a stale oracle.
Outer command timeouts are required, as with the existing engine harnesses.

The corpus contains the six upstream accumulator unit-test cases and their
subcases, 196 pairs drawn from floating-point edges (signed zero, NaN,
infinities, subnormals, extremes), and 16 seeds × 16 sequences × 64 mixed
operations, checking bounds bits and flags after every operation. Enum layout
and representative discriminants are also compared. Six upstream accumulator
test functions are ported as Rust tests, with an additional boundary/reset/
non-finite/merge regression. Existing enum tests bring the unit total to 13.

The initial comparison failed against an intentionally unimplemented Rust
driver. Changing the point upper-X comparison from `<` to `<=` is the deliberate
mutation used to check that the tests reject changed overlap behavior. Results
and exact commands are recorded in `PROGRESS-rust-dlist.md` at the repo root.

The crate and its driver/tests forbid unsafe code. This does not make the
transitive geometry/fml dependencies free of unsafe code; see their READMEs.

## Region, R-tree, color, storage and vertices: tests and oracle

From `experiments/flutter` (cargo through `~/heavy.sh` on the shared server):

```sh
DL_UPSTREAM_SRC=<engine src at the pinned commit> cargo test -p display_list \
  --lib --bins --test accumulation_rect --test dl_region_unittests \
  --test dl_rtree_unittests --test dl_storage_unittests \
  --test dl_color_unittests --test dl_vertices_unittests --test geometry_oracle
```

- Upstream unit tests, ported in order: `dl_region_unittests.cc` (17 of 18;
  the 18th, `TestAgainstSkRegion`, compares with Skia), `dl_rtree_unittests.cc`
  (6 of 9; the other 3 are debug-only death tests for null pointers and a
  negative count, which a Rust slice cannot express), `dl_color_unittests.cc`
  (18 of 18), `dl_storage_unittests.cc` (4 of 4), `dl_vertices_unittests.cc`
  (26 of 26).
- `tests/geometry_oracle.rs` builds unchanged upstream `dl_region.cc`,
  `dl_rtree.cc`, `dl_color.cc` and `dl_storage.cc` with `clang++`
  (`oracle/geometry_dump.cc`) and compares its stdout byte for byte with
  `display_list_geometry_dump`. It runs `TestAgainstSkRegion`'s loop (max
  sizes 100/400/800, 1/10/100/1000 rects per side) against upstream's own
  `DlRegion` instead of SkRegion, plus 200 dense, negative and binary-search
  cases; R-trees of 0 to 500 rects with ids, a predicate, empty and NaN rects
  and 24 queries each; 4,000 colors across all three spaces; 100 storage
  growth sequences. `DL_UPSTREAM_SRC` names an engine `src` holding
  `flutter/display_list`, `flutter/impeller/geometry` and `flutter/fml` at the
  pinned commit (default: this tree's `engine/src`, which has them on the
  `feat/rust-stack-experiments` branch). `dl_rtree.h` includes Skia's
  `SkRefCnt.h` only for its base class; `oracle/shim` stands in for it with
  the same layout, so no Skia checkout is needed.
- Left out of the oracle because upstream's result is undefined there: an
  empty rectangle given to `DlRegion` (upstream's sweep never advances past
  it and loops forever; the port keeps that), and 8-bit conversion of NaN or
  out-of-range color components.

## DlPath and DlPathBuilder: tests and oracle

`geometry/dl_path.h/.cc` (`DlPath`) and `geometry/dl_path_builder.h/.cc`
(`DlPathBuilder`) are ported over `skia_path`
(`engine/src/flutter/third_party/skia/rust`), the port of the part of Skia's
`SkPath` they wrap, with the conversions they use from
`dl_geometry_conversions.h`. `DlPath` implements Impeller's `PathSource`, so
`dispatch` drives any `PathReceiver` (conics reduced to quads when the
receiver declines them, as upstream). Copies share their path and render
count, so `will_render_sk_path` turns every copy non-volatile together.

- Upstream unit tests, ported in order: `dl_path_unittests.cc` (37 of 37;
  the two inverse-fill death tests are debug-only `should_panic`, as upstream
  runs them only without NDEBUG) and `dl_path_builder_unittests.cc` (21 of
  21), with a recording receiver standing in for the gmock
  `DlPathReceiverMock`.
- `tests/dl_path_oracle.rs` builds unchanged upstream `dl_path.cc` and
  `dl_path_builder.cc` with clang++ and libc++ over unchanged Skia (the 36
  files `skia_path` ports and links), Impeller geometry and fml, and compares
  48 seeded scripts of 500 lines byte for byte with `dl_path_dump`: every
  builder verb, rects, ovals, circles, round rects, round superellipses,
  arcs with and without center, appended paths, every `DlPath::Make*`,
  `WithOffset`, `WithFillType`, `operator+`, `operator==`, `Contains`
  probes, and for every path its bounds, fill type, convexity, volatility,
  `IsRect`/`IsOval`/`IsRoundRect`/`IsLine` and the full `Dispatch` with
  and without conic support. `SKIA_SRC` names the Skia checkout (default
  `flutter/third_party/skia` under `DL_UPSTREAM_SRC`); `DL_PATH_ORACLE_CXX`
  the compiler.

## Remaining work and measurements

`DisplayList`, `DisplayListBuilder`, op records, dispatch, serialization,
paint, effects, images, text and culling are not implemented here yet.
`DlPath` was what blocked them and is now ported; text only reaches
`SkTextBlob` through the abstract `DlText` (`dl_text.h`), whose Skia
implementation belongs to the Skia backend, so the builder needs no more
of Skia. Next: paint and effects, the matrix/clip tracker, then the
builder, the op records and dispatch with `display_list_unittests.cc`. There is no full-list equality/hash or op-stream oracle.
No placeholder modules are exported or counted as tests. The inherited
unverified scaffold is not part of this crate's supported implementation.

| Required gate | Status |
|---|---|
| Foundation byte comparison | See progress log; not full-list parity |
| Full C++ display list build/link | Pending Skia dependency/build setup |
| R-tree, region, color, storage | Oracle identical (geometry_oracle.rs) |
| Op streams, bounds/culling, list equality/hash | Not measured (no builder yet) |
| Upstream display-list benchmarks, fastest/median | Not measured |
| Peak RSS, stripped/unstripped size, compile/cold-start | Not measured |
| Instruction counts | Not measured |
| Miri / workspace release tests | See progress log |

The benchmark cases under upstream `benchmarking/` require the actual builder
and dispatch path. A small accumulator microbenchmark would not satisfy that
bar, so no substitute performance claim is made. This foundation does not
meet the brief's whole-component completion or performance gates.
