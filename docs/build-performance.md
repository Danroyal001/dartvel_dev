# Build performance: what a build costs, measured

Every Dartvel build ends with a timings table (`build/dartvel_build_timings.json`,
from `DVBuildTimings`). Phases marked "beside" run alongside another phase and
are not added to the total. This page records what was measured before and
after each change that made builds faster or lighter, so a claim here can be
checked against the run that produced it.

For a comparison with a plain Flutter build of a fresh app (cold, warm and
one-line web builds, the Android APK), see
[benchmarks/build-speed-vs-flutter.md](benchmarks/build-speed-vs-flutter.md).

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

## A page edit reads only the routes that ran its code, 24 December 2026

A one-sentence edit to dartvel.dev's features page changes one of the app's
316 code files in the WebAssembly build the read loads (the features page's
own module; `main.dart.wasm` and `main.dart.mjs` do not change), yet every
one of 81 routes was read again: 320 to 386 s of every page-edit build. Each
route's capture was already keyed by the code files its tab fetched; two
parts of the key every route shares defeated it:

- Flutter's bootstrap names every file of the build with the hash of its
  content, the app's code files included, and it is part of that key.
- The link-preview cards' identity in that key held a hash of all of the
  app's code. The card is drawn in the route's own tab after its read, so
  the code that drew it is already among the route's recorded code files.

The shared key now leaves out the bootstrap's hashes of the app's code files
and the cards' code hash (a card kept between builds is still keyed by it),
and what the build writes after the read (the routes manifest, the service
worker's file list, the cards), which the next build finds still in its
output and no page loads.

Proof on dartvel.dev, 24 December, load 7 to 15: P0 a build with the change;
P1 the features page edited and built again; P2 the same edited sources with
the capture cache emptied, every route read afresh (the control).

| Run | Routes read | Read phase | Wall |
|---|---:|---:|---:|
| P1, the edit | 3 (78 reused) | 39.2 s | 392 s |
| P2, every route read afresh | 81 | 243.3 s | 302 s (Flutter's output reused) |
| page-edit builds before the change (23 December) | 81 | 320 to 386 s | 785 to 886 s |

P1 against P2: every route's semantics tree and layout capture is
byte-identical, the shell (`index.html`) is identical, and every SSR
document in the routes manifest is identical; the only differences are the
file names of three link-preview card pictures, which differ between any two
builds (the docs menu's scrollbar caught part way through fading).

## The routes manifest at brotli 9, 24 December 2026

`dartvel_routes.json` (16.5 MB on dartvel.dev) is rewritten on every build
that changes a page, after the read, so its encoding is the last thing the
pack waits for. With the binary's own codec on the live manifest (nice 19,
load 10 to 15):

| Level | Time | Size |
|---|---:|---:|
| brotli 11 (before) | 76.5 s | 1.15 MB |
| brotli 9 (after) | 4.5 s | 1.51 MB |
| brotli 7 | 2.9 s | 1.56 MB |
| brotli 5 | 1.3 s | 1.64 MB |

Builds after a one-sentence edit to the features page, interleaved, load 8 to
17 (every route was read again in these builds, since the edit changed
`main.dart.js`, which every route's tab loads, so their totals move with the
read and are not compared):

| Run | backend compile wait + pack |
|---|---:|
| before, round 1 | 128.1 s |
| after, round 1 | 35.6 s |
| before, round 2 | 129.3 s |
| after, round 2 | 31.1 s |

The pack after a page edit is **about 95 s shorter**, for 360 KB more inside
the binary. The manifest decodes to the same bytes (tested), so every page
is the same. Only the server reads the file; since #520 it is never sent.

## Incremental builds: each step reruns only for what it reads, 25 December 2026

Owner, 25 December: builds are a bottleneck; we need incremental builds,
change detection and deploys. What a one-file edit cost before, where the
seconds went, and what changed.

### Where the seconds of a one-file edit went (before)

A `dartvel create` app (9 routes; a model and an asset added), each edit
built after the last, `main` at 67f8b469c, load 11 to 18:

| Edit | Wall s | Flutter's web compile | Semantics read | Rest |
|---|---:|---:|---:|---:|
| page | 283 | 198 | 32 (1 route read) | 50 |
| backend function | 261 | 202 | 9 (all reused) | 46 |
| data model | 378 | 281 | 53 | 41 |
| asset (`assets/hello.txt`) | 332 | 201 | 59 | 61 |

dartvel.dev, backend function edit (`contact.dart`): 262 s, of which 190 s
is Flutter's compile. Every edit recompiled the whole Flutter app, because
the web compile was keyed on every file of `lib/` and every package
depended on by path. The backend compile (beside Flutter's, so hidden) was
keyed the same way: on dartvel.dev it is `gen_kernel --aot` 28.2 s and
`gen_snapshot` 17.7 s, and it was the whole critical path for a backend-only
build once the web compile is kept.

### What changed

1. **Change detection.** Each compile is keyed on the Dart its entry
   reaches (`import`, `export`, `part`, every conditional URI), read by a
   scanner that stops at the first declaration and keys on every file, as
   before, when it is not certain (`source_closure.dart`; it agrees with the
   analyzer on 88,197 files of this repository and the pub cache). The web
   app never imports a backend function's source, so a backend edit keeps
   Flutter's compile; a page edit keeps the backend compile.
2. **Asset-only edits** restore the last web output and write the changed
   assets over their byte-for-byte copies (`asset_patch.dart`).
3. **Every step says why it ran** ("Backend compile: runs, 1 input changed:
   .dart_tool/dartvel_backend_fn0.g.dart"), and
   `build/dartvel_build_changes.json` lists the steps kept or run and the
   routes whose server documents changed (all of them when the backend was
   recompiled, since the binary renders on request).
4. **The backend's front end is incremental.** `frontend_server`,
   initialised from the last build's kernel and told exactly which files
   changed, recompiles those libraries only; `gen_kernel --aot --from-dill`
   runs the global transformations; `gen_snapshot` as before. On
   dartvel.dev:

   | Step | Before | Clean (new road) | One backend file edited |
   |---|---:|---:|---:|
   | front end | 28.2 s (with the transformations) | 12.4 s | 2.6 s (0.2 s if nothing changed) |
   | global AOT transformations | (in the above) | 13.5 s | 13.5 s |
   | `gen_snapshot` | 17.7 s | 17.7 s | 17.7 s |
   | **backend compile** | **45.9 s** | **43.6 s** | **33.8 s** |

5. **`dartvel dev` hot reloads a backend function body** into the running
   backend through the VM service (`reloadSources`), in about a second,
   instead of restarting it.

### After

The same app and edits on the branch (load 4 to 12; the before runs had
load 11 to 18, so compare the phases as well as the wall time):

| Edit | Before wall s | After wall s | What ran |
|---|---:|---:|---|
| nothing (warm) | 81 | 47 | nothing |
| page | 283 | 227 | web compile (153 s), 2 routes read; backend kept |
| backend function | 261 | **53** | backend front end incremental (1 file); web kept, every capture reused |
| data model | 378 | 252 | both compiles (the model is in both programs), front end incremental (4 files) |
| asset | 332 | **82** | no compile (1.3 s); the 9 routes read again |

dartvel.dev (81 routes, shared build cache, load 6 to 13):

| Edit | Before | After |
|---|---:|---:|
| backend function | 262 s (Flutter 190 s) | **115 s** (Flutter kept, 2.8 s; this run also laid out every SSR document again, 34 s, because the CLI itself had changed between the two builds) |
| asset (one screenshot) | (recompiled, as the backend edit) | **231 s**: compile kept (1.8 s), but every route read again (177 s) |
| page (one sentence) | 392 s (24 Dec) | 309 s: Flutter 158 s, 3 routes read, backend kept |

### Same output

The `dartvel create` app was built through the five edits incrementally,
then from the same sources with nothing kept (no build cache, no kept
kernel, no `build/`):

- Every web file is byte-identical except those carrying the build's time
  (`flutter_service_worker.js`'s `BUILD`, the `?v=` stamps in
  `flutter_bootstrap.js` and `index.html`, Flutter's random
  `serviceWorkerVersion`) and the link-preview card's file name; with those
  normalised, they are identical.
- Every route's entry in the routes manifest is identical (14 of 14).
- The compiled backend, executable and loading unit, is byte for byte the
  clean build's.

The incremental backend is not byte for byte what `gen_kernel --aot` from
source wrote before this change (the kernel reaches the global
transformations by another road; same size, different bytes), so a clean
build now takes the new road too, and the test runs both programs and
compares what they print.

### What is still slow, and why

- **Flutter's web compile**, 150 to 240 s on every edit that changes the
  app's code (page, model). dart2js and dart2wasm have no incremental mode,
  and per-deferred-library caching is not possible from outside: both
  compile the whole program in one global pass (type inference and tree
  shaking across libraries), so a library's output depends on every other
  library, and the split into deferred parts is decided by that same pass.
  Development builds already use the incremental compiler: `dartvel dev`
  runs `flutter run` (DDC, hot reload).
- **An asset edit still reads every route again** (177 s of 231 on
  dartvel.dev): the capture key holds every file of the web output except
  the app's code. Tracking assets per route the way code files are tracked
  would read only the routes that fetched the asset; it needs proof that
  every asset a page draws is fetched by the page itself (not a worker)
  before it can be trusted not to keep a stale capture.
- **The backend's global transformations and `gen_snapshot`** (13.5 s and
  17.7 s on dartvel.dev) read the whole program. The Rust type-flow port
  (rust/ROADMAP.md) is the one that would cut the 13.5 s; the kernel reader
  and writer alone do not help, since no step reads and writes kernel
  without the analysis in between.
- **Deploys** copy one binary and restart: on this server the copy is under
  a second, so shipping a delta would save nothing here. The binary stays
  one file (assets, Studio, units inside): a delta of embedded assets would
  need the server to assemble files at start, which is the rule this
  avoids. `tool/deploy_site_server.sh` now skips a build identical to the
  live release, and the build report says which routes a deploy's
  before-and-after check needs.

## Tried and dropped: layout pictures at half the device scale

The pictures are the render tree in logical pixels, so taking them at device
scale 0.5 should leave them unchanged while each software-rendered frame has a
quarter of the pixels. Three reads of every route from the same sources, on 24
December (load 13 to 18): every layout capture and every SSR document was
byte-identical at both scales, but the layout read took 1292 and 1459
route-seconds at 0.5 against 1191 at 1. The pixels are not what the read waits
for, so the change was not made. (An earlier pair suggested halving; it
compared a run with timing instrumentation, at a different load, against one
without.)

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
   pictures a route. A profile of one cold read (24 December, 1549 pictures):
   49% of it is the page settling after each resize or scheme switch (the app
   drawing at the new size until it is idle), 33% is carrying the pictures
   from Chrome to the build (122 MB of JSON), 10% is the resizes themselves,
   5% is the app making the picture. Rendering at fewer pixels did not help
   (above); fewer settles or a smaller picture would.
2. **A page edit still compiles the whole app**: Flutter's dart2js and
   dart2wasm (about 5 minutes on this server) have no incremental release
   mode; what follows the compile is now proportional to the edit.
3. **Peak memory** is Flutter's compile: dart2js, dart2wasm and the backend
   compile at once, 3.4 GB on dartvel.dev.
