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

- Depends on Dartvel 3.50.1.

## 3.50.0 — 2026-12-05

- Released with Dartvel 3.50.0, built on Flutter 3.50.2 and Dart 3.14.2 (the new floor: Dart 3.14.0, Flutter 3.50.0). See the root CHANGELOG.md.

## 3.47.28 — 2026-12-05

- Depends on Dartvel 3.47.28.

## 3.47.27 — 2026-12-04

- Depends on Dartvel 3.47.27.

## 3.47.26 — 2026-12-04

- Depends on Dartvel 3.47.26.

## 3.47.25 — 2026-12-03

- Version aligned with dartvel_core 3.47.25.

## 3.47.24 — 2026-12-01

- Version aligned with dartvel_core 3.47.24.

## 3.47.23 — 2026-11-29

- Version aligned with dartvel_flutter 3.47.23.

## 3.47.22 — 2026-11-28

- Version aligned with dartvel_flutter 3.47.22.

## 3.47.21 — 2026-11-28

- Version aligned with dartvel_flutter 3.47.21.

## 3.47.20 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.20.

## 3.47.19 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.19.

## 3.47.18 — 2026-11-26

- Switched off by `DARTVEL_OFF=analytics` or `module:<id>`: no script loaded, nothing forwarded.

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

## 3.47.10 — 2026-11-25

- Meta Pixel turns on from the server's secrets alone. With `pixelId` left empty the backend read `META_PIXEL_ID`, but a browser has no environment, so the client never saw an id and the pixel never loaded. The client now asks its backend which pixel to load (a new internal `settings` operation that answers the server's id and nothing else), once per page load and only after consent; setting `META_PIXEL_ID` and `META_CONVERSIONS_API_TOKEN` turns the pixel on with no rebuild.
- Meta Pixel counts each route change once. Meta's `fbevents.js` sends a `PageView` of its own, with no event id, on every `history.pushState`, which in a Dartvel app is every route change, while the module sends that view itself with the event id its Conversions API twin carries: with the pixel on, every route change after the first page counted twice and could not be de-duplicated. `fbevents.js` also drops every `PageView` after the first of a page load, so the module's own browser views of later routes never left the page. The module now sets `fbq.disablePushState` and `fbq.allowDuplicatePageViews` before `init`; each `PageView`, `ViewContent`, `Lead`, `InitiateCheckout` and `Purchase` goes out once from the browser and once to the Conversions API with the same event id.

## 3.47.6 — 2026-11-18

- Ad conversions: `DV.Analytics.track(DVPurchase(...))` and the other recommended events go out as the Meta standard event (`ViewContent`, `AddToCart`, `InitiateCheckout`, `Purchase`, `CompleteRegistration`, `Lead`) in the browser and through the Conversions API with one event id.
- The kept click id is written to the `_fbc` cookie when the pixel loads, so a visitor who accepts on their second page is still attributed to the ad; the landing page view carries `utm_*`.
- The module loads after the visitor accepts, even when it starts before `DV.Analytics`.
- Declares its `capabilities:` (`META_PIXEL_ID`, `META_CONVERSIONS_API_TOKEN`, `graph.facebook.com`), so an app that mounts it passes the build's declaration check. The `accessTokenSecret` setting is gone: the token is read by its fixed name.

## 3.47.5 — 2026-11-17

- Version aligned with dartvel_core 3.47.5.

## 3.47.4 — 2026-11-16

- Version aligned with dartvel_core 3.47.4.

## 3.47.3 — 2026-11-16

- Version aligned with dartvel_core 3.47.3.

## 3.47.2 — 2026-11-15

- First release.
