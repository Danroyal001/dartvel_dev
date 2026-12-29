## 3.50.14 — 2026-12-29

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

## 3.47.11 — 2026-11-26

- Version aligned with dartvel_core 3.47.11.

## 3.47.10 — 2026-11-25

- Version aligned with dartvel_core 3.47.10.

## 3.47.9 — 2026-11-25

- Version aligned with dartvel_core 3.47.9.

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

- Version aligned with dartvel_core 0.13.17.

## 0.13.16 — 2026-10-22

- Version aligned with dartvel_core 0.13.16.

## 0.13.15 — 2026-10-22

- Version aligned with dartvel_core 0.13.15.

## 0.13.14 — 2026-10-22

- Version aligned with dartvel_core 0.13.14.

## 0.13.13 — 2026-10-21

- Version aligned with dartvel_core 0.13.13.

## 0.13.12 — 2026-10-21

- Version aligned with dartvel_core 0.13.12.


## 0.13.11 — 2026-10-21

- Version aligned with dartvel_core 0.13.11.


## 0.13.10 — 2026-10-21

- Version aligned with dartvel_core 0.13.10.


## 0.13.9 — 2026-10-20

- Version aligned with dartvel_core 0.13.9.


## 0.13.8 — 2026-10-20

- Version aligned with dartvel_core 0.13.8.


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

- Version bump to match Dartvel 0.13.2.

## 0.13.1 — 2026-10-15

- Version bump to match Dartvel 0.13.1.

## 0.13.0 — 2026-10-15

- Version bump to match Dartvel 0.13.0.

## 0.12.2 — 2026-10-14

- Released alongside dartvel_core 0.12.2; no changes in this package.

## 0.12.1 — 2026-10-14

- Released alongside dartvel_cli 0.12.1 (model field defaults survive reads and migrations); no changes in this package.

## 0.12.0

- Released with the rest of Dartvel 0.12.0; see the repository CHANGELOG.

## 0.11.5

- Version alignment with Dartvel 0.11.5.

## 0.11.4 — 2026-10-08

- First release: DVBox.scene renders through Flutter Scene (Flutter GPU natively, WebGL2 in browsers).
