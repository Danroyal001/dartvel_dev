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

- The retired router builder writes `package:material_ui/material_ui.dart`, not the `package:flutter/material.dart` Flutter 3.50 deprecates.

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

- A `@DVBoot` body keeps its file's imports, the generated client barrel and double-quoted imports included. A boot function that called a generated client function analysed clean and then failed the web build with "Undefined name".

## 3.47.2 — 2026-11-15

- Version aligned with dartvel_core 3.47.2.

## 3.47.1 — 2026-11-14

- Version aligned with dartvel_core 3.47.1.

## 3.47.0 — 2026-11-14

- The version now follows Flutter's. From this release a Dartvel version is `<Flutter major>.<Flutter minor>.<Dartvel release>`: 3.47.0 is the first release numbered on Flutter 3.47, and the last number counts Dartvel's own releases on it. The release before this one was 0.13.51. Every published package, the CLI, the npm packages and the Homebrew formula carry the same version.
- Moving from 0.13.x: a caret does not cross the line (`^0.13.51` stops below 0.14.0), so `pub upgrade` alone keeps a project on 0.13.51. Install the 3.47.0 CLI (`npm install -g dartvel_dev@latest`, `dartvel update` or `brew upgrade dartvel_dev`) and run `dartvel upgrade --project` in the project.
- The retirement notice says the `build_runner` builders are removed in a later release. It named `dartvel_generator` 2.0.0, a version this numbering skips.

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


## 1.4.7 — 2026-10-08

- Resolve the matching 0.11.4 Dartvel package family (hooks 2).

## 1.4.6 — 2026-10-08

- Resolve the matching 0.11.3 Dartvel package family.

## 1.4.5 — 2026-10-05

- Resolve the matching 0.11.1 Dartvel package family.

## 1.4.4 — 2026-10-05

- Refresh the core dependency to 0.11.0 and allow lints 4.x through 6.x.

## 1.4.3 — 2026-10-02

- Accepts dartvel_core 0.10.0. No changes in this package.

## 1.4.2

- Accepts dartvel_core 0.9.0. No changes in this package.

## 1.4.1

- Accepts dartvel_core 0.8.0. No changes in this package.

## 1.4.0

- **1.4.0 follows 1.3.1.** 0.6.1 and 0.6.2 below were published with the
  family's numbers by mistake. pub orders them below 1.3.1, which stayed the
  version a new dependency resolved, and they changed nothing the builders
  generate.

- **The retired builders read Dart 3.13.** `analyzer` is `^14.4.0`, which
  parses primary constructors; on the 10.x it required, any library
  written with one failed the build with "This requires the
  'primary-constructors' language feature to be enabled".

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

## 1.3.1

- Accepts dartvel_core 0.6.0. No change to what it generates; the builders
  are still retired and removed in 2.0.0.

## 1.3.0

- **The `build_runner` builders are retired.** Generate with `dart run
  dartvel_cli:dartvel routes` instead, or with `dartvel build`, which
  generates before it builds. The CLI writes the whole client -- the
  `dartvel_client` barrel every page imports, the router, each page's body,
  functional widgets, models, backend functions and config -- where these
  builders wrote only the router, env, config, runtime and page bodies, and so
  could never generate a client from a clean checkout: with no barrel the
  first page's `@DVPage` cannot be resolved and the build stops. Every project
  on this path was already running `dartvel routes` first.
- Nothing breaks today. The builders still generate exactly what they
  generated before and are still `auto_apply: dependents`; each now logs one
  warning per build naming the command that replaces it and the release that
  removes it. They were kept rather than deleted because a builder that
  vanishes takes the `router.g.dart` it wrote into `lib/` with it, leaving a
  project broken with no explanation.
- **Removal is scheduled for `dartvel_generator` 2.0.0.** To migrate: drop
  `build_runner` and `dartvel_generator` from `dev_dependencies` and run `dart
  run dartvel_cli:dartvel routes`. Keep `build_runner` only for some other
  package's builders; `dartvel build` and `dartvel dev` still run it for those.

The three fixes below landed in the same release: they are what made the
case for retiring the path rather than keeping two generators in step over
one concern.

- Pages are split out of main.dart.js on the web when built with
  `dart run build_runner build`, as `dartvel routes` has done since the
  change that introduced it. The router builder copied each private page's
  body into router.g.dart, which is eager, so dart2js found all of it
  reachable from `main()` and the page's deferred import guarded nothing. A
  new `page_body_builder` writes each lowered body into
  `lib/dartvel_client/pages/<path under lib>.g.dart`, and the router imports
  that library `deferred` and calls its `dvPageBody`. The pages directory is
  read from the pubspec, so a custom `dartvel.pagesDir` works; a deleted
  page's body library is removed by build_runner with its input.
- The build_runner router registers every page with `DVRoutePreloaders`, as
  `dartvel routes` always has. Without it no link in a build_runner
  application preloaded anything, and `dartvel build web` could not tell
  which deferred import a route loads.
- A function page gets a data scope. The build_runner router built every
  other route inside a `DvDataLoader` and skipped it for function pages, so a
  function page that read `DvDataScope.of(context)` found nothing above it
  and threw -- basic_app's own page does, and its widget test failed.
  `dartvel routes` never had the exception.

## 1.2.0

- Follows `dartvel_core` 0.4.0.
- Generated model queries filter by tenant where a model asks for it: a tenant
  column, a predicate on every read, the tenant written into every write, and
  a delete that cannot reach another tenant's row. They arrive together
  because any one of them alone looks exactly like the feature working.

## 1.1.1

- Corrected the constraints on sibling Dartvel packages, which named the
  previous release rather than the one published alongside them. A caret on a
  0.x version stops at the next minor, so `dartvel_core: ^0.2.1` excluded the
  0.3.1 published beside it -- a user installing the 0.3.1 set resolved 0.2.x
  for every sibling and got none of what that release contained. `dart pub
  publish --dry-run` could not see it, because it resolves against
  pubspec_overrides.yaml and every sibling points at a local path.

## 1.1.0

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

## 1.0.0

- Initial version.
