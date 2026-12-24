# What "finished" means for the Rust port

Written 24 Dec 2026. This is the plan for the whole port of the Dart SDK and
the Flutter engine to Rust, with where each part stands today. It counts
upstream lines (non-test Dart or C++ at the commits `experiments/README.md`
names), because that is what has to be matched; Rust lines say nothing about
how much of upstream is covered.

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
| `pkg/front_end` (the CFE, Dart to kernel) | 221,100 | **0%** (the kernel type algebra it calls is ported, in the `pkg/kernel` row; its own type-schema environment, which adds the unknown type `_` and the closures, is not) | no | the largest single part; first the type-schema environment on top of the ported algebra |
| `pkg/kernel` | 88,300 | binary reader and writer (230 components byte-identical; damaged input 0 of 56,567 mutations differ on 31 bases), canonical names, the text printer (28 of 28 texts identical), import table, partial core types / class hierarchy / type environment; since 24 Dec the metadata section in the reader and writer (with the VM's repositories: 13 of 13 components identical, 11 carrying metadata, among them the Dartvel CLI's own `--aot` kernel, 46.8 MB with 437,455 metadata entries). Since 24 Dec also the type algebra: the subtype test (`src/types.dart`), standard upper and lower bounds (`src/standard_bounds.dart`, with the hierarchy's legacy upper bound), type equality, `norm`, `computeNonNull`, the replacement visitor, the substitutors with fresh structural parameters, `FunctionTypeInstantiator` and the eliminators of `type_algebra.dart` (about 6,000 upstream lines): 72,000 of 72,000 answers identical on random and signature-derived pairs over four components' class hierarchies, 315,000 of 315,000 on 5,000 pairs from each of seven more, and 719 of 719 vectors of upstream's own tests (`norm_test`, `non_null_test`, `shared_type_tests`). About **27%** (was 20%) | no | the rest of the class hierarchy and type environment and cloning TFA's analysis and transformer need; `bounds_checks.dart` (instantiate to bounds, bound violations) |
| `pkg/vm` type-flow analysis (TFA) | 16,100 | `types.dart` (446/446 + 51,005 lattice cases identical), `summary_collector.dart` (12/12 `.expect` files identical), parts of `summary.dart`, `calls.dart`. About **35%** (unchanged on 24 Dec: none of `analysis.dart` or `transformer.dart` is ported yet) | no | `analysis.dart` (2,436 lines; first the rest of `summary.dart`, `apply`, and summaries that name variables and nodes by identity rather than by their text, as the collector port does now), `transformer.dart` (3,074), `signature_shaking.dart`, `table_selector_assigner.dart`, `unboxing_info.dart`, then the `gen_kernel --aot` stage |
| `pkg/vm` metadata repositories (`lib/metadata`, `modular/metadata`) | 1,200 | the binary form of all twelve repositories in its ten files (the metadata oracle in the `pkg/kernel` row). **100%** of what the stage reads and writes | no | used by the TFA stage |
| `dart_style` (formatter) | 26,200 | `GroupCode`, `State`/`Shape` (260 + 442 rows identical). About **3%** | no | piece classes, solver, AST-to-piece visitor |
| `dart:core` `Uri.parse` | (one function of `uri.dart`) | 1,240,813 inputs identical | no | used by the kernel reader only |
| **Phase A total** | **about 758,000** | **about 16%** (117,500 lines; was 15%, 111,500) | **about 7%** (the parse path) | |

The first part of Phase A that can ship after the parser is the type-flow
stage of `gen_kernel --aot`, which `dartvel build web-server` and every AOT
build run: kernel in, kernel out, so the reader, writer and lattice already
done are most of its edges, and since 24 Dec so is the metadata the stage
writes its results in. What it still needs is the analysis engine and the
transformer (about 10,000 Dart lines, not started), and a VM at the port's
Dart version to run the `gen_snapshot` checks end to end (Dartvel is on
Dart 3.14; the port is at 3.15.0-dev).

## Phase B: the engine

| Part | Upstream (non-test) | Ported and proven | Shipped | Next step |
|---|---|---|---|---|
| `fml` | 13,400 | portable and POSIX/Linux parts, every upstream test of them ported and passing. About **75%** (the Darwin, Android, Windows and Fuchsia files, 3,500 lines, are not) | no | wire into the `-dv` engine build |
| Impeller `geometry` | 9,100 | **100%**: every file; 340 upstream tests ported, 350 of 351 pass, 1 skipped as upstream skips it off Apple | no | same |
| Rest of Impeller (entity, renderer, display list dispatch, …) | 107,100 | 0% | no | needs the engine build |
| `display_list` | 23,500 | enums and `DlAccumulationRect` (oracle identical). About **1%** | no | the builder and the ops |
| `flow`, `lib/ui`, `runtime`, `txt` | 41,100 | 0% | no | |
| `shell/common`, embedder API, Linux shell | 61,800 | 0% | no | |
| **Phase B total** | **about 255,800** | **about 7%** (19,000 lines) | **0%** | |

No part of Phase B can ship before the `-dv` engine is built and tested on
this machine with the Rust linked in; until then every engine number is a
unit-test and oracle result, not a running app.

## Whole port

| | Upstream lines in scope | Ported and proven | Shipped |
|---|---|---|---|
| A + B | about 1,014,000 | **about 13%** (136,500 lines; 130,500 before 24 Dec's type algebra) | **about 3%** |

These are estimates by lines and they lean generous where a file is only
partly ported. The port is early: the one shipped piece is the parser, and
the next piece that can ship (the type-flow stage) is about a third done.

## Blockers that are not code

- **No shipped consumer yet** for the kernel reader, `Uri.parse`, TFA or
  the engine ports. The graduation rule (`experiments/README.md`) needs one,
  so they stay in `experiments/` until the TFA stage or the engine build
  exists.
- **Dart version.** The port follows Dart 3.15.0-dev; Dartvel ships Dart
  3.14 (Flutter 3.50). The kernel format differs (141 against 138), so a
  kernel stage can only ship once Dartvel moves to the Flutter release that
  carries 3.15. Checked 24 Dec: Flutter's beta is 3.51.0-0.3.pre with Dart
  3.15.0-118.1.beta, whose kernel format is 141, the port's; stable is still
  3.50.x. So it is a Dartvel version bump (to the Flutter stable that
  carries Dart 3.15, expected as 3.52), and the plan is to wait for that
  stable rather than ship on beta. Until then a kernel stage has nothing to
  plug into, whatever its progress.
- **Engine build.** The `-dv` engine fork has not been built on this
  machine (disk and memory); Phase B waits on it.
- **Oracles need upstream.** The byte-for-byte oracles run against the full
  upstream checkouts, which live on branch `feat/rust-stack-experiments`,
  not on `main`.

## Updating this file

Change a percentage only with the oracle result that moved it, and say in
the row what was proven. When a part ships, move it into `rust/` with its
tests and record the commit in `rust/README.md`.
