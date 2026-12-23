# Build performance: what a build costs, measured

Every Dartvel build ends with a timings table (`build/dartvel_build_timings.json`,
from `DVBuildTimings`). Phases marked "beside" run alongside another phase and
are not added to the total. This page records what was measured before and
after each change that made builds faster or lighter, so a claim here can be
checked against the run that produced it.

## How it is measured

On the shared 8-core production server, through `~/heavy.sh` (nice 19, its own
systemd scope with an 8 GB memory cap), while other agents' builds and the
production services ran. The load average moved between 5 and 34 during the
runs below, so wall-clock seconds are noisy. Each run therefore also records:

- **CPU seconds**: the scope's `cpu.stat` `usage_usec` over the build (every
  process the build started, Chrome included). It moves far less with the
  machine's load than wall time does, though the semantics read's browser
  tabs use more CPU the longer they wait.
- **Peak memory**: the highest anonymous memory of the scope, sampled every
  second (page cache left out, since the kernel can always drop it).

Before and after builds are interleaved (before, after, before, after) so they
see the same load. Comparison builds set `SOURCE_DATE_EPOCH`.

- **Cold**: no `build/`, no `.dart_tool/`, and an empty `~/.dartvel/cache`
  (a `HOME` whose `.dartvel/cache` is empty), so nothing is reused, not even
  Flutter's engine files' encodings.
- **Warm**: the same project built again with nothing changed.

The app is dartvel.dev (`sites/dartvel_site`: 81 routes read, SSR-first at six
widths, WebAssembly with Flutter's deferred loading, Studio), built with
`dart run dartvel_cli:dartvel build web-server`.

## Kept documents and theme, encoding ahead (#370), 22-23 December 2026

"Before" is `main` at 633a5dc77; "after" is `perf/build-speed` rebased on it.

### Warm rebuild, nothing changed

| Run | Wall s | CPU s | Peak memory |
|---|---:|---:|---:|
| before, round 1 | 264.4 | 229.3 | 1199 MB |
| after, round 1 | 262.4 | 126.2 | 631 MB |
| before, round 2 | 237.0 | 216.2 | 1270 MB |
| after, round 2 | 190.1 | 116.0 | 576 MB |

A warm rebuild uses **46% less CPU and half the memory**. Wall time moved
less (-1% and -20%) because the load average was 25 to 34 during these runs:
at nice 19 a build mostly waits for a core. What went:

| Phase | Before | After |
|---|---:|---:|
| documents and theme, on every core | 102.1 / 108.0 s | 21.5 / 13.7 s ("82 kept, 0 laid out") |
| routes manifest (SSR documents) | 106.9 / 110.0 s | 32.0 / 17.3 s |

### Cold

| Run | Wall s | CPU s | Peak memory |
|---|---:|---:|---:|
| after | 1058.2 | 3309.3 | 3460 MB |
| before | 1289.3 | 3090.5 | 3433 MB |

| Phase | Before | After |
|---|---:|---:|
| flutter build web-server | 327.8 | 294.7 |
| semantics + SSR-first layout read | 589.0 | 465.2 |
| documents and theme, on every core | 89.0 | 36.5 |
| web output encoded ahead (beside the read) | | 109.0, 340 files |
| backend compile wait + pack into one binary | 210.7 | 190.5 |
| **Total** | **1285.3** | **1053.3** |

The cold build was 18% faster in wall time here, but an earlier pair on the
same day at higher load came out the other way (1119 s before, 1476 s after),
and the two phases that this change does not touch (Flutter's compile and the
browser read) moved as much as the ones it does. Read the cold numbers as:
laying each route out once saves 50 s of the documents phase on every core;
encoding ahead moves the pack's brotli work to beside the read, which shortens
the build when the machine has cores to spare and does not reduce the CPU it
uses. Peak memory is the same, and is reached during Flutter's compile
(dart2js, dart2wasm and the backend compile at once), not in anything this
change touches.

### What changed

Four commits, each with its own test first:

1. **Each route's SSR document and the data-page theme are kept between
   builds** (`DVDocumentCache`, `documents/` in the app's shared build
   cache). The key is a SHA-256 of every input: the route's semantics tree
   and layout capture, `ssrFirst`, the fonts, the pubspec, and the code that
   lays them out (`dvToolIdentity`: the sources of every package dartvel_cli
   depends on, from the project's package graph). A kept value is never
   stale; `--no-cache`, or a CLI with no identity, keeps nothing.
2. **The web output is encoded into the pack's cache ahead of the pack**
   (`dvPreEncodeWebOutput`, two isolates): Flutter's output beside the
   semantics read, and the routes manifest once it is written. The cache is
   keyed by content, so the pack is the same bytes and a file rewritten later
   is encoded again.
3. **dartvel_core: one layout gives a page's document and its theme part**
   (`dvSsrFirstLayoutWithTheme`).
4. **The routes manifest lays each route out once** for both
   (`dvRouteDocumentsAndTheme`).

A fifth change, running generation from the build's own `dart run` snapshot
instead of a second `dart run`, was dropped: Dart 3.14 runs a package
executable from a temporary `concatenated.dill` with its script URI
overridden to the source file, so the snapshot it looked for is never the
running script and it always fell back to `dart run`. Generation takes 14 to
17 s either way (three interleaved runs each).

### Output

Every route's SSR document in `dartvel_routes.json` is byte-identical between
the two builds, in both cold pairs, except `/docs/building`, whose text this
change edits. The shell and its theme (`index.html`) are identical. Flutter's
JavaScript and WebAssembly differ in bytes because dartvel_core, which the app
compiles in, changed. Two or three of 81 link-preview cards differ between any
two builds: the picture caught the docs menu's scrollbar part way through
fading (and one cold build on `main` drew no card for two routes); that is the
card capture's timing, on both sides, not this change.

## Reusing captures: each code file hashed once, 23 December 2026

A warm rebuild still spent most of its "semantics + SSR-first layout read"
deciding that every route's capture could be reused: 23.7 of 26.3 s on
dartvel.dev (timed inside the build). Each route's check read and hashed
every code file its tab had fetched, 3780 files and 328 MB of SHA-256 for 81
routes, to look at the same 8.7 MB of code; SHA-256 in Dart runs at about
34 MB/s at nice 19 on this server. `DVAppCodeHashes` now reads and hashes
each file once per build. Warm rebuilds of dartvel.dev, interleaved, load 4
to 7:

| Run | Read phase | Total | Wall s | CPU s |
|---|---:|---:|---:|---:|
| without, round 1 | 15.0 s | 69.5 s | 71.8 | 79.1 |
| without, round 2 | 12.9 s | 60.4 s | 63.3 | 72.6 |
| with, round 2 | 5.6 s | 54.9 s | 56.9 | 65.5 |

(The first "with" build is left out: its new CLI code missed the kept
documents and laid them out again.) The same routes are reused and read,
since each answer is the one a route's own look gives (tested).

## Android: one ABI, Gradle's build cache (#240), 23 December 2026

A `dartvel create` app, `dartvel build android --split-per-abi`, release,
signed with a throwaway key. "Fresh" removes `build/` first, as a new
checkout or a release worktree has none; `~/.gradle` is the machine's own,
as on any developer machine. Interleaved main/branch, load 7 to 14.

| Run | Wall s | CPU s | Peak memory |
|---|---:|---:|---:|
| main, fresh, all ABIs, round 1 | 287.8 | 763.7 | 3125 MB |
| #240, fresh, all ABIs, round 1 | 92.5 | 174.6 | 1417 MB |
| main, fresh, all ABIs, round 2 | 223.3 | 613.4 | 3561 MB |
| #240, fresh, all ABIs, round 2 | 74.3 | 174.1 | 1426 MB |
| #240, fresh, `--arch arm` | 69.7 | 161.1 | 1321 MB |
| main, warm, all ABIs | 65.8 | 143.9 | 1274 MB |
| #240, warm, `--arch arm` | 51.3 | 121.4 | 1208 MB |

A fresh checkout of an app built before is **3 times faster and uses a
quarter of the CPU and less than half the memory**: Gradle's build cache
lives in `~/.gradle/caches`, which outlives the regenerated `android/`
folder. The first build after the change pays full price to fill it (438 s,
1020 CPU s at load 9 to 14, against main's 678 s, 1247 CPU s at load 20).

Output: the APKs' entries (the CRC of every file) are identical between two
branch builds, between an all-ABI build and `--arch arm` (`armeabi-v7a`), and
between main and the branch except `libdartjni.so`, whose only difference is
its 20-byte GNU build ID.

## Where a cold web-server build's time goes now

`main`, cold, dartvel.dev (the "before" build above):

| Phase | Seconds | Share |
|---|---:|---:|
| generate (`dartvel routes`) | 12.7 | 1% |
| flutter build web-server (dart2js and dart2wasm beside each other) | 327.8 | 26% |
| semantics + SSR-first layout read (81 routes, 6 tabs) | 589.0 | 46% |
| routes manifest (documents and theme) | 91.9 | 7% |
| backend compile wait + pack into one binary | 210.7 | 16% |
| everything else | 53.2 | 4% |
| **Total** | **1285.3** | |

The read is the largest cost: a median of 36 s a route, of which the
SSR-first layout (18 pictures a route: six widths, light, a taller screen,
and dark) is about 70%, and the link-preview cards most of the rest.

## 3 December 2026 (69 routes, before these changes)

The first measurement, on `main` at 8b1adaf65 with Flutter's engine encodings
already cached: cold 743 s (Flutter 239 s, the read 267 s, the pack 132 s, the
routes manifest 41 s), warm 110 s, of which the routes manifest was 40.5 s
and generation 19 s. Laying each route out once took the documents phase from
35 to 40 s to 31 to 32 s; keeping them made it a cache read.

## The next biggest opportunities

1. **The SSR-first layout read**: about 70% of every route's read, 18
   software-rendered pictures a route, and the phase most slowed by a loaded
   machine. Keep the Chrome read; make each picture cheaper.
2. **`dartvel_routes.json`** (13 MB, about 70 s of brotli 11 on one core) is
   the long pole of a pack after a one-page edit, since it is rewritten after
   the read and nothing is left to overlap with its encoding.
3. **Peak memory** is Flutter's compile: dart2js, dart2wasm and the backend
   compile at once, 3.4 GB on dartvel.dev.
