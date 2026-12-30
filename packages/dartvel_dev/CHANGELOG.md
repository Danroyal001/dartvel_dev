## 3.50.14 — 2026-12-30

- One page pipeline for `dartvel dev --release` and the web-server binary (`dvServePage`) with the page Content-Security-Policy on every reply (a repeat-visit `304` included); texted one-time codes fill themselves in (WebOTP, Android SMS User Consent); Studio's records list is one shared table (pages, sorting, search, filters, bulk actions); new first-party modules `dartvel_blog`, `dartvel_comments`, `dartvel_contact` and `dartvel_gallery` and a site template; backups and restore (CLI and Studio), automatic rollback of a failed deploy, a one-command server installer, spam protection for forms, a content API, translations, activity and Redirects screens in Studio, a content workflow, form fixes and two-factor sign-in checks in Rust. See the root CHANGELOG.md.

## 3.50.13 — 2026-12-28

- The server-rendered "Show password" button works under the app's Content-Security-Policy (a hashed script with `data-dv-reveal`, no inline `onclick`); `DVClock` and `DVClockBuilder` keep the time of day fixed in the build's capture and the handover frame, then show the real time, so a clock on a server-rendered page no longer shows the build hour; the GStreamer web stub carries the whole Linux API (`DVGStreamer.runToEos`, `DVGStreamerPlayer`, `DVGStreamerFrameEncoder`), so apps that use it analyze and build for the web. See the root CHANGELOG.md.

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

- Released with Dartvel 3.50.3: `dartvel.server.requestTimeoutSeconds` for long uploads. See the root CHANGELOG.md.

## 3.50.2 — 2026-12-06

- Released with Dartvel 3.50.2: ad clicks served from the page cache, a linear CSS minifier, one-hop redirects, analytics that never block, previews in the app's theme, and shared payment merchants with refunds. See the root CHANGELOG.md.

## 3.50.1 — 2026-12-05

- Released with Dartvel 3.50.1: consented first-party analytics (visits, referrers, clicks and named events counted on your own server, Studio Analytics, GA4 forwarding), and site search that reads page text, not styling. See the root CHANGELOG.md.

## 3.50.0 — 2026-12-05

- Released with Dartvel 3.50.0, built on Flutter 3.50.2 and Dart 3.14.2 (the new floor: Dart 3.14.0, Flutter 3.50.0). See the root CHANGELOG.md.

## 3.47.28 — 2026-12-05

- Released with Dartvel 3.47.28: SSR-first fields keep typing while the app starts, link previews on every link (with a safe server-side unfurl), social link-preview cards for every route, depth and motion on the modifier chain, and equal-height grid rows. See the root CHANGELOG.md.

## 3.47.27 — 2026-12-04

- Released with Dartvel 3.47.27: data models with a nullable list, map or nested model field compile again; `dartvel routes` about twice as fast on widget-heavy apps. See the root CHANGELOG.md.

## 3.47.26 — 2026-12-04

- Released with Dartvel 3.47.26: data models with a list, a map or a nested model field save (they were refused by SQLite); mounted modules with pages and server code build and run. See the root CHANGELOG.md.

## 3.47.25 — 2026-12-03

- Version aligned with dartvel_core 3.47.25.

## 3.47.24 — 2026-12-01

- Version aligned with dartvel_core 3.47.24.

## 3.47.23 — 2026-11-29

- Version aligned with dartvel_core 3.47.23.

## 3.47.22 — 2026-11-28

- Version aligned with dartvel_core 3.47.22.

## 3.47.21 — 2026-11-28

- Version aligned with dartvel_core 3.47.21.

## 3.47.20 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.20.

## 3.47.19 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.19.

## 3.47.18 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.18.

## 3.47.17 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.17.

## 3.47.16 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.16.

## 3.47.15 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.15.

## 3.47.14 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.14.

## 3.47.13 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.13.

## 3.47.12 — 2026-11-26

- Version aligned with dartvel_core 3.47.12.

## 3.47.6 — 2026-11-20

- Version aligned with dartvel_core 3.47.6.

## 3.47.5 — 2026-11-17

- Version aligned with dartvel_core 3.47.5.

## 3.47.4 — 2026-11-16

- Version aligned with dartvel_core 3.47.4.

## 3.47.3 — 2026-11-16

- Version aligned with dartvel_core 3.47.3.

## 3.47.2 — 2026-11-15

- Version aligned with dartvel_core 3.47.2.

## 3.47.1 — 2026-11-14

- Version aligned with dartvel_core 3.47.1.

## 3.47.0 — 2026-11-14

- The version now follows Flutter's. From this release a Dartvel version is `<Flutter major>.<Flutter minor>.<Dartvel release>`: 3.47.0 is the first release numbered on Flutter 3.47, and the last number counts Dartvel's own releases on it. The release before this one was 0.13.51. Every published package, the CLI, the npm packages and the Homebrew formula carry the same version.
- Moving from 0.13.x: a caret does not cross the line (`^0.13.51` stops below 0.14.0), so `pub upgrade` alone keeps a project on 0.13.51. Install the 3.47.0 CLI (`npm install -g dartvel_dev@latest`, `dartvel update` or `brew upgrade dartvel_dev`) and run `dartvel upgrade --project` in the project.
- Version aligned with dartvel_core 3.47.0.

## 0.13.44 — 2026-11-12

- Version aligned with dartvel_core 0.13.44.

## 0.13.43 — 2026-11-12

- Version aligned with dartvel_core 0.13.43.

## 0.13.42 — 2026-11-12

- Version aligned with dartvel_core 0.13.42.

## 0.13.41 — 2026-11-11

- Version aligned with dartvel_core 0.13.41.

## 0.13.40 — 2026-11-11

- Version aligned with dartvel_core 0.13.40.

## 0.13.39 — 2026-11-11

- Version aligned with dartvel_core 0.13.39.

## 0.13.38 — 2026-11-11

- Version aligned with dartvel_core 0.13.38.

## 0.13.37 — 2026-11-11

- Version aligned with dartvel_core 0.13.37.

## 0.13.36 — 2026-11-11

- Version aligned with dartvel_core 0.13.36.

## 0.13.35 — 2026-11-11

- Version aligned with dartvel_core 0.13.35.

## 0.13.34 — 2026-11-10

- Version aligned with dartvel_core 0.13.34.

## 0.13.33 — 2026-11-10

- Version aligned with dartvel_core 0.13.33.

## 0.13.32 — 2026-11-10

- Version aligned with dartvel_core 0.13.32.

## 0.13.31 — 2026-11-10

- Version aligned with dartvel_core 0.13.31.

## 0.13.30 — 2026-11-10

- Version aligned with dartvel_core 0.13.30.

## 0.13.29 — 2026-11-09

- Version aligned with dartvel_core 0.13.29.

## 0.13.28 — 2026-11-09

- Version aligned with dartvel_core 0.13.28.

## 0.13.27 — 2026-11-09

- Version aligned with dartvel_core 0.13.27.

## 0.13.26 — 2026-11-07

- Version aligned with dartvel_core 0.13.26.

## 0.13.25 — 2026-11-07

- Version aligned with dartvel_core 0.13.25.

## 0.13.24 — 2026-11-07

- Version aligned with dartvel_core 0.13.24.

## 0.13.23 — 2026-11-07

- Version aligned with dartvel_core 0.13.23.

## 0.13.22 — 2026-11-07

- Version aligned with dartvel_core 0.13.22.

## 0.13.21 — 2026-11-05

- Version aligned with dartvel_core 0.13.21.

## 0.13.20 — 2026-11-05

- Version aligned with dartvel_core 0.13.20.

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
- `dartvel_documents` compiles for the web: PDFium sits behind a conditional import, and on the web `DVDocuments.open` answers `DVDocumentUnavailable` with the reason. Its first version imported `dart:ffi` from the public library, which broke Media-Bits' web build.
- New package `dartvel_documents`: PDFs drawn by a bundled, sha256-pinned PDFium (every desktop and mobile target), presentations converted with LibreOffice where installed; `DVDocuments.open`, `renderPage`, `DVDocumentPage`. Verified on Linux x64; other targets bundle it but are not yet run. Built for Media-Bits' PowerPoint and PDF items.

## 0.13.15 — 2026-10-22

- `DVMediaController.play()` after the end starts again from the start, as a browser's video does. On Linux a finished video stayed on its last frame and Play did nothing. Found in Media-Bits' transport.
- Linux file and message dialogs belong to the window the person is using (transient for it, modal, centred on it), never to a window opened with `takesFocus: false`. With no owner the window manager placed them where it liked; with a projector filling another display that was behind the projector, and nothing seemed to happen. Found in Media-Bits on a two-display desk.

## 0.13.14 — 2026-10-22

- Native scaffold cleanup retains Flutter's resolved plugin metadata, so a fresh development build can name the JNI and other native plugins in its shell manifest. Counter-app tests and IDE artifacts are still removed.
- An armed `.draggable(...)` refreshes its outgoing payload on rebuild and clears it on removal.
- Drop zones and draggables retain their names as `title` and `aria-label` in the server document, including names derived from their text, through the existing semantics renderer.
- Drag and drop on one widget and out of the app: `DVModifier().dropTarget(onDrop: ...)` takes files, links and text dropped on it (the smallest target under the drop wins, else the window), and `.draggable(DVDragPayload(...))` carries them to a drop target in the app or, in a browser, out to other tabs and applications. `DVDropEvent` gains `urls`, and its `files` are `DVIncomingFile`s read with `await file.readBytes()` whether the platform gave a path, an Android content URI or a browser `File`; `DVDragDrop.draggingOver` still reports a drag over an accepting window. Drop zones and draggables are named like every hoverable control (their words or `.tooltip(...)`), enforced at run time and by the tooltip lint. `dartvel build android` writes a JNI-reached `OnDragListener` bridge and `dartvel build ios` a `UIDropInteraction`/`UIDragInteraction` bridge. Verified: widget and window delivery in tests, and in headless Chrome a file, link and text dropped through Chrome's own drag pipeline plus a drag out of a `.draggable()`. Not yet run on an Android or iOS device; desktops have no drag out to other applications yet.
- Breaking: `DVDroppedFile` is replaced by `DVIncomingFile`. Its synchronous `bytes` is now `await file.readBytes()`, and `mimeType` is nullable instead of an empty string.
- `dartvelDefaultTheme` names its bundled Manrope by asset path (`packages/dartvel_flutter/Manrope`) instead of passing `package:`. Flutter hands a theme's package on to every style merged into it, so a widget naming an installed font loaded with `DV.Platform.fonts` asked for `packages/dartvel_flutter/<font>` and was drawn in Manrope. Found in Media-Bits' font picker on Linux, where every font previewed the same.

## 0.13.13 — 2026-10-21

- `DV.Platform.fonts`: the installed font families and faces (`families()`, `faces()`), and `load(family)` to render a picked family through FontLoader. Linux via fontconfig (the list matches `fc-list`, verified in a running app) and the web via the Local Font Access API (verified in headless Chrome); Windows (registry), macOS (CoreText) and Android (`/system/fonts`) written and unit-tested, not yet run there; iOS and other browsers answer an empty list with the reason.
- `DVWindowOptions(takesFocus: false)`: a projector or stage-display window that never takes the keyboard from the operator's window, when it opens, when it is clicked, or through a widget inside it. Built on Linux (GTK accept-focus and focus-on-map off) and verified with two windows under openbox on a two-monitor X server; elsewhere the window opens with `DV-WINDOW-016` on its `codes`.
- A native folder generated by `flutter create` or a vendor embedder's `create` (tizen, elinux, webos, tvos) leaves nothing else in the project, also when the command fails: no counter-app `test/widget_test.dart`, `.metadata`, `.iml`, `lib/main.dart` or empty `test/`. 0.13.10 covered only a successful `flutter create`.
- File associations: `dartvel.fileAssociations` (or `DartvelConfig.fileAssociations` in a Dart config class, same parser and messages) is registered by `dartvel build` on every target: web manifest `file_handlers`, a Linux/Sony eLinux desktop entry and shared-mime-info package, a per-user Windows registry script, macOS/iOS document types and UTIs, Android intent filters, Tizen app controls. Opened files arrive on `DV.Platform.associations.opened` on every target, with `pick()` as the fallback; per-type icons on web, Linux and Windows. Verified on Linux (a file opened through `gio open` reaches the running app, a second file is handed to the same instance) and on the web (manifest handlers and `launchQueue` delivery in headless Chrome). Android, iOS, macOS, Windows and an installed PWA are generated and unit-tested, not yet run there; Tizen delivery is not wired; no MSIX is produced.
- Build cache: `dartvel build web` / `web-server` reuse Flutter's web build and each route's semantics capture when their inputs' contents are unchanged (`.dartvel/cache`, `--no-cache` to bypass). A warm rebuild of a fresh `dartvel create` app took 73 s instead of 263 s with byte-identical output, server binary included; a backend-only edit recompiles Flutter but reuses every capture. The Flutter web step now starts from an empty `build/web`.
- `SOURCE_DATE_EPOCH` fixes the service worker's build id, so two builds of the same sources can be compared byte for byte.

## 0.13.12 — 2026-10-21

- App icon quick actions (`dartvel.appShortcuts`, `DVAppShortcut`) declared once and written by the build for every target: the web manifest's shortcuts, Android `shortcuts.xml`, iOS `UIApplicationShortcutItems`, Linux desktop actions. Each opens its route.
- `DVContextMenu`: a per-element menu opened by right-click, long-press, the menu key or Shift+F10, and by screen readers as custom actions. On the web it adds "More" for the browser's menu and leaves Shift+right-click to the browser; it steps aside for selected text so Copy and Select all still open; every item's tooltip is its label.
- Android media: `dartvel build` writes a Media3 (ExoPlayer) player, media session and CameraX camera bridge behind the existing `DVMediaController` and `DVCameraController` contracts, with device selection, permissions and one native event decoder shared with Apple targets. Built and unit-tested; not yet verified on a device. Apple players and cameras are not implemented yet.


## 0.13.11 — 2026-10-21

- A web-server binary built without Studio answers `/_dartvel/pages` with an empty list instead of a 404 on every page load.


## 0.13.10 — 2026-10-21

- Linux video, cameras and screens through GStreamer: frames drawn into Flutter, webcams and capture cards (`DVCameraDevice`, `DVBox.camera(device:)`), each display as a screen (`DVCameraLens.screen`; also the web's `getDisplayMedia`), JPEG photos and MP4 recording; the first audio output or microphone that opens.
- `DVWidgetRecorder` and `DVBox.recorded`: record part of the screen to MP4 or stream it over RTMP. `loop:` on media boxes; one camera or player shared by several boxes.
- `dartvel.startRoutes` (the page an installed target opens on); the build shows the generator's error; `dartvel_windowing` builds for the web, with `showInWindowDialog`.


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

- Dartvel 0.13.2: `generatePages`, always-visible page scrollbars.

## 0.13.1 — 2026-10-15

- Dartvel 0.13.1: host routing rewritten; pages keep their own descriptions.

## 0.13.0 — 2026-10-15

- Dartvel 0.13.0: one-line `DV.run(args)` entry, middleware fields, typed backend functions, conventions checks, host routing.

## 0.12.2 — 2026-10-14

- Released alongside dartvel_core, dartvel_flutter and dartvel_cli 0.12.2: the password eye everywhere, form fields in server-rendered HTML, private `/metrics`, and site pages read from a web-server binary.

## 0.12.1 — 2026-10-14

- Released alongside dartvel_cli 0.12.1 (model field defaults survive reads and migrations); no changes in this package.

## 0.12.0

- Released with the rest of Dartvel 0.12.0; see the repository CHANGELOG.

## 0.11.5

- Version alignment with Dartvel 0.11.5.

## 0.11.4 — 2026-10-08

- Resolve the matching 0.11.4 Dartvel package family.

## 0.11.3 — 2026-10-08

- Resolve the matching 0.11.3 Dartvel package family.

## 0.11.2 — 2026-10-07

- Resolve the matching 0.11.2 Dartvel package family.

## 0.11.1 — 2026-10-05

- Resolve the matching 0.11.1 Dartvel package family.

## 0.11.0 — 2026-10-05

- Resolve the matching 0.11.0 core, Flutter, shelf and CLI package family.

## 0.10.0 — 2026-10-02

- Released with dartvel_core, dartvel_shelf, dartvel_flutter and dartvel_cli
  0.10.0, and dartvel_generator 1.4.3. No code changes in this package.

## 0.9.3

- Released with dartvel_core, dartvel_flutter and dartvel_cli 0.9.3, and
  dartvel_shelf 0.9.2: Studio lists every page and designs data models,
  upstream Shelf adapter (`fromShelf`), native WebSockets with event-driven
  delivery, response body backpressure, and native static file streaming.
  The constraints on its siblings move with them.

## 0.9.2

- Released with dartvel_core, dartvel_flutter and dartvel_cli 0.9.2: the web
  page shows its text and a loading bar before Flutter starts, a DV loading
  bar for page loads and `DV.progress`, and Dartvel pages in a host on
  auto_route or Flutter's Navigator. The constraints on its siblings move
  with them.

## 0.9.1

- Released with dartvel_core, dartvel_shelf, dartvel_flutter and dartvel_cli
  0.9.1: Studio's own sign-in, and one page renderer for both web targets.

## 0.9.0

- Released with dartvel_core, dartvel_flutter and dartvel_cli 0.9.0: module
  sources reach more platforms through a carrier per target, and
  `DVBox.threePane`. The constraints on its siblings move with them.

## 0.8.0

- Released with dartvel_core, dartvel_flutter and dartvel_cli 0.8.0: links to
  headings, password managers on the auth pages, `dartvel add` for Dart,
  npm, C, Rust, WebAssembly, JVM and Apple sources, and the Studio formula
  bar and command palette. The constraints on its siblings move with them.

## 0.7.1

- Released with dartvel_flutter 0.7.1, which fixes Esc on a web page; no
  changes in this package.

## 0.7.0

- **`dartvel_database.dart` exports the cache adapters again.** It showed
  `DVCacheAdapter`, `DVMemoryCacheAdapter` and `DVDatabaseCacheAdapter` from
  dartvel_flutter, which had stopped exporting two of them, so publishing
  warned `undefined_shown_name` and an import of this entrypoint could not
  reach them. dartvel_flutter exports every adapter now, for
  `DV.Cache.withAdapter`, and this entrypoint shows `DVCache`, `DVCacheView`
  and all five adapters.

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

- Tracks dartvel_core, dartvel_flutter and dartvel_cli 0.6.0 and
  dartvel_shelf 0.7.0. See their changelogs; several changes are breaking.

## 0.5.0

Ships the 0.5.0 CLI: link prefetch, per-page deferred bundles, image variants,
the launch splash, shell-first web-server streaming, and the retirement of the
build_runner generation path. Raises its floor to dartvel_cli 0.5.0.

## 0.4.1

Raises its floor to dartvel_cli 0.4.1, so an install can no longer resolve the
0.4.0 CLI that reported itself as 0.3.2 and offered itself as an update for
ever. The `^0.4.0` it declared would already admit 0.4.1; this makes 0.4.1 the
least it will accept.

## 0.4.0

Follows the 0.4.0 set, depending on each sibling with a caret constraint on
the version published beside it.

The 0.4.0 entry here first said this package pins its siblings exactly. It
does not: the constraints are carets, as they are for every package in the
set. Corrected in 0.4.1.

## 0.3.2

- Corrected the constraints on sibling Dartvel packages, which named the
  previous release rather than the one published alongside them. A caret on a
  0.x version stops at the next minor, so `dartvel_core: ^0.2.1` excluded the
  0.3.1 published beside it -- a user installing the 0.3.1 set resolved 0.2.x
  for every sibling and got none of what that release contained. `dart pub
  publish --dry-run` could not see it, because it resolves against
  pubspec_overrides.yaml and every sibling points at a local path.

## 0.3.1

- Ships the 0.3.1 CLI, which adds `dartvel update`.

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
