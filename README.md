# Dartvel

https://dartvel.dev/


> **Flutter's Laravel.**
>
> An AI-native, full-stack platform for building Flutter apps. Write pages, data models and backend functions; Dartvel generates the rest.

---

## Status: read this first

Dartvel is released software: it is published on pub.dev and npm, and each
release is tagged on GitHub. Much of it is shipped. Some parts are partial or
only designed, and this section exists so you can tell the difference without
reading the source.

**[NEW_SPEC.md](NEW_SPEC.md) is a design specification.** It describes where
Dartvel is going. Where the spec or this README disagrees with the code, the
code wins.

**Published**, and installable by pub, Homebrew, npm, apt, dnf, pacman, apk, AppImage and a tarball. See
[Getting Started](#-getting-started).

[dartvel.dev](https://dartvel.dev) is built with Dartvel, which is the reason
several of its worst bugs are fixed: Flutter's hash URLs silently sent every
deep link to `/`, the semantics tree was never built so no crawler and no
screen reader saw anything, and links tore the document down and rebuilt the
whole application instead of routing. None of those show up in a unit test.

**Status lives in one file, and a tool checks it.**
[`docs/spec-status.json`](docs/spec-status.json) records every spec section
with two labels: how much its public surface can still move (`Draft` or
`Contract`) and how much is built (`Designed`, `Partial` or `Shipped`). A
partial section says what is missing. `dart run tool/spec_status_check.dart`
fails when a section claims to be built and the evidence it names does not
exist, and `dartvel spec status` prints the summary. This README does not
repeat the totals, because a count copied by hand is wrong a week later.

The feature table below uses the same labels. ⚠️ Partial means there is an API
and working pieces, with gaps the index names. 📐 Designed means the contract
is settled and nothing is built behind it yet.

**How "verified" is used here.** A target marked ✅ in
[docs/build-targets.md](docs/build-targets.md) had its build run and its
artifact inspected. That proves it compiles and links. It does not prove the
application starts, so most targets go further: the
[runtime verification workflow](.github/workflows/runtime-verification.yml)
launches the app on every push and photographs what it drew: Linux, the web,
Android on an emulator, macOS, iOS and tvOS on simulators, Windows and Sony
eLinux on a virtual device. The
web-server build is started and asked for each route. A capture is checked for
*pixels*. Every job used to end at `test -s capture.png`, which a blank screen
satisfies: a crash before the first frame still writes a full-size image of
one colour.

webOS runs in a Wayland window on ARM under emulation in its own workflow. Its
engine is a 32-bit ARM build Google does not publish, so Dartvel builds it
from source. It has not been run on a television. Tizen builds and has not
been run. The paid targets (see [Paid targets](#paid-targets)) are verified in
the private repository that builds them.

If you hit something that claims to work and does not, that is a bug in these
docs as much as in the code. Please report it.

---

## 📖 The Complete Vision

Dartvel simplifies developer workflows. Instead of writing controllers, repositories, DTOs, route maps, or boilerplate state folders, you primarily write:
* **Pages** (`@DVPage()`)
* **Models** (`@DVModel`)
* **Backend Functions** (`@DVBackendFunction()`)
* **UI & Style Modifiers** (`DVBox`, `DVText`, chained on the widget: `DVText('Save').fontSize(17).onTap(save)`)
* **Business Logic**

Everything else is automatically compiled, generated, or served by the framework.

`dartvel build web-server` bundles the app into one executable. Its indexed
asset pack reads files on request, serves precompressed bytes when accepted,
and keeps Studio assets private. Linux builds can load deferred AOT code from
the same executable. See [the binary layout and HTTP policy](docs/web-server-binary.md).
With `dartvel.security.pageCsp` it also sends each page its own
Content-Security-Policy, filling `'inline-scripts'` with the hashes of that
page's inline scripts, so a new build is never refused by an old list.
A page whose content comes from your data sends that content in the first
document too: export `dartvelRoutePageData` from `lib/backend/page_data/index.dart`
and return `DVPageData` with a `document` of headings, paragraphs and links.
Text that depends on when the page is asked for (a date, today's menu) is marked
in the widget with `.pageSlot('name')`; return
`DVPageData.slots({'name': ...})` for that route and the binary serves the
captured page with each request's own text in it, instead of the build's.
The build captures pages with no backend, so a page that draws from its data
(a hotel's name, rooms and rules) was captured in its loading state. Put sample
answers for the calls it makes in `capture/answers.json`
(`{"GET /api/core/site": {"body": {...}}, "GET /api/rooms/photo": {"file": "room.jpg"}}`)
and the page is captured with its rows. What the page draws from those answers
is marked as sample data and is served only where the request's page data says
the same words; with no page data, none of it is served. Share cards and the
search index are made from the capture too, so use the site's real default
content as the sample.
The web-server binary then reads those GET endpoints again for each visitor,
as that visitor (their host and cookies), and serves the captured page with
their own values: another hotel's name, phone, rules and rooms, with one row
per item. Answers are kept as their Cache-Control says and the reads are
time-boxed; anything that cannot be lined up leaves the sample out instead.
Mark a list yourself with `.pageRows('rooms')` (or `.pageRow('rooms')` on each
row) and answer `DVPageData.rows({'rooms': [...]})` to give its rows from page
data; a module slot's cards are rows already.
With SSR-first, a `document` that only repeats words the captured page already
has (a sign-in page's heading and links) is served as the captured page, laid
out in the app's look, under the data's title and description; a document
with anything more is the request's own and is served as written. A page the
build could not capture (a parameterised route such as `/r/:slug`, whose
document comes from the data) is laid out in the app's look the web-server
build works out from every page it did capture: the fonts, sizes, weights and
colours (light and dark) the app gives a heading of each level, a paragraph, a
list item and a link, the column it sets text in at each width, where its first
block starts and the space after each kind of block.

---

## 🚀 Key Features

| Feature | Description | Status |
| :--- | :--- | :--- |
| **UI Primitives** | `DVBox`, `DVText`, `DVNavLink`, and fluent styling through `DVModifier`; scrollable lists build only the rows on screen with no builder to write | ⚠️ Partial |
| **Routing** | File-based pages with strongly-typed navigation targets, generated onto `go_router`. Path URLs on the web, and `DVNavLink` for links that preload and preview (every link previews by default: pages live, other sites from their title, description and image, files and addresses by kind) | ⚠️ Partial |
| **State Management** | Riverpod-powered signals (`context.signal`, reactive models, `DV.global`) | ⚠️ Partial |
| **Data models & Forms** | `@DVModel` generates schema, CRUD, validation, serialization, `User.Form()` to create, `user.Form()` to edit, `User.Table(...)` and `User.Page(...)`. Search, import and export are members of the model too, and so are typed queries (`where`, `orderBy`, `count`, `sum`, ...). Relationships by key field (`customerId`), no relationships by model-typed field yet, no generated `==`/`hashCode`/`merge` | ⚠️ Partial |
| **Data API for other sites and apps** | The model data API (`/_dartvel/data/<Model>`) gains paging with a total, filters, sorting and an OpenAPI 3.1 document. Off by default, `dartvel.dataApi` (or the switches on a data model's settings in Studio) opens chosen data models, code ones included, to other sites and apps: keys made and taken back on Studio's API screen (stored hashed, read or read-write, limited by their platform API rate plan), writes only where opened, and the same handler at the alias `/api/v1/<Model>`. Same read rules; sensitive fields never sent. No number comparisons or cursor paging yet | ⚠️ Partial |
| **Record History** | Versioned writes refused on conflict, opt-in history with revert, soft delete and restore on generated models. No Studio history view or scheduled retention yet | ⚠️ Partial |
| **Offline-First Models** | `@DVModel(offline:)`: `Order.save()`, `destroy()` and reads work with no network; the queue goes to the generated backend by itself on reconnect (SQLite on devices, IndexedDB on the web) and sign-out clears it. `encrypt: true` is not applied yet | ⚠️ Partial |
| **Local data models** | `@DVModel(local: true)`: the same `save()`, `destroy()`, `find()`, `where()` and `orderBy()`, kept in the device's own database with no server and no queue, so there is no bound on how much it holds and sign-out leaves it alone. Search over a local model and relations between local models are not built | ⚠️ Partial |
| **Backend Runtime** | Axum/Tokio Rust server calling Dart over FFI, with SSE streams | ⚠️ Partial |
| **Platform APIs** | `DV.Platform` through `dart:ffi` and jnigen, never platform channels. Coverage differs per target; iOS now binds about what Android does (most of it through a Swift shim `dartvel build ios` compiles in, not yet run on an iPhone); `dart tool/binding_coverage.dart` counts it from the source | ⚠️ Partial |
| **Audio Calls** | `DV.Calls.audio()`: a one-to-one audio call over WebRTC, the two descriptions carried between the sides by the app's own backend functions (no signalling server), `call.watch(context)` for the state. Works in browsers (secure pages) and on Android builds that declare `dartvel.calls: true`, including Android TV. Not built yet for iOS, macOS, Windows and Linux, which answer `unavailable` | ⚠️ Partial |
| **Authentication** | Local provider with salted password hashes, OAuth2 (PKCE) presets for Google, GitHub, GitLab, Bitbucket and Microsoft, LDAP, SAML 2.0, passkeys (WebAuthn) and Sign-In with Ethereum; e-mail confirmation at sign-up by a signed single-use link (`dartvel.auth.emailVerification`), and signed links for any route (`DV.FileStorage.signedRoute`). Password reset by e-mailed link (`dartvel.auth.passwordReset`); authentication events (`DVLoggedIn`, `DVLoginFailed`, `DVLockedOut` ...) | ⚠️ Partial |
| **Sessions & Second Factor** | Hashed session tokens rotated at every privilege change, device lists and revocation, TOTP with recovery codes, served by the generated backend, in memory, in the database or in Redis (`dartvel.sessions`). No passkey second factor or per-tenant MFA policy yet | ⚠️ Partial |
| **Outbound HTTP** | `DV.Http` with declared hosts, retries, a per-host circuit breaker and test fakes. A native client speaks HTTP/2 and HTTP/3 ([details](docs/http-transport.md)). No provider adapters use `DV.Http` yet | ⚠️ Partial |
| **Outbound Webhooks** | `DVWebhooks`: durable deliveries on queues, HMAC signing with key rotation, private-address refusal on every hop, dead letters. Subscriptions are not generated models yet | ⚠️ Partial |
| **Database** | SQLite (file and in-memory, WAL), PostgreSQL and MySQL, each on its own wire protocol, with TLS on both network engines | ⚠️ Partial |
| **Queues & Jobs** | `@DVJob` with typed dispatch and handlers on seven adapters: in-memory, database, Redis, SQS, RabbitMQ, Pub/Sub and Kafka. The four hosted ones are tested in CI against a real broker. No delayed jobs, backoff schedule or uniqueness keys yet | ⚠️ Partial |
| **Events & Observers** | `DV.Events`: typed events and listeners with priority and stop, queued listeners that run as jobs, delivery after a `DV.transaction` commits (dropped on rollback), `DV.Test.fakeEvents()`. `Model.observe(...)`: saving, creating, updating, deleting, restoring and their past tenses, with replace and veto. Authentication events (`DVLoggedIn`, `DVLoginFailed`, `DVLockedOut` ...) | ⚠️ Partial |
| **Cache** | `DV.Cache.get/set/has/delete`, with read-through (`compute:`), tags and a stale window as options, on a server and a device alike. The default store is `dartvel.cache` in pubspec.yaml: memory, database, Redis or Memcached; `DV.Cache.withAdapter` switches store in code. No model query cache or invalidation generated from model writes yet | ⚠️ Partial |
| **Billing** | `DV.Billing` on a server and a device: subscriptions through Stripe, Paddle or Bachs, one-time orders through Bachs, Paystack or Flutterwave (naira or dollars, refunds on Paystack and Flutterwave, one merchant account shared by several apps through `referencePrefix`), signed webhooks. The provider is `dartvel.billing` in pubspec.yaml, built at first use with its keys from the environment; `DARTVEL_BILLING_PROVIDER` switches provider and `DARTVEL_BILLING_SITE_URL` moves the return addresses without a rebuild. Bachs one-time orders run against its sandbox and Flutterwave against its test mode; the rest against fakes | ⚠️ Partial |
| **File Storage** | One surface on both sides: the filesystem this process is standing on (a server's disk, or the directory an app owns on a device), memory, S3 and S3-compatible stores (R2, MinIO), Azure Blob and Google Cloud Storage. No streaming put and get yet | ⚠️ Partial |
| **Notifications** | SMTP and HTTP mail (Resend, SendGrid, Postmark, Mailgun, SES), FCM (service-account tokens from Secrets, topics, data messages; the Android and web device halves are built from `dartvel.push`), APNS over HTTP/2, Web Push (RFC 8291/8292) and Twilio SMS. No push has met a real FCM or browser push service yet. No bounce webhooks, attachments or durable inbox | ⚠️ Partial |
| **Search** | SQLite FTS5, PostgreSQL full-text, Meilisearch, Algolia and OpenSearch/Elasticsearch behind one provider contract, kept filled by saving a model | ⚠️ Partial |
| **Semantic Search** | `@DVModel(semantic: true)` gives a data model `useSemanticSearch` and `semanticSearch`: embeddings queued on save, keyword, semantic and hybrid modes, tenant scoping pushed into the vector query. The only vector adapter is in-memory | ⚠️ Partial |
| **SEO** | `dartvel build web` writes head tags, JSON-LD, per-route HTML from the semantics tree, a link-preview card per page, `sitemap.xml` and `robots.txt` | ✅ Shipped |
| **PWA** | Manifest, icons, a service worker that keeps the app, its fonts, renderer and page parts so a second visit loads from the device, applies a release on the next visit and replays writes made offline (tested in a real Chrome on every push), an offline page, and `DV.Platform.install` | ✅ Shipped |
| **Web fonts** | Every web build serves its fonts as subset WOFF2 under content-hashed names, drops static weights a variable font draws and families nothing names, and serves Roboto itself instead of fetching it from fonts.gstatic.com | ✅ Shipped |
| **AI Integration** | Adapters for Claude, OpenAI, Gemini, OpenRouter and Ollama plus a deterministic local one, structured output, tool calling and agents . tool approvals, lazy MCP tool catalogs and per-step agent middleware are designed, not built | ⚠️ Partial |
| **Feature Flags** | Typed flags from `@DVFlags`, percentage and targeted rollout, `dartvel flags list` and `prune`. Nothing publishes rules per environment yet | ⚠️ Partial |
| **OTA Updates** | `dartvel updates release`, `patch` and `rollback` over Shorebird, or into a patch source your own web-server binary hosts. Patches apply on Android; iOS is not proven | ⚠️ Partial |
| **Crash Reporting** | Crashes written by the handler and sent on the next launch, breadcrumbs, fingerprints, release health. Android: a JVM handler, and release symbols (R8 mapping, `--split-debug-info`) collected at build, uploaded with `dartvel symbols upload` and used to read each report. No native signal handler, iOS dSYMs or web source maps yet | ⚠️ Partial |
| **Usage Metering** | Per-tenant counters and gauges with limits, billing periods and reporting to a billing provider. No `@DVMeter` generation or CLI yet | ⚠️ Partial |
| **Observability** | `DV.log`: one structured stream on every target, mirrored to logcat, the Apple unified log, journald and the browser console over FFI, a capped rotating log file on each device with export and share, sensitive fields and secrets redacted, opt-in shipping to your own backend. Prometheus metrics on `/metrics` (private to the host, private networks and `DARTVEL_METRICS_TOKEN`), real health checks on `/health`, W3C Trace Context. OpenTelemetry: traces, metrics and logs over OTLP/HTTP (protobuf or JSON) to any collector from `dartvel.openTelemetry` or the standard `OTEL_*` variables, with spans for every request, database statement, outbound call, job, schedule and page render by the semantic conventions. No gRPC export or job-to-request trace links, and native code cannot log into the stream yet | ⚠️ Partial |

| **Sensitive Fields** | `@DVModel.sensitiveField()` keeps fields out of public serialization, logs and AI context; `encrypted: true` adds AES-256-GCM at rest on the generated model's own read and write path | ⚠️ Partial |
| **Lifecycle Signals** | Read-only enum signals: `DV.lifecycle.app`/`.build`, `context.lifecycle.page`/`.request`/`.transaction`. Some states are not emitted yet | ⚠️ Partial |
| **Modules** | `DV.Modules.<id>` with modules mounted at build time, their pages, backend functions, cron and tables merged into the parent | ⚠️ Partial |
| **Module Sources** | `dartvel add <source>` resolves a source into a module. A Dartvel project is mounted directly; a local OpenAPI document or GraphQL schema is generated into a pure Dart module whose calls go over `DV.Http`. Dart, npm, C, Rust, WebAssembly, Maven/jar and Swift/pod sources are wrapped automatically; native C, Cargo and Swift directories are detected. PyPI, Go and .proto wrapping are planned | ⚠️ Partial |
| **Native Binding Graph** | Five binding kinds beneath modules (FFI, JNI, web, WASM, Node), with carriers chosen per environment. The set is closed and checked; none of the kinds is built | ⚠️ Partial |
| **Module Health** | Watched upstreams, scheduled regeneration, mechanical health signals, `dartvel modules export`. Designed, not built | 📐 Designed |
| **Reversible Transactions** | `DV.transaction(...)` with `context.afterCommit(...)` and `context.compensate(...)` | ⚠️ Partial |
| **Scheduling** | `@DVBackendCron` and `@DVClientCron`, a cron evaluator, and database leases so one process runs each occurrence. No per-target capability report yet | ⚠️ Partial |
| **Testing** | `dartvel test` with unit, e2e, golden, native, accessibility and release modes; generated model factories with sequences . `dartvel test --impacted` and `--evals` are designed, not built | ⚠️ Partial |
| **Deployment** | `dartvel build web-server` makes one executable with the backend, the web app and Studio. `dartvel deploy` ships to Firebase, Vercel, Netlify and Cloudflare, or writes a per-function artifact | ⚠️ Partial |
| **Dartvel Studio** | The admin dashboard and visual page editor. The web-server binary serves it at `/__studio`: always in a development build, and in a release build only when `dartvel.admin.enabled` is set, which every `dartvel create` project does (an app that never says keeps it off) | ⚠️ Partial |
| **Development Builds & Preview** | Development builds pair with `dartvel dev` over TLS. **Dartvel Preview** (`apps/dartvel_preview`) runs any project on Android and desktops without building it first, with instant hot reload. iPhone, TV/embedded and store builds not built yet | ⚠️ Partial |
| **Dartvel Cloud** | The CLI side of hosted builds and store deploys (`--cloud`). The hosted service has not launched | ⚠️ Partial |
| **Data Workflows** | CSV, NDJSON and Excel import and export, resumable chunked imports on queues, scheduled reports. No PDF export | ⚠️ Partial |
| **Secrets** | Declared under `dartvel.secrets`, with `DV-SECRETS-001` failing a build that reaches a backend secret from client code, and the application key held in the Windows, macOS, Android and iOS key stores. No Vault or KMS adapters | ⚠️ Partial |
| **i18n** | CLDR plural rules, typed translation keys, route locale negotiation, and `dartvel i18n extract`/`check` over ARB catalogues | ⚠️ Partial |
| **Accessibility** | Contrast and tap-target checks, `DVTable` keyboard navigation, and keyboard, D-pad and switch control on every page with nothing added; opt-in reader controls (`dartvel.accessibility.defaultControls: true`: an accessibility button and panel with text size, high contrast and reduced motion, plus voice mode's position and language with `voice:`, applied app-wide, kept per visitor as data models on the device, the system's settings respected, and already in the server-rendered first frame), plus a release gate in `dartvel build web` that audits the semantics tree a real browser produced. Every form is a keyboard form too: Tab walks it, Enter submits from the last field, and password fields get a `DVVisibilityToggle` eye by default, everywhere (forms, account pages, Studio) and already in the server-rendered HTML: one "Show password" button with `aria-pressed`. Everything hoverable has a tooltip that is also its screen-reader name and its HTML `title`/`aria-label` (`.tooltip('...')` on a `DVBox`); a nameless icon control fails `dartvel build` with its file and line. Tab and Shift+Tab reach every control on a long page, including rows a lazy list has not built yet and the footer after them; on the web, with `dartvel.web.lazyBackfill: true` (off by default), a screen reader reading line by line and the browser's find reach those rows too (they are built while the page is idle), a link is named by its own words, and what a reader selects is also the document's selection, so `window.getSelection()` and the browser's own Copy see it | ✅ Shipped |
| **Terminal Rendering** | Build-time backend selection (`dartvel.terminal`), terminal size and graphics detection. The terminal-only `-cli`/`-tui` targets are paid | ⚠️ Partial |
| **Multi-Window** | A window is a route and `open()` never fails. Real OS windows open on Linux through `dartvel_windowing`; elsewhere `DV.Window` degrades and reports a stable code | ⚠️ Partial |
| **Kiosk Mode** | Policies validated by `dartvel doctor`, the idle and reset clock, and hardware-key blocking on Linux | ⚠️ Partial |
| **Build Targets** | Mobile, web, desktop, TV and embedded through vendor embedders, with toolchain preflight and auto-install | ⚠️ Partial, see [Build Targets](#-build-targets) |
| **Coding Agents** | `dartvel create` and `dartvel init` write `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `CONVENTIONS.md`, the Cursor, Windsurf, Cline, Kiro and Copilot files and `.aider.conf.yml` from one generated block, and `dartvel dev` keeps that block matched to the Dartvel version installed. Text outside the block is yours and is never touched. No architecture documents, `SKILL.md` files, `dartvel agent` commands or `llms.txt` yet | ⚠️ Partial |

---

## 🧩 Modules

A module is a whole Dartvel application mounted inside another, or a
capability behind one Dart surface, added with `dartvel add` and reached as
`DV.Modules.<id>`. See [the Modules docs](https://dartvel.dev/docs/modules).

Modules switch on and off while the app runs, like WordPress plugins:
`DV.Modules.enable/disable/uninstall(id)` or Studio's Modules screen
(`/__studio/modules`), with no rebuild. A disabled module's pages and
functions answer 404 and its menu links and dashboard cards go away; removing
one runs its uninstall hook and deletes the records its data models own. A
module declares what it needs (`dependsOn`), whether it can be switched off
(`required`), its `hooks` (install, enable, disable, uninstall, upgrade), its
`settings` (edited in Studio) and its menu links and cards (`ui`, through
`DVModuleSlots`). The server-rendered page goes with it: a link or card a module
added is marked when the build captures the page, and while the module is off
the server leaves it out, so a reader without scripts or a crawler never gets
a dead link, and what came after it is already where the app draws it, so
nothing moves when the app takes over. See [Switch modules on and off](https://dartvel.dev/docs/modules#switch-on-and-off).

### First-party modules

The modules Dartvel maintains itself live in [`modules/`](modules/README.md)
and are published to pub.dev with every release.

| Module | Add it | Reached as | What it is |
|---|---|---|---|
| [`dartvel_meta_pixel`](modules/dartvel_meta_pixel/README.md) | `dartvel add meta-pixel` | `DV.Modules.metaPixel` | Meta (Facebook) Pixel: a page view per route and standard and custom events in the browser, and the same events through your backend to the Conversions API with the same event id, so an in-app browser that blocks the pixel still reports |
| [`dartvel_google_analytics`](modules/dartvel_google_analytics/README.md) | `dartvel add google-analytics` | `DV.Modules.googleAnalytics` | Google Analytics 4: gtag in the browser with a `page_view` per route and the recommended events, and the Measurement Protocol from your backend and from devices |
| [`dartvel_woocommerce`](modules/dartvel_woocommerce/README.md) | `dartvel add woocommerce` | `DV.Modules.woocommerce` | WooCommerce: a typed REST API v3 client for the backend, and checkout through the store's own payment gateways, confirmed by the store's signed webhook or by asking it |
| [`dartvel_google_ads`](modules/dartvel_google_ads/README.md) | `dartvel add google-ads` | `DV.Modules.googleAds` | Google ads: AdSense on the web and web-server builds, AdMob on Android and iOS, after the visitor's choice, with `GoogleAdSlot` drawing a fallback (such as Adbirt) where Google cannot show an ad |
| [`dartvel_adbirt`](modules/dartvel_adbirt/README.md) | `dartvel add adbirt` | `DV.Modules.adbirt` | Adbirt ads through the SigmaDev SSP on every target, embedded included, with house ads when Adbirt has none |

All three wait for the visitor's consent where the application declares a
consent policy (`dartvel.analytics.consent`), add the origins they need to
the page policy you declared (`dartvel.security.pageCsp`), do nothing when
they are not configured, and read their secrets only from the server's
environment. Mount WooCommerce beside the two analytics modules and a
purchase is reported to both when the store confirms the payment, not when
the buyer comes back.

```yaml
dartvel:
  modules:
    metaPixel:
      package: dartvel_meta_pixel
      backendPolicy: public
      config: { pixelId: "1234567890" }
    googleAnalytics:
      package: dartvel_google_analytics
      backendPolicy: public
      config: { measurementId: G-XXXXXXXXXX }
    woocommerce:
      package: dartvel_woocommerce
      backendPolicy: public
      config: { storeUrl: https://shop.example.com }
```

### First-party interaction analytics

`dartvel.analytics.interactions` counts visits, page views, link and button
clicks and the referrer of each visit on your own server, only after the
visitor accepts measurement in the consent banner (Do Not Track and Global
Privacy Control count as no). Nothing is stored before consent, not even a
session entry, and withdrawing consent stops it at once.

```yaml
dartvel:
  analytics:
    consent:
      version: "2026-12-04"
      categories:
        essential: { required: true }
        analytics: { default: denied }
    interactions:
      retentionDays: 395   # daily counts; a raw sample is kept 30 days at most
      # category: analytics, clicks: true, pageViews: true,
      # respectDoNotTrack: true, googleAnalytics: true, exclude: [/admin]
```

```dart
// A press counted as an event, not a plain click (also sent to GA4 by name).
DVText('Book on WhatsApp').onTap(openWhatsApp).track('book_whatsapp');
DVNavLink.external(whatsappLink, track: 'book_whatsapp', child: ...);
// Left out of the counts; a page that counts nothing.
DVText('Delete account').onTap(confirm).untracked();
@DVPage(analytics: DVPageAnalytics.off)
```

Studio's Analytics screen (`/__studio/analytics`) shows the totals, named
events per 100 visits, top pages, top clicks, referrers and each day, and
`/__studio/api/analytics/export` downloads the counts as JSON.
`DVInteractionSettings.privacyNotice()` gives the paragraphs for your privacy
page. With the Google Analytics module mounted, clicks are also sent as
`click`, `outbound_click` and each named event.

Studio's Activity screen (`/__studio/activity`) is the application's activity
log: Studio edits, publishing, data records created, changed and deleted,
access given and taken away, module and setting changes, and every sign-in,
refused sign-in and sign-out, with who, when, from where (the address cut
short) and, for a changed record, each field's old and new value (a sensitive
field only as changed). Filter it by who, what, object, words and dates; the
filters are the address (`/__studio/activity?kind=sign-in-failed`), each entry
has its own (`/__studio/activity/<id>`), and
`/__studio/api/activity/export?format=csv` (or `json`) downloads the filtered
view. Entries are kept 90 days unless the owner changes it on the screen.
Not recorded yet: the review workflow's draft, approve and schedule steps (a
workflow model's record shows them in its own version history), and
changes the application's own code saves through its data models (those are in
the record's history when the model keeps one).

### Data models that go through review

A data model whose records somebody has to sign off -- articles, price lists,
policies -- says so on the model:

```dart
@DVModel(workflow: true)
class const _Article({required final String id, required final String title});
```

Its records then go through the content workflow pages, scenes and
translations use (`dartvel_content_versions`, under the kind `Article`, or
`blog.BlogPost` for a module's model). In Studio's Data screen
(`/__studio/models/Article`) the records listed are the workflow's, drafts
included, with a State column first, and the record editor
(`/__studio/models/Article/<id>`) shows the record's state, Save draft,
Submit for review, Approve, Schedule (a date and time), Publish and Withdraw,
each enabled or refused with the workflow's reason, and the version history.
The model's table holds what was published and nothing else: Publish writes
the record there, Withdraw deletes it (or marks it deleted with
`softDelete: true`), and a draft is on no page and in no data API answer.
A direct create, change or delete -- Studio's plain save or the model data
API -- is refused with `403 workflow`. Nobody approves a version they edited;
anybody granted Studio may do the rest, unless the application registers
policies for `Article.edit`, `.review`, `.reviewOwn`, `.schedule` or
`.publish` with `DV.Auth.authorization.registerAction`. A scheduled publish
runs on the server at its slot.

Reviewing a record, in the same editor:

- **What changed.** A draft or a version in review lists each field it
  changes from the published record, before and after (every value, for a
  record nobody published yet); a screen reader reads each as one sentence.
- **Preview** opens the record's own public page in a new tab with the draft
  in it (the blog shows a previewed post even before it is live), at its own address (`/blog/posts/hello?dv_record_preview=<signed
  link>`, good for an hour). Only that request, and the app's own calls after
  the page loads, read the draft; it is sent `Cache-Control: private,
  no-store` and `X-Robots-Tag: noindex`, and everybody else sees what is
  published. The page is the model's generated record page, or the page file
  that says `@DVPage(record: Article)`. The link is signed with a key kept in
  the application's database, or `DARTVEL_PREVIEW_KEY`.
- **Reviewer.** Submit for review asks one person on the Studio team, picked
  from a list, and notifies them through `DV.Notifications`; nobody is asked
  to review their own version.
- **Request changes** sends a version in review back to draft with a note,
  which the author reads above the record.
- **Schedule** is picked with a date and a time picker, in the person's time
  zone (shown beside it), and **Cancel schedule** takes a scheduled version
  back to approved.

A draft is held to the fields its model cannot do without -- every field
that is neither nullable nor given a default, such as a blog post's
`publishAt` -- and to the rules the model declares with `@DVModel.validate`,
when it is saved or edited and again at submit, approve, schedule and
publish: a blog post with no publish time, no slug, or the slug
`Hello World`, is refused with every problem at once, each said beside the
buttons and under its field (by the label the form shows, "Publish at
cannot be empty."), and is not kept. A version stored before the
model asked for a field cannot move on until it is filled in, and one
scheduled without it is not put live at its slot: it goes back to approved,
with the reason as its note.

A record that still lacks such a field -- stored before the field was
required, or written around the model -- is left out of what reads the
model (a query, `find`, `all`): its page answers 404 as for a missing
record, never an error, and every other record still shows. Counts and
pages leave it out too, so a list never says more than it shows or offers
an empty last page. `find` by key reports it once in the log. Declare a
default or backfill it.

The model's own `save()` and `destroy()` are refused too, from any
application code, with `DVWorkflowWriteRefused` (a 403 refusal, with the same
words): the workflow's publish is the only write.



### Translations in Studio

`dartvel i18n extract` writes each language's catalogue to
`lib/l10n/app_<locale>.arb`, and the build carries them into the project
graph. Studio's Translations screen (`/__studio/translations`) lists every
language with how many texts it is missing; `/__studio/translations/fr` shows
each text beside the default language's, and `/__studio/translations/fr/<key>`
edits one. Each save publishes a new version of that language's catalog
through the content workflow (`dartvel_content_versions`, with its author and
history, like a page or a scene), and is served without a rebuild: the server
render puts it in the page, and the app applies it before
its first frame (and from `/_dartvel/i18n/<locale>.json`, one cached file per
language, when the reader switches language). A text resolves as: the change
for that language, its built-in text, the default language's change, the
default language's text. A change that drops or renames a placeholder the
original has (`{name}`, `{count, plural, ...}`) is refused with the reason.
`DV.I18n.t` and `DV.I18n.plural` format every message the same way, changed
or built in, so ICU plural and select work in a compiled catalogue too.
Languages can be added there, and each one exported and imported as ARB for a
translator to work on offline. Changing a field of a data model per language
is not built yet.

### Ads (AdSense and AdMob)

`dartvel.ads` names the consent category that decides advertising and the
IDs Google gave you; `DVAdSlot` places one ad. The slot reserves its height,
so nothing moves when the ad arrives, and holds nothing until the visitor has
answered: yes is personalised ads, no is non-personalised. The server-rendered
page only ever has the empty, labelled box.

```yaml
dartvel:
  analytics:
    consent:
      version: "2026-12-04"
      categories:
        ads: { default: denied, tracking: true }
  ads:
    consent: ads
    adsense: { publisherId: ca-pub-1234567890123456 }
    admob: { androidAppId: ca-app-pub-1234567890123456~1111111111 }
```

```dart
DVAdSlot(adsenseSlot: '1234567890', androidUnitId: 'ca-app-pub-1234567890123456/2222222222', height: 90)
```

The build writes the AdMob app ID into the Android manifest and the iOS
Info.plist. On Android and iOS the banner comes from the Google Mobile Ads SDK,
which the [`dartvel_google_ads`](modules/dartvel_google_ads/README.md) module
links: add the module and no native folder is edited. See
[Analytics and consent](https://dartvel.dev/docs/analytics#ads).

One "ads off" switch covers every ad source: `DV.Ads.adsOff = true` (the same
value as `DV.Modules.googleAds.adsOff` and `DV.Modules.adbirt.adsOff`) for a
paying member, kept on the device; a slot then takes no space and asks for
nothing. `DVAdSlot(fallback: ...)` draws another source where Google cannot
show an ad (desktop, embedded, or a view Google has no ad for). The same
ads as modules: [`dartvel_google_ads`](modules/dartvel_google_ads/README.md)
and [`dartvel_adbirt`](modules/dartvel_adbirt/README.md).

---

## 🛠️ CLI Commands

A selection. `dartvel --help` lists every command and `dartvel help <command>`
explains one.

```bash
# Start a project
dartvel create my_app              # alias: new
dartvel init                       # add Dartvel to an existing Flutter project
dartvel doctor
`dartvel doctor --conventions`        # check DV-CONV-0xx convention rules
dartvel doctor --target tizen      # check one target's toolchain

# Develop: generation, hot reload, backend, native runtime, device pairing
dartvel dev                        # aliases: run, start

# Build (see Build Targets below)
dartvel build [platform]
dartvel build web-server
dartvel build ios --profile development
dartvel build android --cloud      # on Dartvel Cloud, once it launches

# Studio access on a deployed web-server binary
dartvel admin setup-code --database dartvel_data/data.db   # a fresh code to claim Studio at /__studio/setup
dartvel admin grant <user-id> --database dartvel_data/data.db
dartvel admin revoke <user-id> --database dartvel_data/data.db
dartvel admin list --database dartvel_data/data.db

# Over-the-air updates
dartvel updates release
dartvel updates patch
dartvel updates rollback --release-version 1.2.0 --patch-number 3

# Stores and deployment
dartvel deploy --store play        # also: appstore, testflight, firebase-app-distribution
dartvel store data-safety --out store/   # Play Data safety CSV + worksheet from the pubspec (docs/data-safety.md)
dartvel deploy --provider vercel    # also: firebase-hosting, netlify, cloudflare

# Database
dartvel db migrate
dartvel db push
dartvel db pull
dartvel db seed
dartvel backup create              # database + stored files; also list, verify, restore, prune

# Generators
dartvel routes                     # regenerate the client without a build
dartvel generate page
dartvel generate model
dartvel generate backend-function
dartvel generate form

# Look around
dartvel inspect routes             # also: models, functions, jobs
dartvel spec status                # what is built, per spec section
dartvel flags list
dartvel explain DV-WINDOW-004      # what a diagnostic code means
dartvel explain DV-KIOSK           # every code in a family
```

Dartvel degrades rather than throwing where a target cannot do what was asked.
A phone has no second window, and a web popup outside a user gesture is
blocked. Every degradation carries a stable code that keeps its meaning between
releases, and `dartvel explain` is how you read one without searching the
specification by hand.

---

## 🎯 Build Targets

```bash
dartvel build              # every target this host can build
dartvel build web
dartvel build web-server   # one executable: backend, web app and Studio
dartvel build android --profile development   # a build dartvel dev can pair with
dartvel build android      # release: signed with your key (dartvel.android.signing), never the debug key
dartvel build android --format aab   # an App Bundle for Play, with data-safety.csv and a worksheet beside it
dartvel build tizen        # alias: dartvel build tpk
dartvel build sony-elinux --format iso        # also: sony-elinux-iso, sony-elinux-img
dartvel build webos
dartvel build tvos --simulator   # the only unsigned tvOS build
dartvel targets           # what this install can build, free and paid
```

A short version of [docs/build-targets.md](docs/build-targets.md), which has
the evidence for every row. "Runs" means the application was launched and
what it drew was checked, usually on every push.

| Target | Status |
| :--- | :--- |
| `linux`, `web`, `android`, `macos`, `ios`, `windows` | ✅ Build and run in CI (emulator and simulator for the mobile targets) |
| `web-server` | ✅ Builds and runs on the host it is built on: linux-x64, linux-arm64, macos-arm64, macos-x64, windows-x64 and windows-arm64, each verified in CI |
| `tvos` | ✅ Builds and runs on a simulator in debug. Signed device builds are not verified |
| `sony-elinux` | ✅ Builds and runs on a virtual device, debug and release |
| `webos` | ✅ Runs in a Wayland window on ARM under emulation. Not run on a television |
| `fireos` | ✅ Builds (the Android toolchain) |
| `tizen` / `tpk` | ✅ Builds a signed TPK where Tizen Studio is installed. CI can only check that it skips, since the SDK is licence-gated |

Flutter has **no desktop cross-compilation**. Windows needs Windows, and the
Apple targets need macOS. `dartvel build` skips what the host cannot build
instead of failing the whole run, and the
[CI matrix](.github/workflows/platform-build-matrix.yml) covers the hosts a
development machine does not have.

### App icons on every platform

One icon config, `dartvel.icon`, and every build draws what its platform
expects from it. Each platform can override any key under its own
`dartvel.<platform>.icon` (`android`, `ios`, `macos`, `web`, `linux`).

An app that sets no icon carries the **Dartvel logo** on every one of these
targets (the adaptive icon with its monochrome layer, the legacy mipmaps, the
Apple icon sets, the web and PWA icons, Windows, Linux, the embedders and the
splash), never the Flutter logo the generated platform folders start with.
Naming any icon art (`dartvel.icon.image`, `dartvel.pwa.icon`, a `foreground`,
or `assets/icon.png`) replaces it everywhere. The logo is drawn by the CLI and
written to `.dart_tool/dartvel/default_icon/`, never into your sources.

```yaml
dartvel:
  icon:
    image: assets/icon.png           # the app icon (dartvel.pwa.icon still works)
    background: "#0b7a75"            # a colour (quote it), or an image drawn full bleed
    foreground: assets/icon_fg.png   # a 108dp layer: the art inside the middle 66dp
    monochrome: assets/icon_mono.png # Android 13 themed icons
    svg: assets/icon.svg             # Linux's scalable icon
  android:
    icon:
      background: "#000000"          # Android only
```

| Platform | What the build writes |
| :--- | :--- |
| Android | An adaptive icon (Android 8+): the foreground, or the app icon inside the 66dp safe zone, over the background (else `dartvel.pwa.backgroundColor`, `themeColor`, white); a monochrome layer for themed icons when there is a foreground or a `monochrome`; the legacy mipmaps for older Android |
| iOS | Every size the app icon set lists, opaque (the App Store refuses alpha); with layers, the background full bleed with the foreground on it |
| macOS | Apple's rounded square (824 of 1024) with its margin and shadow, cut from a full-bleed icon or the layers; an icon drawn with its own shape is kept as drawn |
| Android TV | A 320x180 banner (the background across it, the icon in the middle) for a home app (`dartvel.android.launcher: true`) |
| tvOS | Every image the app icon brand assets name: the layered app icons (an opaque back from the background, the icon on a transparent front) and the top shelf images |
| webOS | `meta/icon.png` (80x80) and `largeIcon.png` (130x130), named in `appinfo.json` with the app's name and the background as `iconColor` |
| Tizen | The icon `tizen-manifest.xml` names, 512x512, or 512x423 for a TV (`--device-profile tv`) |
| Windows | `app_icon.ico` at 16 to 256 |
| Linux | hicolor PNGs at 16 to 512 and the SVG, in the bundle, deb, rpm, flatpak, snap and AppImage |
| Web | `favicon.ico` (16, 32, 48), `favicon.png`, `apple-touch-icon.png`, the manifest icons, and maskable icons whose 80% safe zone holds the foreground's safe circle |

Not built yet: MSIX tiles (Dartvel builds no MSIX) and an icon preview in Studio.

### Paid targets

`visionos`, `horizon`, `chrome-extension`, `firefox-extension`, `vscode`,
`telegram`, the terminal targets (`linux-cli`, `macos-cli`, `windows-cli`,
`fuchsia-cli`, each also `-tui`) and `fuchsia` are targets Flutter does not
officially support. From the release after 0.11.5 they are included in every Dartvel Cloud plan
and are not part of the free install, and neither are the runtime APIs that go
with them (`DV.Platform.telegram`, Telegram sign-in and Stars, the XR runtime
behind `DV.Window`, `DVTerminalSurface`, `DVBrowserExtension`), which live in
the private `dartvel_runtimes_pro` package behind public extension points: `dartvel build visionos --cloud` builds
one on Cloud, and `dartvel targets add pro` adds the private packages that
build them, and provide those runtimes, on your machine. On a free install `dartvel build visionos` says
which plan includes it and exits; it never fails with a stack trace, sends
nothing anywhere, and puts no licence key in your app. Dartvel 0.11.5 and
earlier built them in the open and remain MIT licensed. The extension point
is public: see [the CLI README](packages/dartvel_cli/README.md#build-targets-from-a-package).

**New here? [docs/getting-started.md](docs/getting-started.md)** walks through
a project, a page, a model and a backend function.

### Toolchain preflight

Before building, Dartvel checks that the host supports the target and that the required tools are installed. Missing tools are named, and Dartvel offers to install what it safely can:

```bash
dartvel build tizen                      # asks before installing
dartvel build tizen --auto-install       # installs without asking
dartvel build tizen --no-auto-install    # never installs; fail instead
dartvel doctor --target tizen            # just check
```

Under CI (`CI=true`, `GITHUB_ACTIONS`, and friends) it installs unattended, so a pipeline never hangs on a prompt. Anything installed mid-run is added to `PATH` immediately, so the build that installed a toolchain can use it.

Dartvel auto-installs the embedders (from its forks), the webOS `ares` CLI, and Linux desktop dependencies. It deliberately does **not** auto-install licence-gated or multi-gigabyte vendor SDKs (Xcode, Visual Studio, the Android SDK, Tizen Studio) and prints instructions for those instead.

### Embedder forks

Embedded and TV targets run through a dedicated Flutter embedder, never plain `flutter build`. Dartvel forks each one so it can be pinned and patched against the Flutter version Dartvel ships:

| Target | Embedder fork | Upstream | Vendor |
| :--- | :--- | :--- | :--- |
| `tizen` | [Danroyal001/dartvel_tizen](https://github.com/Danroyal001/dartvel_tizen) | [flutter-tizen/flutter-tizen](https://github.com/flutter-tizen/flutter-tizen) | Samsung |
| `sony-elinux` | [Danroyal001/dartvel_elinux](https://github.com/Danroyal001/dartvel_elinux) | [sony/flutter-elinux](https://github.com/sony/flutter-elinux) | Sony |
| `webos` | [Danroyal001/dartvel_webos](https://github.com/Danroyal001/dartvel_webos) | [lg-flutter-webos/flutter-webos](https://github.com/lg-flutter-webos/flutter-webos) | LG |
| `tvos` | [Danroyal001/dartvel_tvos](https://github.com/Danroyal001/dartvel_tvos) | [fluttertv/flutter-tvos](https://github.com/fluttertv/flutter-tvos) | Apple TV (community) |

Vendor embedders download a prebuilt Flutter engine per version, so a target
can lag behind Dartvel's Flutter, and bumping a version pin cannot fix that.
The webOS and eLinux release engines are built from source for this reason. An
embedder's Flutter can also be too old for Dartvel's floor of Dart 3.14 and
Flutter 3.50. Details are in [docs/build-targets.md](docs/build-targets.md).

---

## 📦 Getting Started

### 1. Install

The CLI is a single self-contained binary. The Dart runtime and the Rust
server library are linked into it, and it carries its Rust syntax checker
inside itself (a port of the Dart analyzer's parser that `dartvel build` and
`dartvel doctor` ask first; see [`rust/`](rust/README.md)), so nothing has to
be installed first.
**You do not need Dart or Flutter to run `dartvel`.** You do need Flutter to
*build* an application, for whichever target you are building.

```bash
# pub: the CLI as a global command
dart pub global activate dartvel_cli

# Homebrew: a prebuilt binary
brew install Danroyal001/dartvel_dev/dartvel_dev

# pub: inside a project that has dartvel_cli as a dev_dependency
dart run dartvel_cli:dartvel --help

# npm: downloads the same prebuilt binary
npx dartvel_dev --help

# Debian, Ubuntu (apt): add the signed repository once, then install
sudo install -d -m 0755 /usr/share/keyrings
curl -fsSL https://apt.dartvel.dev/dartvel.gpg | sudo tee /usr/share/keyrings/dartvel.gpg >/dev/null
curl -fsSL https://apt.dartvel.dev/dartvel.sources | sudo tee /etc/apt/sources.list.d/dartvel.sources >/dev/null
sudo apt update && sudo apt install dartvel

# Fedora, RHEL and clones, Amazon Linux 2023 (dnf)
sudo curl -fsSL https://rpm.dartvel.dev/dartvel.repo -o /etc/yum.repos.d/dartvel.repo
sudo dnf install dartvel

# Any Linux: a tarball with a checksum- and signature-checked installer
curl -fsSL https://dl.dartvel.dev/install.sh | sh
```

Arch (pacman), Alpine (apk), AppImage, Nix, openSUSE and the exact commands for
each are in [docs/linux-package-repositories.md](docs/linux-package-repositories.md)
and [docs/build-targets.md](docs/build-targets.md#linux-packages---format);
the same code packages your own app with `dartvel build linux --format deb|rpm|snap|pacman|apk|appimage|tarball|nix|flatpak|docker-distroless`.

```bash

Activate `dartvel_cli`, not `dartvel_dev`: `dartvel_dev` is the package an
application depends on, and it depends on the Flutter SDK, which pub does not
run as a global command.

Or take the binary straight from a
[release](https://github.com/Danroyal001/dartvel_dev/releases): Linux, macOS
and Windows on x64, Linux and macOS on arm64. (0.11.3, released 2026-10-08,
ships Linux binaries first; macOS and Windows follow when the release workflow
runs.) Then put it on your PATH:

```bash
dartvel ensure-path
```

`dartvel --version` reports the CLI, the Dart SDK, Flutter and Shorebird, so a
missing toolchain shows up before a build fails on it.

**The published name is `dartvel_dev` and the command is `dartvel`.** They
differ because `dartvel` was taken on pub.dev on 2026-08-06 by an unrelated
package. Everything you interact with is called `dartvel`.

### 2. Add it to a project

```yaml
dependencies:
  dartvel_dev: ^3.47.0
```

Or the pieces directly, where you want only some of them:
[`dartvel_core`](https://pub.dev/packages/dartvel_core) (models, database,
cache, queues, auth, notifications, AI),
[`dartvel_flutter`](https://pub.dev/packages/dartvel_flutter) (UI, routing,
signals, native platform APIs),
[`dartvel_shelf`](https://pub.dev/packages/dartvel_shelf) (the Rust runtime),
[`dartvel_cli`](https://pub.dev/packages/dartvel_cli) (generation, build,
dev server, deploy). Every package needs Dart 3.14 and Flutter 3.50 or newer.

To add Dartvel to a Flutter project you already have, run `dartvel init` (or
`dartvel create`: they are one command). It shows its plan, then adds the
dependency and the `dartvel:` key and nothing else. Your router stays yours:
`dartvelGoRouter` for go_router, `dartvelAutoRoutes` for auto_route,
`dartvelRouteFactory` for Navigator 1.0, `dartvelNavigator2_0Routes` spread into
a Navigator 2.0 route table, and `dartvelRouterConfig` for
`MaterialApp.router`.

### 3. Start it

```bash
dartvel create my_app
cd my_app
dartvel dev
```

`dartvel create` sets up a clean project with **ephemeral native platform folders**:
no `android/`, `ios/`, `web/`, or desktop folders clutter your repository at create time,
and `.gitignore` treats them as build outputs. All target platforms are enabled by default.
When you run `dartvel build <platform>` or `dartvel dev` / `run`, missing platform folders
are auto-generated quietly before any native writers (launcher identity, splash, deep links,
kiosk, widgets) run.

`dartvel dev` runs generation, the Flutter app and the backend together, and
reloads only what changed: a page edit hot-reloads Flutter, a backend edit
restarts the server, a Rust edit rebuilds the native library. It also prints a
QR code for [development builds](#-development-builds-and-pairing) on your
phone.

Generation is the CLI's job. `dartvel dev` and `dartvel build` run it first,
and `dartvel routes` runs it alone. It writes the client under
`lib/dartvel_client/`, and application code imports that one barrel.

### 4. Add a page

Routing is file-based. `lib/pages/about.dart` is served at `/about`:

```dart
import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'About us')
Widget _aboutPage(BuildContext context) => const DVBox.list(<Widget>[
      DVText('About us'),
      DVText('We make tools for Flutter teams.'),
    ]);
```

The annotated function is private. Dartvel generates the public route from it.

### 5. Declare a data model

```dart
// lib/models/article.dart
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class const _Article({
  required final String slug,
  required final String title,
  required final bool published,
});
```

`_Article` generates the public `Article`, with its table, CRUD, validation,
serialization and widgets. Application code uses `Article`:

```dart
final Article article = Article(slug: 'hello-world', title: 'Hello', published: false);
await article.save();
final Article? found = await Article.find('hello-world');

// On the class, a form that creates. On an article, a form that edits it.
// Neither takes a callback: saving is what a form does, and the policy
// decides whether this reader may.
Widget composer() => Article.Form();
Widget editor(Article article) => article.Form();
Widget table(List<Article> articles) => Article.Table(articles);
```

When adding a field, declare a default such as `final String storyJson = ''`.
Older records read that default when the stored value is missing or null,
on SQL and document stores. `dartvel db migrate` also backfills literal SQL
defaults. A required field without a default fails with the data model,
field and record key named; backfill those records deliberately.

### 6. Write a backend function

```dart
// lib/backend/functions/hello.get.dart is served at GET /api/hello.
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<Map<String, Object?>> _hello(String name) async =>
    <String, Object?>{'greeting': 'Hello, $name'};
```

The file name sets the route and the HTTP method. The Axum server calls the
function over FFI, and the generated client calls it by name from anywhere in
the app:

```dart
final Map<String, Object?> greeting = await hello(name: 'Ada');
```

A function that returns a `DVExportResult` answers with the file itself: the
bytes as the body, its content type, and a `Content-Disposition` naming the
file, so `GET /api/articles.csv` downloads `articles.csv`. Its client function
returns that `DVExportResult`. See
[Return a file to download](https://dartvel.dev/docs/backend-functions#files).

A function says no with a reason by throwing `DVRefusal`: the route answers
422 (or the status you pass) with `{"error": message}`, and the client
function throws `DVBackendFunctionException` carrying that message, ready to
show. Any other exception is a 500 that names nothing, and a client function
never returns an error answer as its result. See
[Refuse a request with a reason](https://dartvel.dev/docs/backend-functions#refuse).

A function checks its inputs the same way a data model checks its fields: by
the rules written beside them, on the server, on every call.

```dart
@DVBackendFunction(rules: {
  'email': [DVRule.required, DVRule.email],
  'items.*.qty': [DVRule.min(1)],
})
Future<Order> _checkout(String email, List<Line> items) async => ...;
```

A refusal answers 422 with `{"error": "...", "errors": {"email": ["email is required."]}}`.
The generated client function throws `DVValidationException`, which carries the
messages by field, and `DVForm` shows each one under its input. A model field
carries the same rules with `@DVModel.validate(rules: [...])`, and
`DV.Validation.validate(data, rules)` checks anything else. See
[Validation](NEW_SPEC.md#validation).

---

## 🖥️ One binary: web-server and Studio

Public GET pages with compiled content keep their rendered HTML after the first
request. Cookies, authorization, guarded routes and runtime data bypass this
process-local cache. Studio saves/publishes and successful OTA updates purge it.
Use `cache: false` on a `DVRoute` in route config to opt out. Safe pages
send ETags and require revalidation, so browsers and CDNs can reuse bytes while
seeing content changes. See [the cache policy](docs/web-server-binary.md#rendered-public-page-cache).

After it starts, the server renders each static page into that cache, one at
a time with a short pause between, so the first visitor does not wait for a
render: once without Accept-Language (as crawlers ask) and, when the pages
declare locales, once in the default one. It logs how many pages it warmed and
how long it took. The cache keys on the host, Accept-Language, the theme,
locale and Sec-GPC headers (and a tenant header), not on per-visitor headers
such as User-Agent or X-Forwarded-For.

### Signed-in pages are real pages too

A page behind sign-in is server-rendered like any other. `dartvel build
web-server` opens each guarded route signed in as a stand-in session, and the
server fills in each visitor's own name, email and data before it sends the
page, so a signed-in reader sees the real page, with its links and navigation,
from the first frame. The stand-in's values never reach anybody, one visitor's
values never reach another, and the answer is `Cache-Control: private,
no-store`. To capture a page with its data, answer its calls in
`capture/answers.json` with values the page shows as they are (leave out a
date or status it formats: that text is sent as captured); give your own fixture user with a `GET /api/auth/session`
answer there (use your API path). A page the stand-in cannot open is sent the
app shell: the signed-in pages as links and the page's declared title and
description. See [Guarded pages](docs/web-server-binary.md#guarded-pages).

### Turn a framework feature off without a rebuild

Set `DARTVEL_OFF` in the server's environment (or `.env`) and restart the
binary; nothing is rebuilt. Names are separated by commas or spaces, and the
server logs at start which are on and any name it does not know.

```bash
DARTVEL_OFF=page-scroll-button,ssr-first ./server
```

| Switch | What it turns off |
|---|---|
| `page-scroll-button` | The `pageScrollToTop` "To the bottom / Back to top" button, and its tap target. The page still scrolls. |
| `ssr-first` | SSR-first: pages are served as a `ssrFirst: false` build serves them. |
| `analytics` | Every analytics module (Meta Pixel, Google Analytics): no vendor script loads, the server forwards nothing. |
| `module:<id>` | One mounted module, by its `dartvel.modules` id. |
| `cache-warm` | Warming the page cache at start. |

The browser learns what is off from one `<meta name="dartvel-off">` tag the
server adds to every page it serves. With nothing off, or only server switches
off, no tag is added and every byte is what it was. Apps outside a browser have
nothing off.


Studio inherits the application’s effective Material theme. New projects use
`dartvelDefaultTheme(.light)` and `dartvelDefaultTheme(.dark)`, shared with the
Dartvel site, including its bundled Manrope font.

A project gives itself its own colours once, under `dartvel.theme` in
`pubspec.yaml`, and everything the framework draws for it uses them: pages,
the card a link previews on hover, menus, tooltips and Studio. Each colour is
optional; a misspelt name or a colour that is not `#RRGGBB` stops the build.
An app with its own `@DVAppRoot` sets its theme there, and can build it with
`dvProjectTheme(base, DVThemeColors(...))`.

```yaml
dartvel:
  theme:
    light: { background: "#F6F8FE", surface: "#FFFFFF", sunken: "#EAF0FC", text: "#13235B", muted: "#4A5680", outline: "#D5DEF5", primary: "#2B4FBF", onPrimary: "#FFFFFF" }
    dark:  { background: "#0D173D", surface: "#14214F", sunken: "#1B2A60", text: "#F2F5FF", muted: "#B7C3E8", outline: "#2A3A75", primary: "#9DB4F2", onPrimary: "#0D173D" }
```

A link's preview card is always drawn in the theme the link is drawn in,
including a module's or a page's own theme below the app's, light and dark. A
card about another site shows that site's title and picture, never its
colours. Full theme parity is still
partial: Studio’s control colour tokens now resolve against the application’s colour
scheme. Complete browser-flow and server-rendered first-frame parity remain
unverified.

`dartvel build web-server` writes `build/server`, a single executable that
carries the backend, the native server library and the web app. It runs on
the operating system and CPU it was built on, so build on the kind of machine
you deploy to, then copy it there and start it:

```bash
dartvel build web-server
scp build/server host:/srv/my_app/
ssh host 'cd /srv/my_app && DARTVEL_PORT=8080 ./server'
```

With no `DATABASE_URL` it creates a SQLite database in `dartvel_data/` beside
itself on the first run, with a table per model, and reuses it after that.
`DARTVEL_DATA_DIR` moves that directory. Pages are rendered on request, with
the head, structured data and crawler-visible text generated from each page's
data.

Until the app has loaded, a visitor sees the splash: the logo, a pulsing
"Loading…" line and a loading bar across the top that follows the real
downloads. They stay until the app's own first frame is on screen, then go. On
the web, the router and page loader hold that frame until the initial route,
its data and deferred code are ready, so the splash gives way to the finished
page, never to a loading shell. A browser with no script gets the page's
document instead.

SSR-first is on by default (since 3.47.11; `dartvel.web.ssrFirst: false`
turns it off): each page shows its server-rendered document from
the first paint instead of the splash, laid out the way the app's first frame
draws the page: the build's capture records what the app painted at each
width (`ssrFirst: {widths: [...]}`, default 360, 390, 768, 1024, 1366, 1920),
light and dark, and the document's own text, links and fields are placed at
those boxes in the app's fonts and colours, over a layer that draws its
surfaces and images. It is still the real document (selection, find, Tab and
screen readers work on it), and Flutter takes over in place at its first
frame. Its fields can be typed in before the app loads; at the handover
what was typed, the caret and the focus move into the app's field of the
same name (a form the app builds a few frames later, such as a sign-in
form shown after the session check, is waited for, at most 6 s), and a button or a key pressed early is pressed in the app once it is
there. Each width is also read at a taller screen, so a section the height
of the screen fits any screen. A custom painter or shader is code the build
cannot read; draw glows with `DVRadialGradient`/`DVGradientPainter` and
gradient-filled text with `DVGradientSpan` in a `DVGradientText`, and the
document draws them too. A link or button whose name is not the words it
paints ("Browse every recipe" painting "Recipes") carries the painted words
as its own text, so Ctrl+F finds the link by what is on screen while a screen
reader still hears its name. A link on the fold, its box cut by the screen's
edge, keeps its own words even when a heading further down has the same ones.
With scripting off the document is a reading column, and a form in it keeps
the app's look for its fields and buttons (fill, border, corners, colours;
light and dark) rather than the browser's grey boxes.
See docs/web-performance.md.

Earlier releases (0.13.22 to 0.13.24) showed a picture of each page, captured
at build time, before the app loaded. It was removed: it looked finished but
did nothing when pressed, and visitors took the site for broken. A project
that still sets `dartvel.web.firstFrame` builds as before, with one warning
that the key can be deleted.

Both web targets build WebAssembly by default (`flutter build web --wasm`):
Chromium browsers with WasmGC (Chrome for Android included), Safari 26.2 and
later (with every iOS browser on that WebKit) and Firefox 147 and later run the
dart2wasm app on the skwasm renderer, and every other browser gets the dart2js
and CanvasKit app from the same build. `dartvel.web.wasm: false` builds dart2js
alone; `dartvel.web.wasm: {safari: false}` or `{firefox: false}` leaves that
browser on dart2js. The wasm app is code-split like the dart2js one, by
Flutter's own `--enable-wasm-deferred-loading`: each page is a module of its
own that loads once, when the page is first shown, and Studio's modules are
kept out of the public files exactly as its dart2js parts are. The dart2js app
is built with `--no-deprecated-js-interop`, so `dart:html`, `dart:js` and
`dart:js_util` fail its compile as they fail the wasm one
(`dartvel.web.deprecatedJsInterop: true` allows them).
The prerendered HTML, splash and progress bar are unchanged; the page preloads whichever app and renderer the loader will pick.

skwasm draws on a worker thread only on a cross-origin isolated page. A
web-server build of a wasm app sends COOP `same-origin` and COEP
`credentialless` unless the build finds something they would break: a script
or iframe from another site in `web/index.html`, a platform view
(`HtmlElementView`) in the app, or a package known to open a popup or embed
another site (Google sign-in, Firebase Auth, webviews, maps, Stripe, Paystack).
COOP cuts a popup on another site off from the page that opened it; COEP loads
other sites' files without cookies and refuses their iframes unless they opt in.
`dartvel.web.crossOriginIsolated: true` or `false` decides outright.

Studio’s inspector edits uniform or per-side padding and margin. Named edges
override the uniform value; saved documents and exported Dart preserve those
values. Compact spacing and size fields announce their full property names to
assistive technology. Layers support keyboard selection and expansion; palette
tiles support keyboard insertion without dragging. Broader Studio feature and accessibility coverage remains partial; see
[the parity checklist](docs/studio/PARITY.md).

The binary also carries Studio at `/__studio` (`dartvel.admin.path` moves
it): the page builder, a table of each model's records with an edit form, the
build's routes, functions and jobs, and the list of Studio grants. Studio is
not a second application: its screens are routes of your own app, rendered by
the binary like every other page, and its code is a deferred library of your
app whose parts the binary keeps in memory and hands only to a session with
the Studio grant. A public page loads none of it. It reads and writes through
the binary's own database. A development build serves it with no
configuration. A release build includes it only when `pubspec.yaml` asks
(`enabled: false` leaves Studio out of the app altogether, and a static
`dartvel build web` never carries it, since it has no server to guard it):

```yaml
dartvel:
  admin:
    enabled: true
```

Studio signs people in itself, at `/__studio/login` (under `dartvel.admin.path`
when that moves it), against the application's own accounts: a signed-out
visit to a Studio page is sent there and comes back once signed in, with the
second factor asked for when the account has one. It does not use the
application's `/login`, so it works with `dartvel.auth.pages` turned off, and with `dartvel.auth: false`.
Every other path under the mount sends a stranger to the sign-in, and Studio's
code and its API answer a stranger as a path nobody serves. Nothing under the
mount is ever a file.

Every Studio screen has its own address under the mount: `<mount>` is Pages,
`<mount>/<screen>` is that screen, and `<mount>/<screen>/<object>` opens one thing
inside it. So a screen can be linked, bookmarked and reloaded, and each is
also served as a document a reader without the app can read. And Studio answers
the keyboard: every control in it takes the focus, Enter and Space both press
it, a screen reader is told its role and its name, and the focus is drawn as a
ring on the control itself, so a control with nothing to do is off rather than
looking live. The sign-in action uses the same focusable control: Tab from
the password reaches Sign in, Enter activates it, and submitting the password
field also signs in. Email and password fields have accessible labels.
Readable aliases include `/__studio/data`, `/__studio/sitemap` and
`/__studio/team`. A record has a deep link too, such as
`/__studio/data/Product/p-1`; selecting or closing it updates the address.
A data model with a `@DVModel.statusField(waiting: 'pending', actions:
{'Approve': 'approved', 'Reject': 'rejected'})` is a queue in the Data screen:
the waiting records are counted beside the model, one press lists only them,
and each action is one click on a row. Every row of the records table is named
for a screen reader ("Open <title>") and opens with Enter.
In a record's form, a field that refers to another data model is chosen from
that model's records by their title (its `@DVModel.pageTitle()` field, or its
first text field), with the id as the secondary line and a search over both.

Signing in is not enough: it opens only for a person allowed the
`Studio.access` action, and by default nobody is. Grants live in the
application's own database.

The first owner claims Studio in the browser. On its first start with no Studio owner, a
web-server binary prints a one-time setup code to its log (stdout, so
`journalctl -u <service>` or the container log) and keeps only a SHA-256 hash
of it. Open `/__studio/setup`, type the code, and sign in or create the account
that will own Studio; that account is granted Studio and the code is spent.
From then on the page says Studio already has an owner, and no code is printed
or accepted again while anybody holds a grant, restarts included (an app that
registers its own `Studio.access` rule gets no code at all). The code
carries 140 bits from a secure random and is compared in constant time;
attempts are limited to five per client per 15 minutes; the claim needs the
CSRF header Studio's own page sends and refuses a request another site sent.
The code is never in a page or a response. Lost the log? Print a new code, which
replaces the old one:

```bash
dartvel admin setup-code --database dartvel_data/data.db
```

The owner, or anybody with a shell on the server, gives more people a grant:

```bash
dartvel admin grant user_123 --database dartvel_data/data.db
dartvel admin list --database dartvel_data/data.db
dartvel admin revoke user_123 --database dartvel_data/data.db
```

### Redirects without a rebuild

`dartvel.redirects` in `pubspec.yaml` sends an old address somewhere new, as code.
Studio's **Redirects** screen (`/__studio/redirects`) does the same from the
browser, with no rebuild: Old address, New address and Kind (moved for good
301, moved for now 302, gone 410, or the form-keeping 307/308), a note and a
visit count, each at its own address (`/__studio/redirects/old-page`), with CSV
import and export and a "where does this address end up?" check. They are
kept in the application's database and the web server reads them through a
cache a Studio save clears, so no request reads the database and no visit is
written one by one. When a stored redirect and `dartvel.redirects` name the
same address the stored one wins; the compiled ones show read-only. A redirect
that would loop, or one for Studio's own addresses or the API, is refused.
Details: [docs/web-server-binary.md](docs/web-server-binary.md#redirects-kept-in-studio).

### Your own HTML on every page

Analytics, a tag manager, site verification or a chat widget usually arrives
as HTML to paste into every page. Dartvel takes it in three places, under
`dartvel.platforms.web.document`: `head` (inside `<head>`), `bodyStart`
(right after `<body>` opens) and `bodyEnd` (right before `</body>` closes,
after the page itself). Each entry is inline `html:` or a `file:` under `html/`:

```yaml
dartvel:
  platforms:
    web:
      document:
        head:
          - html: <meta name="google-site-verification" content="your-code">
          - file: html/analytics.html
        bodyEnd:
          - html: <script src="https://cdn.example.com/chat.js" async></script>
```

A Dart config class sets the same thing as `DartvelConfig.platforms`
(`DVPlatformSettings` → `DVWebSettings` → `DVWebDocumentSlots` of
`DVHtmlSnippet.html(...)` and `DVHtmlSnippet.file(DVWebFile.analytics)`;
`DVWebFile` is generated for each HTML file under `html/`, so a renamed file is
a compile error). Studio's **Platforms** screen (`/__studio/platforms/web`)
edits the same setting: on `dartvel dev` it saves into `pubspec.yaml`, on a
deployed app the GitHub screen sends it as a `pubspec.yaml` change.
Its **App icon** page (`/__studio/platforms/icon`) shows the app icon as each
platform shows it (Android round, squircle, themed, legacy and TV; iPhone and
iPad; macOS; Windows; Linux; the installed web app and the browser tab; Apple
TV; webOS; Tizen), drawn by the build with the same code that draws the icons,
and the `dartvel.icon` settings they came from.

The build writes the snippets into the shell every page is made from, so
prerendered pages, pages the web server renders on request, the not-found and
offline pages and Studio all carry them, in the server-rendered document; the
app taking over does not run them again. They are copied as written (the
minifier leaves them alone). HTML that would break the page fails the build,
naming the entry: an element left open, a stray closing tag, page structure,
an element a head cannot hold, or a `<title>`/description, which each page
sets. With `dartvel.security.pageCsp`, the policy gains the hosts the snippets
load from, and their inline scripts' hashes (per page with `'inline-scripts'`,
from the snippet otherwise).

The HTML runs with the page's full authority: only add HTML from a source you
trust. In Studio only the app's owner may change it (the `Studio.editPlatforms`
action; an app names its own editors with
`registerAction(dvStudioEditPlatformsAction, ...)`).

Platform settings now group under `dartvel.platforms.<platform>`. The older
homes, such as `dartvel.web.fonts` or `dartvel.android.permissions`, keep
working; where both set the same key, `platforms` wins. The map's keys are the
platforms the project builds for, so the list `dartvel create` writes
(`platforms: [web, android, ...]`) is the same declaration with nothing set
yet; it keeps working, and Studio turns it into the map, every target kept,
when it first saves a setting.

dartvel.dev itself runs this way: one binary behind nginx, with Studio
enabled and granted to its owner. `sites/dartvel_site/README.md` has the
service, the deploy script and the rollback.

Hosts: `dartvel_shelf` ships its native library for linux-x64, linux-arm64,
macos-arm64, macos-x64, windows-x64 and windows-arm64, and CI builds the binary
on each one, copies it alone into an empty directory and checks that it serves
a page, writes to the SQLite file it creates and keeps that across a restart.
On Windows the file is `build/server.exe`. There is no cross-building: a Linux
arm64 server needs a binary built on Linux arm64.

Limits today: the macOS binary has only the ad-hoc signature `dart compile exe`
gives it, and a copy downloaded through a browser has not been tried.
PostgreSQL and MySQL are not migrated automatically on start.

---

## 📲 Development builds and Dartvel Preview

There are two ways to run and test your project on a device:

1. **Dartvel Preview** (`apps/dartvel_preview`): the Expo Go equivalent for every
   platform Dartvel builds for. Build Preview once, and it runs *any* Dartvel
   project served by `dartvel dev` on your local network without having to compile
   that project for the device first.
2. **A project development build**: your own project built with `--profile development`,
   including your custom native plugins and permissions.

### Dartvel Preview (Expo Go for every platform)

`dartvel dev` prints a Dartvel Preview code alongside its pairing links and QR code:

```text
dartvel-preview://open?name=shop&pair=dartvel-dev%3A%2F%2Fpair...&web=http%3A%2F%2F192.168.1.20%3A5000
```

Build Preview once for your device or machine:

```bash
cd apps/dartvel_preview
dartvel build android --profile development   # a phone or emulator
dartvel build linux --profile development     # or macos, windows
dartvel build web                             # any browser
```

Then in any Dartvel project, run `dartvel dev` and connect:
- **On a phone or tablet:** scan the QR code with Dartvel Preview or open the link.
- **On desktop:** paste the link or launch Preview with the link argument:
  `./build/linux/x64/debug/bundle/dartvel_preview 'dartvel-preview://open?...'`
- **In a browser:** open Preview's web build, which embeds your project's web build in a responsive frame.

On development builds (Android, Linux, macOS, Windows), Preview hands the pairing
link to its native tunnel. `dartvel dev` attaches, hot-restarts Preview into your
project's code, and hot-reloads on every save.

**Limits today:** Preview is built from source and not yet distributed in app stores.
It includes `dartvel_flutter` and the common native plugins it declares; if your project
uses a native plugin Preview was not built with, build a project development build instead.
iOS runs web builds or development builds via Xcode/simulator (iOS debug builds need a debugger
attached, and store builds cannot run downloaded JIT code). TV and embedded targets are not yet supported.
To return to Preview's launcher from a running project, restart the Preview app.

### Project development builds

A project development build is your own app compiled with a development profile:

```bash
dartvel build android --profile development   # also ios, macos, linux, windows
```

That is a Flutter debug build carrying Dartvel's pairing code. `dartvel dev`
always serves pairing: it prints a QR code, and a development build that scans
it connects over TLS, checks that the server holds the key from the link, and
hot reloads on every save. Each run of `dartvel dev` uses a fresh key and token.
The pairing port defaults to 8787 (`--pairing-port`).

`dartvel deploy --store` refuses a development build for Play's alpha, beta and
production tracks and for the App Store. Play internal testing, TestFlight and
Firebase accept one.

CI pairs, edits and hot reloads on an Android emulator, an iOS simulator, and
Linux, macOS and Windows desktops.

---

## 🚚 Over-the-air updates

`dartvel updates` drives [Shorebird](https://shorebird.dev), the Flutter code
push tool, and `DV.Updates.check()` and `apply()` call its updater over FFI in
the running app.

```bash
dartvel updates release --platform android
dartvel updates patch --platform android
dartvel updates rollback --release-version 1.2.0 --patch-number 3
```

Patches do not have to go through Shorebird's service. With `--patch-source`,
releases and patches are published into a patch source your own web-server
binary serves, and no Shorebird account is needed:

```bash
export DARTVEL_UPDATES_TOKEN=...   # the token the server was started with
dartvel updates patch --patch-source https://app.example.com/
```

CI releases the example this way, patches it into its running web-server
binary, and checks that an Android emulator picks the patch up after a
relaunch. `--patch-source` is Android only for now, and applying a patch on
iOS has not been proven, because it needs a physical device and a signing
team.

---

## ☁️ Dartvel Cloud

Dartvel Cloud runs builds and store uploads on machines Dartvel operates, so
a TV, device, browser or editor build does not need that vendor's SDK on your
desk, and an iOS build does not need a Mac. The CLI side is in this
repository:

```bash
export DARTVEL_CLOUD_TOKEN=...
dartvel key cloud android-keystore ./upload.jks   # keep a signing credential there
dartvel key cloud                      # list them by name, never by value
dartvel build tizen --cloud            # a signed TPK, without Tizen Studio here
dartvel build sony-elinux --cloud      # an eLinux release bundle
dartvel build tvos --cloud --simulator # an Apple TV app, on a macOS worker
dartvel build visionos --cloud         # a paid target, built on a macOS worker
dartvel build android --cloud          # streams the log, downloads to build/cloud/android
dartvel deploy --store play --cloud    # builds an App Bundle in release and uploads it
```

Built end to end in CI against the service and a worker: Android, Fire OS,
iOS, tvOS (simulator), Tizen and Sony eLinux, and the paid `linux-cli` and
Chrome, Firefox and VS Code extensions. macOS, Windows, Linux, web and web-server are accepted
and not yet run end to end. webOS and Fuchsia are not on Cloud, because their
embedders ship a Dart below Dartvel's floor and no local build finishes either.
[docs/build-targets.md](docs/build-targets.md#dartvel-cloud) has what each
came back as.

Every cloud build is paid; there is no free tier for builds. Plans open when the
hosted service launches ([dartvel.dev/cloud](https://dartvel.dev/cloud#plans));
until then the `--cloud` flags have no service to talk to. Building on your own
machines and hosting your own web-server binary stay free.

---

## 🔒 Authentication

Sign-in methods, prebuilt pages, and server-side sessions:

```dart
// Sign in
await DV.Auth.signInWithEmailAndPassword(email: email, password: password);
await DV.Auth.signInWithProvider('google');
await DV.Auth.signInWithPasskey();
await DV.Auth.signInWithWeb3();

// Prebuilt pages
DV.Auth.SignInWithEmailAndPasswordPage();
DV.Auth.SignInWithProviderPage();
DV.Auth.SignInWithPasskeyPage();
```

An application with no accounts turns them off, and its server then serves no
account page and no auth endpoint (every `/api/auth/*` route answers 404):

```yaml
dartvel:
  auth: false          # no accounts at all
  # auth:
  #   signUp: false    # accounts, but nobody opens one through the API
  #   pages: false     # your own sign-in pages; the endpoints stay
```

`pages: false` only removes the prebuilt pages, so on its own a public
`POST /api/auth/sign-up` still opens an account. Studio is unaffected by
either: it signs people in on its own mount.

An account with a second factor stops halfway through sign-in and asks for a
code. TOTP enrollment, recovery codes and device sessions are on `DV.Auth` too:

```dart
try {
  await DV.Auth.signInWithEmailAndPassword(email: email, password: password);
} on DVMfaRequired {
  await DV.Auth.completeSecondFactor(code: await askForCode());
}

final DVTotpEnrollment enrollment = await DV.Auth.enrollTotp();
await DV.Auth.confirmTotp(await askForCode());

final List<DVSession> sessions = await DV.Auth.sessions();
await DV.Auth.revoke(sessions.last.id);   // sign one device out
await DV.Auth.revokeOthers();             // every device but this one
```

Session tokens are stored only as hashes and replaced at every privilege
change. A browser gets a `__Host-` cookie and a native client gets a bearer
token. When `dartvel.hosts` serves several hosts on one registrable domain
(`example.com`, `tools.example.com`, `*.tools.example.com`), the browser
cookie is `__Secure-dv_session` for that domain, so one sign-in and one
sign-out cover them all; `dartvel.auth.sessionScope: host` keeps a session per
host, and a `sessionDomain` that is a public suffix is refused at build time.
`DV.Auth.currentUser` is the signed-in person from the moment the app starts,
after a reload too, and `DV.Auth.user.watch(context)` rebuilds on every change.
Passkeys as a second factor and per-tenant MFA policy are not built yet.

### Spam protection on every form

Every form stops spam bots with nothing to set up: `Model.Form()`, the
sign-up page and the sign-in page carry a signed stamp of when they were drawn
and the page's server-rendered document carries a hidden field only a bot
fills. A form sent within two seconds, sent twice, or with that field filled is
refused with "That did not go through. Wait a moment, then try again." The
hidden field is off the screen, out of the Tab order, silent to screen readers
and never filled by a password manager. Add a captcha to every form with one
block, keeping the secret in the server's environment:

```yaml
dartvel:
  forms:
    minimumSeconds: 2          # default
    challenge:
      provider: turnstile      # turnstile, hcaptcha or recaptcha
      siteKey: 0x4AAAAAAA...
      secret: ${TURNSTILE_SECRET}
```

A backend function a public form submits to refuses callers without the
form's proof when it says so, so a script cannot post to it directly:

```dart
@DVBackendFunction(formProof: DVFormCheck.required)
Future<void> _sendMessage(DVContext context, String message) async { ... }
```

`spamProtection: false` turns it off for the project;
`DVFormSpamProtection(enabled: false, child: ...)` for one form. The captcha
shows in web builds; a phone build does not draw it yet.

### Sign in with another site's accounts

People who have an account at a partner's site, Google or GitHub sign in with
it through any OAuth 2.0 provider that issues authorization codes with PKCE.
Register it in a server boot step; the generated server then serves
`GET /auth/external/<id>/start` and `/auth/external/<id>/callback` (outside the
API base path, so the callback registered with the provider never moves) and
`GET /auth/external`, which lists the providers for a sign-in page:

```dart
@DVBoot(entries: {DVEntryKind.server})
void _signInWith360(DVBoot boot) {
  DVExternalSignIn.register(DVExternalProvider(
    id: '360',
    label: 'Sign in with 360',
    config: DVOAuth2Config(
      clientId: Platform.environment['W360_CLIENT_ID']!,
      clientSecret: Platform.environment['W360_CLIENT_SECRET'],
      authorizationEndpoint: Uri.parse('https://360.example/w360-auth/authorize'),
      tokenEndpoint: Uri.parse('https://360.example/wp-json/w360-auth/v1/token'),
      userInfoEndpoint: Uri.parse('https://360.example/wp-json/w360-auth/v1/userinfo'),
      redirectUri: Uri.parse('https://app.example/auth/external/360/callback'),
      scopes: const <String>['profile', 'email'],
    ),
    availabilityUrl: Uri.parse('https://360.example/wp-json/w360-auth/v1/discovery'),
  ));
  DVExternalSignIn.onSignedIn((DVExternalSignInResult signedIn) async {
    if (signedIn.accountCreated) { /* the app's own row and role */ }
  });
}

// The button: a link to the start, back to where the person was.
DVNavLink.external(DVExternalSignIn.startPath('360', returnTo: DVRoutes.app.path),
    child: DVText('Sign in with 360'));
```

The first sign-in opens a local account and links it to the provider's
subject (never to the e-mail address); later ones find it by that link, in
the `dv_external_identities` table. An address a local account already has is
refused (`external_error=email_in_use`): the person signs in with the password
and follows the same link, which connects the provider to the signed-in
account. The session is the password sign-in's cookie, an account with a
second factor still owes it, and the state that binds the callback to the
browser that started is a single-use, ten-minute `__Host-` cookie. A problem
returns to `/login?external_error=<code>` (`DVExternalSignIn.useSignInPage`
changes the page). With an `availabilityUrl` (the provider's discovery
document, say), a start first checks that it answers 2xx within three seconds
(cached ten minutes up, one minute down) and otherwise returns with
`external_error=provider_unavailable`; `DVExternalSignIn.available(id)` and the
`available` field of `GET /auth/external` let the page show a note instead.

---

## 🔄 Reversible Transactions

Wrap work that must succeed or unwind together. Irreversible effects go in
`afterCommit` so they never fire for work that rolled back; external effects
Dartvel cannot reverse itself register a `compensate` inverse:

```dart
final order = await DV.transaction((context) async {
  final payment = await gateway.charge(cart.total);
  context.compensate(() => gateway.refund(payment.id));   // undo on failure

  final order = await Order.create(paymentId: payment.id);

  context.afterCommit(() async {                          // only if committed
    await DV.Notifications.send(customer.id, OrderConfirmed(order));
  });

  return order;
});
```

On SQLite, PostgreSQL and MySQL the body's database writes are inside a real
`BEGIN` and `COMMIT`: they all happen or none do, and a failure rolls them back
before the compensations run. Another request's statements wait for the
transaction instead of joining it. A model change published inside is delivered
when the transaction commits, and never if it rolls back. A nested call is a
savepoint at the database. `attempts: 3` runs the body again, from a clean
rollback, when the database picked it as a deadlock victim:

```dart
await DV.transaction((context) async { ... }, attempts: 3);
```

Compensations run in **reverse registration order**, so each unwinds while what
it depended on still stands. Nested `DV.transaction` calls join the active
transaction (pass `isolated: true` to opt out), and a failing compensation
doesn't stop the others. `DVCompensationException` carries the original cause
alongside the rollback failures.

---

## 🔁 Lifecycle Signals

Lifecycle is exposed as **read-only** enum signals. The framework owns the
transitions; your code observes them:

```dart
DV.lifecycle.app.listen((state) {
  if (state == DVAppLifecycle.booting) {
    DV.global<PaymentGateway>(PaystackGateway(secret: ...));
  }
});

DV.lifecycle.app.value;   // DVAppLifecycle.ready
DV.lifecycle.build.value; // DVBuildLifecycle.idle
```

Also available: `context.lifecycle.page`, `.request`, and `.transaction`, plus
`DV.Modules.<id>.lifecycle`. There is no setter on the public signal type, so a
failing observer can't break a transition for anyone else.

---

## 🗄️ Database

The database is configuration, not code. The generated backend opens
`DATABASE_URL` -- read from the environment, then the supervisor's
credentials, then `.env` -- for your data models, jobs and schedules, in every
web, worker and cron process. SQLite is the zero-config local database:

```sh
# .env
DATABASE_URL=sqlite:dartvel.db

# production
DATABASE_URL=postgres://shop:secret@db.internal/shop?sslmode=require
```

A web-server binary from `dartvel build` needs no `DATABASE_URL` at all: it
creates a SQLite file beside itself on its first run, with WAL and foreign keys
on. `dartvel db migrate` targets the engine named in `pubspec.yaml`:

```yaml
dartvel:
  database:
    provider: sqlite     # sqlite, postgres or mysql
    path: dartvel.db     # the SQLite file
```

Data is read and written through data models, and the same calls run on every
engine:

```dart
final List<Article> all = await Article.all();
final Article? found = await Article.find('hello-world');
final Article published = await found!.copyWith(published: true).save();
await published.destroy();
```

A model also queries. `where` takes a typed lambda, so a misspelt field or a
comparison the field's type does not have is a compile error, and the filter,
the order, the paging and the aggregate all run in the database:

```dart
final int open = await Order.where((order) => order.status.equals(.open)).count();
final int overdue = await Order
    .where((order) => (order.dueAt < DateTime.now()) & order.paidAt.isNull)
    .sum((order) => order.totalCents);
final List<Order> newest = await Order
    .where((order) => order.totalCents.between(1000, 5000))
    .orderBy((order) => [order.placedAt.desc, order.id.asc])
    .limit(20)
    .all();
final Order? one = await Order.query.firstOrNull();
```

A query is immutable and lazy: `where`, `orderBy`, `limit` and `offset` return
a new one and nothing runs until `all`, `first`, `firstOrNull`, `find`,
`count`, `exists`, `sum`, `avg`, `min` or `max`. Conditions combine with `&`,
`|` and `~` (write the comparison in parentheses: `(a > 1) & b.isNull`),
successive `where` calls join with and, and a captured Dart value is a bound
parameter, never SQL. Text fields have `contains`, `startsWith` and `endsWith`
(case-insensitive unless asked; `%` and `_` in the value are themselves), and a
field the model declares nullable has `isNull` and `isNotNull`. Nulls sort
first ascending on every engine, and `.nullsLast` moves them. `Order.withDeleted`
is a query that includes soft-deleted rows. A field named `where`, `orderBy` or
`query` is refused (DV-QUERY-017), since it would clash with these.

A field named `<model>Id`, `<model>Key` or `<model>Slug` that names a declared
model is a relation, and the models say so without any wiring. The model that
holds the key gets a typed predicate, a lazy accessor and a foreign key in the
schema; the model it points at gets the inverse:

```dart
await Order.where((order) => order.customer.equals(ada)).count();     // by the related model
await Order.where((order) => order.customer.isNull).all();            // pointing at nothing

final order = await Order.find('o1');
order.customer.value;          // throws DVRelationNotLoadedError: it was not loaded
await order.customer.load();   // one statement
await ada.orders.query.count();                       // the inverse, as a query
await ada.orders.where((o) => o.totalCents > 100).all();

// No N+1: one extra statement per relation, however many orders.
final orders = await Order.where((o) => o.status.equals(.open)).include((o) => [o.customer]).all();
orders.first.customer.value;   // loaded, no await
final customers = await Customer.query.include((c) => [c.orders]).all();
customers.first.orders.items;
```

A field whose type is another data model is a relationship too, and the
plainest one: `final Customer customer` stores the customer's key (a foreign
key in the database), and every read loads the customer, one statement per
reference however many records, so `order.customer.name` needs no `await`:

```dart
@DVModel()
class const _Order({required final String id, required final Customer buyer, final Customer? seller});

await Order.where((o) => o.buyer.equals(ada)).all();
await Order.where((o) => o.buyer.region.equals('EU')).count();                 // a path: one statement
await Order.where((o) => (o.total > 100) & o.buyer.name.startsWith('A')).all();
await Order.where((o) => o.buyer.has((c) => c.region.equals('EU'))).count();  // the same, written out
await Customer.where((c) => c.orders.any((o) => o.total > 100)).all();         // has-many, one statement
```

Two fields may point at one model (a buyer and a seller). `@DVModel.embedded()`
keeps a nested model the way every one used to be stored, as JSON inside the
record, for a value with no life of its own (an address on an invoice). It is
what `dartvel migrate-code --apply` writes on every nested model field that
exists, so upgrading changes no one's data: the build names each field that
would change meaning (`DV-REL-001`). A list of models stays embedded. In-memory
development databases cannot answer `has`/`any`/`none` (they run no
subqueries) and say so.

A relation that is not loaded says so (`DVRelationNotLoadedError`) instead of
answering null, which would read as "this order has no customer". The database
enforces the key: a record that points at nobody is refused. A model whose key
is unique per tenant cannot be a foreign key target (the database cannot
enforce a composite one), so its relations are queries and loads only.

Pages of a query are read by the database too. `paginate` counts and pages by
number, `simplePaginate` skips the count and learns only whether another page
follows, and `cursorPaginate` pages by a keyset filter on the order, so page
5,000 costs what page 1 does and no row is skipped or repeated when rows change
behind it:

```dart
final DVPaginator<Order> page = await Order.where((o) => o.vip.isTrue).paginate(page: 2, perPage: 25);
page.items; page.total; page.lastPage; page.hasMorePages;

DVCursorPage<Order> cursor = await Order.query.orderBy((o) => [o.placedAt.desc]).cursorPaginate(perPage: 25);
cursor = await Order.query.orderBy((o) => [o.placedAt.desc]).cursorPaginate(perPage: 25, after: cursor.next);
```

The key is appended to the order, so it is always total. A cursor carries the
last row's values and a digest of the query: one from a different query is a
`DVCursorError` (DV-QUERY-014) rather than a quietly wrong page. The generated
GraphQL list takes `perPage`, `page` and `after`, and `usersPage` returns the
items with `total`, `lastPage`, `hasMorePages` and `next`.

Raw SQL (`DV.Database.query` and `execute`) is being removed from the
application surface in favour of model queries: a SQL string is wrong for
every engine that is not SQL.

SQLite needs `dart:ffi`, so it is not available in a web build. The import is
conditional, so web and Wasm builds do not pull in `dart:ffi` at all.

The Postgres and MySQL engines each speak their own wire protocol, and the
Postgres one negotiates TLS. TLS is what a managed endpoint such as Aurora,
Neon, Supabase or Cloud SQL requires, most of them refusing plaintext
outright. `sslmode` takes libpq's names, so a connection string copied from a
provider's console pastes in unchanged.

The supported engines are SQLite, PostgreSQL and MySQL, each with their
wire-compatible variants. **MongoDB is planned as the first document
database**; the framework is moving its own storage off SQL strings so that it
can be (see Storage-Neutral Records in NEW_SPEC.md). ClickHouse and BigQuery
are sync destinations, not operational databases.

---

## 🧊 Cache

`DV.Cache` is four calls, `get`, `set`, `has` and `delete`, the same from a
page and from a backend function:

```dart
await DV.Cache.set('greeting', 'hello', ttl: const Duration(hours: 1));
final String? greeting = await DV.Cache.get<String>('greeting');
final bool cached = await DV.Cache.has('greeting');
await DV.Cache.delete('greeting');
```

Everything else is an option on those four. `get` with `compute:` computes on
a miss, and callers asking for the same key at once share one compute. Tags
are an option, and `delete(DVCacheTag(...))` drops every key under one:

```dart
final List<String>? names = await DV.Cache.get<List<String>>(
  'products:names',
  compute: fetchProductNames,
  ttl: const Duration(minutes: 10),
  tags: <String>['products'],
  staleFor: const Duration(minutes: 5), // optional: serve stale, refresh behind
);
await DV.Cache.delete(const DVCacheTag('products'));
await DV.Cache.delete(DVCache.all); // every key
```

Where the entries live by default is configuration:

```yaml
dartvel:
  cache:
    store: redis        # memory (default), database, redis or memcached
    url: ${REDIS_URL}   # read from the environment when the server starts
    prefix: "shop:"
```

The build refuses a store or key it does not know and a password written into
pubspec.yaml; the generated server opens the store before it serves anything
and refuses to start when it cannot reach it, rather than giving each instance
a cache of its own and locks that lock nothing. `database` keeps entries in
the database `DATABASE_URL` names. On a device `DV.Cache` is in memory.

Behind `redis` and `memcached` sit Dartvel's own clients, and a multi-node
`DVDistributedCacheAdapter` that places keys by rendezvous hashing rather than
`hash % n` -- with a modulo, adding or removing one node remaps almost every
key, so the cache misses on nearly everything at once and nothing reports an
error. It is not yet a `store:` of its own.

`DV.Cache.withAdapter(adapter)` switches store in code, with the same four
calls. Every call goes to that adapter, and its tags are its own:

```dart
final DVCacheView sessions = DV.Cache.withAdapter(
  await DVRedisCacheAdapter.connect(DV.Secrets.get('SESSIONS_REDIS_URL')),
);
await sessions.set('visitor:42', 'signed in', ttl: const Duration(hours: 8));
```

---

## 📬 Durable queues

With `DATABASE_URL` set, jobs are durable with no setup: the generated backend
keeps them in that database, shared by every web, worker and cron process of
the deployment. Generation writes how each `@DVJob` is encoded, so there is no
codec to register. A job whose encoding is missing from the running process
throws rather than being silently dropped. Without `DATABASE_URL`, jobs stay in
the memory of the process that dispatched them and are lost on restart.

Adapters for five network brokers ship: Redis, SQS, RabbitMQ, Pub/Sub and
Kafka. Nothing in `pubspec.yaml` selects one yet -- the database is the only
broker chosen from configuration. The
four that talk to a hosted service are verified in CI against the real thing --
ElasticMQ, RabbitMQ's own image, Google's emulator and Apache Kafka -- rather
than against a fake, which is how nine bugs were found that every unit test
had passed.

Each is written around what its service actually offers rather than over it.
SQS and Pub/Sub refuse `pending` instead of returning an empty list, because an
empty list reads as "there is nothing" when the truth is "I cannot see". Kafka
is a log, so it has no dead letters, no priority and no out-of-order retry, and
`lag` gives the honest version of a backlog: a distance, not a list.

---

## 🗂️ File storage

`DV.FileStorage` runs on a swappable adapter, defaulting to process-local
memory. `S3FileStorageAdapter` covers AWS S3 and S3-compatible stores
(Cloudflare R2, MinIO), signing each request with SigV4:

```dart
DV.FileStorage.configure(S3FileStorageAdapter(
  bucket: 'assets',
  region: 'us-east-1',
  credentials: DVAwsCredentials(
    accessKeyId: env.awsKeyId,
    secretAccessKey: env.awsSecret,
  ),
  endpoint: Uri.https('minio.internal:9000'),   // optional; R2/MinIO
));

await DV.FileStorage.put('avatar.png', bytes, contentType: 'image/png');
final keys = await DV.FileStorage.list(prefix: 'avatars/');
```

Path-style addressing (`{endpoint}/{bucket}/{key}`) is the default because R2
and MinIO require it; pass `usePathStyle: false` for virtual-hosted AWS
buckets. A missing object reports `DVFileStorageException.isNotFound` rather
than a generic failure, and deleting an object that is already gone succeeds.

`AzureBlobFileStorageAdapter` and `GcsFileStorageAdapter` cover Azure Blob
Storage and Google Cloud Storage. CI runs them against Azurite and
fake-gcs-server, the emulators for each.

### Files on the device

`DV.Platform.fileStorage` is `DV.FileStorage` on the device's own disk: the
same calls, bound to the local adapter whatever `DV.FileStorage` is configured
with. App files need no permission anywhere; `.cache` is the same calls in the
cache directory; `pick()` and `pickDirectory()` open the platform's pickers.

```dart
await DV.Platform.fileStorage.put('drafts/note.txt', bytes);
final List<DVPickedFile> picked = await DV.Platform.fileStorage.pick(type: 'image');
```

| Target | App files | Picked files |
|---|---|---|
| Android | `<filesDir>/dartvel-files` | system picker (a private copy) |
| iOS | `Documents` in the container | not bound yet |
| macOS | `~/Library/Application Support/<app>` | open and folder panels |
| Windows | `%LOCALAPPDATA%\<app>\Files` | open and folder dialogs |
| Linux, embedded Linux | `$XDG_DATA_HOME/<app>` | GTK choosers |
| Web | origin private file system | file input; folders via `showDirectoryPicker` (Chromium) or a read-only folder input |

Wider access is declared once and written per platform at build time:

```yaml
dartvel:
  fileStorage:
    access: [photos, documents]   # also: media, allFiles
    reason: Attach photos and receipts to your orders.
    shareAppFiles: true
```

Android gets the media permissions per API level (and
`MANAGE_EXTERNAL_STORAGE` for `allFiles`), iOS and macOS the Info.plist usage
description, file-sharing and open-in-place keys, macOS the sandbox
entitlements. `requestAccess(.photos)` asks at run time and throws
`DVFileAccessDenied` on a refusal. `DV.Platform.files` is deprecated: it is the
same directory on Android and the web, and `fileStorage` works everywhere.

---

## 🔔 Push notifications

Declare the targets once in `pubspec.yaml`. Nothing goes in `android/` or in a
service worker by hand: the build writes both.

```yaml
dartvel:
  push:
    web:
      vapidPublicKey: BNc...          # `dartvel push vapid-keys` prints a pair
    android:
      fcm:                            # the Firebase console's four values
        projectId: my-project
        appId: "1:1234567890:android:abc123"
        apiKey: AIza...
        senderId: "1234567890"
```

**Sending.** The service-account key file from the Firebase console is the
`FCM_SERVICE_ACCOUNT_JSON` secret (the JSON, or its base64); the VAPID private
key and contact are `VAPID_PRIVATE_KEY` and `VAPID_SUBJECT`. Neither belongs in
`pubspec.yaml`, and the parser refuses one that is there.

```dart
DV.Notifications.register(FirebasePushProvider.fromSecrets());
DV.Notifications.register(WebPushProvider.fromSecrets());
```

`fromSecrets()` signs the service-account JWT and exchanges it for access
tokens itself (cached until a minute before they expire, one retry after a
401), and the key is redacted from logs and is in no error message. Beyond
`send`, `FirebasePushProvider` has `sendTopic(topic, message)` and
`sendData(token, data)`, and FCM's error codes arrive on
`DVPushProviderException`: `isUnregisteredToken` means drop the token,
`isRetryable` means try again later. Passing your own `accessToken:` supplier
still works.

**Receiving.** One API on Android and the web:

```dart
final String? token = await PushNotifications.getToken();  // FCM token, or a browser subscription
await PushNotifications.requestPermission();               // from a tap, never at launch
PushNotifications.onMessage.listen((PushNotification note) { ... });
PushNotifications.onMessageOpenedApp.listen((PushNotification note) { ... });
```

Hand the token to your server; it is what `DVNotificationRoutes.pushTokens`
(Android) or `.webPushSubscriptions` (web) take. Starting push asks for no
permission. On Android the build writes the Firebase service, the JNI bridge,
the manifest entry, the Gradle dependency and the string resources Firebase
reads (no `google-services.json`, no plugin), and declares
`POST_NOTIFICATIONS`. On the web the one generated service worker, shared by
`web` and `web-server`, gets `push` and `notificationclick` handlers. FCM needs
Google Play services, so Fire OS and Horizon OS builds leave it out; Web Push
has no topics, and `subscribeToTopic` there says so.

Verified: the request and error shapes against Google's reference, the
generated Java compiled against `firebase-messaging` 26.0.0, the service worker
run under node, and a release APK built with all of it. **Web Push was run for
real**: in Chrome 155 against Chrome's own push service, a web build's
`PushNotifications.getToken()` returned a real subscription, `WebPushProvider`
sent it an encrypted, VAPID-signed message that the service accepted (201), the
message arrived on `PushNotifications.onMessage`, and with every window closed
the worker showed the notification itself. That run also found that nothing
registered the service worker on a first visit under Flutter 3.47 (its
bootstrap only updates a registration that exists), so `dartvel build` now
registers it. Not verified: a token from a real Android device or a message
delivered by FCM (no Firebase project or device was available), a notification
click in a browser, and push in Firefox or Safari.

---

## ⏱️ Timers that ring

A cooking timer, a break, a parking meter: `DV.Timers` runs several named
countdowns at once, keeps them across a reload or a restart, and rings each
with a chime and a notification. Turn it on with `dartvel.timers: true`.

```dart
await DV.Timers.start('Boil the eggs', const Duration(minutes: 15), id: 'eggs'); // from the tap
for (final DVTimer timer in DV.Timers.watch(context)) DVTimerCountdown(timer).fontSize(40);  // 14:05
await DV.Timers.snooze('eggs', const Duration(minutes: 5));
await DV.Timers.dismiss('eggs');
```

On the web the service worker gives the notification +1 min and +5 min buttons
and it rings while a tab or window is open, in the background too; a closed
browser cannot ring, and `DV.Timers.reach` says so for the app to tell the
person. On Android the build writes a broadcast receiver that rings from a
system alarm with the app closed and the screen off. `DVTimerCountdown` tells a
screen reader "Boil the eggs, 15 minutes left" once a minute, not every second.

---

## 🪲 Crash symbols

A release build is obfuscated, so its stacks are unreadable until they are read
with that build's symbols. For an Android release, `dartvel build android`
gathers them into `build/symbols/<release>/` (R8's `mapping.txt`, Flutter's
`--split-debug-info` files with their build ids, and Gradle's native symbols
when asked), keeping only what this build wrote:

```yaml
dartvel:
  crashes:
    sink: dartvel
    symbols:
      url: https://api.example.com   # https, or http to this machine
      upload: true                   # optional: upload at the end of a release build
```

```sh
export DARTVEL_SYMBOLS_TOKEN=...     # the same secret the backend runs with
dartvel symbols upload               # or: dartvel build android --upload-symbols
```

The backend serves the upload when `sink: dartvel` is declared and the token
secret is set (with none, the route answers 404 to everyone), checks each file
against its hash, and completes a release only when its manifest and every file
it lists have arrived. The crash endpoint then reads each report with its own
release's symbols: Java and Kotlin frames through the mapping, Dart frames
through the `.symbols` file whose build id the stack names. A bug keeps its
group across releases because the group id comes from the original names. A
report whose release has no symbols says `symbolicated: false`.

A Java or Kotlin crash is recorded by a handler the build installs before the
Flutter engine starts, into the same store Dart sends from at the next launch.
Not built: the native signal handler, iOS dSYMs, web source maps, and reading
native frames (the native symbols are stored, not yet used).

---

## ✉️ SMTP

`SmtpMailProvider` speaks SMTP over a raw socket, so it works against any mail
server rather than a vendor API:

```dart
DV.Notifications.mail.useProvider(SmtpMailProvider(
  host: 'smtp.example.com',
  username: env.smtpUser,
  password: env.smtpPassword,
));
```

STARTTLS is issued automatically when the server advertises it and the
connection is not already secure, and capabilities are re-read afterwards
because servers commonly advertise `AUTH` only once the channel is encrypted.
`AUTH PLAIN` is preferred over `AUTH LOGIN`; a server offering neither fails
loudly. A `4xx` reply is reported as `DVSmtpException.isTransient` so callers
can retry rather than treating it as permanent.

Raw TCP is unavailable in browsers, so on web the connection throws
`UnsupportedError` naming the HTTP providers instead. The import is
conditional, verified by a passing `flutter build web` and Wasm dry run.

---

## 💬 SMS

`TwilioSmsProvider` fills the `sms` notification channel:

```dart
DV.Notifications.register(TwilioSmsProvider(
  accountSid: env.twilioAccountSid,
  authToken: env.twilioAuthToken,
  fromNumber: '+15550000000',        // or messagingServiceSid: 'MG…'
));
```

Exactly one of `fromNumber` or `messagingServiceSid` is required, checked at
construction rather than failing on the first send. SMS has no subject line, so
a non-empty `title` becomes the first line of the body rather than being
dropped. Twilio's error code and message are surfaced on
`DVPushProviderException`.

---

**APNS and Web Push are both implemented.**

APNS needed HTTP/2, which `package:http` does not speak. On native it is
`dart:io`'s `HttpClient`, which is HTTP/1.1 only. Rather than narrow the
feature, Dartvel ships a native HTTP/2 client, and `ApnsPushProvider` pins
itself to HTTP/2 so it can never silently downgrade to an endpoint Apple does
not run. See [`docs/http-transport.md`](docs/http-transport.md).

Web Push is `WebPushProvider`: RFC 8291 `aes128gcm` payload encryption and
RFC 8292 VAPID signing, both required rather than optional. The push service is
untrusted infrastructure that never sees the plaintext, and it refuses an
anonymous POST because anyone who learned the endpoint could otherwise send to
it. P-256 ECDH, HKDF and AES-GCM come from `pointycastle`, which this project
already depends on. The earlier note that no bundled library provided them was
looking only at `crypto`.

---

## 🔎 Full-text search

`DVSqliteSearchProvider` indexes records with SQLite's FTS5 extension, so
matching is word-based and results are ranked by relevance:

```dart
final search = DVSqliteSearchProvider<User, UserFacets>(
  database: db,
  records: users,
  document: (user) => '${user.name} ${user.bio}',
  facetMatcher: (user, facets) =>
      facets?.role == null || facets!.role!.contains(user.role),
);
final page = await search.query('ada lovel');   // prefix-matches the last term
```

Unlike `DVInMemorySearchProvider`, which scans for substrings, this matches
whole words (`lovelace` no longer hits `Unlovelaced`) and orders by BM25.
Raw user input is quoted term by term, so FTS5 operators someone types
(`AND`, `*`, `:`, quotes) are searched for literally instead of executing as
query syntax or raising an error.

FTS5 does the matching; models stay in Dart and facets are applied afterwards,
so ranked ids are read in full before paging. That suits datasets that fit in
memory rather than very large corpora.

For hosted search, `MeilisearchProvider` and `AlgoliaSearchProvider` speak the
same `DVSearchProvider` contract over the shared HTTP transport:

```dart
final search = MeilisearchProvider<Product, ProductFacets>(
  baseUrl: Uri.https('search.example.com'),
  apiKey: env.meilisearchKey,
  indexName: 'products',
  fromJson: (hit) => Product.fromJson(hit),
  facetFilter: (facets) => <String>[
    if (facets?.category case final c?) for (final v in c) 'category = "$v"',
  ],
);
```

Dartvel pages are 1-based; Algolia counts from zero, so the page number is
translated in both directions and callers always see the page they asked for.
A rejected query or an unreadable response throws
`DVSearchProviderException` rather than returning an empty page.

`OpenSearchProvider` covers OpenSearch and Elasticsearch, which share this
query API. It translates the three things they do differently so callers still
see one contract: paging is offset-based (`from`/`size`) rather than page
numbers, hits arrive nested under `hits.hits[]._source`, and the total is an
object on 7.x but a bare integer on 6.x. It authenticates with HTTP Basic when
given credentials, an `ApiKey` header when given a key, and neither for an open
cluster.

`DVPostgresSearchProvider` uses PostgreSQL's own full-text engine over a
table you name, so the index lives in the database and cannot go stale
relative to its rows.

---

## 🤖 AI Providers

`DV.AI` is provider-backed. Configure an adapter once, then use the same typed
surface everywhere:

```dart
DV.AI.configure(AnthropicDVAIAdapter(apiKey: DV.Secrets.get('ANTHROPIC_API_KEY')));

final answer = await DV.AI.chat('Summarize this ledger');
final structured = await DV.AI.structuredOutput(
  'Extract the totals',
  const <String, DVJsonValue>{'type': DVJsonString('object')},
);
```

Shipped adapters and what each service actually serves:

| Adapter | Chat | Embeddings | Structured output | Transcription |
| :--- | :---: | :---: | :---: | :---: |
| `AnthropicDVAIAdapter` | ✅ | ❌ | ✅ | ❌ |
| `OpenAIDVAIAdapter` | ✅ | ✅ | ✅ | ✅ |
| `GeminiDVAIAdapter` | ✅ | ✅ | ✅ | ✅ |
| `OpenRouterDVAIAdapter` | ✅ | ❌ | ✅ | ❌ |
| `OllamaDVAIAdapter` | ✅ | ✅ | ✅ | ❌ |
| `LocalDVAIAdapter` | ✅ | ✅ | ✅ | ✅ |

❌ means the provider has no such endpoint: the call throws `UnsupportedError`
naming the capability rather than returning an empty result. Provider rejections
and payloads Dartvel cannot parse throw `DVAIProviderException` carrying the
status code and response body.

Every adapter takes a `send` transport, so tests drive the exact wire format
without network access:

```dart
final adapter = OpenAIDVAIAdapter(
  apiKey: 'test',
  send: (request) async =>
      const DVAIHttpResponse(statusCode: 200, body: '{"choices":[...]}'),
);
```

`LocalDVAIAdapter` stays the deterministic development/test adapter and is what
`DV.Test.fakeAI()` installs.

### Reasoning and extra request fields

Many models think before they answer, and you pay for every thinking token.
For plain text work (translation, rewording, short replies) that is often most
of the bill: on `deepseek/deepseek-v4.1-flash` through OpenRouter, default
reasoning used 2,537 of 2,765 output tokens for one translation, and turning it
off made the same call 6 to 10 times cheaper with the same quality. Set
`reasoning` on the adapter, and override it on one call when that call needs
more thought:

```dart
final translator = OpenRouterDVAIAdapter(
  apiKey: DV.Secrets.get('OPENROUTER_API_KEY'),
  model: 'deepseek/deepseek-v4.1-flash',
  reasoning: const DVAIReasoning.off(),
);

await translator.chat('Translate to Pidgin: $paragraph'); // no reasoning
await translator.chat(
  'Check this contract clause: $clause',
  reasoning: const DVAIReasoning.effort(DVAIReasoningEffort.high),
);
```

`DVAIReasoning.off()`, `.effort(DVAIReasoningEffort.low | medium | high)` and
`.maxTokens(n)` map to each provider's own field. With no setting (the
default), nothing is sent and the model's own default applies, so existing
apps behave as before.

| Adapter | `off()` | `effort(level)` | `maxTokens(n)` |
| :--- | :--- | :--- | :--- |
| `OpenRouterDVAIAdapter` | `reasoning: {enabled: false}` | `reasoning: {effort: level}` | `reasoning: {max_tokens: n}` |
| `OpenAIDVAIAdapter` | `reasoning_effort: "none"` | `reasoning_effort: level` | not sent (OpenAI has no budget field) |
| `AnthropicDVAIAdapter` | `thinking: {type: "disabled"}` | `output_config: {effort: level}` | `thinking: {type: "enabled", budget_tokens: n}` |
| `GeminiDVAIAdapter` | `thinkingConfig: {thinkingBudget: 0}` | `thinkingConfig: {thinkingLevel: LEVEL}` | `thinkingConfig: {thinkingBudget: n}` |
| `OllamaDVAIAdapter` | `think: false` | `think: level` | not sent (Ollama has no budget field) |
| `LocalDVAIAdapter` | ignored | ignored | ignored |

Models differ in what they accept, and a model that refuses a value answers
with an error, which surfaces as `DVAIProviderException`, never a silent
fallback. Known cases: OpenAI accepts `"none"` only on models that can run
without reasoning; Claude models with always-on adaptive thinking (Opus 5.5
and later) refuse `thinking: disabled`, so use `effort(low)` there, and
`budget_tokens` belongs to older extended-thinking models; Gemini 2.5 takes a
budget, Gemini 3 and later take a level, and 2.5 Pro cannot turn thinking off;
on Ollama only some models (gpt-oss) take a level, the rest take on or off.

For a provider field Dartvel does not model yet, pass `extraBody`, a typed
`DVJsonObject`, on the adapter or on one call:

```dart
await translator.chat(
  prompt,
  extraBody: const <String, DVJsonValue>{
    'provider': DVJsonMap(<String, DVJsonValue>{'sort': DVJsonString('price')}),
  },
);
```

`extraBody` only fills in: it never replaces a field the adapter sets itself
(`model`, `messages`, the token limit, `tools`, the structured-output format,
the typed reasoning field), and inside an object the adapter builds, such as
Gemini's `generationConfig`, it adds keys beside the adapter's own. A call's
`extraBody` wins over the adapter's for the same key. `DVAIAgentRequest` takes
`reasoning` and `extraBody` too, and they apply to every model turn of the
run. `DV.AI.chat` and `DV.AI.structuredOutput` pass both to the configured
adapter; an adapter that is not one of the HTTP adapters above ignores them.

### Agents and tool calling

Register a tool with a description and JSON Schema, and the model decides when
to call it:

```dart
DV.AI.registerTool(
  'getWeather',
  (input) => DVJsonString('sunny in ${(input['city']! as DVJsonString).value}'),
  description: 'Look up the current weather for a city.',
  parameters: const <String, DVJsonValue>{
    'type': DVJsonString('object'),
    'properties': DVJsonMap(<String, DVJsonValue>{
      'city': DVJsonMap(<String, DVJsonValue>{'type': DVJsonString('string')}),
    }),
    'required': DVJsonList(<DVJsonValue>[DVJsonString('city')]),
  },
);

final result = await DV.AI.runAgent(
  const DVAIAgentRequest(
    goal: 'What is the weather in Paris?',
    tools: <String>['getWeather'],
  ),
);
result.usedTools; // ['getWeather']: only tools the model actually called
```

`AnthropicDVAIAdapter` drives the Messages API `tool_use`/`tool_result` loop and
`OpenAIDVAIAdapter` (with `OpenRouterDVAIAdapter`) drives `tool_calls`. The
model selects tools and decides when to stop. `GeminiDVAIAdapter` and
`OllamaDVAIAdapter` use the prompt-based fallback: allowed tools run up front
and their results go into the prompt. The fallback is also used when a request
names no registered tool.

A tool that throws is reported back to the model as an error result so it can
recover, and is left out of `usedTools`. A loop that never settles fails with
`DVAIProviderException` after `maxAgentIterations` (8) model turns rather than
spinning.

---

## 📱 Platform: Expo-style native APIs

Hardware and OS APIs sit behind one static interface:

```dart
final photoBytes = await DV.Platform.camera.takePhoto();
final coordinates = await DV.Platform.location.getCoordinates();
await DV.Platform.haptics.impact();
```

Each call goes to a binding registered through `dart:ffi` or jnigen. On a target
with no binding for a call, the call throws a "not registered" error. How many
calls each target binds varies a lot, and `dart tool/binding_coverage.dart`
counts them. Android permissions are declared under `dartvel.android.permissions` in
`pubspec.yaml`.

File types are declared once, under `dartvel.fileAssociations` (or the same field
of a Dart config class), and `dartvel build` registers them on every target that
can be opened with a file: intent filters on Android, document types on iOS and
macOS, `file_handlers` for an installed web app, a desktop entry on Linux and
Sony eLinux, a registry script on Windows and app controls on Tizen. The files
arrive on `DV.Platform.associations.opened` the same way everywhere, and
`DV.Platform.associations.pick()` is the fallback where nothing can open the app:

```yaml
dartvel:
  fileAssociations:
    - mimeType: application/x-shop-order
      extensions: [order]
      description: Shop order
```

```dart
DV.Platform.associations.opened.listen((DVOpenedFile file) async {
  final List<int> bytes = await file.read();
});
```

Verified on Linux (a file opened with `gio open` reaches the built app, and
files opened while it runs reach the same instance) and on the web (manifest
handlers, and a `launchQueue` file with its bytes, in headless Chrome). Android,
iOS, macOS and Windows are generated and unit-tested but not yet run on a
device; an installed PWA's OS launch has not been exercised; Tizen delivery is
not wired, so use the picker there. Desktop registration takes effect once the
generated files are installed, and no MSIX is produced.

Repeat `dartvel build web` and `web-server` runs reuse Flutter's web build,
each route's capture and the backend compile while their inputs are
unchanged (`.dartvel/cache`, `--no-cache` to bypass). The steps that run
overlap: the backend compile beside Flutter's, and a semantics read that
boots the app once per browser window and moves it between routes (35
routes: 387 s before, 24 s now). A rebuild after an edit re-reads only the
routes whose code changed (sigmadev.digital, one-line edit: 23.1 min before,
13.1 min now; cold 27.6 to 21.7 min), and every build ends with a table of
where its time went. Measured build times are in
[docs/web-performance.md](docs/web-performance.md#build-time-after-01324);
see the CLI README.

**How this compares to Expo.** People looking for "Expo for Flutter" usually
want some of these:

| What Expo gives you | Dartvel today |
| :--- | :--- |
| An SDK of native modules: camera, location, notifications, SQLite, secure store, auth sessions | `DV.Platform.*` bindings, plus framework services you configure in `pubspec.yaml` and code. Nothing is copied into your project to maintain |
| Server code: Expo Router API routes and server functions, hosted on EAS Hosting | `@DVBackendFunction` with a generated typed client, data models, auth and queues, served by the one binary `dartvel build web-server` makes. You host it; Cloud hosting is designed, not built |
| Over-the-air updates | `dartvel updates` over Shorebird, with `DV.Updates` bound over FFI and an optional self-hosted patch source. Proven on Android; see [Over-the-air updates](#-over-the-air-updates) |
| Development builds & Preview | `--profile development` builds for your project, plus **Dartvel Preview** (the Expo Go equivalent for every platform) to run any project without compiling it first. See [Development builds and Dartvel Preview](#-development-builds-and-dartvel-preview) |
| Cloud builds, credentials and store submission (EAS) | The CLI for [Dartvel Cloud](#-dartvel-cloud) is built and the hosted service has not launched. Locally, `dartvel deploy --store` hands the upload for Play, the App Store, TestFlight or Firebase to that store's own tool |

### Drag and drop

A window (`DV.Platform.dragDrop`) or one widget (`.dropTarget(...)`) takes
files, links and text dropped from another application, and
`.draggable(...)` carries them to a drop target in the app, or out of a
browser page. Browser drops and drag-out are verified; the Android and
iOS bridges are generated by `dartvel build` and have not been run on a
device. See [the Flutter package](packages/dartvel_flutter/README.md#drag-and-drop)
for the API, the accessibility rules and what is verified where.


---

## 🔗 Links

`DVNavLink` is a link, not a tap handler. That distinction earned itself: the
dartvel.dev header was hand-rolled twice and shipped dead once, because
`onTap: () => DV.Navigation.to(target)` compiles, runs and navigates nowhere:
it builds the callback and never calls it.

```dart
DVNavLink(
  to: DVRoutes.docs,
  child: const DVText('Documentation'),
)
```

A Flutter app is a canvas, so almost nothing a link normally does exists
unless the link does it. Each of these works the same on every platform,
rather than only where the system happens to provide it:

| | |
| :--- | :--- |
| **Navigates** | with its padding as part of the hit area, so a click that looks on-target does not miss |
| **Announces itself** | as a link carrying its destination, not as tappable text |
| **Takes keyboard focus** | and answers Enter, with a focus node you can supply |
| **Middle and modifier click** | open the destination beside this page instead of replacing it |
| **Preloads** | Dartvel pages are deferred, so a hover fetches the bundle the click is about to need: the same work, a few hundred milliseconds earlier |
| **Previews** | a card of the destination on a resting pointer, and on a long press where there is no pointer |

Link previews are the part iOS gives to Safari and nothing gives to anyone
else. Dartvel built the router, so it can build the destination. That is why
this works on a phone, a television and the web alike.

```dart
DVNavLink(
  to: DVRoutes.report,
  preload: DVLinkPreload.immediate,  // none | hover | immediate
  preview: DVLinkPreview.none,       // none | auto
  child: const DVText('Annual report'),
)
```

The preview is a picture of a destination, not the destination: it ignores
pointers, so a stray tap inside cannot activate whatever it is showing.
Preloading is an optimisation, so a failure is reported and swallowed rather
than stopping the tap that follows.

---

### Upgrading the CLI

Run `dartvel upgrade` from the packaged binary to install the latest release
for your host. It verifies SHA-256, installs the command on PATH and removes
stale copies. Framework transaction compensations restore the previous binary
and PATH configuration if a step fails. Open a new terminal to refresh PATH.
Windows deletes locked rename-aside binaries on a later CLI invocation.

`dartvel update` uses the same flow, with `--check` and `--force`.
`dartvel upgrade --plan` reports project changes without writing them.
`dartvel upgrade --project` moves the Dartvel packages in `pubspec.yaml` (and
in modules whose source is a folder of the project) to the CLI's release and
resolves them; the rest of the plan is still applied by hand. It also moves the project off
Flutter's deprecated `flutter/material` and `flutter/cupertino` libraries onto
`material_ui` and `cupertino_ui`, with Flutter's own
`dart fix --apply --code=migrate_design_widgets`. For a pub
installation, use `dart pub global activate dartvel_cli`. See
[CLI upgrade](docs/cli-upgrade.md).

### Versions

From 3.47.0 a Dartvel version is `<Flutter major>.<Flutter minor>.<Dartvel
release>`: 3.50.x is built on Flutter 3.50 (3.47.x was on Flutter 3.47), and the last number counts
Dartvel's own releases on it. Every published package and the CLI carry the
same version. The release before 3.47.0 was 0.13.51, and a caret does not
cross that line (`^0.13.51` stops below 0.14.0), so an existing project moves
with:

```bash
npm install -g dartvel_dev@latest   # or: dartvel update, brew upgrade dartvel_dev
dartvel upgrade --project
```

Prebuilt authentication pages and generated data-model forms share keyboard, pending-save and theme behavior. See [auth and form UX](docs/auth-forms-ux.md) for branding options, the custom panel slot, and current server-rendering limitations.

Application entry is `void main() => DV.run();`, importing the generated client.
Pure Dartvel apps use the generated themed root and `pages/index.dart`. Startup
functions use `@DVBoot()` and may call the app's generated functions and data models; `@DVAppRoot()` is optional for an existing Flutter host.
Backend function callers pass typed arguments and receive generated data models;
serialization belongs to generation. Page and backend middleware is the
annotation's `middleware: [...]` field. Your own middleware is a private function
marked `@DVMiddleware.define('role')` under `lib/backend/middleware/`, named on a
function with `DVMiddlewares.use('role', args: ['admin'])`; it can refuse before the
function runs and change the response after it. `dartvel.middleware.global` and
`dartvel.middleware.groups` in `pubspec.yaml` set what runs first and name reusable
lists, and `DVMiddlewares.without(...)` takes one off a route (the Middleware section
of `NEW_SPEC.md` has the rules).
