# Experiments: the Rust port of the Dart SDK and Flutter

**Not shipped.** This folder is the in-progress port of the Dart SDK and the
Flutter engine to Rust. No Dartvel release builds, runs or publishes anything
from here: the `dartvel` CLI, the pub packages and the npm package do not
depend on it, and its Cargo workspaces are separate from `rust/` (the Rust
that does ship). It is on `main` so the work is visible and kept current
with the rest of the repository, not because any of it is ready.

When a piece is ready it graduates into `rust/` (see below). Until then,
treat everything here as a draft.

## What is in it

Each crate sits at the path of the upstream package it ports, in a `rust/`
folder beside where the Dart or C++ lives upstream, and mirrors that
package's files one for one, upstream's names included, so it can be read
against the original line by line.

Dart SDK (Cargo workspace `dart_sdk/Cargo.toml`):

| Crate | Ports | Rust files | Lines |
|---|---|---|---|
| `dart_sdk/pkg/_fe_analyzer_shared/rust` | the scanner and the parser | 71 | about 45,000 |
| `dart_sdk/pkg/analyzer/rust` | the AST, `AstBuilder`, diagnostics, visitors, `toSource`, `NodeLocator2`, the element model and parts of resolution and type analysis | 105 | about 133,000 |
| `dart_sdk/pkg/front_end/rust` | the first slice of the CFE's constant evaluator (declines, so Dart decides, where it is not complete) | 8 | about 2,900 |
| `dart_sdk/pkg/kernel/rust` | the kernel AST, the `.dill` binary reader and writer, the text printer, and the type algebra (subtyping, standard bounds, equality, `norm`, `NonNull`) | 34 | about 22,600 |
| `dart_sdk/pkg/vm/rust` | the AOT global type-flow analysis (TFA) | 13 | about 6,000 |
| `dart_sdk/sdk/lib/core/rust` | parts of `dart:core`, starting with `Uri` | 5 | about 2,700 |
| `dart_sdk/third_party/pkg/dart_style/rust` | the first pieces of the formatter's back end (no formatter yet) | 12 | about 800 |

Flutter engine (Cargo workspace `flutter/Cargo.toml`):

| Crate | Ports | Rust files | Lines |
|---|---|---|---|
| `flutter/engine/src/flutter/fml/rust` | `fml`, the engine's foundation library (every file of the Linux build) | 114 | about 19,600 |
| `flutter/engine/src/flutter/impeller/geometry/rust` | Impeller's geometry library | 52 | about 23,000 |
| `flutter/engine/src/flutter/impeller/tessellator/rust` | Impeller's tessellator (path pruning and flattening, convex fill, circle, ellipse, round rect and arc vertices) | 8 | about 3,300 |
| `flutter/engine/src/flutter/impeller/entity/geometry/rust` | Impeller's stroke generation and filled path geometry (partial: the path geometry of `entity/geometry`) | 7 | about 2,700 |
| `flutter/engine/src/flutter/display_list/rust` | the display list's region, R-tree, color, storage, vertices, `DlPath` and `DlPathBuilder` (partial; no builder yet) | 28 | about 7,300 |
| `flutter/engine/src/flutter/shell/common/rust` | the parts of `shell/common` that need only `fml`: base64, the frame pipeline, the thread host, displays, the resource cache limit calculator (partial) | 16 | about 1,600 |
| `flutter/engine/src/flutter/third_party/skia/rust` | the part of Skia's `SkPath` that `DlPath` wraps (`skia_path`) | 16 | about 6,100 |

Each crate's own `README.md` says what is ported, what is not, and what has
been measured. Dart tooling for the effort:

| Path | What it is |
|---|---|
| `rust_stack/` | Phase 0: measuring what has to be ported (line counts, speed and memory baselines) |
| `oracles/` | deterministic dumps of the formatter's output and the analyzer's diagnostics, and the byte-for-byte compare a port is checked with |
| (moved) | the optional-semicolon `.dv` dialect graduated into the CLI on 25 December 2026: `packages/dartvel_cli/lib/src/dv/`, documented in `docs/dv/` |

Dartvel's platform forks (`dartvel_tizen`, `dartvel_webos`, `dartvel_tvos`,
`dartvel_elinux`, `dartvel_fuchsia`, `dartvel_mix`, `dartvel_cli_flt`,
`dartvel_vscode`, `dartvel-passepartout`) keep their own repositories under
`github.com/Danroyal001`; they are not copied or linked in here.

## How it maps to upstream

- Dart SDK: `dart-lang/sdk` at commit `ceea75dd2b82` (Dart 3.15.0-dev).
  Licence: `dart_sdk/LICENSE` (BSD-3-Clause) and `dart_sdk/PATENT_GRANT`.
- dart_style: `dart-lang/dart_style` at `76978d23bfb3`, the revision the SDK's
  `DEPS` names. Licence: `dart_sdk/third_party/pkg/dart_style/LICENSE`.
- Flutter: `flutter/flutter` at commit `c3f5b027df2b`, engine included.
  Licence: `flutter/LICENSE`, `flutter/engine/src/flutter/LICENSE` and
  `flutter/PATENT_GRANT`.
- Ported on branch `feat/rust-stack-experiments` (pull request #180), up to
  commit `86a143d67` (pull request #542). That branch holds the full upstream checkouts
  in-tree beside the Rust (about 75,000 files, 470 MiB). `main` keeps only
  what Dartvel wrote: the `rust/` crates, the two workspace manifests, the
  licences and the Dart tooling above.

The oracle tests (`*_oracle.rs`, `tests/oracle.rs`, `uri_oracle.rs`,
`damage_oracle.rs`, `roundtrip_oracle.rs` and a few `vm` tests) run the
upstream Dart or C++ beside each crate and compare the output byte for
byte, so they need that upstream source next to the crate. To run them,
either use the branch, or put this folder's `rust/` crates and manifests over
upstream checkouts at the commits above (`experiments/dart_sdk` = the SDK,
`experiments/flutter` = Flutter). Without the upstream source those tests
fail at their first file read; the unit tests do not need it. Skia is not on the
branch: the `skia_path` and `DlPath` oracles take a Skia checkout at the
revision flutter's `DEPS` pins through `SKIA_SRC`.

```sh
cd experiments/dart_sdk && cargo test   # or experiments/flutter
```

## How a piece graduates into `rust/`

A port moves from here into `rust/`, and from there into a release, only
when all of these hold:

1. It is a drop-in replacement for the Dart (or C++) part it ports, used by
   something a Dartvel release ships. Nothing outside it changes shape to
   make room for it.
2. It comes with the tests that check it against what it replaces, and it
   passes upstream's own tests for that part, unmodified.
3. Dart stays in the build and decides until the port is proven on
   everything it can be given: Rust may make an answer faster, never
   different.

`rust/README.md` records, for every graduated file, the commit here it was
copied from. The first graduates were the scanner, the parser and the AST
builder behind the CLI's syntax helper (`rust/fe_analyzer_shared`,
`rust/analyzer`).

## Rules here

- Rust is allowed here and in `rust/` and `packages/<name>/rust/`. Python is
  refused everywhere, here included; Dart tooling is still Dart.
- Nothing in `packages/`, `sites/`, `apps/` or `rust/` may depend on
  anything here.
- Every Dart experiment is its own package with its own `pubspec.yaml`,
  outside the pub workspace: `cd experiments/<name> && dart pub get && dart test`.
  `.github/workflows/experiments.yml` runs them.
