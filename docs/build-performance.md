# Build performance: where a web-server build's time goes

Measured on 3 December 2026 on the shared 8-core production server, through
`~/heavy.sh` (nice 19, 7 GB memory cap) while other agents' builds ran, so
the load average was 13 to 18 for most runs. Every build ends with the
timings table this page quotes (`build/dartvel_build_timings.json`, from
`DVBuildTimings`). Phases marked "beside" ran alongside another phase and
are not added to the total. "Before" is `main` at 8b1adaf65; "after" is
`perf/build-speed`.

The app is dartvel.dev (`sites/dartvel_site`, 69 routes, SSR-first at six
widths, WebAssembly with the deferred-loading split, Studio). Comparison
builds set `SOURCE_DATE_EPOCH`.

- **Cold**: a fresh worktree (no `build/`, `.dart_tool/` or build cache);
  Flutter's engine files were already in the machine's shared encoding
  cache, as on any machine that has built a Dartvel app.
- **Warm**: the same project again with nothing changed.
- **Hot**: one sentence changed on one page (`lib/pages/features.dart`).

## Before: where the time goes

| Phase | Cold s | Cold % | Warm s | Warm % |
|---|---:|---:|---:|---:|
| generate (`dart run dartvel_cli:dartvel routes`) | 19.3 | 2.6 | 19.0 | 17.2 |
| Flutter build, with the deferred wasm split | 238.8 | 32.1 | 2.8 (reused) | 2.5 |
| &nbsp;&nbsp;dart2js (beside) | 181.4 | | | |
| &nbsp;&nbsp;dart2wasm, Flutter's own module (beside) | 112.0 | | | |
| &nbsp;&nbsp;dart2wasm, deferred split (beside, the long pole) | 233.8 | | | |
| image variants | 8.0 | 1.1 | 0.4 | 0.4 |
| fonts (WOFF2, subsetting) | 6.9 | 0.9 | 3.5 | 3.2 |
| semantics + SSR-first layout read (69 routes, 6 tabs) | 267.0 | 35.9 | 12.9 (reused) | 11.7 |
| PWA, SEO, splash, hints, versioning, slots | 2.0 | 0.3 | 1.8 | 1.6 |
| routes manifest (documents and theme 39.0 / 39.7) | 40.9 | 5.5 | 40.5 | 36.8 |
| Studio pages, docs site | 3.9 | 0.5 | 1.3 | 1.2 |
| minify | 1.0 | 0.1 | 0.5 | 0.5 |
| service worker asset list | 3.6 | 0.5 | 1.7 | 1.5 |
| backend compile wait + pack into one binary | 132.0 | 17.8 | 11.6 | 10.5 |
| **Total (timed)** | **743.2** | | **110.2** | |
| wall clock, including `flutter pub get` and `dart run`'s own start | 809 | | 123 | |

What the cold build spends its time on:

- **The semantics and SSR-first layout read (36%).** 1452 route-seconds
  across 6 browser tabs, of which the SSR-first layout (18 pictures a
  route: six widths, light, tall and dark) is 1088 s (75%); 6 app boots
  took 132 s. The median route took 18 s; `/docs` 59 s and `/` 53 s.
- **Flutter's compile (32%).** The critical path is the deferred-loading
  dart2wasm rerun (234 s), which starts when Flutter starts its own
  dart2wasm; dart2js (181 s) and Flutter's throwaway `-O0` module (112 s)
  run beside it.
- **The pack (18%).** Almost all of it is brotli 11: 239 of the app's own
  files encoded after everything else had finished. `dartvel_routes.json`
  alone, 13 MB of SSR documents, takes 70 s or more on one core on a busy
  machine.
- **The routes manifest (6%),** which laid every route out twice at once:
  once for its document and once for its part of the data-page theme.

A warm rebuild is dominated by the routes manifest (37%) and generation
(17%), neither of which needed to do anything.

A fresh `dartvel create` app (6 routes), before: cold 320 s timed (360 s
wall), of which Flutter is 241 s; warm 30 s timed (44 s wall), of which
generation is 9.7 s.

## What changed

Five commits, each with its own test first:

1. **Each route's SSR document and the data-page theme are kept between
   builds** (`DVDocumentCache`, `documents/` in the app's shared build
   cache). The key is a SHA-256 of every input: the route's semantics tree
   and layout capture, `ssrFirst`, the fonts, the pubspec, and a hash of
   the code that lays them out (`dvToolIdentity`). A kept value is never
   stale; `--no-cache`, or a CLI with no identity, keeps nothing.
2. **The web output is encoded into the pack's cache ahead of the pack**
   (`dvPreEncodeWebOutput`, two isolates): Flutter's output beside the
   semantics read, and the routes manifest once it is written. The cache
   is keyed by content, so the pack is the same bytes and a file rewritten
   later is encoded again.
3. **Generation runs the build's own snapshot** instead of a second
   `dart run`, which spent 9.5 s checking pub and running the build hooks
   that the first `dart run` had just run (the snapshot starts in 2.2 s).
4. **dartvel_core: one layout gives a page's document and its theme
   part** (`dvSsrFirstLayoutWithTheme`).
5. **The routes manifest lays each route out once** for both
   (`dvRouteDocumentsAndTheme`).

## After

| Phase | Before | After | Change |
|---|---:|---:|---|
| generate | 19.0 to 19.3 s | 8.1 to 8.8 s | -55% on every build |
| documents and theme (nothing kept) | 35 to 40 s | 31 to 32 s, at load 15 to 18 | one layout per route instead of two |
| documents and theme (kept) | 39.7 s | a cache read (the create app: "11 kept, 0 laid out", 2.1 s) | see the note below |
| pack, build that re-read every route | 132.0 s (cold) | 11.4 s, with 135 files encoded beside the read in 21.3 s | -91% |
| pack, create app cold | 18.0 s | 3.8 s | -79% |
| generate, create app | 11.3 s | 2.5 s | -78% |

Builds whose numbers are quoted:

- Warm with nothing changed, after the generation and pre-encoding
  changes (final-1/final-2): 120.9 s and 78.6 s timed (main: 110.2 and
  111.9 s). The 78.6 s build had no kept documents (see the note).
- A build that re-read every route after the dartvel_core change (s2-a,
  load 15 to 18): pack 11.4 s against main's 132.0 s cold and 78.9 s hot.
- Hot, one sentence changed (s2-hot, 3 routes read, 66 reused): 411.4 s.
  Here the pack still took 77.7 s, as main's did (78.9 s), because
  `dartvel_routes.json` is rewritten after the read and its brotli
  encoding (about 70 s on a busy machine) is then the long pole: encoding
  it ahead has nothing left to overlap with.

**Note: the document cache missed on the second build of dartvel.dev.**
Its key used a hash of the `dart run` snapshot, and `dart run` rewrites
the snapshot, in other bytes, on the run after a source change. The cache
is never wrong when that happens, only unused. The CLI is now named by the
sources in its package graph instead (2.9 s to hash on dartvel.dev, once a
build); a clean cold and warm measurement of it is waiting for the server
to be free.

**Output.** Every web file, the routes manifest (so every SSR document and
the theme) and every pack entry were compared with main's build of the
same sources by `compare.dart`: identical through the generation and
pre-encoding changes, except Flutter's `serviceWorkerVersion`, which is
new on every real Flutter compile. After the dartvel_core change the
WebAssembly modules, Studio's code and one backend code unit are compiled
from a different dartvel_core and differ in bytes; every HTML, JSON and
JavaScript file, `dartvel_routes.json` included, is still identical.

## The next biggest opportunities

1. **The SSR-first layout read (about 1100 of 1450 route-seconds cold).**
   18 software-rendered pictures a route. Fewer widths (each laid out by
   interpolation), or the tall and dark pictures only where the page
   differs, would cut it the most; it is also the phase most slowed by a
   loaded machine.
2. **`dartvel_routes.json` (13 MB, about 70 s of brotli 11 on one core).**
   It is the long pole of every hot pack. Splitting it per route would
   encode only the routes that changed; a lower brotli quality for a file
   only the server reads would also do, but changes what the binary
   carries.
3. **The deferred dart2wasm rerun (234 s, the cold critical path).**
   Flutter's own `-O0` module (112 s) still runs beside it for nothing but
   its log line and files. Running the deferred compile alone would free a
   core and memory.
4. **Hot builds re-read every route when the static web output changes.**
   main's hot build of one sentence re-read all 69 routes (207 s), the
   branch's re-read 3. Find which non-code file changed (subset fonts are
   the likely one) and leave it out of the capture key when it cannot
   change what a page draws.
5. **The theme is worked out again on any change.** Keeping each page's
   theme part would leave a hot build only the changed routes to lay out.
