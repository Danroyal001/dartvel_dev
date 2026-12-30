# What "finished" means for the Rust port

Written 24 Dec 2026. This is the plan for the whole port of the Dart SDK and
the Flutter engine to Rust, with where each part stands today. It counts
upstream lines (non-test Dart or C++ at the commits `experiments/README.md`
and `README.md` name), because that is what has to be matched; Rust lines
say nothing about how much of upstream is covered.

## The bar (unchanged)

Every part is a drop-in for the Dart or C++ it ports, inside the real
pipeline: same input, same output, byte for byte, errors included; upstream's
own tests pass unchanged; Dart stays in the build and decides until the port
is proven on everything it can be given. A part counts as **ported** when its
oracle against upstream shows no difference, and as **shipped** only when a
Dartvel release runs it (`rust/`). Lines a Rust file names but does not yet
cover do not count; where only an upper bound is known, the table says so.

## Scope

"Finished" is two phases, each made of parts that can ship one at a time:

- **A. The build toolchain** (Dart, runs on the developer's machine and in
  `dartvel build`): what turns Dart source into kernel and checks it. This
  is where the port can make builds faster.
- **B. The engine on the targets we build and test here** (C++, Linux and
  the web-server binary): `fml`, Impeller, the display list, `flow`,
  `lib/ui`, `runtime`, `txt`, `shell/common`, the embedder API and the Linux
  shell. This needs our `-dv` engine fork built on this machine before any
  of it can be wired in.

Not in scope, and not promised: the Dart VM itself (`runtime/vm`, about
543,000 lines of C++, plus `runtime/bin` 86,000), the `dart:` libraries as
the VM runs them (`sdk/lib`, 265,000 lines of Dart), the other engine
platforms (Android, iOS, macOS, Windows, Fuchsia shells), Skia and other
third-party code, and the Flutter framework (Dart; it stays Dart). Porting
the VM would be a rewrite, not a drop-in, and would need the owner's
decision first.

## Phase A: the build toolchain

| Part | Upstream (non-test) | Ported and proven | Shipped | Next step |
|---|---|---|---|---|
| Scanner and parser (`pkg/_fe_analyzer_shared` `scanner/`, `parser/`) | 34,400 lines | **100%**: tokens, parser events and errors identical on 5,152 files incl. `tests/language` | **yes**, 3.47.2: the CLI's syntax check (`rust/fe_analyzer_shared`) | keep in step with upstream as Dart moves |
| Rest of `_fe_analyzer_shared` (flow analysis, shared type inference, exhaustiveness) | about 43,700 | 0% | no | comes with the analyzer's resolver |
| `pkg/analyzer` | 328,700 (incl. generated) | parse path complete (AST, `AstBuilder`, diagnostics, visitors, `toSource`); element model linking and body resolution in slices. Estimate **about 15%** proven; the Rust files name Dart files totalling 161,000 lines, the upper bound | parse path only (`rust/analyzer`) | linking (inference from initializers, overrides, constants), then body resolution and flow analysis |
| `pkg/front_end` (the CFE, Dart to kernel) | 221,100 | since 24 Dec the constant evaluator (`constant_evaluator.dart`, `constant_collection_builders.dart`, `constant_int_folder.dart`, 7,666 lines together) for the VM target, as a drop-in that declines (Dart decides) where it is not complete: the transformer over non-pattern code and every evaluation path that ends in a value, its type checks through the kernel type algebra (pkg/kernel row). Oracle against **Dart 3.14.2** (Dartvel's shipped SDK) fed the captured, unevaluated kernel of 407 programs (upstream's constant-evaluation suite and the kernel corpus): **350 identical, 40 declined, 0 differ** (24 Dec on 3.15.0-dev: 274 / 115 / 0); the first 466 of all 4,012 CFE test cases: 378 / 76 / 0. The 40 are upstream's error messages (35, not ported yet) and const extension type members (5). 17 programs, the VM platform and the Dartvel CLI cannot be fed at all: upstream's binary format cannot hold unlowered patterns (crate README). About **2%** (roughly 3,500 of the evaluator's lines answer; messages, pattern lowering and const functions do not) | no | the evaluator's messages (`TypeLabeler`, 59 templates), extension type members; patterns need an encoding of pre-lowering patterns the kernel crate's reader accepts, then the lowering |
| `pkg/kernel` | 88,300 | binary reader and writer (230 components byte-identical; damaged input 0 of 56,567 mutations differ on 31 bases), canonical names, the text printer (28 of 28 texts identical), import table, partial core types / class hierarchy / type environment; since 24 Dec the metadata section in the reader and writer (with the VM's repositories: 13 of 13 components identical, 11 carrying metadata, among them the Dartvel CLI's own `--aot` kernel, 46.8 MB with 437,455 metadata entries). Since 24 Dec also the type algebra: the subtype test (`src/types.dart`), standard upper and lower bounds (`src/standard_bounds.dart`, with the hierarchy's legacy upper bound), type equality, `norm`, `computeNonNull`, the replacement visitor, the substitutors with fresh structural parameters, `FunctionTypeInstantiator` and the eliminators of `type_algebra.dart` (about 6,000 upstream lines): 72,000 of 72,000 answers identical on random and signature-derived pairs over four components' class hierarchies, 315,000 of 315,000 on 5,000 pairs from each of seven more, and 719 of 719 vectors of upstream's own tests (`norm_test`, `non_null_test`, `shared_type_tests`). About **27%** (was 20%) | no | the rest of the class hierarchy and type environment and cloning TFA's analysis and transformer need; `bounds_checks.dart` (instantiate to bounds, bound violations) |
| `pkg/vm` type-flow analysis (TFA) | 16,100 | `types.dart` (446/446 + 51,005 lattice cases identical), `summary_collector.dart` (12/12 `.expect` files identical), parts of `summary.dart`, `calls.dart`. About **35%** before 25 Dec. Since 25 Dec: the first two steps of `transformer.dart` (`CleanupAnnotations`, `MoveFieldInitializers`) and `mayHaveSideEffects`, byte-identical to upstream Dart 3.14.2 (what Dartvel ships) at step c0 on 101 of 101 components (4 corpus programs, the Dartvel CLI, all 96 of pkg/vm's runnable TFA testcases; also 49 of 49 on the 3.15.0-dev checkout); the shared interface `AnalysisResults` (#559), and upstream's analysis results dumped and read back whole (keys step 101 of 101 on 3.14.2). Since 25 Dec also the tree shaker (`TreeShaker`, `FieldMorpher`, both passes, the type and constant visitors, `_ConstantTreeShaker`, `FinalizableTypes`; about 1,650 upstream lines), fed upstream's analysis results: step c1 byte-identical on 101 of 101 components (Dartvel CLI included), two deliberate mutations caught. Since 29 Dec all of `analysis.dart` with `Summary.apply` and the rest of `summary.dart` (#568, about 2,450 upstream lines): every answer the transformer can ask identical to upstream Dart 3.14.2 on 101 of 101 components (the Dartvel CLI's 325,571 facts included), fed upstream's roots. 3.14.2's analysis differs from the 3.15.0-dev checkout the port mirrors in about 1,100 upstream lines (records, recursive invocations, local functions, summary simplifications); the port answers as either (`Upstream`), and is also identical to 3.15.0-dev on 13 of 13. Since 29 Dec also RTA (`rta.dart`), the entry-point visitor and `NativeCodeOracle` (`native_code.dart`) and the VM's pragma parser (`modular/transformations/pragma.dart`), about 1,500 upstream lines: the oracle no longer replays upstream's roots; the port computes them from `input.dill` (its cleanup, RTA and field-initializer move must give `c0.dill` byte for byte) and they equal upstream's line for line on 101 of 101 components, with the analysis identical on them; two deliberate mutations caught. Since 29 Dec the stage also runs on the port alone up to step c1 (input, cleanup, RTA, field initializers, the analysis, the tree shaker fed by it): byte-identical to upstream's `c1.dill` on 101 of 101, the Dartvel CLI included. Since 29 Dec also step final: devirtualization and `AnnotateKernel` (`transformer.dart`), `signature_shaking.dart`, `table_selector_assigner.dart`, `unboxing_info.dart` (about 2,300 upstream lines): the whole stage on the port alone, from gen_kernel's input to its output, is byte-identical to upstream Dart 3.14.2's `transformComponent` on 101 of 101 components (the Dartvel CLI's 46.9 MB kernel included), none declined; two deliberate mutations caught. The transformer and analysis are ported whole. Since 29 Dec the stage has its call site: the CLI carries a gen_kernel of its own (upstream's 3.14.2 `gen_kernel.dart` and `kernel_front_end.dart` with only the stage swapped for this port over FFI, `rust/dartvel_tfa`), which the Linux server compile runs, falling back to the SDK's gen_kernel on any decline; real builds found two differences the corpus never reached (an import renumbering, the signature shaker's selector-wide decision), both fixed and in the corpus. About **82%** (was 68%) | carried from the next release, **off by default** (`DARTVEL_TFA=rust`): same AOT snapshot, but slower and with more memory than upstream's stage, and the kernel not byte-identical after the round trip (`README.md`, "The type-flow stage") | the passes around the stage (mixin deduplication, unreachable code elimination with the VM constant evaluator, call-site annotator, obfuscation prohibitions, deferred loading), so the build needs no Dart for them and the component is not written and read back around the stage |
| `pkg/vm` metadata repositories (`lib/metadata`, `modular/metadata`) | 1,200 | the binary form of all twelve repositories in its ten files (the metadata oracle in the `pkg/kernel` row). **100%** of what the stage reads and writes | no | used by the TFA stage |
| `dart_style` (formatter) | 26,200 | `GroupCode`, `State`/`Shape` (260 + 442 rows identical). About **3%** | no | piece classes, solver, AST-to-piece visitor |
| `dart:core` `Uri.parse` | (one function of `uri.dart`) | 1,240,813 inputs identical | no | used by the kernel reader only |
| **Phase A total** | **about 758,000** | **about 17%** (about 127,250 lines; 124,950 before 29 Dec's step final, 123,450 before 29 Dec's RTA and entry points, 121,000 before 29 Dec's TFA analysis; was 15%, 111,500) | **about 7%** (the parse path; the type-flow stage is carried from the next release but off by default, so not counted) | |

The second part of Phase A to ship, after the parser, is the type-flow stage
of `gen_kernel --aot`, which `dartvel build web-server` runs: on Linux from
the next release, through a gen_kernel of the CLI's own (upstream's, with
only the stage swapped; `README.md`, "The type-flow stage"). It carries the
kernel reader and writer, the metadata and the whole of TFA with it. The
next step is the passes around the stage (the VM constant evaluator is the
large one), so the driver no longer writes the component out for the stage
and reads it back.

## Phase B: the engine

| Part | Upstream (non-test) | Ported and proven | Shipped | Next step |
|---|---|---|---|---|
| `fml` (Linux build) | 10,500 | **100%** (since 25 Dec): every file the Linux engine build compiles (`icu_util` and `backtrace_stub.cc` were the last) and `TaskRunner` subclassing, as the shell's embedder runners need it; every upstream fml unittest that build runs is ported and passes except `RefCountedTest.DebugChecks` (raw `delete` of a ref-counted object, which Rust cannot express) and `TimePoint.DartClockIsMonotonic` (it tests `flutter/runtime`'s clock); 237 unit tests pass in a release build. The Darwin, Android, Windows, Fuchsia and QNX files (2,830 lines, earlier counted in this row) are other platforms, outside the scope above | no | wire into the `-dv` engine build |
| Impeller `geometry` | 9,100 | **100%**: every file; 340 upstream tests ported, 350 of 351 pass, 1 skipped as upstream skips it off Apple | no | same |
| Impeller `tessellator` | 2,500 | `path_tessellator` and `tessellator` (since 24 Dec): path pruning and curve flattening, convex fill as strip or fan with or without primitive restart (Impeller fills concave paths with the same triangles through the stencil), circle, ellipse, round rect, round-cap line and arc vertices; 28 upstream tests ported, 27 pass, 1 ignored (it tests the libtess front end); vertex and index buffers byte-identical to upstream on the oracle. About **84%** (the libtess2 front end and its C API, 400 lines, drive third-party libtess2, which is not ported) | no | wire into the `-dv` engine build |
| Rest of Impeller (entity, renderer, display list dispatch, …) | 104,600 | stroke generation and filled path geometry (since 24 Dec: `entity/geometry` `stroke_path_geometry`, `fill_path_geometry` and the parts of `geometry` they use, about 1,400 lines; 20 upstream tests ported and passing; stroke and fill vertex buffers byte-identical on the oracle). About **1%** | no | the other `entity/geometry` classes need the entity layer; the rest needs the engine build |
| `display_list` | 23,500 | enums and `DlAccumulationRect`; since 24 Dec `DlRegion`, `DlRTree`, `DlColor`, `DisplayListStorage`, `DlVertices` and the geometry type names: 71 of upstream's 75 tests of them ported and passing (the other 4: a comparison with SkRegion, run instead against upstream's own `DlRegion` in a byte-for-byte oracle, and 3 debug-only null-pointer death tests a slice cannot express), and the oracle identical on region, R-tree, color and storage. Since 25 Dec `DlPath` and `DlPathBuilder` (736 lines) over `skia_path`, a port of the part of Skia's `SkPath` they wrap (see the note below the table): 37 of 37 and 21 of 21 upstream tests passing, and unchanged upstream `dl_path.cc`/`dl_path_builder.cc` built over unchanged Skia identical on 48 oracle scripts. About **14%** (3,403 upstream lines). `DisplayList`, its builder, the op records and dispatch are **not** ported yet; the `DlPath` blocker is gone, and text needs no Skia (the builder only holds the abstract `DlText`) | no | paint and effects, the matrix/clip tracker, then the builder, the op records and dispatch with `display_list_unittests.cc` |
| `flow`, `lib/ui`, `runtime`, `txt` | 41,100 | 0% | no | |
| `shell/common`, embedder API, Linux shell | 61,800 | since 25 Dec the `shell/common` parts that need only `fml`: `base64`, the generic frame `Pipeline`, `ThreadHost`, `Display`/`DisplayManager`, the variable refresh rate display and the resource cache limit calculator (1,060 lines); all 16 upstream tests of them ported and passing, and upstream's own C++ and the port identical on a random oracle. About **2%** | no | the vsync waiters and the animator need `lib/ui` and `flow` first |
| **Phase B total** | **about 252,900** | **about 11%** (27,100 lines; 10% before 25 Dec's `DlPath`, 8% before the tessellator and stroker, 24,850 lines before 25 Dec's fml and shell/common) | **0%** | |

Skia is not in scope and is not counted above, but `DlPath` wraps `SkPath`,
so the display list could not be ported as a drop-in without the part of
Skia it reaches. Since 25 Dec `skia_path`
(`engine/src/flutter/third_party/skia/rust`) ports exactly that part, at
the revision flutter's `DEPS` pins: `SkPath`, `SkPathData`, `SkPathBuilder`,
`SkPath::Iter`, rect/oval/round-rect detection, convexity, containment,
`SkRRect` and the geometry and matrix pieces those reach. 37 unchanged Skia
files built with clang++ and libc++ are identical with it on 65 oracle
scripts, and 11 tests from Skia's `PathTest.cpp` pass.

Why `shell/common`'s fml-only parts came after `fml` (25 Dec): with `fml`
done, the candidates named were Impeller's tessellator and path pieces
(taken by the tessellator helper, and its paths wait on the `SkPath` port),
the display list (owned by the display list and `SkPath` helpers) and the
text shaping bridge (it needs `txt` and Skia's paragraph library, neither
started). Of what was left, these files were the only ones whose every
dependency is already ported: about 1,060 upstream lines with 16 upstream
tests and a C++ oracle that builds from this checkout. They are the shell's
own plumbing the Linux embedder starts from: the frame `Pipeline` between
the animator and the rasterizer, the engine's `ThreadHost`, the display
refresh rate the vsync waiter reads, and `base64` for the persistent cache.

No part of Phase B can ship before the `-dv` engine is built and tested on
this machine with the Rust linked in; until then every engine number is a
unit-test and oracle result, not a running app.

## Whole port

| | Upstream lines in scope | Ported and proven | Shipped |
|---|---|---|---|
| A + B | about 1,011,000 | **about 14%** (145,950 lines; 143,650 before 29 Dec's step final, 142,150 before 29 Dec's RTA and entry points, 139,700 before 29 Dec's TFA analysis; 139,000 before 25 Dec's `DlPath`, 138,000 before 25 Dec's constant evaluator work, 136,500 before 25 Dec's fml and shell/common, 130,500 before 24 Dec's type algebra) | **about 3%** (the type-flow stage is carried but off by default, above) |

These are estimates by lines and they lean generous where a file is only
partly ported. The port is early: the one shipped piece is the parser, and
the second (the type-flow stage) is carried by the Linux CLI from the next
release, off by default, inside a gen_kernel of our own whose other passes
are still upstream's Dart.

## Blockers that are not code

- **No shipped consumer yet** for `Uri.parse` on its own or the engine
  ports (re-checked call site by call site for 3.50.12, below, "Shipping
  check"). The kernel reader and writer and TFA have one since 29 Dec 2026:
  the type-flow stage of the Linux server compile, opt-in (`README.md`, "The
  type-flow stage"), so they moved from `experiments/` into `rust/dart_sdk`
  with their tests.
- **Dart version: not a blocker after all (corrected 24 Dec).** This row
  said Dartvel's Dart 3.14 writes kernel format 138 and the port reads 141.
  The 138 came from the server's stray `/snap/bin/dart` (3.13.4). The Dart
  Dartvel ships, 3.14.2 in Flutter 3.50.2, writes **141**: the first eight
  bytes of its `vm_platform_product.dill` are `90 ab cd ef 00 00 00 8d`. So
  a kernel stage can plug into the current Dart; what it lacks is the TFA
  analysis and transformer, not a version.
- **Engine build.** The `-dv` engine fork has not been built on this
  machine (disk and memory); Phase B waits on it.
- **Oracles need upstream.** The byte-for-byte oracles run against the full
  upstream checkouts, which live on branch `feat/rust-stack-experiments`,
  not on `main`.

## Shipping check for 3.50.12 (24 Dec 2026)

The owner asked for every proven piece to go live in the next release. Each
proven piece was looked for a place in shipped Dartvel (the CLI, the build
pipeline, `dartvel_core`/`dartvel_shelf`, `dartvel_flutter`) that does the
same job in Dart today, because a drop-in needs a job to drop into. A call
added where no such job exists would run Rust for nothing and only cost
time, so none was added.

| Piece | Proof | Where shipped Dartvel does that job | Verdict |
|---|---|---|---|
| Scanner, parser, AST (`rust/`) | 5,152 files identical | `dartvel build`/`doctor` syntax check | **already live** since 3.47.2; unchanged |
| Kernel reader/writer, metadata | 230 + 13/13 components identical | nowhere: `dvCompileServer` runs the SDK's `gen_kernel` and `gen_snapshot`; no Dartvel Dart code reads or writes a `.dill` (`grep` of `packages/*/lib`) | not shippable alone: a read-then-write in the pipeline changes nothing and adds time. It ships inside the TFA stage, which replaces the type-flow part of `gen_kernel --aot` (since 29 Dec: carried in the Linux server compile from the next release, off by default) |
| Kernel text printer | 28/28 texts identical | nowhere: no Dartvel command prints kernel | nothing to replace |
| Damage oracle | 0 of 56,567 mutations differ | a test of the reader, not a feature | nothing to ship |
| `Uri.parse` | 1,240,813 inputs identical | `Uri.parse`/`tryParse` all over the CLI and server; the hot one is `_requestUrl` in `dartvel_shelf/lib/src/server.dart`, once per request | not a speed-up: the port returns `Uri.parse(s).toString()` text, and every caller needs a Dart `Uri` object, so Dart still parses after Rust. Measured below |
| `display_list` region, R-tree, color, storage, vertices | 71/75 upstream tests, oracle identical | nowhere in Dart: Dartvel has no region or R-tree of its own (`grep -i rtree\|DlRegion` over `packages/` is empty); SSR layout and hit-testing are Flutter's framework (Dart) and the engine (C++) | engine only; see below |
| Impeller geometry | 350/351 upstream tests | the engine (C++) | engine only; see below |
| `fml` (portable + POSIX/Linux) | every upstream test of it | the engine (C++) | engine only; see below |

### Measurements

**`Uri.parse`**, 24 Dec, both AOT-compiled (`dart compile exe`, Dart 3.14.2;
the port in release with thin LTO), 400,000 calls per URL, request URLs as
`_requestUrl` builds them, results identical:

| URL | Dart `Uri.tryParse` | Rust port, native loop | Rust over FFI, then the `Uri` the server needs |
|---|---|---|---|
| `http://127.0.0.1:8740/` (22 chars) | 300 ns | 397 ns | 1,224 ns |
| `/docs/getting-started` (42) | 498 ns | 553 ns | 2,051 ns |
| `/docs/studio/parity?tab=layout&from=home#x` (63) | 619 ns | 605 ns | 2,301 ns |
| `/api/v1/orders/12345/items?expand=...` (87) | 599 ns | 681 ns | 2,986 ns |
| `/search?q=caf%C3%A9%20menu&lang=en` (55) | 1,154 ns | 1,286 ns | 4,247 ns |

The port is a faithful copy of `uri.dart`, so natively it runs at Dart's
speed (within -2% to +32%); across FFI, with the strings copied each way
and the `Uri` still built in Dart, a request pays 3.7 to 4.9 times more.
It would make every request slower, so it does not go on that path.

**Kernel reader and writer on Dartvel's own kernel**, 24 Dec. Kernel
written by the SDK Dartvel ships (Dart 3.14.2, `gen_kernel_aot`, the exact
step `dvCompileServer` runs), read and written again by the port:

| Kernel | Size | `gen_kernel` (SDK) | Port round trip | Bytes that differ |
|---|---|---|---|---|
| `hello`, plain | 8.5 MB | 1.2 s | 0.17-0.20 s in process | 8 (the SDK hash) |
| `hello`, `--aot` | 5.3 MB | 2.8 s | 0.25 s, metadata included | 8 (the SDK hash) |
| the Dartvel CLI, `--aot` | 46.0 MB | 76.1 s, 816 MB | 5.5 s, 389 MB, metadata included | 8 (the SDK hash) |

The eight bytes are the SDK hash, which the port writes as `0000000000`,
as upstream run from source does (`tag.rs`, `expectedSdkHash`); a stage
inside `dartvel build` would write the SDK's own hash. Without the VM's
metadata repositories (plain `BinaryBuilder`, as upstream) an AOT kernel
loses its metadata, as upstream's does. So the reader and writer are proven
on real Dartvel kernel at the Dart it ships; what is missing for a speed-up
is the TFA stage that does work between the two.

### Second pass, 26 Dec, before the 3.50.12 release

Five more pieces were proven after the first pass. Each was looked for a
job in shipped Dartvel the same way, and for each one the answer is the
same as for the engine rows above: no Dartvel code does that job in Dart,
so there is nothing for it to drop into. No call site was added, because a
call site with nothing to replace would run Rust for nothing.

| Piece | Proof | Where shipped Dartvel does that job | Verdict |
|---|---|---|---|
| TFA tree shaker, step c1 (#565, #575) | 101/101 components byte-identical to Dart 3.14.2, the Dartvel CLI included | inside the SDK's `gen_kernel --aot`, which `dvCompileServer` runs as one program. The shaker needs the type-flow analysis results, and only that same `gen_kernel` run produces them (the analysis port, #568, matches 3.14.2 but nothing feeds it inside a build until RTA and step final are ported) | not shippable alone: it ships with the analysis port, as the TFA stage that replaces the type-flow part of `gen_kernel --aot` |
| TFA analysis (#568) | every fact the transformer reads identical to Dart 3.14.2 on 101/101 components, the Dartvel CLI included (325,571 facts) | the same `gen_kernel --aot` run; its roots (RTA and the entry-point visitor) are ported since 29 Dec and match on 101/101, and its only consumer that is ported is the tree shaker | not shippable alone: same stage as the row above |
| TFA step final and the whole stage (29 Dec) | input to output byte-identical to Dart 3.14.2's `transformComponent` on 101/101 components, the Dartvel CLI included, none declined | the same `gen_kernel --aot` run, between mixin deduplication and unreachable code elimination before it and the call-site annotator, obfuscation prohibitions and deferred loading after it, none of which is ported; the SDK snapshot has no flag to stop before the stage or resume after it | not shippable yet: the stage is whole, but it has no call site until those passes run outside gen_kernel (ported, or a Dart driver from pkg/vm) |
| CFE constant evaluator (#564, #573) | 350 identical, 40 declined, 0 differ on 407 programs (Dart 3.14.2) | inside the SDK's front end (`gen_kernel`, `frontend_server`); Dartvel runs the front end as the SDK ships it and evaluates no constants of its own | front end only: it needs a front end that calls it, the same position as the engine pieces |
| Impeller tessellator and stroker (#570) | vertex and index buffers byte-identical, 155,510,302 bytes | the engine (C++) | engine only; steps 1-6 below |
| `fml` (#571) | every upstream Linux unittest but two | the engine (C++) | engine only; steps 1-6 below |
| `skia_path`, `DlPath`, `DlPathBuilder` (#576) | 65 + 48 oracle scripts identical; 37/37 and 21/21 upstream tests | the engine (C++); no Dart path geometry exists in `packages/` (the icon code only encodes PNG) | engine only; steps 1-6 below |

So 3.50.12 ships the same Rust as 3.50.11: the syntax check. What would
change that is either the whole TFA stage (ported and byte-identical since 29 Dec;
its call site is left), which then goes
into `dvCompileServer` with `gen_kernel` kept as the fallback and a byte
comparison in tests, or a Dartvel engine build (below).

### What an engine fork would take (answer to "wire them into the engine")

Dartvel does **not** build or fork the Flutter engine for any app it ships.
Every app runs Google's prebuilt engine: `libflutter.so` on Android, the
Linux GTK and embedder libraries, the iOS/macOS frameworks, CanvasKit and
skwasm from `gstatic.com` on the web, and the `dartaotruntime` of the Dart
SDK on the web-server binary. `dartvel engine build`
(`packages/dartvel_cli/lib/src/build/engine_build.dart`,
`.github/workflows/engine-build.yml`) compiles **stock** upstream source,
unpatched, for what Google does not publish (32-bit ARM for webOS, debug and
profile embedder engines), on a GitHub runner; it has no step that swaps a
source file. So Impeller geometry, `display_list` and `fml` cannot be live in
any app today, and saying otherwise would be false. To make them live:

1. **Port at the right revision.** The engine ports follow `flutter/flutter`
   `c3f5b027df2b` (main, 29 Oct); Dartvel ships Flutter 3.50.2, whose engine
   is `243fd893673d`, and `c3f5b027df2b` is not an ancestor of it. Every
   ported file is diffed against the 3.50.2 source and the oracles re-run
   there (or Dartvel moves to a Flutter whose engine contains the port's
   commit).
2. **A C++ face for each Rust piece.** The engine calls these as C++
   classes, not functions: `fml::TaskRunner`, `fml::MessageLoop` and the
   other `fml` types are subclassed and held by `shared_ptr` across `shell/`,
   `flow/` and `runtime/`. Each needs a header with the same class names and
   layout over the Rust (with the `cxx` crate or hand-written `extern "C"`),
   and upstream's C++ unit tests linked against it, unchanged.
3. **Only where FFI cannot lose.** About two thirds of Impeller geometry
   (5,900 of 9,100 lines) is inline code in headers (`Matrix`, `Point`,
   `Rect`, `Size` arithmetic) that the C++ compiler inlines into every
   caller. A call across a language boundary per vector operation is slower
   than inlined C++, so those stay C++; only out-of-line work (matrix
   decomposition, round-rect and superellipse parameters, path sources,
   `DlRegion` and `DlRTree` building) is a candidate, each measured in
   `impeller/geometry/geometry_benchmarks.cc` before it is switched.
4. **Rust in the engine's GN build.** The engine's buildroot has no Rust
   toolchain wired for these targets; add one (Chromium's `build/rust`
   templates are the starting point) for every target triple: Linux x64,
   arm64 and arm; Android arm, arm64 and x64 (NDK); iOS and macOS (on
   Codemagic, the only Mac we have); Windows x64 and arm64; and
   `wasm32-unknown-emscripten` for CanvasKit and skwasm on the web.
5. **Build and host the engines.** One engine build per target and mode
   (debug, profile, release): the checkout is tens of gigabytes and a build
   wants 16 GB or more of memory. This server has 20 GB of disk free and runs
   production, and GitHub Actions is billing-locked, so it needs a build
   machine. The artifacts are then served the way Google serves its own (an
   `engine.version` stamp in Dartvel's Flutter fork and an artifact host set
   through `FLUTTER_STORAGE_BASE_URL`), and `dartvel build` checks their
   hashes.
6. **Prove it per app.** Golden-image tests of the engine and every Dartvel
   app's screenshots identical before and after, plus frame-time numbers, as
   the bar at the top of this file requires.

Until steps 1 to 5 exist, Phase B stays at "proven, not shipped".

## Updating this file

Change a percentage only with the oracle result that moved it, and say in
the row what was proven. When a part ships, move it into `rust/` with its
tests and record the commit in `rust/README.md`.
