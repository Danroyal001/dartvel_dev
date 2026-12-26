# Build speed: Dartvel vs Flutter

How long a Dartvel build takes next to a plain Flutter build of a fresh app,
measured on 24 December 2026. The short answer:

- **Nothing changed:** Dartvel rebuilds in about **38 s** (it reuses every step
  whose inputs are unchanged); Flutter recompiles everything, about **180 s**.
- **Cold web build:** Dartvel takes about **2x** Flutter's time (349 s vs
  173 s median; CPU 576 s vs 278 s). Both tools run dart2js and dart2wasm by
  default (Flutter for a Wasm "dry run" whose output it discards), but Dartvel
  keeps and ships the Wasm build, compiles a bigger app (its scaffold), and
  then opens every page in headless Chrome to write the server-rendered HTML
  (SSR-first) that crawlers and no-JavaScript visitors read.
- **One-line text change:** Dartvel is slower, 277 s vs 213 s median. The
  Flutter compile re-runs in both; Dartvel re-reads only the changed page, but
  its compile is the full one above.
- **Like for like** (Dartvel with `dartvel.web.wasm: false` and
  `--no-prerender`: JavaScript only and no browser read, close to what
  `flutter build web` ships; it also skips Flutter's Wasm dry run, so it
  compiles a little less than Flutter does): cold 236 s vs 173 s wall but
  237 vs 278 CPU s (the lean runs met heavier load), one-line change 165 s vs
  213 s wall and 170 vs 266 CPU s, nothing changed 15-48 s vs
  180 s.
- **Android APK (arm64), cold:** Dartvel 316 s vs Flutter 230 s median (the
  interleaved pairs: 365 vs 223 s, 267 vs 190 s); nothing changed, both about
  62 s. Dartvel's own timings put almost all of a cold APK build in its
  `flutter build android` step (319 of 329 s); the gap was not broken down
  further (a bigger app to AOT-compile is the likely part). Its APK is larger (18.6 MB vs
  15.0 MB) because the scaffold has more app code (`libapp.so` 6.4 MB).

## Method

- **Apps.** `flutter create --platforms=web,android bench_flutter` (the counter
  app, one screen) and `dartvel create bench_dartvel --no-desktop` (the default
  scaffold: 9 routes including the sign-in pages, Studio's guarded routes, PWA,
  SSR-first). They are the two tools' own starting points, not the same app:
  the Dartvel scaffold has more code and more pages.
- **Defaults.** `flutter build web --release` builds JavaScript (dart2js) and,
  since Flutter 3.29, also runs a WebAssembly *dry run* (a dart2wasm compile
  whose output is thrown away, to warn about Wasm incompatibilities).
  `dartvel build web` builds both WebAssembly (skwasm) and JavaScript (dart2js,
  the fallback) side by side, with source maps, and then reads each route's
  semantics in headless Chrome to write its HTML (the prerender / SSR-first
  capture). The "lean" Dartvel rows turn both off: `dartvel: web: wasm: false`
  in `pubspec.yaml` and `--no-prerender`; Dartvel then also passes
  `--no-wasm-dry-run`.
- **Cases.**
  - *Cold:* `flutter clean` + `flutter pub get` (not timed) and, for Dartvel,
    an empty build cache (`~/.dartvel/cache/builds/<app>`).
  - *Warm:* the same command again with nothing changed.
  - *One-line:* one string on the home page changed, then build.
  - Runs interleaved Flutter, Dartvel, Flutter, Dartvel..., 3 runs of each web
    case, 2 of the lean cases. APK: 4 cold Flutter runs, 2 cold Dartvel runs
    (Dartvel's first two refused to build, below), interleaved in pairs. The
    shared Gradle and Maven caches in `~/.gradle` stayed warm for both tools.
- **Timing.** `/usr/bin/time -v` around the build command: wall seconds and
  user+system CPU seconds of every process the build waited for. (For the
  APK, Gradle's work happens in the Gradle daemon, which `time` does not see,
  so the APK rows give wall time only: the CPU column swings from 8 s to
  347 s depending on whether a Gradle daemon was already running.)
- **Machine.** The shared 8-core production server (AMD EPYC, 24 GB RAM,
  Linux 7.0), every build through `~/heavy.sh` (nice 19, an 8 GB memory cap),
  while production services and other agents' builds and tests ran. The
  1-minute load average during the runs was **5.7 to 48.5** on 8 cores, so
  **wall times are noisy**; the CPU seconds move much less and are the better
  comparison. Medians are reported; every run is listed below.
- **Versions.** Flutter 3.50.2 (stable, Dart 3.14.2) for both; Dartvel CLI
  3.50.11 (`dartvel_cli` from pub.dev, run as `dart run dartvel_cli:dartvel`).

## Results (medians)

| Case | Flutter 3.50.2 wall / CPU | Dartvel 3.50.11 default wall / CPU | Dartvel lean (no Wasm, no prerender) wall / CPU |
|---|---|---|---|
| Web, cold | 173 s / 278 s | 349 s / 576 s | 236 s / 237 s (mean of 2) |
| Web, nothing changed | 180 s / 182 s | **38 s / 17 s** | 15-48 s / 15-32 s (2 runs) |
| Web, one-line change | 213 s / 266 s | 277 s / 471 s | 165 s / 170 s (mean of 2) |
| Web output (bytes on disk) | 41,569,155 | 47,669,767 | 43,520,148 |
| `dartvel build web-server` (one binary), cold / warm | n/a | 310 s / 29 s (binary 29,328,360 bytes) | n/a |
| Android APK, arm64, cold (wall) | 230 s (4 runs) | 316 s (2 runs) | n/a |
| Android APK, arm64, nothing changed (wall) | 62 s (2 runs) | 62 s (1 run) | n/a |
| APK size (bytes) | 15,045,231 | 18,594,792 | n/a |

Output size is dominated by the CanvasKit files Flutter ships (38.0 MB of
every build above); a browser downloads only the one renderer it uses.
Dartvel's default adds the WebAssembly app (`main.dart.wasm`, 3.6 MB) next to
the JavaScript one (`main.dart.js`, 3.5 MB), plus the prerendered pages and
service worker.

## Where Dartvel's time goes

Dartvel writes each build's phases to `build/dartvel_build_timings.json`.
Third cold default build (load 6.7, the quietest run):

| Phase | Seconds |
|---|---|
| Generate routes | 3.4 |
| `flutter build web --wasm` (dart2js 120 s and dart2wasm 149 s side by side) | 156.4 |
| Semantics + SSR-first read of 9 routes in Chrome | 33.7 |
| Fonts, PWA, SEO, static pages, the rest | 3.0 |
| **Total** | 201.9 |

On the one-line change the route read re-ran only the changed page (1 read,
8 reused, 17 s), but the compile is a full one again (169 s): Flutter's web
compilers have no incremental release mode, in either tool. With nothing
changed, Dartvel's build cache skips the compile and every route read
(about 12 s of work; the rest of the 14-64 s wall time is `dart run`
  starting the CLI on a loaded machine), where `flutter build web` compiles everything again.

## Caveats

- Not the same app: Dartvel's scaffold has 9 routes and Studio; Flutter's
  counter app has one screen. A bigger app costs Dartvel more in the route
  read (it grows with the number of routes) and both tools more in the
  compile.
- The box was busy (load up to 48 on 8 cores). The first cold Dartvel run
  (809 s at load 38.5) is three times the third (242 s at load 6.7); the
  medians hide some of that, not all.
- Dartvel is slower on a cold or changed default build because it does more
  work: it keeps the Wasm build instead of discarding it, compiles a bigger
  scaffold, and reads every page in headless Chrome. That work is what gives every page real HTML from the first paint;
  the lean rows show the cost without it.
- Dartvel will not sign a release APK with the debug key (Flutter does, by
  default). Its first two APK builds stopped at that check after 53-56 s;
  the measured runs set `DARTVEL_ANDROID_KEYSTORE`, `_PASSWORD` and
  `_KEY_ALIAS` to a throwaway key.
- Raw data: every run is in the table below (wall s / CPU s / 1-min load).

## Every run

| Case | Run | Wall s | CPU s | Load (1 min) | Output bytes |
|---|---|---|---|---|---|
| flutter_web_cold | 1 | 145 | 250 | 12.18 | 41569153 |
| dartvel_web_cold | 1 | 809 | 595 | 38.54 | 47494923 |
| flutter_web_warm | 1 | 232 | 182 | 48.50 | 41569153 |
| dartvel_web_warm | 1 | 64 | 31 | 37.18 | 47494923 |
| flutter_web_edit | 1 | 306 | 304 | 23.05 | 41569156 |
| dartvel_web_edit | 1 | 459 | 535 | 15.54 | 47519206 |
| flutter_web_cold | 2 | 237 | 308 | 13.11 | 41569155 |
| dartvel_web_cold | 2 | 349 | 576 | 21.08 | 47669679 |
| flutter_web_warm | 2 | 180 | 196 | 11.75 | 41569155 |
| dartvel_web_warm | 2 | 14 | 15 | 10.17 | 47669679 |
| flutter_web_edit | 2 | 144 | 253 | 8.29 | 41569156 |
| dartvel_web_edit | 2 | 199 | 468 | 7.52 | 47669742 |
| flutter_web_cold | 3 | 172 | 278 | 8.40 | 41569156 |
| dartvel_web_cold | 3 | 242 | 526 | 6.70 | 47669723 |
| flutter_web_warm | 3 | 141 | 179 | 5.70 | 41569156 |
| dartvel_web_warm | 3 | 38 | 17 | 16.04 | 47669723 |
| flutter_web_edit | 3 | 213 | 266 | 12.26 | 41569155 |
| dartvel_web_edit | 3 | 277 | 471 | 11.80 | 47669767 |
| dartvel_lean_cold | 1 | 221 | 228 | 14.65 | 43520142 |
| dartvel_lean_warm | 1 | 48 | 32 | 19.98 | 43520142 |
| dartvel_lean_edit | 1 | 160 | 162 | 11.00 | 43520148 |
| dartvel_lean_cold | 2 | 250 | 245 | 23.05 | 43520148 |
| dartvel_lean_warm | 2 | 15 | 15 | 20.45 | 43520148 |
| dartvel_lean_edit | 2 | 171 | 178 | 18.56 | 43520148 |
| flutter_apk_cold | 1 | 237 | 9 | 14.00 | 15045231 |
| flutter_apk_cold | 2 | 312 | 8 | 25.50 | 15045231 |
| flutter_apk_warm | 1 | 66 | 7 | 13.20 | 15045231 |
| dartvel_webserver_cold | 1 | 310 | 588 | 15.86 | - |
| dartvel_webserver_warm | 1 | 29 | 29 | 13.27 | - |
| flutter_apk_cold | 3 | 223 | 9 | 17.09 | 15045231 |
| dartvel_apk_cold | 3 | 365 | 67 | 13.66 | 18594792 |
| flutter_apk_cold | 4 | 190 | 8 | 13.87 | 15045231 |
| dartvel_apk_cold | 4 | 267 | 347 | 11.81 | 18594792 |
| flutter_apk_warm | 2 | 58 | 98 | 11.33 | 15045231 |
| dartvel_apk_warm | 2 | 62 | 118 | 11.82 | 18594792 |

Reproduce: create the two apps as above with Flutter 3.50.2 on the `PATH`,
then time each command under `/usr/bin/time -v`, interleaving the tools.
