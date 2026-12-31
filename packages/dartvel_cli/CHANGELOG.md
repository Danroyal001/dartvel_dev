## 3.50.14 — 2026-12-30

- A route the semantics read draws short (nothing, or no h1) is read again up to twice in a fresh window with a longer wait before the accessibility gate judges it; each retry is logged. The build cache no longer stores a short capture, and a stored one with no body is a miss. See the root CHANGELOG.md.
- A web-server build carries the capture answers the server may read again (`captureAnswers`: GET with a JSON body only); the capture writes `.pageRow` rows as `<div data-dv-row>`. See the root CHANGELOG.md.
- Capture answers: `capture/answers.json` answers the capture's API calls (`DVCaptureAnswers`), and what pages draw from them is marked as data. See the root CHANGELOG.md.
- **New: `dartvel admin setup-code`** prints a fresh one-time code to claim Studio at `<mount>/setup` while it has no owner; the generated backend prints one on a start with no owner. See the root CHANGELOG.
- `dvBuildImageVariants`: every web-server build resizes Studio Media uploads; `@DVModel.sortOrder()` is carried to Studio. See the root CHANGELOG.md.

- **Fix: `dartvel dev --release` sends the page Content-Security-Policy the binary sends.** With `dartvel.security.pageCsp` declared, the preview now runs the binary's own page-policy step (`dvPagePolicy`, dartvel_shelf) over every HTML response, with the same per-page script hashes, so a script production refuses is refused in the preview too. It sent no policy before.

- `dartvel dev --release` and the web-server binary serve pages through one pipeline (`dvServePage`), so the preview answers as production does. See the root CHANGELOG.md.

## 3.50.13 — 2026-12-28

- The server-rendered "Show password" button works under the page's Content-Security-Policy: a hashed script element with `data-dv-reveal` instead of an inline `onclick`, which no policy hash allows. See the root CHANGELOG.md.

## 3.50.12 — 2026-12-26

- Nearly every `dartvel` command is a typed `@DVCommand` function, and `dartvel deploy --dev` / `--provider server` / `--watch` install a web-server build with an incremental rebuild per edit; builds rerun only what an edit touches and the backend hot reloads a function edit; sign-in, sign-up and account pages carry the app's own name, icon and colours, and an app with no icon gets the Dartvel logo; social sign-in in one line per provider (`DVExternalProvider.google`, GitHub, GitLab, Bitbucket, Microsoft, LinkedIn, Slack, X); mail with cc, bcc, reply-to and attachments on every provider; phone device APIs (keep awake, orientation, brightness, battery, review, calendar, compose, secure storage); `DV.Calls`, `dartvel.ads`, offline backend function calls, several billing providers, per-tenant modules and addresses; the `.dv` language; `dartvel inspect schedules`; a pinned window on Windows is placed on its display again. Full list: the repository CHANGELOG.md.

## 3.50.11 — 2026-12-24

- Text buttons take a press anywhere on their box, and a screen-sized control no longer covers the server-rendered page; Android builds declare only the permissions the code uses (`DVCameraControls.photo` for a camera box with no microphone; biometric and foreground-service permissions only when used; no DUMP or BLUETOOTH_PRIVILEGED components); "Sign in with" links work from the keyboard and screen readers; the server-rendered page keeps a header and a bottom bar fixed; a page in a full-screen layout scrolls and its scroll button clears a bottom navigation bar; the web-server no longer sends its routes manifest; page-edit builds re-read only the routes that ran the changed code. See the root CHANGELOG.md.

## 3.50.10 — 2026-12-23

- Sign in with another site's accounts (`DVExternalSignIn`, any OAuth 2.0 provider); YouTube and Vimeo play inside the page; charts (`DVBox.chart(DVChart.bars(...))`); account deletion now erases the account's sessions, Studio grants and first-run ownership, and the privacy log keeps a pseudonym; Android adaptive launcher icons and one `dartvel.icon` config for every platform (with Studio's App icon page); one real application id for every native build, never `com.example`; RECORD_AUDIO only when the app records video; `--arch` one-ABI Android builds with Gradle's build cache; lighter web-server rebuilds; fixes for a function returning the app's own data model, function-typed widget parameters and the server-rendered password eye. See the root CHANGELOG.md.

## 3.50.9 — 2026-12-22

- Modules switch on and off while the app runs (enable, disable, uninstall with data cleanup, dependencies, settings, hooks, menu and dashboard slots, Studio's Modules screen); backend functions read the raw request (signed webhooks, client address); DVCameraBox; fixes for `_guard` pages signed out, `DV.Theme.setMode`, SQL keyword field names, id+slug models, module function names and types, private declarations in function files, DVNavLink focus, a server whose database is down or absent. See the root CHANGELOG.md.

## 3.50.8 — 2026-12-17

- Released with Dartvel 3.50.8: in the SSR-first document a consent banner, bottom sheet or app bar pinned over the page's links now takes the press, so a link under it can no longer be pressed through it. See the root CHANGELOG.md.

## 3.50.7 — 2026-12-16

- Released with Dartvel 3.50.7: Windows media, screen, cameras and window pinning, local-only data models (`@DVModel(local: true)`), `DVGStreamerPipeline`, network cameras, `DVSerialConnection.listen()`, `DVModifier.onHold`, and fixes for apk signing and for pages captured while their route was still loading. See the root CHANGELOG.md.

## 3.50.6 — 2026-12-12

- Released with Dartvel 3.50.6: web builds work again (3.50.5 failed in dart2js on a 64-bit literal), plus the data layer (relations, references, pagination, validation), middleware, events, sessions (Redis), model sync across instances, hosted search indexing, signed routes, e-mail verification, password reset, auth events and the rate limiter, backend function parameter validation, background and durable functions, queue scheduling, reversible file and cache transactions, and Linux packaging channels. See the root CHANGELOG.md.

## 3.50.5 — 2026-12-10

- Released with Dartvel 3.50.5: `DV.Platform.apps.forceStop` and `closeAppReport` for a home app's Recents, sessions, database pagination and Linux packages. See the root CHANGELOG.md.

## 3.50.4 — 2026-12-10

- Released with Dartvel 3.50.4: `DV.Platform.apps.closeApp` for a home app's Recents, and extension popup fixes. See the root CHANGELOG.md.

## 3.50.3 — 2026-12-06

- `dartvel.server.requestTimeoutSeconds` in pubspec.yaml sets how long one request may take (default 60), emitted into the generated serve call. See the root CHANGELOG.md.

## 3.50.2 — 2026-12-06

- The generated root theme reads `dartvel.theme` (light and dark colours) from pubspec.yaml. Released with Dartvel 3.50.2; see the root CHANGELOG.md.

## 3.50.1 — 2026-12-05

- `dartvel.analytics.interactions` generates the interaction settings, starts the collector in the client, serves `<api>/_dartvel/analytics/collect` and carries `@DVPage(analytics:)`. A consent category the policy does not declare stops the build.

## 3.50.0 — 2026-12-05

- `dartvel routes` writes `test/flutter_test_config.dart` (when the project has a test folder and no config of its own) that loads every page's deferred library with `dvLoadDeferredPages(dartvelDeferredPageLoaders)` before each test file: on Flutter 3.50 a widget test cannot finish a deferred load in fake time.
- Dartvel 3.50 builds on Flutter 3.50.2 (Dart 3.14.2); Dart 3.14.0 and Flutter 3.50.0 are the new floor of every package and of the scaffold (`sdk: ">=3.14.0 <4.0.0"`, `flutter: ">=3.50.0"`). Android: native folders are still generated by Flutter at build time, so an app gets Flutter 3.50's defaults (AGP 9.3.1, Gradle 9.5, Java 17, compile and target SDK 36, minimum SDK 24); the Android library `dartvel add maven:` writes for a JVM module now uses the same numbers (it said compile SDK 35, minimum SDK 21) and Gradle 9's `=` assignments.
- The wasm app is code-split by Flutter itself: web builds pass Flutter 3.50's `--enable-wasm-deferred-loading`, and the second dart2wasm compile Dartvel ran beside Flutter's (the logged command, rerun with `--enable-deferred-loading` and `--deferred-map`) is gone, with the patch it made to `main.dart.mjs`. Dartvel's deferred-module loader, which fetches each module once and tries one that failed again, is now handed to flutter.js as `wasmDeferredModulesLoader` from the bootstrap; flutter.js's own fetches a module every time a page asks for it. Which modules each page and Studio need is worked out without dart2wasm's map, which `flutter build web` cannot ask for: the build asks for source maps, matches the libraries in each module with dart2js's exact table of the parts each import loads, and deletes the maps (and every reference to them) before anything is published. Studio's own modules are still kept out of the public files; when none can be told apart the wasm app is left out, as before.
- Safari 26.2+ (and every iOS browser on that WebKit) and Firefox 147+ run the wasm app. flutter.js 3.50 keeps both on dart2js by default; Dartvel's bootstrap allows them, with its own WebKit 26.2 gate (flutter.js has none; it gates Firefox before 147 itself). The splash's app preload, the renderer hints and each route's module preloads decide by the same test, so no browser downloads the app or renderer it will not run. `dartvel.web.wasm: {safari: false}` or `{firefox: false}` leaves either on dart2js.
- dart2js builds with `--no-deprecated-js-interop`: `dart:html`, `dart:js` and `dart:js_util` are a compile error in the dart2js app, as they always are in the wasm app. `dartvel.web.deprecatedJsInterop: true` allows them again.
- New projects, the generated client and `dartvel generate` output import `package:material_ui/material_ui.dart`, never the `package:flutter/material.dart` Flutter 3.50 deprecates, and `dartvel create` writes `material_ui: ^1.11.1` (one constant, `dvMaterialUiVersion`, beside `dartvelPackageVersion`; a test holds it to what dartvel_flutter declares).
- `dartvel upgrade --project` moves an application onto `material_ui`/`cupertino_ui`. It adds `material_ui` to a Flutter project that depends on dartvel_flutter (and `cupertino_ui` where a source imports `flutter/cupertino.dart`) at the versions Dartvel was tested on, resolves, then runs Flutter's `dart fix --apply --code=migrate_design_widgets` in the project and each local module that imports either library. A failed fix, or an import the fix left behind, is named and the command exits 1. A project already on this release but still on the old imports is moved too.
- `dartvel upgrade --project` moves a Dartvel Flutter app's widget tests from `find.byTooltip` to `find.dvTooltip` (`package:dartvel_flutter/testing.dart`), which finds a Dartvel control's tooltip on Flutter 3.50. The generated client (`lib/dartvel_client`) is no longer reported as an import the fix left behind: the next `dartvel routes` or `dartvel build` writes it again in material_ui.
- `tool/ci/design_imports_check.dart` fails when any tracked Dart file, generator templates and their strings included, names `flutter/material` or `flutter/cupertino`.

## 3.47.28 — 2026-12-05

- `dartvel.motion` in `pubspec.yaml` (`enabled`, `hoverLift`, `pressScale`, `tiltDegrees`, `perspective`, `durationMs`, `revealStepMs`, `focusRingColor`) is written into `DVMotion.app` at startup, the defaults every motion modifier reads. A project without the block generates exactly what it did before; a colour that is not `#RRGGBB` is refused.
- Link-preview cards for every public route, drawn by the app in its own theme during the SSR-first capture and named in og:image with its size; `dartvel.seo.card` and `@DVPage(card:, image:)` resolve field by field like every SEO setting. See the root CHANGELOG.md.

## 3.47.27 — 2026-12-04

- A data model with a nullable list, map or nested model field compiles again: 3.47.26 generated a `save()` that Dart refused (a field does not promote after a null check). Fixed by asserting the value before it is encoded.
- `dartvel routes` reads each file's top-level names once per generation instead of once per `@DVFunctionalWidget`, page, `@DVAppRoot`/`@DVBoot` or job handler in it. On sigmadev-dv one 25 KB file with nine widgets was read nine times at 0.7-0.8 s a read; `dartvel routes` there went from 12.9 s to 6.3 s (median of five alternating runs), and its 276 generated files are byte-identical.

## 3.47.26 — 2026-12-04

- Data models with a list, a map or a nested model field save: the generated `save()` stored the Dart object, which SQLite refused (every save was a 500); it now stores the JSON text `_fromRow` reads back.
- A web-server binary makes a mounted module's tables as it starts, beside its own: each module writes its tables as `moduleTables` in its schema file and the parent adds those of every module sharing its database (`schema-isolated` under the module's name). Before, a mounted module's first query failed with "no such table".
- A backend function keeps its imports of a mounted module's server libraries. A module is a Flutter package (it has pages), so every import into it was judged to reach Flutter and dropped from the lowered function, and the backend failed with "Method not found". A Dartvel project mounted as a module is now judged library by library, like the application's own files.
- A mounted module's pages are drawn as their own routes draw them: the parent calls the module's new `dartvelModulePage(pattern, params, query, outerLayout:)`, so `context.dvParams` and `context.dvQuery` work (they threw a null check), the page has its data loader, SEO and page shell, and with `shell: inherit` the parent's layouts sit inside the shell. Before, the parent built the bare page class: no header, no Material text style.
- `dartvel build` no longer refuses every mounted module that has a generated client (DV-MODULE-001, "egress to a base URL built at runtime"). The generated DV facade forwards `registerRuntime(baseUrl: baseUrl)` to the runtime; that line names no host, and the call supplying the value is the generated registration already exempted. A value forwarded anywhere else is still unresolved.

## 3.47.25 — 2026-12-03

- SSR-first layout capture waits for the app inside the page (one call per picture instead of polling every 100 ms): about 45% faster, byte-identical output.
- The build cache is shared by every checkout of an app (`~/.dartvel/cache/builds/<app>`, or `DARTVEL_BUILD_CACHE`).
- Server-rendered links to other sites carry `target="_blank" rel="noopener"`; links to the app's own pages, `seo.siteUrl` and `dartvel.hosts` stay in the tab.

## 3.47.24 — 2026-12-01

- `seo.siteUrl` defaults to a public https `prodBackendHost` and `seo.image` to the app icon, so the sitemap, the readable /sitemap page, og:url and og:image are written without configuration.
- `@DVFunctionalWidget` parameters split at top-level commas only: commas inside a default string, list or map stay in it.

## 3.47.23 — 2026-11-29

- Generated servers keep crash records in `DARTVEL_DATA_DIR/crashes` when no `DARTVEL_CRASH_DIR` is set.

## 3.47.22 — 2026-11-28

- Generated test factories create nested-model fields with that model's own factory; a model whose first field is a list, map or model and that has no `id` is refused with a reason.
- Android home app: the Recents service settings open scrolled to the service and highlighted.

## 3.47.21 — 2026-11-28

- Generated data models: enum fields encode as their name and decode with `values.byName` (also in lists, maps and stored rows); lists of models encode as maps; `List` fields use `core.List` inside the class; defaulted and nullable fields are optional in the constructor; the test factory defaults lists and maps of enums or models to empty. The web-server passes the query string to page data.

## 3.47.20 — 2026-11-26

- `dartvel.timers: true`: the generated runtime installs `DV.Timers`, the service worker relays a timer notification's snooze and dismiss to every open window (or opens the app with the action when none is left), and an Android build writes `DartvelTimerReceiver` (system alarm-clock alarm, alarm-sound notification with snooze and dismiss, re-armed after a reboot) with its manifest entries, taken back out when the setting goes.

## 3.47.19 — 2026-11-26

- Generates `@DVModel(storage: DVModelStorage.device)` models declared outside `lib/models/` into `lib/dartvel_client/device_models.g.dart` (exported by the barrel; the runtime reads each before the first frame). A device model in `lib/models/`, a non-nullable field without a default, or a field type a device cannot keep stops generation with the file, field and type named.

## 3.47.18 — 2026-11-26

- Faster web and web-server builds with the same output: a route's capture is reused while the app code its tab fetched is unchanged (a one-line page edit re-read 38 of sigmadev.digital's 225 routes instead of all), Flutter's throwaway one-module wasm is compiled at -O0, the SSR-first documents and data-page theme are laid out on every core, the read fits the memory the build may use, subset fonts are shared in ~/.dartvel/cache/web_fonts, and every build prints a timings table (build/dartvel_build_timings.json).

## 3.47.17 — 2026-11-26

- Reads `dartvel.accessibility.defaultControls`. The 3.47.16 key `dartvel.accessibility.controls` still works for one release, with a `[!] Deprecated config` line in the build and in `dartvel doctor`.
- `dartvel upgrade --project` moves the first-party modules (`dartvel_google_analytics`, `dartvel_meta_pixel`, ...) with the framework. They are published with every release, and one left on an older release is no longer "released with the framework", so the next build refused it as an unpinned module (sigmadev.digital on 3.47.15 with its analytics and pixel modules still on 3.47.13).

## 3.47.16 — 2026-11-26

- `dartvel.accessibility.controls`: the generated root installs the accessibility controls before the first frame and sits inside `DVAccessibilityFrame` (the default root also gets a high-contrast theme), and the SSR-first head reads the visitor's stored settings. A misspelt setting stops the build.

## 3.47.15 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.15.

## 3.47.14 — 2026-11-26

- A web-server build writes the app's look for pages it could not capture (`dvSsrFirstTheme`, worked out from every captured route) into the shell, so a parameterised route's data document is laid out in it under SSR-first.

## 3.47.13 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.13.

## 3.47.12 — 2026-11-26

- Version aligned with dartvel_core 3.47.12.

## 3.47.11 — 2026-11-26

- **SSR-first is on by default.** Every web and web-server build shows each page's server-rendered document, laid out in the app's own look, from the first paint, and Flutter takes over in place: the page can be read, searched, selected, tabbed through and typed into from the first round trip instead of after the splash. `dartvel.web.ssrFirst: false` (or `ssrFirst: {enabled: false}`) turns it off and keeps the splash until the app's first frame; `ssrFirst: {widths: [...]}` still picks the widths. A new project's pubspec says, commented out, how to turn it off. The build now also records the layout capture for every route, which adds to the capture time.
- With SSR-first, links a narrow screen folds into a menu are real links on every page. dartvel.dev's docs side menu and its header GitHub and pub.dev links went out as pictures of text on every docs page but the first few: no `<a>` behind them, not found by Ctrl+F, not reached by Tab. The build reads each route's document in a tab that moved there from the route before it, and the layout capture of that route left the tab at a fixed 800 x 600 instead of the size it found it at, so every later route was read at 800 px, where the docs shell shows a menu button and no menu, while the menu painted at 1366 and 1920 was laid out as decoration. Every route is now read at one named size (`dvSemanticsReadViewport`, 1280 x 1024) and the layout capture puts the tab back where it found it. The 13 feature pages that had lost their GitHub and pub.dev links get them back too.
- With SSR-first, a page's links and buttons take their clicks before the app loads at every width. On sigmadev.digital at 1366 px every click on the header links and the hero's buttons landed on the page shell's "To the bottom" button, whose box on the semantics host is the whole screen: it paints no words of its own, but everything painted lies inside its box, so it was placed above the page. A control that paints no words of its own and covers half the screen or more is no longer placed; it stays a Tab stop that shows itself when focused.
- With SSR-first, a menu link laid out below the fold of a panel that scrolls on its own no longer takes another link's words. On dartvel.dev's docs pages at 1024 and 1366 px "Privacy and erasure" (low in the side menu, nothing painted) took the footer's "Privacy", which was then drawn as a picture of text under an empty link. Text of a control with nothing painted in its box at a width is matched last at that width.
- With SSR-first, code samples drawn with SelectableText are the document's own text where they are drawn: selectable, and found by Ctrl+F there. They were drawn as pictures of text (CSS content), the document's copy hidden, on every dartvel.dev docs page.

## 3.47.10 — 2026-11-25

- With SSR-first, text fields can be typed in before the app takes over. Since 3.47.8 no field of the server-rendered page was placed: the box the app paints for it was drawn, but the document's own input stayed in the reading column underneath, so a tap on the box hit the painting and typing went nowhere until Flutter had loaded (sigmadev.digital's keyword density checker on a phone: 8-15 s and more). Every field is now the document's own `<input>`/`<textarea>` over its box, above everything painted, labelled by its `<label>`: a tap or click focuses it and the phone keyboard opens. An empty field has the app's font, colour and inner padding (top and bottom too for a multi-line field), the hint the app paints in it is its placeholder (gone as the visitor types), and a multi-line field holds the text the app starts it with.
- A backend function parameter of a class of your own is decoded on the server. The client sent it with `toJson` but the route handed the function the raw map, so it failed at its first use. The route now calls the class's `fromJson` (also for `List<YourClass>` and `YourClass?`); a missing or malformed one answers 400. A `Map<String, Object?>` parameter was cut at the comma inside the type and produced a bogus parameter named `MapString`; parameter lists now split only at top-level commas.
- `.input(kind: ...)` opens the right keyboard. `DVInputKind` (text, email, phone, number, decimal, url, password, newPassword, name, streetAddress, oneTimeCode) sets the keyboard, the autofill hints and, on the web, the input's type, `inputmode` and `autocomplete`, in the server-rendered page too. password and newPassword also hide the text. A field with no kind is unchanged.

## 3.47.9 — 2026-11-25

- With SSR-first there is no white or blank frame before the page. The browser painted its own white canvas, then a half-laid-out page, before the server-rendered document: `html` is now painted in the splash colours (light and dark), the SSR-first head holds the first paint until the whole first screen is in (`<link rel="expect" blocking="render">` naming a `#dv-first-screen` marker written after the document, with the page's own URL because of `<base href="/">`), and only bundled fallback fonts are named (system fallbacks only cost font lookups before the first layout; Flutter web never draws with them). On sigmadev.digital (Fast 3G, 4x CPU) the first paint is now the whole first screen instead of a blank frame at 0.4-0.5 s.
- A sentence with links reads as one sentence in the server-rendered page. A paragraph whose links are placed with `DVWidgetSpan` went out as an element per piece, a `<p>` for each run of text and an `<a>` for each link, so sigmadev.digital/about read "Get a free quote . Our privacy policy , terms and refund policy explain...": a selection came out a line per piece, Ctrl+F found no "free quote." and a screen reader paused at every piece. The document now writes the sentence as one `<p>` with its links in place, with a space between pieces except before closing punctuation (`. , ; : ! ? ) ] }` and the like) and after opening punctuation. Words are never joined.
- A functional widget whose named parameter has a default ending in a brace, such as `Map<String, int> badges = const <String, int>{}`, followed by more parameters, generates a widget that compiles. The brace was taken for the end of the named parameters and cut off.
- Storage adapters a test sets with `DVDeviceStorage.useAdapters` stay in force when the app starts. The generated start calls `DVDeviceStorage.declare`, which dropped them, so a widget test that pumped the whole app wrote to the real device directory (on Linux `~/.local/share/<app>`) and the next run started from what the last one left there. They now last until `DVDeviceStorage.reset()`.
- Screen readers and the browser's find reach the whole of a long page on the web. A row a lazy list had not built had no semantics node and no text, so a screen reader reading line by line (a virtual cursor) stopped at the last row built and never read the footer of a layout that is one scrollable `DVBox.list`, and Ctrl+F after a navigation inside the app missed the same rows. With `dartvel.web.lazyBackfill: true` in pubspec.yaml, once the page is idle the rows still waiting are built a few at a time (a scrollable list grows its cache until it covers the list); the first frame is as lazy as before, and nothing changes off the web. **Off by default:** on long lists the idle building kept the main thread busy and the heap high (sigmadev.digital's 177-tool catalogue at 4x CPU: JS heap peak 50-58 MB instead of 15-21 MB, the first 15 s at 4-7 fps instead of about 45), so without the setting a screen reader's virtual cursor and Ctrl+F after an in-app navigation reach what they reached in 3.47.8. Tab and Shift+Tab reach every row either way.

## 3.47.8 — 2026-11-24

- SSR-first closes its last visible gaps. New primitives that paint in Flutter and are read back by the build: `DVRadialGradient` (elliptical radial gradient sized to the box), `DVGradientPainter` / `DVDescribedPainter` (gradients over a box from a `CustomPaint`) and `DVGradientSpan` in a `DVGradientText` (gradient-filled text along its line pieces); the document draws them in CSS, the text as its own selectable text with `background-clip: text`. Text fields get their border and fill before the app starts (worked out from the `InputDecoration` and theme). Each width is also read at a taller screen, so sections sized to the screen fit any screen height (`dvh`). A closed menu's link no longer takes words painted elsewhere and becomes an invisible Tab stop; a control the layout never places shows itself when focused. Linear gradients keep their angle and stops on any box shape, radial ones their radius. On sigmadev.digital the home page's handover pixel difference fell from 8-12 % to 3-5 %, pricing from 3-6 % to 1-4 %.
- **Security:** an application with no accounts can turn its auth API off. `dartvel.auth.pages: false` removed only the account pages: whenever the server had a database, every `/api/auth/*` endpoint was still served over the provider installed for Studio, so anyone could `POST /api/auth/sign-up` and get an account and a session on an app that has no accounts. `dartvel.auth: false` now means no accounts: no account page, every `/api/auth/*` route answers 404, and the client no longer asks for a session at start. `dartvel.auth.signUp: false` closes sign-up alone (page and endpoint) for apps whose accounts are made another way. `pages: false` is unchanged, since apps with their own sign-in pages call those endpoints; an app that uses it to mean "no accounts" should switch to `auth: false`. Studio is unaffected (it signs in on its own mount). `dartvel.telegram` with `auth: false` is refused.
- The syntax check's Rust helper parses several files at once (one thread per processor, at most 8; `--jobs N`), answering in the same order with the same answers. The check before `dartvel build` and in `dartvel doctor` went from 477 to 122 ms on dartvel_flutter's 695 files and from 161 to 109 ms on a 553-file app (the Dart analyzer: 629 and 221 ms). A helper started again after it died parses one file at a time, so the file it died on is still the one sent to Dart.

## 3.47.6 — 2026-11-20

- The prerender waits while the app holds the capture (`DVCaptureHold` in dartvel_flutter, read from `globalThis.__dvCaptureHolds`), in the semantics capture and the page screenshots. A page whose text looked settled while the consent banner was still reading the stored answer was written with the banner on some pages and without it on others (sigmadev.digital, 19 Nov 2026).

- The web splash logo is in the page itself when it is small (up to 16 KB, `dvSplashInlineLimit`; an icon at 3x is a few kilobytes), so it is drawn with the first paint. A preloaded image is fetched at low priority and the app's wasm at high, so on a slow line the logo arrived after the loading line and the bar, and the splash read "Loading…" over nothing. A larger picture stays a file beside `index.html`, preloaded as before; the file is written either way.

- A redirect whose target has its own query now keeps the request's query too: the target's parameters are defaults, a parameter the request also names takes the request's value, and the request's others follow (`dvRedirectLocation`). A tagged short link such as `/w/store: /product/store?utm_source=whatsapp` used to drop an ad's `utm_*` and `fbclid`.

## 3.47.5 — 2026-11-17

- Your own HTML on every web page: `dartvel.platforms.web.document` takes `head`, `bodyStart` and `bodyEnd` lists of inline `html:` or `file: html/...` entries (a Dart config class sets `DartvelConfig.platforms`, with a generated `DVWebFile` per HTML file under html/). The build writes them into the shell every page is made from, copied as written; refuses HTML that would break the page before compiling; and adds their hosts, and their inline scripts' hashes where the policy cannot work them out per page, to `dartvel.security.pageCsp`. Studio has a Platforms screen (`/__studio/platforms/web`) that edits the same setting: into pubspec.yaml on `dartvel dev`, through the GitHub screen on a deployed app, owner only by default (`Studio.editPlatforms`).
- Platform settings group under `dartvel.platforms.<platform>`. `dartvel.web`, `dartvel.android` and the other top-level platform keys keep working as the same objects; where both homes set a key, `platforms` wins. The project graph is version 3 (it carries them for Studio).
- Studio on `dartvel dev --release` opens for the browser holding the development grant. The Studio app asks `<mount>/api/access` before any screen, and only the sign-in path answered it, which a development grant skips, so every Studio page went to the sign-in.
- `dartvel.billing` in pubspec.yaml now configures `DV.Billing` on the server. The generator carries the block into the generated server (every role), and `DV.Billing` builds the declared provider the first time something asks for it, reading its keys through DVSecrets then: a server whose keys are not set still starts, `DV.Billing.isSetUp` is false and checkout says which variable is missing. A block the reader refuses (DV-BILLING-001) fails the build. `DV.Billing` is now in dartvel_core, so backend functions reach it through `package:dartvel_core/dv.dart`, the same object a page reaches. New on it: `providerName`, `isSetUp`, `confirmsOnReturn`, `providerNamed(name)` (a provider built from the same block with its own default keys, for that provider's webhook route), `successUrl`/`cancelUrl`, `checkoutOrder`/`orderStatus` for one-time orders, and `handleWebhook(..., provider:)`. `DVBillingProviderName.confirmsOnReturn` (false for Bachs, which fulfils on its signed webhook only) and `DVBillingProviderName.of(provider)`. Two variables change the block without a rebuild: `DARTVEL_BILLING_PROVIDER` names another official provider (its keys are read from that provider's default variables), and `DARTVEL_BILLING_SITE_URL` moves the declared return addresses to another origin, for a staging copy or a test on a spare port. A provider built from the block sends through DV.Http, over HTTPS, to its own API hosts only.
- The build keeps a `pageSlot` mark in a page's document as `<span data-dv-slot="name">` inside its paragraph or heading, so the server can fill it on request.
- Imports left unused in 3.47.4 are gone, so pub.dev's analysis shows no warnings.

## 3.47.4 — 2026-11-16

- The generator writes `lib/dartvel_client/main.g.dart` (keeps the process arguments, calls lib/main.dart's main); `dartvel build` and `dartvel dev` compile it unless `--target` says otherwise. The generated `DV.run` takes optional arguments and falls back to the kept ones. The scaffold's main is `void main() => DV.run();`.
- `dartvel prerender` runs `dartvel build web`'s own capture and writes nothing itself. Its old flags are accepted and ignored with a note.
- `--brownfield` copies top-level files into the staged module and links only folders, so the project is never written through a link.
- The web splash and Studio's splash share one name per splash picture.
- The deployed server and the preview send a signed-out visitor of a guarded page to sign-in by core's `dvHostedSignInLocation`.
- `dartvel build --cloud` treats a project in a folder its parent repository ignores as its own project and sends its files.

## 3.47.3 — 2026-11-16

- One download per boot file. The splash preloaded `main.dart.mjs` and `main.dart.wasm` by their plain names while `flutter_bootstrap.js` asked for them at `?v=<build>`, so every Blink visitor downloaded the app twice. The build now gives the inline splash script's boot-file names the same `?v=<build>` as the loader; page text is untouched.
- `dartvel build` shows the compiler's errors when the web app does not compile (`file:line:col: Error: message`, as they happen and again at the end with the source line) under "The app does not compile". A failed wasm build said only "ProcessException ... exit code 254".
- Page guards wait for the start-up session restore. A guarded page opened directly (a reload, a link from an email, the return from a payment page) reached its guard before `DV.Auth` had restored the session and sent a signed-in person to sign in; every generated guard chain now awaits `dvPageAuthSettled()` first.
- The generated router runs a page's server state: a function page's `initServerState:` client function after its code loads, a class page's `initServerState()` before `loadData`, and passes the route's params and query as the loader's `dependsOn`.
- `web_mcp.g.dart`, generated for every project: the AI-tool backend functions as WebMCP tools calling their client functions, registered by the web runtime beside the browser bindings.
- The generated `DV.run` hands the project's splash to the runtime (`_dvBootSplash`), its picture resized to the launch screen's width at 3x and carried as base64; `null` when `splash.progress` or `splash.enabled` is false.
- `dartvel build <target> --brownfield` (android, ios, macos): stages the project as a Flutter module, runs `flutter build aar`, `ios-framework` or `macos-framework`, and writes the artifact and a `HOST.md` to `build/brownfield/<target>`. Other targets are refused before anything is generated (exit 69). The generated `application.g.dart` gains `dartvelRunEmbedded(project)`, hidden from the barrel.

## 3.47.2 — 2026-11-15

- `dartvel add meta-pixel`, `dartvel add google-analytics` and `dartvel add woocommerce` add a first-party module by name: the pub dependency at this CLI's release and a `package:` mount with the policy its carried operations need. The plan lists the module's settings and the secrets the server's environment supplies.
- A module's `dartvel.module.csp` origins are added to `dartvel.security.pageCsp`; `dartvel.module.start` is called from the generated `registerDartvelModules`; `dartvel.modules.<id>.config` is compiled into the module's registration; carried operations are served for `package:` mounts and run with `DVModuleRpc.request` set.
- `dartvel upgrade --project` moves a project whose constraints already admit the release but whose `pubspec.lock` is behind it (`^3.47.0` locked at 3.47.0, with 3.47.1 out). It said "Nothing was changed" and left the lock where it was; it now runs `pub upgrade` on the Dartvel packages.

## 3.47.1 — 2026-11-14

- `dartvel build` and `dartvel doctor` check that the project's Dart sources parse, before anything is generated, and report each syntax error with its file, line and column; the build stops on them (exit 65). Release binaries answer most files with a Rust port of the analyzer's parser carried inside the CLI; `package:analyzer` (a new dependency) decides every file it does not vouch for, and every file when it is absent. See the repository CHANGELOG.
- `dartvel.android.launcher: true`: the generated MainActivity tells the app about Home, Back, Recents ("recentapps"), every close-system-dialogs reason, pause, stop, user-leave hint and focus changes as they happen (`dev.dartvel/system_keys`), and hears the broadcast for as long as the app runs rather than only while visible. An activity written by 0.13.51 is brought up to date.
- `dartvel.android.recentsService: true` (with `launcher: true`): the build writes an opt-in accessibility service, `DartvelRecentsService`. A home app can never be the phone's Recents; once the person turns the service on in Accessibility settings, the Recents key, the Recents button or the system's Recents window opening brings the home app forward to show its own. It asks for window changes, clicks and keys only, never for what is on the screen. Turning the setting off removes the service, its resources and its manifest entry.
- `dartvel add` writes `dartvel_core: ^<this release>` into the module it generates. It wrote `^0.9.0`, which stopped below 0.10.0 and so admitted no Dartvel released since. A module already generated keeps its files and still matches its lock; `dartvel add --refresh <id>` regenerates it with the new constraint, and the lock then pins a new wrapper hash (that changed line is the only difference).
- `dartvel upgrade --project` leaves a module `dartvel add` generated as it is and names `dartvel add --refresh <id>`: its lock pins every generated byte, so editing its pubspec would read as a hand edit (DV-MODULE-016).

## 3.47.0 — 2026-11-14

- The version now follows Flutter's. From this release a Dartvel version is `<Flutter major>.<Flutter minor>.<Dartvel release>`: 3.47.0 is the first release numbered on Flutter 3.47, and the last number counts Dartvel's own releases on it. The release before this one was 0.13.51. Every published package, the CLI, the npm packages and the Homebrew formula carry the same version.
- Moving from 0.13.x: a caret does not cross the line (`^0.13.51` stops below 0.14.0), so `pub upgrade` alone keeps a project on 0.13.51. Install the 3.47.0 CLI (`npm install -g dartvel_dev@latest`, `dartvel update` or `brew upgrade dartvel_dev`) and run `dartvel upgrade --project` in the project.
- The generated backend installs the session scope `dartvel.hosts` and `dartvel.auth` describe: one `__Secure-dv_session` for hosts on one registrable domain, refused at build time when `sessionDomain` is a public suffix or not a parent of every host. Where hosts are declared, a state-changing request from an origin that is not one of them (or in `dartvel.server.cors`) is refused with 403.
- The generated client asks who is signed in at start on every target, the web included (`DV.Auth.restore()`).
- `dartvel upgrade --project` moves the Dartvel packages in a project's `pubspec.yaml`, and in modules whose source is a folder of the project, to the CLI's release and resolves them. Only the constraint is rewritten; a path, git or overridden dependency is reported and left alone, a project newer than the CLI is refused, and every file is put back if the packages do not resolve. `dartvel upgrade --plan` names it where a constraint excludes the release.
- Mounted hosts: `dartvel dev --release` serves a page on a mounted host of `dartvel.hosts` with its links to routes outside the mount pointing at the host that owns them, as the web-server binary does. They were paths the mounted host does not have, so a site's navigation and footer links on a subdomain answered 404.
- `dartvel_generator`'s retirement notice no longer names 2.0.0 as the release that removes the builders; it says a later release.

## 0.13.51 — 2026-11-13

- `DV.Platform.apps.homePresses`: Home pressed while a home app (`dartvel.android.launcher: true`) is in front, or bringing it back, so a launcher can close its drawer. The generated launcher MainActivity stamps the Home intent; activities written by earlier versions are upgraded.
- `DV.Platform.apps.recentsPresses`: Recents pressed while a home app is in front and the phone showed nothing over it (HiOS hosts Recents in its own launcher), so the app can show its own recent apps. The launcher MainActivity stamps the system's "recentapps" broadcast while visible.
- `pageScroll` is now `pageScrollToTop` on `@DVFunctionalWidget`, DVClassWidget and DartvelLayout (a clearer name; 0.13.50 shipped the old one).

## 0.13.50 — 2026-11-13

- `@DVFunctionalWidget(pageScroll: true)` generates a widget whose page has the long-page "To the bottom / Back to top" button; the generator reads annotations with attributes.

## 0.13.47 — 2026-11-13

- Web (wasm): each deferred module is fetched and instantiated once. Every page asks for the shared modules too, so preloading links re-downloaded and re-instantiated them: 812 requests in 3 s of scrolling on tools.sigmadev.digital, now 52.

## 0.13.45 — 2026-11-12

- Every site with `dartvel.seo.siteUrl` gets a `/sitemap` route (unless it defines one); sitemap.xml does not list it.

## 0.13.44 — 2026-11-12

- Version aligned with dartvel_core 0.13.44.

## 0.13.43 — 2026-11-12

- The page capture marks each page (`window.__dvCapture`) so lazy lists build every row for the page HTML.

## 0.13.42 — 2026-11-12

- `dartvel.security.pageCsp` in pubspec.yaml: the web-server binary sends it with every page, filling in `'inline-scripts'` per page, so a proxy never has to pin one build's hashes.

## 0.13.41 — 2026-11-11

- Version aligned with dartvel_core 0.13.41.

## 0.13.40 — 2026-11-11

- Version aligned with dartvel_core 0.13.40.

## 0.13.39 — 2026-11-11

- Version aligned with dartvel_core 0.13.39.

## 0.13.38 — 2026-11-11

- `dartvel.android.launcher` also puts the wallpaper behind the Android 12+ launch theme (values-v31, values-night-v31).

## 0.13.37 — 2026-11-11

- Version aligned with dartvel_core 0.13.37.

## 0.13.36 — 2026-11-11

- `dartvel.android.launcher` declares MAIN/HOME in `<queries>`: with the other home apps hidden (Android 11+), `isDefaultLauncher()` saw only the app itself and always answered yes, so an app never offered to become the home app.

## 0.13.35 — 2026-11-11

- `dartvel.hosts` redirecting hosts reach the web-server manifest (`hostRedirects`) and `dartvel dev --release` answers them too.
- `dartvel.android.launcher` declares the dock roles (dial, SMS, browser, camera, email, maps) and the home-app screens in `<queries>`.

## 0.13.34 — 2026-11-10

- `dartvel.android.launcher: true` now also shows the wallpaper behind the app (both window themes, transparent Flutter surface), keeps the home app when Back reaches its first page, and lists it on Android TV (LEANBACK_LAUNCHER, banner, leanback/touchscreen not required).

## 0.13.33 — 2026-11-10

- Version aligned with dartvel_core 0.13.33.

## 0.13.32 — 2026-11-10

- A functional widget's own dart: imports (dart:convert, dart:math) reach widgets.g.dart, so jsonEncode or math.max in a widget compiles.
- The conventions check no longer scans top-level folders the project's .gitignore excludes, such as the generated android/, so a fresh build stops flagging its own gradlew.bat (DV-CONV-016).

## 0.13.31 — 2026-11-10

- A backend function parameter named `query`, `body` or `headers` stops the build with the file, the parameter and the fix, instead of generating a client function that declares the name twice and does not compile.
- A functional widget calling a helper whose return type is a record (`List<(String, String)> facts(...)`) now compiles: the helper is qualified like any other.
- The agent docs `dartvel create` and `dartvel dev` write name the installed documentation from `~`, not the machine's home path, so a fresh project no longer fails its own DV-CONV-017 check.

## 0.13.30 — 2026-11-10

- `dartvel.android.launcher: true` makes an app eligible as the phone's home screen: the build adds HOME/DEFAULT to the launcher activity and the MAIN/LAUNCHER `<queries>` entry Android 11+ needs to see other apps, in marked blocks a later build replaces.
- Version aligned with dartvel_core 0.13.30.

## 0.13.29 — 2026-11-09

- Generated backend routes answer a thrown `DVRefusal` with its status and `{"error": message}` (not recorded as a crash); any other exception is still a bare 500. Generated typed client functions throw `DVBackendFunctionException` on any answer that is not 2xx, instead of returning the error text as the result.
- Web builds never ship Flutter's template branding. favicon.png and apple-touch-icon.png are generated with the four manifest icons from dartvel.pwa.icon (or assets/icon.png); a project with no icon gets a monogram of its name and a warning. The manifest, page title, description and iOS app title take the name, description and colours from dartvel.pwa, then dartvel.seo, never the package name, "A new Flutter project." or #0175C2. Flutter template icons left in web/ are reported.
- Version aligned with dartvel_core 0.13.29.

## 0.13.28 — 2026-11-09

- `dartvel: display: scaling:` and `screen:` in pubspec.yaml reach the app as defines on build and dev; a value the app would not understand fails the build.
- Version aligned with dartvel_core 0.13.28.

## 0.13.27 — 2026-11-09

- Version aligned with dartvel_core 0.13.27.

## 0.13.26 — 2026-11-07

- Web builds are much faster: the semantics read runs on a pool of browser windows with the app booted once per window (35 routes: 387 s to 23 s), the deferred dart2wasm compile runs beside Flutter's own, the web-server backend compiles beside Flutter and is reused when unchanged, image variants are made on isolates and kept by content, and Flutter's engine files are compressed while Flutter compiles. A 30-page sample builds cold in 277 s instead of 951 s, and in 20 s when nothing changed. `--capture-jobs` sets the window count; `--no-capture-in-app` reads every route with a fresh load.

## 0.13.25 — 2026-11-07

- Version aligned with dartvel_core 0.13.25.

## 0.13.24 — 2026-11-07

- Version aligned with dartvel_core 0.13.24.

## 0.13.23 — 2026-11-07

- Version aligned with dartvel_core 0.13.23.

## 0.13.22 — 2026-11-07

- Version aligned with dartvel_core 0.13.22.

## 0.13.21 — 2026-11-05

- Projects with a raw handler typed `Future<Response>` build again: 0.13.20's file-download check did not compile on those routes.

## 0.13.20 — 2026-11-05

- Generated servers answer a `DVExportResult` function with the file; generated clients return the `DVExportResult` (bytes, type, name) and throw on an error answer; OpenAPI describes it as a binary download.

## 0.13.19 — 2026-11-04

- Version aligned with dartvel_core 0.13.19.

## 0.13.18 — 2026-11-01

- Version aligned with dartvel_core 0.13.18.

## 0.13.17 — 2026-11-01

- The accessibility audit sees headings inside landmark wrappers: the semantics capture walks into `<header>`, `<nav>` and `<main>`, so a page whose level-1 heading is its app bar title is no longer reported as having none. Captures from the old walker are not reused.


- Before the app loads, a web page is the app's own first screen. The build captures each public route in Chrome at `dartvel.web.firstFrame.widths` (default 390, 1366, 1920), light and dark; a visitor at that width sees the picture from the first byte, with the words laid over it to select, find (Ctrl+F) and follow, and Flutter's first frame replaces it with the same pixels (under 0.1% changed in the browser test). Other widths keep the splash. `dartvel.web.firstFrame: false` turns it off.
- `dartvel --version | head -1` (or any command piped into a reader that stops early) ends quietly instead of printing an unhandled broken-pipe exception and exiting 255.

## 0.13.16 — 2026-10-22

- A backend now compiles when the app has a data model with its own pages (the default). The pages' static-path lookup named `DV.Database`, which a backend compiled without Flutter does not have, so `dartvel build web-server` failed for any such app. Found by the new browser conformance test.
- Version aligned with dartvel_core 0.13.16.

## 0.13.15 — 2026-10-22

- Version aligned with dartvel_core 0.13.15.

## 0.13.14 — 2026-10-22

- `dartvel build android` writes `DartvelDragDrop.java` and `dartvel build ios` writes `DartvelDragDrop.swift` and adds it to Runner's Sources (`android_drag_drop_bridge.dart`, `ios_drag_drop_bridge.dart`).
- The tooltip lint also judges `.dropTarget(` and `.draggable(` chains on an icon-only `DVBox`.

## 0.13.13 — 2026-10-21

- `dartvel.fileAssociations` registered at build time on every target (web `file_handlers`, Linux desktop entry + shared-mime-info, Windows registry script, Apple document types/UTIs, Android intent filters and `DartvelOpenActivity`, Tizen app controls), with per-type icons on web, Linux and Windows; `dartvel:` may name a Dart config class (`dvDartvelSection`).
- Build cache (`build_cache.dart`, `--[no-]cache`): Flutter web output and per-route semantics captures reused by content hash; the Flutter web step starts from an empty `build/web`.
- `dvServiceWorkerBuildId`: `SOURCE_DATE_EPOCH` fixes the service worker's build id.
- Generating a native folder removes what the vendor embedders' `create` adds besides it too, and cleans up after a `create` that fails (`dvGeneratePlatformScaffold`).

## 0.13.12 — 2026-10-21

- Generate Media3/CameraX Java, inferred camera permissions and dependencies for Android media call sites; remove unused generated bridges on rebuild.
- Write `dartvel.appShortcuts` into each target at build time: the web manifest's shortcuts, Android `shortcuts.xml`, iOS `UIApplicationShortcutItems`, Linux desktop actions.

## 0.13.11 — 2026-10-21

- A server built without Studio (switched off, or compiled out of a release) answers `/_dartvel/pages` with an empty list. 0.13.10 fixed the development server only; the generated server, which a web-server binary runs, still answered 404 on every page load.


## 0.13.10 — 2026-10-21

- `dartvel.startRoutes`: the page an installed target opens on (`{linux: /editor}`); a route that is not a page fails the build.
- `dartvel build` shows why generating the client failed instead of only that it did.
- `@DVAppRoot` and `@DVBoot` functions may carry another annotation, such as `@pragma('vm:entry-point')`.
- Generating a native folder removes what `flutter create` adds besides it (a counter-app `test/widget_test.dart`, `.metadata`).
- The launcher and window title fall back to `dartvel.seo.siteName` when `dartvel.pwa` has no name.
- A web-server build without Studio answers `/_dartvel/pages` with an empty list; the web app asks on every page and every visitor's console showed a 404.


## 0.13.9 — 2026-10-20

- Ordinary pages carry request-time data in their first document: export `dartvelRoutePageData` (route pattern -> resolver) from `lib/backend/page_data/index.dart`; `DVPageData.document` holds typed headings, paragraphs and links (`DVDocumentBlock`), escaped, with unsafe link schemes written as text. The file may not import Flutter (`DV-PAGE-010`).
- A backend function returning a model, or a model holding models, encodes (`dvToEncodable`); the server registers the application's models at startup. Before, `jsonEncode` failed on the generated extension `toJson`.


## 0.13.8 — 2026-10-20

- CSV import reads what export writes: a quoted value keeps its commas, quotes and line breaks (`dvParseCsv`, `dvSplitCsvRecords`), and resumable CSV chunks are cut by record. An app's own `exportCsv` file with a note like "first, second" could not be imported back.
- Fields typed `List<T>`, `Map<String, T>` or another model are rebuilt from JSON element by element (nested models through their own parser) instead of a cast that threw on decoded JSON.


## 0.13.7 — 2026-10-18

- `DVModifier.maxWidth`/`maxHeight` hold inside a column that stretches its children: the bounded box sits at the start edge instead of being forced to the full width (a lead paragraph capped at 680 ran 1,270 pixels). Under loose constraints nothing changes; `.centered()` still centres.
- `@DVBoot` bodies are lowered outside `abstract final class DV`, into a top-level `_dvBootSteps` list, so an app name that matches one of DV's statics (`Session`) resolves to the app's own.


## 0.13.6 — 2026-10-17

- `DVIconButton` is removed: an icon-only control is `DVBox(Icon(...), DVModifier().tooltip(...).onTap(...))`, with `.minimumTapTarget(width: 48, height: 48)` for touch. It stretched to fill whatever held it (an eye icon filled a password field).
- `DVAuthAppearance.frameBuilder` draws an app's own sign-in screen around the framework form; `signInTitle`/`signUpTitle`; `dartvel.auth.forgotPassword` links the sign-in form to the app's reset page; narrow screens show the brand.
- `DVBox.row` honours an explicit `crossAlign: .stretch`; an unset row still centres.


## 0.13.5 — 2026-10-17

- `@DVBoot` runs in every entry its code can run in: the app, and the web server, worker and cron processes, through one runner in dartvel_core (`DVBootStep`, `dvRunBoot`). A hook in a file that imports Flutter stays in the app; naming `server` from one is refused (`DV-RUN-008`).

## 0.13.4 — 2026-10-17

- Generation copies enums only from `lib/models` files that declare a data model; another file there keeps its own enums, so importing it beside the barrel compiles again.
- The prebuilt auth pages show a `dartvel.pwa.icon` (or `dartvel.auth.heroImage`) from the `web/` folder on the web, instead of a silent 404 on `/assets/web/...`.

## 0.13.3 — 2026-10-17

- An `@DVAppRoot` may wrap the project's own `@DVFunctionalWidget` (the application entry imports the generated widgets).

## 0.13.2 — 2026-10-15

- Generates with `generatePages`; `migrate-code` rule `generate-pages`.

## 0.13.1 — 2026-10-15

- `dartvel.hosts` in pubspec.yaml: validated by generation (a problem fails the build), carried into the web-server manifest, and installed in the client as a const `dartvelHosts` table with `dvUseHosts`, only when declared. The web-server sitemap lists each page at its public URL, pages take their host's `name`, and its `description` where they declare none. `dartvel dev --release` serves hosts as the binary does; `dartvel build web` warns that hosts need the web-server build.

## 0.13.0 — 2026-10-15

- `DV.run(args)` entry template, `@DVBoot`/`@DVAppRoot` generation and the typed `DV` facade.
- `middleware:` fields on `@DVPage` and `@DVBackendFunction`; typed model arguments and returns in backend functions.
- `dartvel doctor --conventions` and `dartvel build --strict` (DV-CONV-001..011).
- Host routing manifest for web-server builds; minifier fix.

## 0.12.2 — 2026-10-14

- The page capture keeps text fields: each is a labelled input in the server-rendered HTML, a password with the eye.
- `dartvel metrics --token` sends `DARTVEL_METRICS_TOKEN`.

## 0.12.1 — 2026-10-14

- Adding a data model field with a declared default now reads older missing or null values through that default; generated SQL migrations backfill literal defaults, and a required field with no default fails with the model, field and record key in the error.

## 0.12.0

- **Breaking (paid targets):** the build targets Flutter does not officially support now need a paid Dartvel Cloud plan, and their code has left this repository: `visionos`, `horizon`, `chrome-extension`, `firefox-extension`, `vscode`, `telegram` (`dartvel build telegram` and `dartvel dev telegram`), the terminal targets (`linux-cli`, `macos-cli`, `windows-cli`, `fuchsia-cli`, each also `-tui`) and `fuchsia`. On a free install `dartvel build <target>` exits 69 with what the target is, `dartvel build <target> --cloud` and `dartvel targets add pro` (which adds the private `dartvel_targets_pro` package as a dev dependency); `dartvel doctor --target` answers the same way, and `dartvel build all` builds only free targets. `dartvel engine --os fuchsia` is gone with the Fuchsia target, and a `web` or `web-server` build of a project that declares `dartvel.telegram` no longer loads Telegram's SDK. Free targets are unchanged: Android, Fire OS, iOS, web and web-server, Windows, macOS, Linux, Sony eLinux, tvOS, Tizen and webOS. The runtime APIs that go with them are paid too: see the next entry. Dartvel 0.11.5 and earlier built every one of these targets in the open and remain MIT licensed.
- **Breaking (paid runtimes):** the runtime APIs behind those targets now need a paid Dartvel Cloud plan from the next release, and their code has left this repository for the private `dartvel_runtimes_pro` package: `DV.Platform.telegram`, `DVTelegramFrame` and the rest of the Telegram host API, Telegram sign-in (`DVTelegramAuthProvider`, `DVTelegramInitDataValidator`), Telegram Stars purchases (`DVTelegramStarsAdapter`), `DVTelegramConfig`, the XR runtime behind `DV.Window` (`DVXR`, `DVSpatialSession`, `DVSpatialCapability`, `DVXRConfig`, `DV.Test.fakeXR` and the rest of `xr/`), `DVTerminalSurface` with terminal size and graphics negotiation (`DV.Platform.terminal`) and `DVBrowserExtension` (`DV.Platform.browserExtension`). They plug into new public extension points that stay MIT: `DVPlatformHost` (`DV.Platform.registerHost`), `DVWindowSpaceBackend` (`DVWindowManager.registerSpaceBackend`, with `DVWindowOptions.space` and an opaque `DVWindowingCapability.spatial` replacing the XR-typed options and capability), `DVAttachedSurface` (`DV.Platform.useRenderSurface(surface, attached: ...)`, `DV.Platform.attachedSurface`), `DVWindowSharedStore.reserveNamespace` and the `dartvel_runtimes.yaml` manifest the generators read. With no package, a volume or immersive window is a page that says `DV-WINDOW-014`/`015`, the browser-extension flags are false, and `dartvel.telegram` stops generation with exit 69; `dartvel targets add runtimes` (or `add pro`) adds the package. A `dartvel:` section that configures a runtime may not hold a key that reads as a secret. `DVStore.telegram` and the `telegram` / `telegramStars` product fields stay as the identifiers of an invoice-writing store. Dartvel 0.11.5 and earlier shipped all of this in the open and remain MIT licensed.
- `package:dartvel_cli/build_targets.dart`: the public extension point for targets the CLI does not build itself. A `DVBuildTarget` either builds itself or rides a free platform's pipeline through `DVPlatformVariant` (extra Flutter arguments, steps left out, hooks before and after the Flutter build); a package names its targets in `dartvel_targets.yaml` and the CLI runs the build through the package's executable. `dartvel targets` lists what an install can build.

## 0.11.5

- Generated web-server binaries serve cached public pages; routes accept `cache: false`.

## 0.11.4 — 2026-10-08

- `dartvel.scene3d.enabled`: the build switches Flutter GPU on in each platform's files and the generated runtime installs `dartvel_scene`; turning 3D on without the package is refused with the fix.
- Generated FFI and Apple modules use `hooks` 2 and `native_toolchain_c` 0.19.4.
- New projects use the 0.11.4 package family.

## 0.11.3 — 2026-10-08

- `dartvel.redirects`: redirects declared in pubspec (301/302/307/308), written to the web-server manifest and answered before routing.
- A backend function returning `String` is read as the response text on the client, never JSON-decoded.
- New projects use the 0.11.3 package family.

## 0.11.2 — 2026-10-07

- `dartvel upgrade` installs the latest CLI transactionally (download, checksum, PATH repair, old binary removed, full rollback on failure).
- Native folders are ephemeral: `dartvel create` makes none and enables every platform; `dartvel build`/`dev` generate the platform folder they need. Default icon `assets/icon.png`.
- Launcher name and icon from `dartvel.pwa` on Android, Fire OS, iOS, macOS, Windows and Linux.
- The web-server manifest carries the sign-in route; old captures of guarded routes are deleted before a build.
- New projects use the 0.11.2 package family.

## 0.11.0 — 2026-10-05

- Unify create/init adoption behavior, refresh coding-agent rules and architecture documentation, and declare file-storage permissions in native builds.
- New projects use the 0.11.0 package family.

## 0.10.0 — 2026-10-02

- **`dartvel.webPrerender` is gone.** It was read and never used: every web
  build prerenders and web-server renders on request. A project that still
  sets it gets one deprecation warning from the build and from `dartvel
  doctor`; nothing breaks.
- The generator reads `@DVBackendFunction(aiTool: ...)` with a bracket- and
  string-aware scan, so a description containing brackets no longer drops the
  tool silently.
- `dartvel admin grant` and `revoke` accept an email and resolve it to the
  account id, and refuse an email no account has. Before, an email was stored
  as the account id and reported as granted, and Studio still refused the
  person.
- The Studio browser check counts a crash as a failure and lists the checks
  that did not run.

- **Sensitive fields are write-only, not hidden.** The generated client
  registers each `@DVModel.sensitiveField()` (unless `showInForms: true`) as
  a write-only form field, so `Model.Form()` draws it like a password field.
  The GraphQL `save<Model>` mutation takes it as an optional argument and
  keeps the stored value when it is left out or empty. Before, the mutation
  replaced it with the generated default, so an update through GraphQL
  blanked it. It is still not a field of the GraphQL type. Studio's model
  specs mark `encrypted: true` fields, so Studio seals a value before it
  stores it.

- **A data model may be called `Post`, `Route`, `Get`, `Put`, `Delete` or
  `Patch`.** Those are also dartvel_core's HTTP annotations (and `Route` is
  Flutter's), and the generated client imported the framework unprefixed
  beside the models, so such a project did not compile: "'Post' is exported
  from both". A generated client function returning one compiled against the
  annotation instead. The barrel, the router, the functional widgets, the page
  bodies and `functions.g.dart` now hide the application's model names from
  every framework import and export, the client functions import the models
  they name, and the router refers to Flutter's `Route`, `RouteSettings` and
  `Page` by prefix. The model is the only `Post` an application sees; a page
  that also imports Flutter's widgets library hides `Route` from it, as with
  any two libraries that share a name.

- **The build no longer overwrites an `.htaccess` somebody took over.** The
  generated file said it was only created when absent while every build
  rewrote it. Dartvel now rewrites only its own copy (first line
  `# Written by dartvel build web.`), so fixes to the generated rules still
  reach every project; delete that line to keep your edits, or keep your own
  in `web/.htaccess`, which wins as before. The header says so.

- **`Model.Form()` never shows a sensitive field.** The form drew an input
  for every field the model's internal serializer carried, so a
  `@DVModel.sensitiveField()` appeared on the generated form prefilled with
  its value, while a `DVForm.builder` form hid it. The generated client now
  registers the fields a form may show (`registerDVModelFormFields`), and the
  form neither draws, prefills nor accepts a value for any other: an edit
  keeps the stored value as it was. `showInForms: true` still puts a field
  back.

- **The documentation site is off unless `pubspec.yaml` turns it on, and
  compiled when it is.** `dartvel.docs.enabled: true` makes a build compile
  `DVDocsApp` for `dartvel.docs.path` (default `/docs`) with the document
  beside it; nothing else does, for any application or profile.
  `dartvel.docs.access` is `studio` by default: a `web-server` build carries
  the site in a section of the binary of its own and serves it behind Studio's
  sign-in and grant, and refuses when it serves no Studio. A static `web`
  build carries only an `access: public` site, at its mount, and refuses one
  behind Studio, which a static host cannot keep. Either build refuses a mount
  that an application page is at or inside, naming the page's file. See
  `docs/docs_options.md`.
- `dartvel docs --serve` compiles the site for the root of its loopback port,
  where it serves it. It was compiled for `/docs/`, so the shell asked the
  server for `/docs/flutter_bootstrap.js` and got the shell back.

- **`dartvel docs` writes a document, not nine pages of hand-written HTML.**
  It emitted `index.html`, `models.html`, `functions.html`, `routes.html`,
  `jobs.html`, `policies.html`, `modules.html`, `diagnostics.html` and a page
  per decision record, each with a stylesheet and a stylesheet link and an
  `<a href>` for every link -- hand-authored markup with the framework's own
  theme nowhere in it, growing a second name for every page the graph already
  had. It writes `docs.json` now, beside `graph.json`, and the site is
  `DVDocsApp`: pages, tables, lists, code and the navigation are all values in
  a payload an application draws. Three consequences worth stating: a doc
  comment is a sentence somebody wrote and is carried verbatim, so the payload
  contains whatever a comment contains and a test asserts exactly that rather
  than escaping it; a link is a `DVDocsTarget` naming a page id and an anchor
  in it, so it cannot break by pointing at a file that moved; and the block
  kinds and span kinds are enumerated in `docs_site_test.dart`, because an
  unknown kind is the one thing that could make the document mean something
  other than what it says. The types themselves moved to `dartvel_core`, next
  to the app that draws them: the two packages do not depend on each other and
  a wire format declared twice is one half can change on its own.

- **The build writes one file into the admin root, and it is the graph.** It
  wrote four: a static dashboard, its stylesheet, its script and the graph.
  The dashboard was hand-authored HTML emitted by a build step, and the very
  next step of the same build compiled `DVStudioApp` into the same root and
  deleted all three by name -- so the build authored a page, a stylesheet and a
  script that could never be opened by anybody. `graph.json` is what survives
  and all three readers of it are runtime ones: Studio's site map, task and
  module sections, and the server taking its worker queue names from it. The
  columns those sections show now live in `dartvel_flutter`, next to the
  sections that read them, and this test now holds the producer side of that
  contract -- that a real `DartvelProjectGraph` has each key its readers ask
  for, with a value in it. `studio_build` still deletes the three files, so a
  `build/web` from before this has no dashboard left sitting beside Studio.

- **A failed navigation goes to the app's offline page, and a host's
  not-found document is a copy of the app's.** The build wrote both pages as
  hand-authored HTML with inline CSS, in a colour sanitised out of the
  project's own theme, and the worker served the offline one from the cache
  for as long as the cache lived. It now redirects to `/offline` with the
  path being opened as `from` -- never to itself -- and `404.html` is a copy
  of the `404/index.html` the build rendered. Both routes are out of
  `sitemap.xml`: a crawler spends a request on each address in one, and two
  of those would end on a page whose whole content is that something went
  wrong. `404.html` moved out of the PWA block, so a project with
  `dartvel.pwa.enabled: false` has one.

- **`/404` and `/offline` are routes in every generated client**, drawn by
  `DVNotFoundPage` and `DVOfflinePage`. They were documents the build wrote by
  hand at build time: two pages outside the router, with no theme, no capture
  and no editor, and the offline one could not have been a page in principle,
  being served exactly when the network is gone. As routes they prerender
  through the same `dvRenderRoutePage` as every other page. Neither is in
  `dartvelRouteManifest` or `DVRoutes` -- those are the pages the application
  wrote, and a crawler should not be handed two URLs that exist to report a
  problem -- so `dvNotFoundRoute` and `dvOfflineRoute` are how they are named.
  A page at either path is the application's and gets no generated route.
- **Studio is part of the application.** The generated router mounts
  Studio's routes at `dartvel.admin`'s mount behind the `dartvel.studio`
  define, and generates none when Studio is turned off. `dartvel build
  web-server` passes the define when it serves Studio, moves the parts only
  Studio's screens load out of `build/web` into `build/studio/parts`, and the
  binary carries them in memory in a section of its own. A static
  `dartvel build web` never carries Studio, and a build whose Studio code
  would be public is stopped.
- The separately built Studio (`dvBuildStudio`) and the static admin
  dashboard are gone; `build/studio/data` holds only the graph and page
  structures Studio reads through its API.
- `dartvel preview` serves Studio as the binary does. `dartvel dev` runs
  Studio as a route of the web app, with Flutter's development server
  passing `<mount>/api/` to the backend.

## 0.9.4

- The splash is back while Flutter boots. 0.9.2 showed a page's crawler text as
  the page until the first frame; visitors now see the splash, as before 0.9.2.
  The text stays in the document for crawlers, find, print and no-JS visitors.

## 0.9.3

- **Studio pages and data models reach every project:** `dartvel admin generate`
  opens Studio over the project's own compiled routes and models, the router
  generates `dartvelPagePreview`, and `dartvel dev` can write designed models
  to `lib/models` as `@DVModel` declarations.

## 0.9.2

- **Adopt Dartvel without changing routers: go_router, auto_route or
  Flutter's Navigator.** The generated client has `dartvelOnGenerateRoute`
  for Navigator 1.0 and `dartvelPageFor` for Navigator 2.0, and
  `dartvelAutoRoutes` in a project that depends on auto_route. `dartvel init`
  says which router an app uses and how to mount into it, and names any other
  router with the three it could be.

- **The web page shows its own text and a loading bar before Flutter
  starts.** The text the build writes for crawlers is the page until the
  first frame, over the splash colour, so the largest contentful paint is
  that text. A thin bar across the top follows real progress (the compiled
  app, the renderer, a font), creeps between milestones and completes on the
  first frame; it is a `progressbar` to assistive technology and still under
  reduced motion. On by default: `dartvel.splash.progress: false` turns it
  off, `splash.progressColor` colours it. `main.dart.js` is preloaded from
  the head. See docs/web-performance.md for the numbers.

## 0.9.1

- The web-server build writes each route's page into its manifest, and
  `dartvel preview` renders it with `dvRenderRoutePage`, as the static build
  does.
- The PWA service worker leaves Studio and API reads to the browser.
- The semantics capture gives each route 120 seconds and three tries.

- **`dartvel create <folder>` names the project the way `flutter create`
  does.** The folder is created and names the package; `--name` is gone and
  `--project-name` overrides the folder's name, refusing a name that is not a
  valid package name with the one it would suggest. With no folder, `create`
  asks whether the current folder is the one, and typing a name creates that
  folder instead. `dartvel init` in a folder with no project does the same; in
  an existing project it still adds Dartvel to it.

## 0.9.0

- **Placement follows call sites: every module source reaches more platforms.**
  A Dart package that needs `dart:io` carries its asynchronous calls from the
  browser to a generated backend route, behind the policy the application
  names in `dartvel.modules.<id>.backendPolicy` (DV-MODULE-021 without one).
  C and Rust compile to WebAssembly for the browser when the module is
  generated, and functions of numbers are real there. npm packages and
  WebAssembly binaries run on the Linux, macOS and Windows desktops in the Node
  `dartvel build` copies into the bundle. A Swift package that imports no
  Apple framework runs on Linux, Windows and the backend; one that does names
  the import. `--elsewhere` still opts out.

- Generated modules depend on `dartvel_core ^0.9.0`.

## 0.8.0

- **`dartvel add pub:`, `git:` and `path:` wrap a Dart package as a module.**
  The package's public functions that every environment can call become
  `DV.Modules.<id>`, with the outcome of each on native, web and backend
  declared in the generated pubspec and a carrier per environment chosen at
  compile time, so a package needing `dart:io` still compiles for the web and
  throws `DVModuleUnavailable` there. The archive is checked against the
  sha256 pub.dev publishes, the source and the generated wrapper are pinned
  in `dartvel.module.lock`, and `--elsewhere noop` makes the calls that
  cannot run do nothing instead.
- **`dartvel add` wraps an npm package, a C library, a Rust crate, a
  WebAssembly binary, a JVM library and a Swift package or CocoaPod.**
  `npm:` runs in a browser through a dynamic `import()` and on the backend
  in Node; `c:` and `cargo:` are built for the target by the module's own
  hook and bound with `@Native`; `wasm:` is instantiated by the browser or by
  Node, 64-bit integers crossing as BigInt; `maven:` and `jar:` are called
  over JNI through `package:jni` on Android; `swift:` and `pod:` are exported
  to the C ABI by a generated shim and built with Xcode's toolchain for iOS
  and macOS. Each download is checked against its registry's digest. What
  cannot cross -- a callback, a generic, an instance method, a pointer whose
  owner nobody named (DV-BIND-003) -- is listed with the reason. A module for
  some targets declares them, and the build refuses a call from another
  (DV-MODULE-014, now per platform).
- **`dartvel build` refuses a module call it can see cannot run there**
  (DV-MODULE-013), and one to an operation that declares nothing for the
  target (DV-MODULE-014).
- **`dartvel inspect modules [--json]`** reports each module's kind,
  surface, operations and pin, and a hand-edited wrapper as DV-MODULE-016.

## 0.7.1

- Released with dartvel_flutter 0.7.1, which fixes Esc on a web page; no
  changes in this package.

## 0.7.0

- **Fixed: `privacy.g.dart` no longer imports `framework.dart` unused.** A
  project with no data model declaring a subject, retention or sensitive
  field got a warning from its own analyze.
- **Fixed: `dartvel init` checks a project against what the packages really
  depend on.** Its table left out dartvel_core's `path` and still named
  dartvel_core ^0.5.0 for dartvel_flutter; the core constraint now follows
  the release.

- **`dartvel routes` writes an AsyncAPI 3.0 document** for the application's
  `DVWebhookEvent` declarations into `lib/dartvel_client/asyncapi.g.dart`, and
  the generated backend serves it at `<apiBasePath>/asyncapi.json`. A
  declaration whose name is not a string literal stops the build
  (`DV-WEBHOOK-010`).
- **`dartvel.webhooks` reaches the server.** The build reads it with the
  runtime's reader and stops on a block it cannot honour (`DV-WEBHOOK-009`);
  the web, worker and cron roles install it at startup.

- **Breaking: every data model under `lib/models/` gets public pages unless it
  says `generatePages: false`.** Models that stand for accounts,
  sessions, credentials or audit records, rows that are their own privacy
  subject, tenant-scoped models, models with a protected or no `String` key and
  models whose route an application page already serves are skipped with a note
  in the build log. The generated page, static paths and page spec keep
  sensitive and subject fields out, ask the model's `view` and `viewSensitive`
  policies, and the static-path resolver registers the `@DVPolicy` classes
  before it runs.

- **Ctrl+F finds text on a built web page.** Every page `dartvel build web`
  writes carries its text in `hidden="until-found"` sections, one per
  paragraph, that the browser's find searches. Before, the block was
  `display:none`, which find skips. Printing and the no-script view are
  unchanged.
- **`@DVPage(findable: false)` reaches the page shell.** The generator
  writes it into the page's `DVPageScaffoldSpec`, like `selectable`.

- **`dartvel.cache` is read and wired.** `DartvelConfig.cache` checks the
  block (`DV-CACHE-001` to `003`), and the generated server opens the store in
  every role before it serves, works or ticks anything, refusing to start with
  `DV-CACHE-004` or `005` when it cannot.
- The generated client barrel hides the Redis and Memcached clients,
  `DVCacheTags` and the config reader, and exports the cache adapters, which
  `DV.Cache.withAdapter` switches to in code.

- **The generated server runs change capture from `dartvel.capture`.** Web,
  worker and cron processes configure it over the application database before
  `DV.Privacy`; the process that ticks the schedules runs the capture pass, a
  process given no role runs the delivery and backfill jobs itself, and a
  worker works each destination's queue beside its own.

- **`dartvel.capture` is read with the project's configuration**
  (`DartvelConfig.capture`), so a declaration the server could not honour
  stops `routes`, `build` and `dev` (`DV-CDC-006`, `DV-CDC-007`), and the
  build checks each destination's data models are captured (`DV-CDC-008`).

- **Breaking: `@DVModel(capture: true)` no longer generates
  `Model.backfillTo(consumer)`.** The server backfills a destination that has
  never been copied to. The model's server spec carries `capture: true`
  instead, and `ModelGenerator.generate` answers the captured class names.

- **An erasure reaches a captured data model's log and copies.** Its
  `privacy.g.dart` registration names the capture log, and `dartvel privacy
  erase` gives it one over the database it walks.

- **Breaking: an offline data model no longer generates `offlineStore()` or
  `offlineRemote()`.** Its `save()`, `destroy()`, `find()` and `all()` go
  through the device's copy and queue, it gains `syncState`, and it registers
  with the offline runtime as the application starts.
- **The generated runtime sends the offline queue**: `configureDartvelRuntime`
  installs it with the platform's device store, this backend's replay route
  and `DV.Platform.network`.
- **The generated backend asks a policy about its own class.**
  `backend_policies.g.dart` gains `dartvelOfflineResources`, built from each
  server-side policy's resource constructor, and the replay route passes it.

- **Generation inputs may be written with primary constructors.**
  `@DVModel() class const _Order({required final String id});` generates
  what the same model written with fields and a constructor generates, byte
  for byte, including `@DVModel.sensitiveField()` and the other field
  annotations on a parameter. Jobs, policies, privacy, the project graph and
  the docs site read the new shape too. Old-style inputs are unchanged.
- **Generated models, test factories, facets, job payloads and functional
  widgets are declared with primary constructors**, as is the model
  `dartvel db pull --local` suggests. Their constructors take the same
  arguments as before.

- **Breaking: the SDK floor is Dart 3.13.0 and Flutter 3.47.0.** Dart 3.13
  is the first release with primary constructors
  (`class Point(final int x, final int y);`), which the `dartvel create`
  scaffold, the samples and generated data models are written with; on Dart
  3.12 they are a compile error. Flutter 3.47.0 is the first stable release
  that ships Dart 3.13.0. Raise `environment: sdk:` to `">=3.13.0 <4.0.0"`
  and upgrade Flutter before taking this release.

## 0.6.2

- Documentation only: install the CLI with `dart pub global activate
  dartvel_cli` first, then Homebrew, the release binaries, dev_dependencies
  and npm.

## 0.6.1

- Declares the platforms it supports in pubspec.yaml, so pub.dev lists
  them instead of inferring them from platform-specific imports. No code
  changes.

## 0.6.0

- **`dartvel doctor` no longer warns about a directory a project does not
  need.** A project with no models printed `[!] lib/models missing` and then
  "All system checks passed!" underneath it. An absent pages, backend
  functions or models directory is now reported with `[-]` as information,
  and the directories checked are the project's configured `pagesDir`,
  `backendDir` and `modelsDir` rather than the defaults.

- **`dartvel dev` serves Studio.** The development backend mounts Studio at
  `dartvel.admin.path` (`/__studio`), compiled in the background into
  `.dart_tool/dartvel_studio` and rebuilt when dependencies change, over the
  project's generated models and database. dev prints a development grant
  link once Studio is compiled; only the browser that opens it gets in, and
  a backend restarted on a change keeps honouring it.

- **`dartvel preview` serves Studio's data, not only its files.** The mount
  is answered by the same `DVAdminServer` the web-server binary mounts, over
  the models the generator described and the project's database
  (`DATABASE_URL`, else the SQLite file `dartvel.database` names), and
  `/_dartvel/pages` serves the pages Studio published. It is open only to the
  browser that opens the development grant link preview prints.

- **The generated backend serves the pages Studio published.**
  `/_dartvel/pages` is answered ahead of the admin and the application's
  routes, so the web app can read them.

- **Studio's model specs say what a field can hold.** A field whose type is
  an enum declared among the models carries its values, and a String or int
  field named `<model>Id`, `<model>Slug` or `<model>Key` for a declared model
  carries the relation.

- **A mounted module's models are in Studio.** A module's generated
  `dartvelStudioModels` names the module and resolves its table through the
  mount, and the generated backend hands every embedded or backend-only
  module's specs to the admin beside the application's own.

- **`dartvel capture pty` runs on macOS and Windows, and can end with Ctrl+C.**
  It called util-linux `script -e -c`, which BSD `script` reads as a file name,
  and Windows has no `script`; there it now opens a ConPTY pseudo console
  through `dart:ffi`. `--interrupt` types Ctrl+C at the end of the window and
  fails unless the application exits 0, which is the difference between a
  terminal app that started and one that gives the terminal back.

- **`dartvel build macos-cli` and `windows-cli` get as far as the embedder.**
  Both ran `flutter build linux` first for native-asset compiler settings that
  only a Linux project reads, which neither host can run. On Windows the
  embedder was looked for without `.exe`, and its absolute path, built with
  `/`, was handed to `where` because the path check asked only for `\`, so an
  installed embedder read as missing and the target skipped.

- **Middleware declared with a typed list runs.** `@DVUseMiddleware(<DVMiddlewareKey>[...])`
  was read as declaring nothing: the reader wanted `[` straight after `(`, so
  the route was served with no auth, no rate limit and no headers, and the
  build succeeded. The typed form and `const` are read now, on backend
  functions and pages alike, and an unknown key in them fails the build.

- **A cloud build brings a macOS app home runnable, and web-server builds on
  the worker OS asked for.** `dartvel build <target> --cloud` wrote every
  download as a plain file: a macOS app lost its Mach-O's executable bit and
  the links its frameworks reach `Versions/Current` through, so it did not
  launch. Programs now come back executable and links come back as links.
  `--cloud-os linux|macos|windows` builds `web-server` on that worker, since
  the executable is for the host that compiled it; other targets refuse it.

- **Model pages resolve against the project's database at build time, or
  say plainly why not.** The resolver configured no `DV.Database`, so every
  `generatePages` model logged `Bad state: DV.Database has no configured
  adapter`, once per build step. It now uses `DATABASE_URL` or the SQLite file
  `dartvel.database` names; with neither it logs one line naming the models
  and how to give them a database, and a build resolves the pages once.

- **The project graph lists every route the router serves.** The Studio routes
  tab, `dartvel inspect` and `dartvel mcp` read it, and it listed only files
  under `lib/pages`: the prebuilt account pages (`/login`, `/sign-up`,
  `/account/*`) and the routes a mounted module contributes were served and
  never shown. Each route now carries a `kind` (`page`, `account page`,
  `module page`) and, for a module page, its `module`.

- **`dartvel.notFoundRedirect` is applied, and the 404 page uses the app
  theme.** The generated redirect tested `state.error`, which go_router never
  sets on a top-level redirect.

- **`dartvel build web-server` tells the app its server keeps the accounts.**
  It passes `--dart-define=DARTVEL_WEB_SERVER=true`, so an application that
  configures the in-memory development auth provider still signs people in
  through the binary's `/api/auth/sign-in` rather than in the browser tab.
  The generated runtime also calls the API on the page's own origin in that
  build, rather than `dartvel.prodBackendHost`.

- **A web-server binary can sign people up and in, so a granted account can
  open Studio.** The generated server served sign-up and sign-in and installed
  no provider behind them, and a web-server binary runs no application code
  before it starts, so every call answered 503 and `dartvel admin grant` had
  nobody to grant. A server with a database now keeps accounts in it with
  `DVDatabaseAuthProvider` when the application installed no provider of its
  own; one it did install is still the one used, and a server with no
  database still answers 503.

- **`dartvel publish` is removed; store submission is `dartvel deploy
  --store`.** `dartvel deploy` already shipped a web build and a server, so a
  second verb for shipping an application was a second place to look. There
  is no alias: `dartvel publish` is the unknown-command error.
  `dartvel deploy --store play|appstore|testflight|firebase-app-distribution`
  takes `--dry-run`, `--artifact`, `--cloud` and `--cloud-token`, refuses
  `--target`, `--provider`, `--functions` and `--function-target`, and the
  store options are refused without `--store` rather than ignored.
- **Stores are declared under `dartvel.deploy.stores.<store>`**, by the name
  `--store` takes. A `dartvel.publish` block is refused before anything runs,
  naming the key each store moved to.
- **`--provider firebase` is refused; Firebase Hosting is
  `--provider firebase-hosting`.** Firebase is a host and a tester store, so
  the bare word names neither, and the refusal names both.

- **A streaming backend function sends JSON events.** The generated server
  wrote each value with `toString()`, so a `Stream<Tick>` went out as
  `Instance of 'Tick'`, which the client dropped without a word, and a string
  with a newline in it arrived as two events. Each event is now one JSON value,
  which the generated client decodes into the declared type.

- **A backend function can return a type of the application's own.** The
  generated client copied the function's return and parameter types into its
  signatures and imported none of them, so `Future<Tick>` or `Stream<Tick>`,
  with `Tick` in a file of the application's, gave a client that did not
  compile. `functions.g.dart` now imports each application file the function
  imports that declares one of those types.

- **`dartvel build web` removes the pages of routes that are gone.**
  `build/web` is not emptied between builds, so a route removed from the
  application kept its `index.html` there and was uploaded with everything
  else. A rebuild now deletes a route page it wrote before for a route that no
  longer exists, and its folder when that is left empty. Files Flutter copied
  from `web/`, and HTML Dartvel did not write as a route page, stay.

- **`dartvel test --watch` watches.** It handed `--watch` to `dart test` or
  `flutter test`, neither of which accepts it, so the command failed at once.
  It now runs the suite, then reruns a changed test file on its own, or the
  suite for any other Dart change, until Ctrl+C.

- **`dartvel deploy --store play` and `appstore` have something to upload, locally
  and with `--cloud`.** `dartvel build android --format aab` writes the bundle
  Play takes and `dartvel build ios --format ipa` the IPA App Store Connect
  takes. The plan now uploads whichever `.ipa` Flutter wrote, whatever it is
  named, and reads a Play service account key from
  `DARTVEL_PLAY_SERVICE_ACCOUNT` when that names one. `--store play --cloud`
  builds an App Bundle, and `--store appstore --cloud` and `testflight --cloud`
  build a signed IPA on a macOS worker; the declaration is checked for the
  worker's operating system before anything is sent.

- **Studio is closed to signed-in customers.** The generated backend served
  the admin on a release mount to any signed-in session. It now installs
  `DVStudioGrants` over its database, so Studio opens only for a person
  granted `Studio.access`, or allowed by the application's own
  `registerAction('Studio.access', ...)`. Nobody is granted by default.
  Anybody else gets what a route that does not exist gets. A
  `--profile development` build still serves the admin with no sign-in.
- **`dartvel admin grant <user-id>`, `revoke` and `list`** manage who may
  open Studio, in the database the application runs with: `--database` for a
  SQLite file such as a web-server binary's `dartvel_data/data.db`, else
  `DATABASE_URL`, else `dartvel.database`. `--tenant` names the tenant the
  account signs in on. A database file that does not exist is refused, not
  created.

- **`dartvel build android --format aab` and `dartvel build ios --format ipa`
  build the packages the stores take.** An App Bundle is `flutter build
  appbundle`, written to `build/app/outputs/bundle/<mode>`. An IPA is `flutter
  build ipa`, signed with the project's Xcode signing or with
  `--export-options-plist`, and written to `build/ios/ipa`; `--no-codesign`
  builds the unsigned archive in `build/ios/archive`. A format on the wrong
  target, an IPA with `--simulator`, and the signing options without
  `--format ipa` are refused before the build starts. `--cloud` sends the
  format and the signing choice with the build.

- **`dartvel updates release`, `patch` and `rollback` take `--patch-source`.**
  With a URL or a directory they work against a patch source the project
  hosts instead of Shorebird's service: release builds with Shorebird's
  Flutter at the project's Flutter version and keeps each architecture's
  compiled Dart; patch diffs each architecture against its release with
  Shorebird's patch tool and publishes the diff with the SHA-256 of the
  patched library, over HTTP with `DARTVEL_UPDATES_TOKEN`; rollback marks a
  patch rolled back on every architecture. The generated backend -- and so
  the web-server binary, which keeps patches in `dartvel_data/updates` --
  serves that patch source whenever `shorebird.yaml`'s `base_url` names
  anything but Shorebird's service. Android only.

- **iOS, macOS and Linux development builds pair with `dartvel dev`.**
  `dartvel build ios|macos|linux --profile development` writes a native
  tunnel (Objective-C on Network.framework, C++ on GIO) compiled into Debug
  builds only. iOS opens the `dartvel-dev://` link through the scheme a
  Debug-only `Info-Development.plist` declares; Linux takes the link as its
  launch flag. `dartvel build ios --simulator` builds for the simulator.

- **Pairing runs over TLS pinned to the key in the link.** `dartvel dev`
  serves the bundle and the tunnel with a self-signed certificate for the
  run's key, the link names an https server, and every device trusts only a
  certificate carrying that key, so the token and the pages are unreadable
  to the rest of the network.

- **`dartvel build <target> --cloud` builds on Dartvel Cloud.** The project is
  zipped without build output, tool caches or `.env` files (git's own file
  list when there is one), sent with its build spec, and built on a Dartvel
  worker: iOS and macOS on macOS, so this machine needs no SDK for the target.
  The build log prints as it arrives, a dropped stream resumes from the last
  event, and the artifacts are downloaded into `build/cloud/<target>` and kept
  only when their size and SHA-256 match. Every cloud build needs a paid plan:
  an account without one exits 77 with the plans page. The token is
  `--cloud-token` or `DARTVEL_CLOUD_TOKEN`.

- **`dartvel deploy --store firebase-app-distribution --cloud` builds and
  uploads on Dartvel Cloud.**
  The declaration is checked locally before anything is sent, and `--dry-run`
  makes the worker print the upload. `play`, `appstore` and `testflight` are
  refused with the reason: Play takes an app bundle and `dartvel build android`
  writes an APK, and App Store Connect takes a signed IPA and `dartvel build
  ios` does not sign.

- **`dartvel key cloud <name> <file>` keeps a signing or store credential in
  Dartvel Cloud for this project.** `-` reads the value from standard input,
  so a password is never an argument; `--delete` removes one; with no name it
  lists what is kept and what can be. Values are never printed. The names are
  the protocol's own: the Android keystore, its password and alias, Firebase
  and Play service accounts, an App Store Connect API key, an iOS distribution
  certificate and a provisioning profile.

- **An index page inside a route group is its folder's index.**
  `lib/pages/(tabs)/index.page.dart` was routed at `/index` rather than `/`,
  so a tabs layout opening on the home page refused every other page in the
  folder as belonging to no tab (`DV-ROUTE-005`).

- **The web-server binary serves the admin dashboard.** `dartvel build
  web-server` wrote the dashboard into build/web/__admin and then left it out
  of build/server, because every web file the binary carries is served to
  anybody, so the one file that is the deployment had no admin. The binary now
  carries it as sections of its own (`admin`, and `admin.mount` with the path
  and whether a sign-in is required), writes it to dartvel_data/.admin rather
  than under the web root, and the generated backend serves it at the mount
  through dartvel_core's `DVAdminServer`. A release build still carries a
  dashboard only when `dartvel.admin.enabled: true`, and serves it only to a
  signed-in session; anybody else gets what a route that does not exist gets.
  `startBackend` and `dartvelMain` take `admin` and `adminRoot`.

- **`dartvel preview` resolves admin files with dartvel_core's
  `dvAdminAsset`**, the same code the web-server binary serves the dashboard
  with, instead of a copy of its own. `DVAdminMount`, `dvAdminFor` and the
  hidden status and headers are re-exported from where they were.

- **A web application registers the browser bindings.** The generated
  `registerPlatformBindings()` returned on the web before registering
  anything, and `DVWebBindings.register()` was called only by the
  framework's own tests, so `DV.Platform.clipboard`, sharing and the other
  browser bindings threw "not registered" in every web build. It now
  registers them on the web and still skips the native classes there.

- **`dartvel upgrade --plan` says what upgrading to this CLI's release
  changes, and changes nothing.** It checks the SDK constraint and the
  installed Dart and Flutter against the floors, each Dartvel package's
  constraint and resolved version (a project newer than the CLI is told to
  run `dartvel update`), shared dependencies such as `go_router`, the
  deprecated names `migrate-code` would rewrite, the files this CLI's
  generator would change with lines added and removed, a recorded protocol
  lockfile, and each mounted module's Dartvel constraints. What it cannot
  check (the protocol contract, the database, plugins and deployment) is
  listed as not checked, never as unchanged. It exits 1 when anything
  blocks. `dartvel upgrade` without `--plan` refuses: applying is not built.
  `dartvel generate --check` now also counts the lines each stale file
  would gain and lose.

- **`dartvel compatibility-check` checks the recorded protocol and gates a
  deploy on the client histogram.** On its own it refuses a project with no
  `dartvel.protocol.lock` or a lockfile edited by hand, prints the protocol
  and what each version in the window is served, and fails on `DV-PROTO-004`.
  With `--against <environment> --histogram <file>` it refuses a deploy when
  a version outside the window carried more than `protocol.strandThreshold`
  of the last seven days' sessions (`DV-PROTO-005`), and refuses an empty
  histogram. Monitoring does not record that histogram yet, so it is passed
  as an export. `--override <reason>` lets a refused deploy through and
  appends the reason and the histogram to
  `.dartvel/compatibility-overrides.jsonl`.

- **`dartvel migrate-code` rewrites deprecated Dartvel names.** It rewrites
  `DVStyleModifier` to `DVModifier`, `.styleModifier(` to `.modifier(`,
  `DV.Storage` to `DV.FileStorage`, `@DVSearchable` and
  `@DVSensitiveModelField` to their `@DVModel` forms, and the three `Debug*`
  providers to the `Local*` ones. It reads tokens, not text, so it leaves
  names in strings and comments alone and still rewrites code inside an
  interpolation. It skips the generated client, `build` and `.dart_tool`.
  By default it only prints each line before and after. `--apply` writes
  them, and writes nothing if any file changed after the plan was made.

- **The semantics capture leaves out routes behind sign-in.** A guarded page
  shows a signed-out browser nothing of its own, and the scaffold's account
  pages waited on a session check against the production API: every web and
  web-server build of a new project died on "Navigation Timeout Exceeded".

- **Only a `handler` that takes the request is a raw handler.** A backend
  function file whose `handler` took the client's arguments, or none, was
  called with the request anyway, and the server binary failed to compile on
  "Too many positional arguments" in a generated file. Such a handler is now
  called with its arguments, like any other function in the file.

- **`dartvel build web-server` writes one file that is the whole
  deployment.** `build/server` carries the backend, the native server
  library and the web app (shell, code and assets) inside itself. Copied
  alone to another machine it starts, keeps its data in `dartvel_data`
  beside itself (`DARTVEL_DATA_DIR` moves it), writes the web files there
  once per build, and renders each page on request. With no `DATABASE_URL`
  it uses SQLite at `dartvel_data/data.db`, creating the file and the
  models' tables on the first run and adding new columns on later ones.
  With `DATABASE_URL` set, that database is used instead. The admin
  dashboard and debug symbols are not carried.
- **A backend with nothing configured has a `DV.Database`.** The generated
  backend configures `DV.Database` with the database it shares with its
  other processes when the application configured none, so a backend
  function's first query no longer throws.

- **`afterCommit` and `compensate` on an injected `DVContext` run.** The
  context a backend function is handed is made per request and is not a
  `DV.transaction`, so its hooks were never read: a receipt registered with
  `afterCommit` was never sent. After-commit work now runs once the function
  returns, and compensations run in reverse when it throws
  (`dvCommitContext`, `dvCompensateContext`).

- **The generated runtime registers the Shorebird update bindings** in
  `registerPlatformBindings`, a no-op on a build without Shorebird's engine.

- **A backend function's body keeps its file's imports.** A private
  `@DVBackendFunction` is lowered out of its file, and the routes file it
  was lowered into imported nothing of the application's, so the first
  `jsonEncode`, relative helper or `as` prefix a body used stopped the whole
  backend compiling. Each function is now written into a library of its own
  with its source file's imports, relative ones rewritten. An import that
  reaches Flutter is left out, since a server cannot compile it.
- **`dartvel create`'s backend compiles.** The scaffold's two functions were
  named `handler`, which the generator reads as a raw handler taking the
  request, and took none. They are `@DVBackendFunction()` functions now.

- **An Android development build hot reloads over the network.**
  `dartvel build android --profile development` writes a small tunnel into
  the debug source set and builds from an entrypoint that starts it. Scanning
  the QR code `dartvel dev` prints pairs the phone: the phone
  dials out, the dev server proves it holds the key from the link, and
  Flutter's own `flutter attach` reaches the app's Dart VM service back
  through the connection. The phone is brought up to date with a hot restart
  on pairing, and every save hot reloads it. The phone's VM service never
  listens on the network. A build missing a native binding the project now
  needs is refused with `DV-DEVCLIENT-002` on both ends. Pairing is always
  on: every `dartvel dev` serves it and prints the code, whether or not a
  device is connected, and there is no flag to turn it on. The local app
  runs as before when there is a device to run it on; with none, or with
  several and no terminal to choose at, `dartvel dev` keeps serving paired
  devices instead of exiting or waiting on a prompt, and neither the local
  app quitting nor a backend that fails to start ends it. The pairing port
  is `--pairing-port`.

- **`dartvel dev` prints a QR code a phone can scan.** With the web-server
  device it prints the LAN address of the preview and a QR code of it, and
  always a QR code of the `dartvel-dev://` pairing link, which
  was printed as text only. The LAN address is chosen by interface: the old
  choice took the first private address, which on a Linux machine with Docker
  can be `docker0`, unreachable from any phone. A web server bound to loopback
  says so instead of printing an address that cannot work. The QR encoder is
  Dart, in the CLI, and is checked module for module against an independent
  encoder's output.

- **Breaking: `dartvel build <target> --profile development|profile|release`
  is the one way to say the mode.** `--profile` was a flag for Flutter's
  profile mode beside a `--release` flag that defaulted to true, so a debug
  build was spelled `--no-release` and a command could say both. It is now an
  option: `development` is a Flutter debug (JIT) build, `profile` and
  `release` are Flutter's own, and `release` is the default. `--release` and
  `--no-release` are gone and are usage errors. `dartvel build dev-client
  --target android|ios` is gone too: a development shell is
  `dartvel build android --profile development`, the same debug build any
  Flutter developer makes, rather than a separate artifact built from a
  generated entrypoint with no application code in it.

- **A backend function named like its own route stops the build with both
  names.** `_getHello` in `hello.get.dart` generates `getHello`, and so does
  the route `GET /hello`, so the client declared `getHello` twice and failed
  to compile inside a generated file. Generation now says which function and
  route collide and suggests a name.

- **An async backend function's typed client needs no mapper for a known
  type.** The return type was converted with its `Future` still attached, so
  `Future<String>` or `Future<Map<String, Object?>>` matched nothing and the
  generated wrapper demanded `fromJson`. Only a custom type needs one now.

- **A comment in a backend function's parameter list no longer breaks the
  generated client.** The list was split on commas as text, so
  `DVContext context, // injected` made the comment part of the next
  parameter's type and `functions.g.dart` failed to compile.

- **A function page's `.loading.dart` and `.error.dart` are used.** They were
  imported for class pages only, while `dartvel create` writes
  `index.loading.dart` and `index.error.dart` beside a function page, so every
  new application carried two files the router never read. A function page
  `_aboutPage` is answered by `AboutPageLoading` and `AboutPageError`.

- **A nested layout sits inside its parent's.** The generated router wrapped
  the root `_layout.dart` first and each deeper layout around it, so
  `lib/pages/docs/_layout.dart` drew around the site header instead of below
  it. The root layout is now outermost.

- **`dartvel build web-server` also compiles the backend into one file.**
  It writes `build/server`, the file `dartvel deploy`'s image runs as
  `/app/server` and `dartvel infra`'s units start as `/opt/<app>/server`,
  and which nothing produced. The build embeds dartvel_shelf's native server
  library for the host and runs `dart compile exe`, so the binary starts
  with nothing beside it. A host with no prebuilt library is told before
  anything is generated, and the web output still builds.
- **`dartvel deploy --target server` builds `web-server`.** It asked for
  `build --platform server`, which is not a platform.

- **`@DVModel(version: false)`, `@DVModel(softDelete: true)`, restore and
  revert are generated.** `version: false` writes without a version check.
  `softDelete: true` makes `destroy()` mark the row, which `find` and `all`
  then skip; `Model.withDeleted.find(id)` and `.all()` read it, and
  `Model.restore(id)` brings it back and publishes
  `DVModelChangeKind.restored`. A model with `history:` gets
  `model.revert(to: entry)`, a new change checked against the version the
  model was read at and refused when it read nothing. A value other than the
  literal `true` or `false` stops the build.

- **Breaking: a generated model built by hand no longer replaces a stored
  row.** `save()` on a model that was not read -- `const Order(id: 'o1', ...)`
  over an existing `o1` -- replaced the row at whatever version it held, the
  lost update Record History exists to refuse. It now throws
  `DVConflictError` (`DV-HISTORY-001`) and leaves the row as it was; a model
  that creates a record, or was loaded, copied or saved, is unaffected.
  Replacing without reading is written at the call:
  `save(onConflict: DVConflict.lastWriteWins)`. A model returned by the
  generated form keeps the version of the model it edits, so the admin still
  saves. GraphQL types carry `dvVersion`, and `saveX` refuses an update of a
  stored record unless it sends back the `dvVersion` it read.

- **A web build on another origin than its API stays signed in.** The
  generated runtime names its backend's origin for credentials in a browser,
  before the session client's first call. On the server,
  `dartvel.server.cors.allowCredentials` is refused with no origins, with
  `methods`, `headers` or `exposeHeaders` set to `any`, or with a plain `http`
  origin off the loopback, and a credentialed policy answers the
  `content-type` and `x-dartvel-csrf-token` headers the generated client
  sends, so a sign-in's preflight passes.

- **A deletion left scheduled when `dartvel.auth.deletionGraceDays` is removed
  is still carried out.** The generated account sweep only ran while a window
  was declared, so a person who asked for deletion under one was kept for
  ever once the project removed it. The sweep now ticks either way, and such a
  deletion is erased at the `erasesAt` the person was given -- not cancelled,
  which only the person may do by signing in, and not brought forward.

- **The generated server starts DV.Privacy's background work.** Where
  `DARTVEL_PRIVACY_KEY` is set, a web process creates the privacy walk's own
  tables and registers its erasure and retention jobs before it serves; a
  worker and a cron process now configure `DV.Privacy` over the shared
  database too, so an erasure queued by a web process runs on a worker; and
  the process that ticks the schedules sweeps retention daily and runs open
  erasures ahead of their deadline hourly, each occurrence claimed through
  the schedule lease.

- **`DV-HTTP-001` and `DV-HTTP-005` stop the build.** `dartvel routes` reads
  every `DV.Http.host('name')` and every absolute URL written as a literal
  (directly, through `Uri.parse`, or as `send`'s second argument) before it
  writes anything. A name nobody declared, or a URL no declared base URL
  covers, is `DV-HTTP-001` wherever it is; a declared host whose `auth.bearer`
  names a backend-scoped secret, used outside the backend directory, is
  `DV-HTTP-005`. Each names the file and line. A URL assembled at runtime is
  not guessed at: the running client refuses it with `DV-HTTP-001`.

- **`dartvel routes` reads `dartvel.http` and installs its hosts at startup.**
  The block was documented and read by nothing, so a project that declared
  its payment gateway in pubspec.yaml met `DV-HTTP-001` on its first
  `DV.Http.host(...)`. Generation now checks the block through the reader the
  running application uses, stops on any key or value it does not understand
  before writing a file, and emits `http.g.dart`, whose
  `configureDartvelHttp()` the client runtime and the web, worker and cron
  server roles call before any application code runs.

- **`dartvel.api.graphql` is read.** `dartvel routes` checks `maxDepth`,
  `maxCost` (`auto` or a whole number of at least 1), `introspection`
  (`development`, `never`, `authenticated`) and `persistedQueries` (`off`,
  `prefer`, `require`) before it writes anything. A key nothing reads stops
  the build, and so does a value the runtime cannot use. The generated
  `buildBackendRouter` installs the declared settings on `DVGraphQL` before
  its first route. A project that declares nothing leaves the runtime's
  settings alone. `/graphql` and `/graphql/stream` pass the whole body to
  `DVGraphQL.executeRequest` and `subscribeRequest`, so a persisted-query hash
  now reaches the manifest. Under `require` the build prints that it extracts
  no client queries yet, so only documents the application loads into
  `DVGraphQL.persistedQueries` itself are answered.

- **The GraphQL fields generated for a model ask its policy.** `posts`
  asks `Post.viewAny`, `post` asks `Post.view` on the record it found,
  `savePost` asks `Post.update` on the stored record (or `Post.create` on the
  new one when none is stored), and `deletePost` asks `Post.delete` on the
  stored record, each before it reads or writes. They sent every request
  straight to `all`, `find`, `save` and `destroy`, so a delete the admin hid
  from somebody could still be sent as a mutation. The caller is
  `DV.Auth.currentUser` unless a server authenticated the request. A model
  no policy answers refuses.

- **`Model.Admin(as:)`.** The generated admin asks the model's policy before
  it offers New, Delete or Save and again before it writes, and `as:` names
  the application's own user the policy is asked about, which a policy
  written against the generated `User` needs. Without it the session's
  `DV.Auth.currentUser` is asked, and a policy that cannot take that refuses
  rather than throwing.

- **The account pages build for the web, and the gate lands on a page.** The
  generated router also serves `DV.Auth.SignInWithEmailAndPasswordPage` at
  `dartvel.auth.pages.signIn` (default `/login`), passing it `from`, and sets
  `dvSignInRoute` to that path. The account routes shipped redirecting a
  signed-out person to `/login` in applications that had no page there, and
  `dartvel build web` refused both the site and the example: the audit read
  the not-found page each gated route landed on, and the sign-up page, and
  found no heading. An application with its own page at the sign-in path
  keeps it. `/login` is no longer a reserved path.

- **`dartvel.auth.deletionGraceDays`.** The number of days a deleted account
  waits before it is erased, during which signing in cancels the deletion.
  `account.g.dart` carries it as `dartvelAccountDeletionGrace`, and the
  generated server installs it, registers the erasure job, and sweeps due
  deletions on the schedule tick in the process that ticks the schedules
  (and in a `cron` process); a `worker` registers the job too. `dartvel
  routes` stops, naming the key, on anything but a whole number from 0 to
  29: a window of thirty days or more would put every account erasure past
  its own thirty-day deadline (DV-PRIVACY-004). Nothing declared keeps
  deletion immediate.

- **The generated backend serves `POST /auth/account/password`,** behind the
  authentication stage and CSRF-checked, and a backend function declaring
  that path stops the build.

- **The prebuilt account pages have routes.** The generated router serves
  `DV.Auth.ProfilePage`, `SecurityPage`, `SessionsPage` and `DeletePage` at
  `/account/profile`, `/account/security`, `/account/sessions` and
  `/account/delete`, each behind `DVAccountPages.requireSession`, and
  `SignUpPage` at `/sign-up` with no gate. `dartvel.auth.pages` moves a page
  (`security: /settings/security`), leaves one out (`delete: false`) or all of
  them (`pages: false`). A page the application put at the same path is the
  application's and gets no generated route. `dartvel routes` stops before
  writing anything, naming the key, on a misspelt page, a value that is not a
  path or `false`, a path with a parameter or a query, two pages at one path,
  and `/login`, `/second-factor` or `/oauth/consent` -- a page behind sign-in
  at the sign-in path would redirect to itself. `router.g.dart` lists
  `dartvelAccountPages`, a `DVAccountPageEntry` per page at its configured
  path, and the gated routes are in `dartvelGuardedRoutes`, so the sitemap
  leaves them out.

- **The generated server wires the account endpoints to mail and erasure.**
  `dartvel routes` writes `account.g.dart` -- `dartvelEmailVerificationMail`,
  the address-change mail with the project's `seo.siteName` (else its package
  name) in the subject and the code only in the body -- and the generated
  server installs it after configuring `DV.Privacy`. An application that
  passes only its provider to `DVAuthEndpoints.install` gets an address change
  that mails the new address and a deletion that erases, or a 503 naming what
  is missing where the process has no mail or no `DARTVEL_PRIVACY_KEY`.

- **A project with a mounted module builds a second time.** `dartvel build`
  checks each module's code against its grant before generating, and that
  check reads the module's generated client too. Once the client existed,
  two lines Dartvel writes into every one were read as the module's own:
  `DV.registerRuntime(baseUrl: () => DartvelRuntime.baseUrl)` as egress to a
  URL built at runtime, and the scheduler in `schedules.g.dart` as cron. So
  the first build passed and every build after `dartvel routes` exited 78
  with DV-MODULE-001, for a module that makes no outbound call and schedules
  nothing. The runtime's own backend registration is no longer egress. The
  same value passed to a declared host, or a registration pointed anywhere
  else, is still unresolved. With no backend schedule, `schedules.g.dart` now
  constructs no scheduler.
- **The generated backend's body limits are enforced by the server, before
  the body is read.** `dartvel.server.maxBodyBytes` sets the largest body the
  native server reads for a route that declares no limit: 1 MiB by default.
  `dartvel routes` refuses a value that is not a positive whole number of
  bytes, including a quoted `"65536"` or `16MB`. The generated `startBackend`
  passes it to `serve()`, with every route's own limit from
  `router.bodyLimits`, and takes a `maxBodyBytes` override. A route declaring
  `uploadLimit` registers `DVBodyLimits.upload` with the server, so an upload
  reads past the server limit, and no other route does. `bodyLimit`
  registers `DVBodyLimits.body`. A route declaring both registers the larger,
  and the Dart check still picks by content type. The crash endpoint
  registers `dartvel.crashes.ingest.maxBytes`, so an ingest limit above the
  server's is not refused first. Raw handlers declaring either key now get
  it too, where before nothing enforced it. Before this, every one of these
  limits was checked in Dart after the native side had already buffered the
  whole body, with no limit. A route's limit is read from `DVBodyLimits` once,
  when `startBackend` builds the router, and the server and the route check
  use that same number. Set `DVBodyLimits` before starting the backend.
- **The generated crash endpoint limits each client source.** With
  `sink: dartvel`, the endpoint passes `DVClientAddress.sourceOf(req)` to
  `DVCrashIngest.accept`, and `dartvel.crashes.ingest.perSourcePerHour` to
  the ingest. That setting defaults to ten installs at their full
  `perInstallPerHour`, and `dartvel routes` refuses it below 1 or below the
  per-install budget. A client writing a new install id per report is
  refused with 429 once its address has stored that many this hour, instead
  of being stored without limit.
- **`dartvel.server.ipv6SourcePrefix` sets how much of an IPv6 address is one
  source.** It defaults to 64, and `dartvel routes` checks it with the
  runtime's own rule: a whole number from 32 to 128, never quoted. Anything
  else stops the build naming the key, because a prefix of 0 would count
  every IPv6 client as one. The generated `startBackend` passes it to
  `DVClientAddress.fromConfiguration`, so every per-source limit counts a
  client's network rather than the address it chose.
- **`dartvel.server.trustedProxies` names the proxies whose forwarded client
  address is believed.** A list of ranges (`127.0.0.1/32`, `10.0.0.0/8`, or a
  bare address), read by `dartvel routes` with the runtime's own parser, so a
  range the server could not read -- or would read wider, like `10.0.0.1/8` --
  stops the build naming the key. `dartvel.server.forwardedHeader` is
  `x-forwarded-for` (the default) or `forwarded`, and nothing else. The
  generated `startBackend` installs `DVClientAddress` from both, plus any
  ranges in `DARTVEL_TRUSTED_PROXIES`, before the router is built, so every
  per-source limit counts the connection's peer unless that peer is a listed
  proxy. A project that names none trusts none.
- **The generated runtime sends `x-dartvel-device`.** Its `DVSessionClient`
  is built with `device: dvSessionDeviceLabel()`, so a session from a native
  client is recorded with its platform and the sessions list can tell devices
  apart.
- **The generated backend serves account changes.** `GET /auth/account`,
  `POST /auth/account/email`, `/auth/account/email/verify` and
  `/auth/account/delete`, behind the authentication stage and CSRF-checked,
  handled by `DVAuthEndpoints`; a function declaring one of these paths stops
  the build.
- **`mfa:` is read by the generator.** A backend function declaring
  `@DVBackendFunction(mfa: ...)` answers a session without the second factor
  with the step-up refusal before its policy is asked or the function runs,
  raw handlers included. A page declaring `@DVPage(mfa: ...)` gets a redirect
  that sends the session to `/second-factor` -- served by
  `DV.Auth.SecondFactorPage` whenever a page declares one -- and back once a
  factor is presented. Generated calls go through `DVStepUp.send`, and the
  runtime installs `DVAuth.installStepUp()`, so a refused call presents the
  challenge and resumes. An `mfa:` value the generator cannot read (anything
  but `DVMfa.required`, `DVMfa.none` or `DVMfa.recent(Duration(...))` with
  literal fields) stops the build naming the file rather than generating the
  route unguarded.
- **A backend function's annotation may span lines.** The declaration under a
  wrapped `@DVBackendFunction(...)` was not found, so its route called a name
  that did not exist; the argument list is now stepped over by counting
  parentheses.
- **The generated backend serves second-factor enrollment.** `GET
  /auth/factors` and `POST /auth/factors/totp`, `/auth/factors/totp/confirm`,
  `/auth/factors/recovery-codes` and `/auth/factors/remove`, behind the
  authentication stage so a session still waiting for its own second factor
  changes nothing, each CSRF-checked and handled by `DVAuthEndpoints`. A
  function declaring one of these paths stops the build, as the sign-in paths
  do.
- **The generated runtime signs `DV.Auth` in through the application's
  backend.** It installs a `DVSessionClient` over `DartvelRuntime.api`, makes
  it `DV.Auth`'s default provider, hands its token to
  `DartvelClient.setAuthToken`, keeps a native token sealed under the key
  `dartvel key` manages, and checks a stored session with the server at launch.
  In a browser no token is kept.
- **The generated backend serves the application's own sign-in.** Under the
  API base path: `POST /auth/sign-up`, `/auth/sign-in`, `/auth/second-factor`
  and `/auth/sign-out` on the request's tenant, and `GET /auth/session`,
  `GET /auth/sessions`, `POST /auth/sessions/revoke` and
  `/auth/sessions/revoke-others` behind the authentication stage, each handled
  by `DVAuthEndpoints`. They are registered before any backend function, so a
  catch-all route cannot shadow them, and a function declaring one of their
  exact paths stops the build. Every POST is CSRF-checked, sign-in included.
- **A generated route answers 401 when signing in is the answer.** A route
  with a quoted `Resource.action` asks `DVBackendPolicy.checkAction`: with no
  session or key on a route whose policy needs a caller it answers 401 with
  `WWW-Authenticate: Bearer` and `no-store`, and every other refusal is still
  the 403 it was, including a key the policy cannot take and a policy that
  takes no caller and says no. The CSRF check still runs first and still
  applies to a session-authenticated state change, bearer or cookie; an API
  key or OAuth token is still exempt.
- **The generated backend authenticates the application's own sessions.**
  Every route's authentication stage -- backend functions, GraphQL, the crash
  endpoint, OpenAPI and health -- now resolves a `Bearer dvs_...` session
  token, which `DartvelClient.setAuthToken` sends, or the `__Host-dv_session`
  cookie into `DVSessionPrincipal.current` on the request's tenant, after the
  platform API's stage and whether or not `dartvel.platformApi` is declared.
  An injected `DVContext` carries it as `context.session` and `context.user`.
  A presented session that does not authenticate -- unknown, rotated away,
  revoked, expired or issued on another tenant -- is a 401 with
  `WWW-Authenticate` and `no-store` on every route, and one carried by the
  cookie clears the cookie. `startBackend` installs the stage over the
  application's database unless the application installed its own first,
  which is where it passes `resolveUser`. `/graphql` and `/graphql/stream`
  pass `authenticated` for a session as for a key. A private backend function
  taking `DVContext` now compiles: its helper copied the parameter list
  verbatim and named a type the generated file imports as `core.DVContext`.
- **The generated client registers `@DVPolicy` classes under the application's
  own answer, as the server does.** `policies.g.dart` used `register`, so
  `configureDartvelRuntime` replaced an answer the application had already
  registered for the same action and resource: the server refused
  `Order.delete` for somebody the client still showed Delete to. It now
  registers through `registerDeclared`, and the client and the server answer
  an action the same way whichever ran first.
- **GraphQL, the crash endpoint, OpenAPI and health run the authentication
  stage.** Each was registered bare -- no tenant scope and no authentication
  stage -- so a key for another tenant was refused with a 401 on a backend
  function's route and not looked at on `/graphql`, where a mutation ran with
  nothing checked, or on the crash endpoint, which stored a report under it.
  All of them now run on the request's tenant and, with
  `dartvel.platformApi` declared, judge an API key or OAuth token as every
  other route does and refuse a bad one with the same 401. `/graphql` and
  `/graphql/stream` pass `authenticated`, and a field's declared policy is
  asked with the key as the caller, so a key's scopes apply to a mutation as
  they do to the backend function it resolves through. The crash endpoint
  refuses a valid key too (403): an install does not report with one, and the
  endpoint declares no action a scope could cover. OpenAPI and health stay
  public -- a partner's tooling sending its key with every request is answered
  -- and so does `/graphql/schema`. The OAuth endpoints are unchanged: each
  authenticates its caller its own way.
- **The generated backend registers `@DVPolicy` classes before any route
  exists.** Every policy class in the application and in the modules it
  merges whose file does not reach Flutter is registered from
  `backend_policies.g.dart` at the top of `buildBackendRouter`, so a route
  declaring `@DVBackendFunction(policy: 'Order.view')` is answered by
  `OrderPolicy.view` with no hand registration, and a module's routes by the
  module's policies. Before, the server registered none: with no
  `DVBackendPolicy.decide` every such route refused, and with a `decide`
  that said yes a route whose policy nobody wrote was opened. `dartvel
  routes` now stops on a route whose `Resource.action` no policy class the
  server can load defines, naming the file -- including one defined only by
  a class that imports the generated client, which the server cannot
  compile. A framework action such as `DVApiKeyResource.viewAny` is left to
  the application to register, and the server refuses to start when it has
  not. A policy class only the client can load is reported on every build.
  A resource parameter may be nullable (`Order? order`), which is how a
  policy answers for a route that has no order to hand it.
- **The generated router serves `/oauth/consent` when
  `dartvel.platformApi.oauth` is on.** The authorization endpoint sends a
  person there, and the route renders `DV.Auth.OAuthConsentPage` with the
  request's query, the generated backend's API base and the generated
  client's headers. Without it every authorization ended on the
  application's not-found page.
- **Generated models persist through `DVRecordTable`, so their tables can be
  erased.** Generated `save()` was a delete then an insert with no version,
  so a model's table had no `_dv_version` column: `dartvel privacy erase` and
  `DV.Privacy.erase` refused every real application, a retention sweep could
  not write at the version it read, history and capture never saw a change,
  and two people saving one record both succeeded while one lost their edit.
  `find`, `all`, `save` and `destroy` now go through a record table carrying
  the tenant scope, the table the tenant resolves to, the sensitive fields and
  the module's database. A model loaded from the database, or copied from one
  with `copyWith`, is saved and destroyed at the version it was read and
  refused with `DVConflictError` when the row has moved; one built by hand
  has read nothing and replaces the row at the version it finds, as `save`
  always has. Created and updated are reported from the write itself. Tables
  carry `_dv_version INTEGER NOT NULL DEFAULT 1` and `_dv_deleted_at`, and
  `.dart_tool/dartvel_schema.g.json` records their types, so `dartvel db
  migrate` adds them to an existing table with the default rather than as
  nullable TEXT -- a NULL version matches no conditional write, and every
  sweep would skip those rows for ever -- and the plan classifies the change
  through the adapter: instant on SQLite, MySQL 8 and PostgreSQL 11+,
  blocking on PostgreSQL 10, where a production rehearsal refuses it without
  an override. The statements written for PostgreSQL add both columns with
  `ADD COLUMN IF NOT EXISTS`. `@DVModel(history: DVHistory(keep: ...))` is
  read, refused when it cannot be, generated into the record table with
  `model.history()`, and carried into `privacy.g.dart`, so an erasure
  removes the log with the row instead of leaving every value it held.
- **A generated backend is an OAuth 2.1 provider when
  `dartvel.platformApi.oauth` is on.** It serves `GET` and `POST
  <api>/oauth/authorize`, `GET <api>/oauth/authorize/request` for the consent
  screen, `POST <api>/oauth/token`, `POST <api>/oauth/introspect`, `POST
  <api>/oauth/revoke` and `GET /.well-known/oauth-authorization-server`, each
  on the request's tenant. Another method is a 405 naming the allowed ones,
  and a CORS preflight is answered only on the token and revocation
  endpoints and the metadata document. The consent answer is checked for a
  CSRF token. A scope may name `DVOAuthToken.introspect`, the framework's
  own action for introspection, without an application policy.
- **A generated backend authenticates API keys and OAuth tokens on every
  route.** With `dartvel.platformApi` declared, each route's lifecycle has an
  authentication stage inside the tenant scope and tracing and outside the
  declared middleware. An `Authorization: Bearer` credential starting `dvk_`
  or `dvat_` is checked against the request's tenant and becomes
  `DVApiPrincipal.current` for the rest of the request; any other bearer is
  the application's and passes through. An invalid, revoked, expired or
  other-tenant credential answers one 401 with one body and
  `WWW-Authenticate: Bearer error="invalid_token"`; a key over its rate plan
  answers 429. `DVBackendPolicy.allows` refuses an action outside the
  principal's scopes before the application's `decide` runs, which then sees
  the principal. A keyed request is refused on a route that declares no
  policy action, and is not asked for a CSRF token. `@DVBackendFunction`
  reads a quoted policy such as `policy: 'Order.view'`, which was dropped and
  left the route unguarded, and stops the build on a quoted policy it cannot
  emit.
- **`dartvel routes` reads `dartvel.platformApi`.** The scopes, rate plans,
  `requireExpiry` and `oauth` lifetimes are parsed before anything is
  written, and a key nothing reads, an action that is not `Resource.action`
  or a rate plan with no window stops the build naming the key. A scope
  naming an action no `@DVPolicy` class in the application or a merged
  module defines stops it with `DV-APIKEY-001`; the check is by resource and
  action together, so `Invoice.view` is not satisfied by an `OrderPolicy`.
  The declaration is generated into `platform_api.g.dart` as
  `dartvelPlatformApi`, exported from the client barrel and parsed at
  startup by the same parser the build used; a project declaring none gets
  `null`.
- **The generated backend's unhandled errors are crash reports.** Each
  process installs `DVServerCrashes` with its role before it does anything
  that can fail. A request that answers 500 is recorded by the web process,
  a schedule that throws by the cron process, and a job dead-lettered after
  its last attempt by the worker, each labelled with that role and the
  pubspec version. Records go in `DARTVEL_CRASH_DIR`, else
  `.dartvel/crashes` beside the application, with the server's install id
  beside them; with `sink: dartvel` they are kept in the application's own
  crash table. A process that cannot install crash reporting says so and
  serves anyway.
- **`dartvel privacy check | export | erase | retention --plan`.** `check`
  lists every model's subject path and retention and fails on
  `DV-PRIVACY-001`. `erase --subject model:id --reason` runs against
  `DATABASE_URL` or the existing SQLite file `dartvel.database` names, under
  `DARTVEL_PRIVACY_KEY`, with the analytics adapters when analytics is
  declared; it needs `--yes`, or a typed `yes` at a terminal outside CI, and
  refuses before deleting anything when a table it reaches is missing or has
  no `_dv_version`. Its output names the subject by pseudonym. `export`
  writes the archive to `--out`, and replaces a file only with `--force`.
  `retention --plan` reports deletions, anonymizations and rows held by a
  longer retention without creating a table or writing a row; `retention`
  without `--plan` is refused.
- **Privacy declarations are read at generation.** `dartvel routes` reads
  every `@DVModel`'s `subject:`, `retain:`, `@DVModel.retain` and `onErase`
  before writing anything, stops on a sensitive field no subject path reaches
  (`DV-PRIVACY-001`) and warns on personal data with no retention
  (`DV-PRIVACY-002`), through `DVPrivacy.check`. It refuses a subject field
  the model does not declare, one holding a model rather than an id, a path
  through an undeclared model, a dated retention with no timestamp to
  measure from, and a subject model with no `id` or `slug` to delete rows
  by. `privacy.g.dart` registers every declaring model in
  `dartvelPrivacyModels`, so the generated server's `DV.Privacy` walks them.
- **The generated backend accepts crash reports when the application sends
  them there.** With `dartvel.crashes.sink: dartvel` the backend serves
  `POST <apiBasePath>/_dartvel/crashes` through `DVCrashIngest`, storing
  reports in the application's database under the declared per-install
  limit and size; the body limit is enforced where the body is read. With
  any other sink there is no endpoint, since nothing would read what it
  accepted. The generated client passes `DartvelRuntime.api` so the runtime
  reaches the same backend.
- **Generated pages sit under the consent banner, and iOS without a tracking
  usage description is a build error.** When `dartvel.analytics` is declared
  every generated route wraps its page in `DVConsentBanner`, since a banner
  an application has to remember to place is one nobody sees. `dartvel
  routes` reports `DV-ANALYTICS-002` through the consent policy's own check
  when a category is declared `tracking: true` and `ios/Runner/Info.plist`
  has no `NSUserTrackingUsageDescription`, which iOS needs before it shows
  App Tracking Transparency -- a key inside a comment does not count.
- **`dartvel.crashes` is checked when the client is generated.** `dartvel
  routes` parses the section with the runtime's own `DVCrashConfig.parse`
  before it writes anything, and refuses a value it cannot honour naming the
  key, where the runtime would have found out on a device. A build mode it
  disables is reported as `DV-CRASH-009`. The generated
  `installDartvelCrashReporting` hands the checked declaration to the
  runtime, so the sample rate, the breadcrumb size, the per-release limit and
  the identity consent category are the ones the pubspec declares.
- **The generated client installs crash reporting.** `configureDartvelRuntime`
  calls the new `installDartvelCrashReporting()`, after the platform
  bindings (on Android they find the directory records are kept in), which
  installs `DV.Crashes` for the application under the pubspec's `version` as
  its release -- `unversioned`, said in every report, when there is none.
  Nothing installed the crash runtime before, so a real application recorded
  no crash at all.
- **`dartvel.analytics` is read at generation and started by the app.**
  `dartvel routes` checks `dartvel.analytics` before writing anything and
  stops on a key or value it does not understand -- `consnet:`,
  `tracknig: true`, `default: grant`, `required: "yes"`, a store other than
  `database`, a flag category the consent policy does not declare, or a
  category name that is not a Dart name -- where each used to be skipped or
  read as false. It writes `analytics.g.dart` (the checked settings,
  `ConsentCategories.<name>` constants, `configureDartvelAnalytics`) and
  `privacy.g.dart` (`configureDartvelBackendPrivacy`), both core-only and
  exported from the barrel. The client runtime starts analytics over the
  device's own database after the platform bindings, which on Android find
  the directory it goes in; the generated server
  starts it over the application's database and configures `DV.Privacy`
  from `DARTVEL_PRIVACY_KEY`.
- **A generated worker runs the application's `@DVJob` handlers.**
  `jobs.g.dart` imported `dartvel_flutter`, which a server cannot load, so
  the generated backend registered no handler and every `DARTVEL_ROLE=worker`
  process refused to start. It is now the server half and imports only
  `dartvel_core`: payloads, codecs, `DVJobQueues`, the handlers a server can
  run and `registerDartvelJobs()`, plus `dartvelClientOnlyJobHandlers`, naming
  each handler that cannot run there and why. A handler goes to the new
  `client_jobs.g.dart` when its body names `DV`, or when it uses what its own
  file declares and that file reaches Flutter -- directly, through another
  file of the application, through the generated barrel, or through a
  package whose pubspec depends on the Flutter SDK. A handler's file is only
  imported when its body uses something the file declares, so a handler
  written against core in a file that imports the barrel still runs on the
  server. `dartvel routes` warns for each client-only handler. The barrel
  exports both halves and the client runtime calls
  `registerDartvelClientJobs()`.
- **Every generated backend role shares the store `DATABASE_URL` names.**
  `startBackend` and each role of `dartvelMain` register the job codecs and
  server handlers and call `DVProcessStores.install()`, so a web process
  dispatches onto the database queue a worker works; a declared web process
  with no `DATABASE_URL` says its jobs reach no worker. A worker with no
  `DATABASE_URL`, or no handler a server can run, exits 78 naming it, and
  names each client-only job it cannot run. A process that ticks schedules
  claims each occurrence through `DVDatabaseScheduleLease` on that database;
  a declared `cron` process with no `DATABASE_URL` exits 78 instead of
  starting, unless `DARTVEL_SCHEDULE_LEASE=none` says it is the only one, and
  one on a SQLite file says the claim holds on one host only. A worker or
  cron process given `DARTVEL_HEALTH_PORT` answers `GET /healthz` there and
  nothing else; no port, no endpoint. `--max-jobs` bounds a worker.
- **`dartvel queue work` works the application's queue.** In a Dartvel
  project it regenerates and runs `.dart_tool/dartvel_server.dart` as a
  worker on `--queue` bounded by `--max-jobs`, instead of draining the CLI
  process's own empty queue with no handler registered. Outside a project it
  still works the process's queue.
- **No test in the CLI moves the process working directory, and the suite
  runs at the default concurrency again.** Twenty-four suites set
  `Directory.current` so the command under test would find their temporary
  project. That value is one for the whole process, so whichever suite ran
  beside them read the wrong tree -- `release_coupling`, `middleware_keys`,
  `banned_names` and `shell_command` failed in turn, a different one each
  run. `concurrency: 1` narrowed it without ending it, because the engine
  hands a suite's slot on before the suite has closed. `admin`, `devtools`,
  `ai`, `analyze`, `build`, `db`, `generate`, `import`, `inspect`, `plugin`,
  `preview`, `task` and `test` now take a `root` and read the
  working directory only when given none, which is what the CLI does;
  `task` runs its command in that root and `test` starts its runner there,
  as `build` now starts `flutter`, the terminal toolchain and the embedders,
  rather than wherever the process happens to be. `readDartvelCliVersion`
  takes `from`. `working_directory_test` runs every suite that mentions the
  working directory with a setter that refuses, and fails naming the suites
  that tried.
- **`dartvel infra plan` and `provision` accept several backend instances,
  workers and cron `enabled: false`.** The command hands the renderer the
  default capabilities, which now say the generated backend reads
  `DARTVEL_PORT` and `DARTVEL_ROLE`, so the specification's own services
  block plans: one unit per instance on its own port, one per worker and
  queue, and a cron unit. `logs.ship` is still refused and still applies
  nothing.
- **The generated backend runs as `web`, `worker` or `cron`, on
  `DARTVEL_PORT`.** `dartvel routes` writes `.dart_tool/dartvel_server.dart`,
  the entry point a deployment compiles, which calls the new generated
  `dartvelMain(arguments)`. It reads `DARTVEL_ROLE` or `--role`,
  `DARTVEL_PORT` and `DARTVEL_QUEUE` through `DVProcessConfiguration`, and
  exits 78 naming the variable when one cannot be honoured -- a port that is
  not 1 to 65535, an unknown role -- instead of falling back to the generated
  port. `web` serves on `DARTVEL_PORT`, else the generated port; given no
  role it is the whole deployment and ticks the schedules, and declared
  `web` it leaves them to the cron process and says so. `worker` works
  `DVQueueWorker` over `DARTVEL_QUEUE` and serves nothing. `cron` ticks the
  schedules and serves nothing. Worker and cron start the preview, modules,
  tenancy and AI tools the way `startBackend` does. `startBackend` binds
  `port`, then `DARTVEL_PORT`, then the generated port, refuses in a worker or
  cron process, starts the schedules only where the process ticks them, and
  takes `process`, `scheduleLease`, `scheduleClock` and `scheduleTick`.
  `dartvelStartBackendSchedules` takes `clock` and `lease`, so cron processes
  sharing a `DVCacheScheduleLease` fire an occurrence once. The preview still
  starts before anything else. The entry point cannot register `@DVJob`
  handlers or a queue adapter itself (`jobs.g.dart` imports
  `dartvel_flutter`), so a worker started from it refuses to start until
  something that runs first registers them.
- **`dartvel deploy --functions` for Cloud Run binds the port Cloud Run
  assigns.** Its Dockerfile set `ENV DARTVEL_PORT=$PORT`, which Docker
  expands when the image is built, when `PORT` is unset, so the server was
  handed an empty port. The image now reads `PORT` when the container starts
  (`CMD ["/bin/sh", "-c", "DARTVEL_PORT=\"$PORT\" exec /app/server"]`), and
  an unset `PORT` still reaches the server empty, which refuses to start
  naming `DARTVEL_PORT`. Every Dockerfile says that the image is one whole
  process given no `DARTVEL_ROLE` -- serving and ticking the schedules -- and
  how to run it as `web`, `cron` and `worker` containers instead. The
  tests run each image's command and read the result through the backend's
  own `DVProcessConfiguration`.
- **The generated runtime gives the shared window store its application
  key store.** The store now encrypts world anchor tokens under the
  application key and refuses them when it has no key store, and it has no
  application id to name one by, so an application nobody wired refused every
  anchor even on a desktop with a keyring. The generated runtime sets
  `DVWindowSharedStore.defaultAppKeys = () => dvAppKeyStoreFor('<package>')`,
  the key store `dartvel key` manages under the same name, before any tuned
  store is made. Nothing asks the keyring anything until a token is written;
  where the platform has no key custody the token is still refused.
- **The generated backend starts a preview before anything else runs.**
  `startBackend` calls `DVPreviewServer.start(Platform.environment)` as its
  first statement, so a backend deployed as a preview captures outbound mail
  and notifications, namespaces its queues and uses its own database before a
  module, tool or schedule is registered, and exits instead of serving when
  it cannot establish any of that. `startBackend` takes `previewMembership`
  for members previews and passes it to `serve`. In any other environment the
  generated backend behaves as before.

- **`@DVModel.model3dField()` is generated like any other media field.** The
  model carries `model3dFields`, the upload limits by field; `viewer3D()`
  renders the first 3D field in a `DVModel3DViewer`; the generated page and
  card render that viewer where the field appears; the field is written and
  read as JSON and gets a bundled factory default. A 3D field declared as
  anything but `DVSceneAsset`, or an annotation argument other than `poster`,
  `maxSizeMb` and `maxTriangles` written as a literal, fails generation with
  the reason rather than generating a field with no limit.

- **`dartvel db pull --local` prints `@DVModel` suggestions from the drift
  tables, isar collections and sqflite `CREATE TABLE` statements a project
  already has.** Column types map to model field types with nullability kept;
  a column with no model field type is named as not mapped rather than
  dropped. Suggestions are printed and never applied, and no sensitive field
  is guessed: the output says sensitivity was not inferred. `db pull` without
  the flag is unchanged.

- **`dartvel db migrate --plan`, `--dry-run --against snapshot` and
  `--production`.** `--plan` prints the class of every change the migration
  would make -- instant, online or blocking, from the SQLite library the CLI
  links -- and applies nothing, nor creates a database that is not there.
  `--dry-run --against snapshot` rehearses against
  `.dartvel/db/production.snapshot.json` (or `--snapshot <file>`): production's
  provider, server version, columns and row counts, gated as production, and
  exits 1 when the gate would refuse. `--production` refuses a blocking change
  without `--allow-blocking <reason>` (`DV-SCHEMA-002`), and a real run's
  override is appended to `.dartvel/db/schema_overrides.jsonl`; a dry run logs
  nothing. A provider the CLI has no connection to, with no snapshot, has
  nothing to classify its changes with, so against production they need the
  override. `--against` without `--dry-run` or `--plan` is refused rather than
  applied.

- **A string earlier in a file no longer hides a secret read from the
  secrets check.** `dvExtractSecretUses` stripped `//` and `/*` without
  knowing where a Dart string began, so
  `final u = 'https://api.example.com'; DV.Secrets.get('STRIPE_KEY');` lost
  everything after the URL's `//` and the read was never reported. A `/*` in
  a string, such as a glob, hid every read to the end of the file. Raw strings,
  triple-quoted strings, interpolations holding quotes and escaped quotes
  broke it the same way, and an undeclared or backend-scoped secret passed
  DV-SECRETS-001 and DV-SECRETS-002. The check now reads source with the lexer
  module trust uses, moved to `lib/src/analysis/dart_source_lexer.dart`, so
  there is one lexer and not two. It also no longer reports a read written
  inside a string or a nested block comment, it counts `DVSecrets().get(...)`
  as module trust already did, and each finding carries the line of the read.

- **`dartvel inspect adoption` reports what is Dartvel-managed and what is
  not: routes, models, screens and functions.** The managed half is generated
  pages, the graph's models and backend functions. The unmanaged half is host
  `GoRoute` paths, classes annotated `@freezed`, `@JsonSerializable`,
  `@MappableClass` or `@collection` and drift tables, files outside
  `pagesDir` that build a `Scaffold`, and `shelf_router` routes. Each kind
  says how it was counted and what it cannot see, and a route path that could
  not be read is listed as not measured instead of being left out of both
  counts. `--json` emits the same inventory.

- **`dartvel routes` fails on a route both the host router and a page define
  (DV-ADOPT-002), and on a model that already has a generated serializer
  (DV-ADOPT-003).** Both are checked before anything is written. Host routes
  are read from `GoRoute(path: ...)` calls, with nested routes joined to their
  parent, shell routes not prefixing, and parameter names ignored when
  comparing; a path that is not a plain string literal is logged as unchecked
  rather than passed. A model conflicts when `@freezed`, `@JsonSerializable`
  or `@MappableClass` sits anywhere in its annotation stack, or the class
  refers to generated `_$Name` code. Previously `@DVModel()` above
  `@freezed` generated no model at all and said nothing, because the model
  generator's pattern steps over `@pragma` only.

- **`dartvel.memory` reaches the running application, and doctor checks it.**
  The generated client installs the `memory` section and each device
  profile's `platform`, `ram` and `memory` override with `DVMemory.configure`
  at startup, so `DV.Memory.allocate` applies the declared defaults and
  per-target ceilings. A project that declares none generates nothing.
  `dartvel doctor` reports configuration mistakes, fails a device profile
  whose resolved memory budget exceeds its declared `ram`, and warns with
  `DV-MEMORY-004` when `touchPages` is forced on a configured mobile or
  embedded platform.
- **`dartvel init` adds Dartvel to a project that already exists, and is no
  longer an alias of `create`.** As an alias it replaced the adopting
  project's pubspec with the scaffold template. It now inserts the Dartvel
  dependency (`dartvel_core`, plus `dartvel_flutter` for a Flutter
  application) and a `dartvel:` key, and nothing else: every original line,
  comment and blank line is kept, and the edit is refused rather than written
  when it cannot be proven to be insertions only. The plan is printed first
  with a compatibility report -- the SDK constraint against Dartvel's floor,
  and every package the project shares with Dartvel against Dartvel's
  constraint, with a blocked `mix` pin naming the `dartvel_mix` drop-in. A
  check that cannot be made is reported as unchecked, never as compatible.
  `pagesDir` and `backendDir` are written out, and mapped away from
  `lib/pages` or `lib/backend` when the project's own files there would be
  claimed as pages or served as endpoints. `--dry-run` writes nothing;
  applying needs a yes at a terminal or `--yes`, refuses a blocked plan, and
  replaces the pubspec with one rename, refusing if it changed after the plan
  was shown. `create`'s DV-ADOPT-005 refusal now points at `init`.

- **`dartvel docs` builds the application's own reference from the project
  graph.** It covers models and fields (types, relations, policies, generated
  surfaces, and example data built from each field's type), backend functions
  (signature, doc comment and the request lifecycle stages in the order the
  generated backend runs them), the route index (pages, generated model pages,
  mounted module pages), jobs and cron, a policy matrix of resource against
  action, the module map with what each module was granted, and the
  diagnostics glossary from the registry `dartvel explain` reads. Descriptions
  are doc comments, read through each node's source mapping. A sensitive field
  is named, marked and never valued. Decision records under `docs/decisions`
  (or `dartvel.docs.decisions`) link to the nodes they name as
  `` `model:Order` ``, `` `function:checkout` `` and so on, and those nodes
  link back. `DV-DOCS-001` is reported for a name that no longer exists, and
  `DV-DOCS-002` for a node whose mapping no longer holds its declaration.
  `graph.json` in the site is byte-for-byte the graph `dartvel mcp` hands an
  agent. Output is byte-deterministic. `--output`, `--fatal-warnings`, and
  `--serve`, which serves on loopback and rebuilds on change.

- **The project graph marks a sensitive field wherever it sits in its
  annotation stack, and reads a backend function with middleware under its
  annotation.** `@DVModel.sensitiveField(encrypted: true)`, and a sensitive
  field with `@DVModel.searchableField()` under it, were described as ordinary
  fields to `dartvel inspect` and to an agent over `dartvel mcp`. The model
  generator already accepted both. A function with `@DVUseMiddleware` below
  `@DVBackendFunction` was read as an unannotated file named after itself, at
  line 1.

- **Generated output is byte-identical for identical inputs, and
  `dartvel generate --check` fails when it is stale.** Every generated file
  used to open with a wall-clock `// BUILD:` stamp, so every regeneration
  rewrote every file whether or not anything had changed. The stamps are gone.
  The generator version is recorded once, in the
  `lib/dartvel_client/dartvel_client.dart` header. `dvGenBuildId`, which
  `dartvel dev` prints when the backend starts, is now a hash of the generated
  backend routes instead of a time. `--check` regenerates two copies of the
  project in a scratch location and writes nothing into the project. It exits
  non-zero and prints `DV-GEN-001` for each path the generator would change,
  and `DV-GEN-002` for each path that differs between the two copies.

- **`dartvel flags list` and `dartvel flags prune`.** `list` prints every
  declared flag with its type, compiled default, owner, expiry and settle
  mode. `prune` prints the flags past their expiry, each with every
  `file:line` of application code that still reads it — generated output and
  the declarations themselves excluded — or says it has no remaining reads and
  can be deleted outright. The reads are the point: deleting a flag means
  deleting the branches it guards, and a list of due names without them is a
  list of reasons to leave the flags in. `set`, `rollout`, `off` and
  `override` change rules a deployment serves and are not here yet.

- **`@DVFlags()` generates typed `Flags` accessors** into
  `lib/dartvel_client/flags.g.dart`. A flag named by a string can be misspelt,
  and a misspelt flag does not throw — it misses and answers its default for
  ever — so each `@DVFlag` field becomes a `DVFeatureFlag<T>` member carrying
  its key, compiled default, owner, expiry, settle mode and, for an enum, its
  values, with its doc comment. `Flags.all` and `registerDartvelFlags()`
  declare them to the runtime. Refused rather than generated around: a flag
  with no `expires:` or `owner:`, a public `@DVFlags` class, a type a flag
  cannot carry (flags hold `bool`, `String`, `int`, `double` and enums; a
  structure is configuration), an impossible date, and a name declared twice.
  A flag past its expiry is a `DV-FLAGS-004` warning naming its owner.

- **`dartvel create` refuses to scaffold over a project it did not create
  (`DV-ADOPT-005`).** One of its steps replaces `pubspec.yaml` with the
  scaffold template. In an empty directory the file being replaced is the one
  `flutter create` wrote a second earlier, which is the intent. In a directory
  that already holds an application it replaced every dependency, version and
  setting the team had declared — and `init` and `new` are aliases of this
  same command, so the word someone with an existing project reaches for first
  was the destructive one. It announced itself as an information line reading
  "Overwriting pubspec.yaml with Dartvel configuration...". Nothing else in
  the CLI destroys a file it did not write. The check runs before
  `flutter create`, because after that there is no way to tell whose pubspec
  is on disk; a `dartvel:` key marks one the template wrote, and a
  commented-out example does not count as one.

- **`dartvel create` no longer pins a new project to a three-release-old
  `dartvel_shelf`.** The scaffold interpolates a version constant for
  dartvel_core, dartvel_flutter and dartvel_cli, but wrote `dartvel_shelf:
  ^0.3.0` as a literal beside them. A caret on a 0.x version stops at the next
  minor, so every project created since shelf 0.4.0 asked for `>=0.3.0 <0.4.0`
  and resolved a shelf from before most of what the project used existed. It
  is `dartvelShelfVersion` now, bumped by `tool/bump_version.dart` with
  everything else. The test that was supposed to cover this read the list of
  packages the constant feeds rather than the constraints the template writes,
  so the one wrong constraint was the one it could not see; it now reads the
  rendered pubspec.
- The site and the example applications declare the packages they are built
  against. All three said `^0.2.1` -- core, flutter and cli -- and `^0.3.0`
  for shelf, while the packages were at 0.5.0 and 0.6.0. Each resolves through
  `pubspec_overrides.yaml`, so nothing here ever built against the constraint
  and nothing failed; a reader copying the file got a release from before the
  features the application demonstrates. `tool/bump_version.dart` bumps them
  with the packages, and `tool/check_constraints.dart` fails the release if
  any application, or any scaffold constraint, stops admitting what is being
  published.

- `dartvel.windowing.enabled` reaches the runtime. The capability has taken
  the parameter since it was written and no build ever passed one, so a
  project that switched windows off still got them, and a window that
  degraded blamed the target rather than the line that withdrew them
  (`DV-WINDOW-005`).

## 0.5.0

- The package no longer ships `lib/builder.dart`, a build_runner Builder that
  wrote nothing and that no `build.yaml` ever declared, so it could not run
  even if a project asked it to. With it goes the `build` dependency every
  install of the CLI was resolving. Nothing imported it; if you did, the
  replacement is `dart run dartvel_cli:dartvel routes`.
- `dartvel create` no longer scaffolds a `build_runner` setup. Dartvel's code
  generation is `dart run dartvel_cli:dartvel routes`, which `dartvel dev` and
  `dartvel build` run for you, so a new project was resolving and downloading
  a builder it never used -- and being pointed at the retired
  `dartvel_generator` path. Add `build_runner` back yourself if some other
  package's builders need it (`json_serializable`, `freezed`,
  `flutter_vscode`); `dartvel dev` and `dartvel build` still run it when it is
  declared. The scaffolded README now has a "Generating" section naming
  `dartvel routes`.
- A home widget's preview page names itself with a level-1 heading of its
  title when it has no bar to carry one. `dartvel build web` audits every
  page for a level-1 heading, and the preview route rendered the widget and
  nothing else, so every application with a home widget failed its own web
  build on that page. With `showAppBar: true` the bar's title is the heading
  and the body does not repeat it; a widget that builds its own Scaffold is
  left alone, since a heading above one would break its layout.
- Image variants, NextFaster's other half. `dartvel build web` writes every
  raster image declared under `flutter.assets` at each configured width
  narrower than it, into `assets/_dartvel/img/<width>/`, and hands the
  application what it wrote as `DARTVEL_IMAGES`: `DVImageView` then asks for
  the width its slot needs on this screen. Never wider than the image, and
  never a width that was not written, so no variant is a 404. A GIF is left
  out, since resizing keeps one frame of an animation. Nor is a variant ever
  a bigger download than its source: re-encoding can undo compression the
  source already had -- the example's 1200-wide PNG came out larger at 1080
  -- and then the source's own bytes are written at that width instead.
- `dartvel.images` in pubspec.yaml: `widths`, `quality` and `remoteHosts`.
  A web-server build carries it into dartvel_routes.json for the server's
  `/_dartvel/image`, which resizes images from those hosts and no others.
- The semantics capture reads the slot each image was laid out in, from the
  page, and the prefetch manifest carries it. A link can then prefetch the
  variant for the visitor's pixel ratio rather than the build's. Those
  images stay out of a page's head, because which file a visitor needs
  depends on a screen the head cannot know.
- A web-server build marks guarded routes `"guarded": true` in
  dartvel_routes.json, from the router's own list, and carries
  `dartvel.web.server.streaming: shell` into the manifest. The server needs
  both to send a route's head before its data: a guarded route's answer
  depends on the request, so it is the one kind of route that must not be
  sent early.
- Pages are split out of main.dart.js on the web. Every page was imported
  `deferred`, but the generator copied each private page's body into the
  router, which is eager, so dart2js found all of it reachable from `main()`:
  the site built with three of its four pages having no deferred part at all
  (`deferredLibraryParts:{p0:[],p1:[],p2:[0],p3:[]}`). A lowered body now goes
  into `lib/dartvel_client/pages/<page>.g.dart`, which only the router's
  deferred import reaches, and every page gets parts of its own that
  `loadLibrary()` fetches.
- The service worker precaches those parts. A page's code used to be in
  main.dart.js, which every visit caches; once it is in a part, a page never
  opened online would fail to load offline.
- Each prerendered page names its own code and first-frame images in its
  head. dart2js writes which part files each deferred import loads into
  main.dart.js; `dartvel build web` reads that table with the generated
  router and adds a `<link rel="preload">` for the page's parts, so a page
  opened directly downloads them alongside main.dart.js instead of a round
  trip after it boots. The semantics capture now also records the images each
  page fetches while it renders, which are preloaded the same way -- as
  `fetch` with `crossorigin` for the bytes Flutter reads, since a preload
  requested any other way is not reused and the image downloads twice.
- The same lists are written to `dartvel_prefetch.json`, which a link reads to
  prefetch a page's images before the visitor gets there.
- A launch splash on every platform, from `dartvel.splash`, with nothing to
  install and nothing to run. The files `flutter create` writes open every
  application on white -- Android's launch theme, iOS's launch storyboard,
  and on the web a blank page for as long as main.dart.js takes -- and macOS
  on black. `dartvel build` now writes the colour and an optional image into
  each: the web shell and so every prerendered page, Android's launch
  background plus the API 31 splash that ignores it, the iOS storyboard with
  a dark-mode colour set, the macOS view and the Linux view. With nothing
  configured the colour is `dartvel.pwa.backgroundColor`, the image the
  project icon, and dark mode gets `#121212` rather than white. On the web
  the splash sits under Flutter's view, so the application covers it the
  moment it paints, and it is hidden with scripting off, where the page's
  content is the noscript block. A launch file somebody designed is left
  alone unless `dartvel.splash.overwrite` is set; Windows needs nothing,
  since its runner shows the window only on the first frame.
- `@DVClientCron` schedules run while a page is on screen rather than from the
  moment the router is created. The timer they started there had no owner:
  it was never stopped, creating a second router started a second one so
  every schedule ran twice, and a widget test that built the router ended
  with it still running -- which is why eight of the example's tests failed.
- Generated code passes the analyzer a Flutter project runs, where an info is
  a failure. Three things in it did not, in any application that used them:
  an AI tool's schema with `const` on one value and not its siblings, a
  redundant `const` in the sitemap entries, and a route target named after a
  page directory with an underscore in it.
- **A route's typed target is lowerCamelCase: `/next_shift` is
  `DVRoutes.nextShift`.** It was `DVRoutes.next_shift`, which Dart's style
  lint rejects. The old name is still generated, as a deprecated alias for
  the new one, so code written against it keeps compiling; it goes in the
  next minor release.
- The renderer starts downloading while the page parses. CanvasKit is 7 MB
  and nothing asked for it until flutter_bootstrap.js had arrived and run;
  index.html, and so every prerendered page, now preconnects to gstatic and
  preloads the CanvasKit files itself. The variant is chosen with the
  loader's own test -- the smaller `chromium` build where Blink has
  ImageDecoder and the ICU break iterators -- and each file is requested the
  way the loader requests it, so in Chrome both are fetched once and the
  loader takes them from the preload. No hints are written for a `--wasm`
  build or a loader told where CanvasKit is or which variant to use, since a
  hint for the wrong file is 7 MB for nothing.
- A web-server build writes `dartvel_prefetch.json` too, keyed by route
  pattern -- parameterised ones included, which the static build cannot
  serve -- so the server can name each route's own deferred parts and images
  in the head it sends. The shell is left alone: it is served for every
  route, and one route's list written into it would be wrong for all the
  others.
- `dartvel preview` streams `shell` as the deployed server does: the head,
  with the route's own parts, before the data; a guarded route waits and
  keeps its status; a record found hidden after the flush is a noindex page.
  It had only the older split, head after the data, so a developer
  previewing `shell` watched every page wait on the resolver and deployed
  something that behaved differently.

## 0.4.1

Fixes two faults the published 0.4.0 carried.

- The 0.4.0 binary reported itself as 0.3.2. `dartvel --version` prints a
  constant that no pubspec mentions, and the bump to 0.4.0 missed it. Because
  `dartvel update` compares the same constant with the latest release, every
  0.4.0 install offered itself 0.4.0 as an update, installed it, and offered
  it again.
- `dartvel create` wrote `^0.2.1` for dartvel_core, dartvel_flutter and
  dartvel_cli, and has since 0.3.0. A caret on a 0.x version stops at the next
  minor, so every new project resolved Dartvel 0.2.x. It writes `^0.4.0` now.
  **A project created with 0.3.x or 0.4.0 still says `^0.2.1`; change those
  three constraints to `^0.4.0` by hand.**
- Both versions are now moved by the release tooling and checked by the gate
  that runs before publishing, so a mismatch stops the publish itself.
- Headless Chrome is one shared copy per machine, in the user cache, instead of
  one per project under `.dart_tool`. A build already in the shared cache is
  reused whichever puppeteer release pins which, so projects resolving
  different puppeteer versions no longer each download their own 380 MB
  browser.

## 0.4.0

- `dartvel build android` writes the Activity, the capture provider and the
  permissions an application declares under `dartvel.android.permissions`,
  plus the two permissions the framework binds whether or not a project asked:
  `VIBRATE` and `USE_BIOMETRIC`. Both are normal permissions, granted at
  install with no dialog, which is exactly why their absence was invisible --
  the application ran, the binding was registered, and the call threw where
  nobody was looking.
- Only normal permissions are ever added on a project's behalf. A dangerous
  one would put a question in front of its users that its author never wrote,
  and there is a test asserting `BLUETOOTH_CONNECT`, `CAMERA`,
  `READ_CONTACTS`, `ACCESS_FINE_LOCATION` and `POST_NOTIFICATIONS` never
  appear in a manifest that asked for nothing.
- `dartvel db migrate` runs the statements it prints. It used to print a line
  per model, say they were synced successfully, and execute nothing at all.
  For Postgres or MySQL it writes the statements out and says it did not run
  them, because the CLI has no connection to a managed database.
- Declared middleware runs. Ten of the nineteen keys now reach the generated
  router in the order declared; the annotation previously had one reader, a
  check that the name was spelled correctly, which then dropped the list.

## 0.3.2

- Corrected the constraints on sibling Dartvel packages, which named the
  previous release rather than the one published alongside them. A caret on a
  0.x version stops at the next minor, so `dartvel_core: ^0.2.1` excluded the
  0.3.1 published beside it -- a user installing the 0.3.1 set resolved 0.2.x
  for every sibling and got none of what that release contained. `dart pub
  publish --dry-run` could not see it, because it resolves against
  pubspec_overrides.yaml and every sibling points at a local path.

## 0.3.1

- `dartvel update` fetches the latest published binary and replaces the running
  one, verifying its checksum first and keeping the old binary alongside. A
  no-op when already current.
- `@DVFunctionalWidget` generates a widget class rather than a function, so a
  generated component can be const and can reach a BuildContext without every
  caller threading one.
- Lowered page and widget bodies carry the imports they were written against,
  and a body that reaches for a private symbol is refused with a message naming
  it rather than emitting generated code that does not compile.

## 0.3.0

Four queue brokers, both network databases reachable over TLS, static
generation that produces pages, and a page that can have a body.

### Queues, on real brokers

Seven adapters now: in-memory, database, Redis, SQS, RabbitMQ, Pub/Sub and
Kafka. The four that talk to a network service are verified in CI against the
real thing -- ElasticMQ, RabbitMQ's own image, Google's emulator and Apache
Kafka -- rather than against a fake that agrees with whatever the adapter does.

That distinction found nine bugs which every unit test had passed: a backoff
sent as an initial delay, an AMQP channel limit above the server's,
delivery-mode written to the wrong bit, publishes returning before the broker
had them, a payloadType that would have stopped every handler matching, a Fetch
reply parsed with three fewer fields than it has, offset commits sent to a
broker that was not the group's coordinator, and a first coordinator lookup
that is always refused and always retriable.

Each adapter is written around what its service actually offers. SQS and
Pub/Sub refuse `pending` rather than returning an empty list, because an empty
list reads as "there is nothing" when the truth is "I cannot see". Kafka is a
log, so it has no dead letters, no priority and no out-of-order retry, and
`lag` gives the honest version of a backlog: a distance, not a list.

### Databases

PostgreSQL and MySQL both negotiate TLS, which is what a managed endpoint
requires -- Aurora, Neon, Supabase, PlanetScale and Cloud SQL all demand it and
most refuse plaintext, so before this the adapters reached localhost and
nothing else. `sslMode` takes libpq's names, so a connection string copied from
a provider's console pastes in unchanged.

A refusal is fatal at `require` and above. Falling back would put the password
on the wire in the clear while the caller believed the connection was
encrypted.

### Pages can have bodies

A private `@DVPage` input had to be a single expression, so every page needing
a local, a loop or a condition was written as a one-line wrapper around a
public helper. Block bodies are lowered into the generated widget now.

`@DVFunctionalWidget` and `@DVBackendFunction` still require expression bodies.

### Static generation

`dartvel build web` writes a page per route and expands parameterised routes
through the application's own resolvers. `@DVModel(generatePages: true)`
now generates the route as well as the paths -- it previously produced a list
of addresses that all resolved to the application's own not-found page.

A page no route serves is refused rather than written.

### The web output

Crawler-visible HTML is built from the page's semantics tree rather than from
string literals in the source, so it carries real headings, anchors and
landmarks instead of one paragraph per source line. Pages gained structured
data, a stylesheet for `sitemap.xml`, and an `.htaccess` that path URLs need
and that nothing was writing.

In-app links push the route instead of tearing the document down and rebuilding
the whole application, which is what a real anchor in the semantics tree does
by default.

## 0.2.1

- First published release.

Dartvel's packages are published under the `dartvel_dev` name on pub.dev.
`dartvel` was taken on 2026-08-06 by an unrelated package, so the published
identifier carries a suffix while the command stays `dartvel`.
## 0.11.1 — 2026-10-05

- Build indexed, deduplicated asset packs with cached compression and deferred
  AOT loading units where the host SDK and embedded native library support them.
