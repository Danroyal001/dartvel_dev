## Unreleased
- `DVImageVariants.copies` and `dvImageVariantOf`; the SSR-first layout writes a picture the app draws differently in a dark scheme as `<picture>` with a dark `<source>`, and a picture drawn from a variant with `srcset` and `sizes`. See the root CHANGELOG.md.
- `DVAIReasoning` (`.off()`, `.effort(DVAIReasoningEffort)`, `.maxTokens(n)`) and `extraBody` on every HTTP AI adapter and per call (`chat`, `structuredOutput`, `DVAIAgentRequest`), mapped to each provider's own reasoning field. Default unchanged: nothing is sent unless set. See the README's "Reasoning and extra request fields".

## 3.50.14 — 2026-12-30
- `DVImageVariants.media`, `.srcset` and `.served`, `dvMediaImageKey`, `DVImageVariantRequest.mediaKey`, `DVDocumentBlock.image(sizes:)` and `toHtml(variants:)`, `DVStudioMediaLibrary.publicReader`, `DVStudioApi.publicMediaBytes`, `@DVModel.sortOrder()` and `DVStudioFieldSpec.sortOrder`. See the root CHANGELOG.md.

- `DVStudioClaim` and `DVAdminServer.announceSetupCode()`: the one-time setup code that claims Studio on a fresh deployment, and the `<mount>/setup` claim routes. See the root CHANGELOG.

- `dvAlignCaptureData`, `DVRoutePage.saying`, `dvCaptureSampleValues`, `DVPageData.rows` and `dvFitPageRows`: a captured page says each request's own values, a list one row an item. See the root CHANGELOG.md.
- `dvMarkCaptureData`, `dvKeepConfirmedData`, `dvCaptureDataAttribute` and `DVRoutePage.confirmed`: runs a capture drew from capture answers are served only where the request's page data says them. See the root CHANGELOG.md.
- `DVSmsCode`, `DVSmsCodeConfig` and `DVNotificationMessage.oneTimeCode`: a texted code ends with `@<host> #<code>` for the site or tenant. `dvDocumentField(smsCode: true)` writes the WebOTP field. See the root CHANGELOG.md.
- `dvParseRedirects` and `DVConfiguredRedirect.toJson`: `dartvel.redirects` has one parser and one type. See the root CHANGELOG.md.

## 3.50.13 — 2026-12-28

- **Studio: a Redirects screen, answered with no rebuild.** `<mount>/redirects` lists the redirects kept in the application's database and the ones from `dartvel.redirects` (read-only, "from the project's settings"); each stored one has its own address, `<mount>/redirects/<old address>`, with its form. Plain words: Old address, New address, Kind (Moved for good 301, Moved for now 302, Gone 410, and the form-keeping 307/308), a note, visit counts and who added it; a confirmation names where visitors go once one is removed; "Where does an address end up?" follows it through every redirect; CSV import and export (`<mount>/api/redirects/export`). The web server (and `dartvel dev --release`) answers them through a cache that a Studio write clears, read again every 30 seconds for other processes, so no request reads the database; visits are counted in memory and written once per redirect every 30 seconds. A stored redirect wins over `dartvel.redirects` for the same address; the query is carried over as for every redirect; a gone address answers 410 with the app's not-found page. On save a redirect that leads back to its own address (through stored and compiled ones) is refused, as is one under Studio's mount, `/api` or `/_dartvel`; a chain longer than one hop is saved with a warning. Not yet: wildcard or pattern redirects (Webflow has them).

- The server-rendered "Show password" button works under the page's Content-Security-Policy: a hashed script element with `data-dv-reveal` instead of an inline `onclick`, which no policy hash allows. See the root CHANGELOG.md.

## 3.50.12 — 2026-12-26

- Nearly every `dartvel` command is a typed `@DVCommand` function, and `dartvel deploy --dev` / `--provider server` / `--watch` install a web-server build with an incremental rebuild per edit; builds rerun only what an edit touches and the backend hot reloads a function edit; sign-in, sign-up and account pages carry the app's own name, icon and colours, and an app with no icon gets the Dartvel logo; social sign-in in one line per provider (`DVExternalProvider.google`, GitHub, GitLab, Bitbucket, Microsoft, LinkedIn, Slack, X); mail with cc, bcc, reply-to and attachments on every provider; phone device APIs (keep awake, orientation, brightness, battery, review, calendar, compose, secure storage); `DV.Calls`, `dartvel.ads`, offline backend function calls, several billing providers, per-tenant modules and addresses; the `.dv` language; `dartvel inspect schedules`; a pinned window on Windows is placed on its display again. Full list: the repository CHANGELOG.md.

## 3.50.11 — 2026-12-24

- Text buttons take a press anywhere on their box, and a screen-sized control no longer covers the server-rendered page; Android builds declare only the permissions the code uses (`DVCameraControls.photo` for a camera box with no microphone; biometric and foreground-service permissions only when used; no DUMP or BLUETOOTH_PRIVILEGED components); "Sign in with" links work from the keyboard and screen readers; the server-rendered page keeps a header and a bottom bar fixed; a page in a full-screen layout scrolls and its scroll button clears a bottom navigation bar; the web-server no longer sends its routes manifest; page-edit builds re-read only the routes that ran the changed code. See the root CHANGELOG.md.

## 3.50.10 — 2026-12-23

- Sign in with another site's accounts (`DVExternalSignIn`, any OAuth 2.0 provider); YouTube and Vimeo play inside the page; charts (`DVBox.chart(DVChart.bars(...))`); account deletion now erases the account's sessions, Studio grants and first-run ownership, and the privacy log keeps a pseudonym; Android adaptive launcher icons and one `dartvel.icon` config for every platform (with Studio's App icon page); one real application id for every native build, never `com.example`; RECORD_AUDIO only when the app records video; `--arch` one-ABI Android builds with Gradle's build cache; lighter web-server rebuilds; fixes for a function returning the app's own data model, function-typed widget parameters and the server-rendered password eye. See the root CHANGELOG.md.

## 3.50.9 — 2026-12-22

- Modules switch on and off while the app runs (enable, disable, uninstall with data cleanup, dependencies, settings, hooks, menu and dashboard slots, Studio's Modules screen); backend functions read the raw request (signed webhooks, client address); DVCameraBox; fixes for `_guard` pages signed out, `DV.Theme.setMode`, SQL keyword field names, id+slug models, module function names and types, private declarations in function files, DVNavLink focus, a server whose database is down or absent. See the root CHANGELOG.md.

## Unreleased

- The server-rendered "Show password" button works under the page's Content-Security-Policy: a hashed script element with `data-dv-reveal` instead of an inline `onclick`, which no policy hash allows. See the root CHANGELOG.md.
## 3.50.8 — 2026-12-17

- In the SSR-first document a surface pinned over the page's links (a consent banner, bottom sheet or app bar) takes the press, so a link under it can no longer be pressed through it. See the root CHANGELOG.md.

## 3.50.7 — 2026-12-16

- Local-only data models, `@DVModel(local: true)`, and the runtime under them (`DVLocalModels`, `dvLocalModelDatabase`). See the root CHANGELOG.md.

## 3.50.6 — 2026-12-12

- Released with Dartvel 3.50.6: web builds work again (3.50.5 failed in dart2js on a 64-bit literal), plus the data layer (relations, references, pagination, validation), middleware, events, sessions (Redis), model sync across instances, hosted search indexing, signed routes, e-mail verification, password reset, auth events and the rate limiter, backend function parameter validation, background and durable functions, queue scheduling, reversible file and cache transactions, and Linux packaging channels. See the root CHANGELOG.md.

## 3.50.5 — 2026-12-10

- Released with Dartvel 3.50.5: `DV.Platform.apps.forceStop` and `closeAppReport` for a home app's Recents, sessions, database pagination and Linux packages. See the root CHANGELOG.md.

## 3.50.4 — 2026-12-10

- Released with Dartvel 3.50.4: `DV.Platform.apps.closeApp` for a home app's Recents, and extension popup fixes. See the root CHANGELOG.md.

## 3.50.3 — 2026-12-06

- Released with Dartvel 3.50.3: `dartvel.server.requestTimeoutSeconds` for long uploads. See the root CHANGELOG.md.

## 3.50.2 — 2026-12-06

- Interaction analytics never block: a booking or outbound tap is sent on the next event-loop turn by beacon, never awaited. `dartvel.billing.referencePrefix` lets several apps share one Flutterwave or Paystack merchant; `DV.Billing.refundOrder` and `DV.Billing.returnReference`. See the root CHANGELOG.md.

## 3.50.1 — 2026-12-05

- `DVInteractions` and `DVInteractionSettings`: first-party, consent-gated interaction analytics (page views with referrer and campaign, clicks, named events), cleaned on the page and again on the server, kept as daily counts with a capped raw sample; the collector at `<api>/_dartvel/analytics/collect`; the Studio Analytics screen and its JSON export. `@DVPage(analytics:)` with `DVPageAnalytics`. Attribution is held in memory until the measurement category is granted. See the root CHANGELOG.md.

## Unreleased

- `DVQuerySource.loadMany`, `dvLoadReferences`, `dvReferenceKey`, `DVBelongsTo.has/eager`, `DVHasMany.any/none`, `DVFilter.in_`, `DVQuery.asKeyCondition`, `@DVModel.embedded()`. See the root CHANGELOG.md.

- `DVBelongsTo`, `DVHasMany`, `DVRelation`, `DVRelationList`, `DVInclude`, `DVLoaded`, `DVRelationNotLoadedError`; `DVQuery.include`. See the root CHANGELOG.md.

- `DVPaginator`, `DVSimplePage`, `DVCursorPage`, `DVCursorError`; `DVQuery.paginate`, `simplePaginate`, `cursorPaginate`, `page`. See the root CHANGELOG.md.
- `dvApplyGeneratedSchema` (indexes, foreign keys, `upgradeColumnTypes`, MySQL adds columns), `DVGeneratedSchemaReport` (indexes, failedIndexes, foreignKeys, foreignKeysNotAdded, failedForeignKeys, typeMismatches, upgraded), `dvTableColumnTypes`, `dvTableIndexes`, `dvIndexName`. See the root CHANGELOG.md.

- `DVTransactional` (`transaction`, `isRetryable`) on the SQLite, PostgreSQL and MySQL adapters; `DVTransactionRunner.call(attempts:, retryIf:)`; `DVModelSync.publish` waits for the commit inside a transaction. See the root CHANGELOG.md.
- `DVQuery`, `DVWhere`, `DVRow`, `DVOrder`, the typed field classes and `DVNotFoundError`: typed model queries compiled to SQL. `DVFilter.not/inList/text/columns`, `DVSort.nullsFirst`, `DVSqlDialect`, `DVRecordTable.select/countWhere/aggregate`. See the root CHANGELOG.md.

- `dartvel.billing.referencePrefix`, `DVBillingRefunds` and `DVBillingRefund`, `DV.Billing.refundOrder`, `DV.Billing.referencePrefix`, `DV.Billing.returnReference` and `dvBillingReturnReference`, `DVBillingWebhookResult.foreign`: Paystack and Flutterwave refund through their APIs, and several applications share one merchant account. See the root CHANGELOG.md.
- `DVSitePages.parse`: `<style>`, `<script>` and `<template>` content is never page text; a line or a phrase shared by more than half the pages is chrome when compared without the per-page `id`/`class`/`style` the layout capture writes (a single word only when every page has it, so code tokens stay).

## 3.50.0 — 2026-12-05

- `DVWasmEngines` and `dvWasmAppRunsHereJs`: which engines besides Chromium a build lets run its wasm app (Safari 26.2+, Firefox 147+ by default), and the one JavaScript test every Dartvel script uses to guess the loader's pick. A web-server binary names a route's wasm modules behind the engines the build wrote into `dartvel_prefetch.json` (`wasmEngines`; Chromium only when absent, as builds before did).

## 3.47.28 — 2026-12-05

- Link-preview cards for every public route, drawn by the app in its own theme during the SSR-first capture and named in og:image with its size; `dartvel.seo.card` and `@DVPage(card:, image:)` resolve field by field like every SEO setting. See the root CHANGELOG.md.
- `GET /_dartvel/link-preview?url=` and `/_dartvel/link-preview/image?url=` are built into every `Router`: the card for a link to another site, read with SSRF checks (http(s) only, no private/loopback/link-local/multicast/metadata addresses before or after redirects, pinned connection, 3 redirects, 5 s, 512 KB, HTML only), cached a day in memory and `DV.Cache`, rate-limited per client. `dvParseLinkPreview`, `dvLinkKindOf` and `DVLinkPreviewData` are exported. The webhook address check now shares `public_address.dart` with it.

## 3.47.27 — 2026-12-04

- Released with Dartvel 3.47.27: data models with a nullable list, map or nested model field compile again; `dartvel routes` about twice as fast on widget-heavy apps. See the root CHANGELOG.md.

## 3.47.26 — 2026-12-04

- Released with Dartvel 3.47.26: data models with a list, a map or a nested model field save (they were refused by SQLite); mounted modules with pages and server code build and run. See the root CHANGELOG.md.

## 3.47.25 — 2026-12-03

- Version aligned with dartvel_core 3.47.25.

## 3.47.24 — 2026-12-01

- Version aligned with dartvel_core 3.47.24.

## 3.47.23 — 2026-11-29

- `dvServerCrashDirectoryFor`: `DARTVEL_CRASH_DIR`, else `DARTVEL_DATA_DIR/crashes`, else `.dartvel/crashes` beside the application.

## 3.47.22 — 2026-11-28

- Version aligned with the 3.47.22 release (no changes in dartvel_core).

## 3.47.21 — 2026-11-28

- `DVPageRequest.query` and `dvMatchRoute(query:)`: page data reads the query string; the page-data cache key includes it.

## 3.47.20 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.20.

## 3.47.19 — 2026-11-26

- `DVModelStorage` and `DVModel(storage:, storageKey:)` for models kept on the device; typed `defaultControls.voice` (`DVAccessibilityVoiceConfig`, the `DVVoiceLanguage` catalog) and `defaultControls.formerKey`. The hand-written `DVAccessibilitySettings` moved to dartvel_flutter as a generated device model.

## 3.47.18 — 2026-11-26

- `DARTVEL_OFF` runtime off switches (`DVOffSwitches`): `page-scroll-button`, `ssr-first`, `analytics`, `module:<id>`, `cache-warm`; `dvWithoutSsrFirst`. The rendered-page cache keys on the headers a kept page can depend on, so a kept page is shared between visitors. `dvSsrFirstThemePage` / `dvSsrFirstThemeFromPages` split the SSR-first theme per page (same result) so a build can work it out on every core.

## 3.47.17 — 2026-11-26

- `dartvel.accessibility.defaultControls` replaces `dartvel.accessibility.controls` (`DartvelConfig.accessibilityDefaultControls`, `DVAccessibilityDefaultControlsConfig`). The old key, getter and class name are read for one more release (deprecated); both keys at once is refused.
- SSR-first: a link on the fold keeps its own words and its box (the layout capture no longer loses a link clipped by the screen edge at a phone's width).

## 3.47.16 — 2026-11-26

- `dartvel.accessibility.controls` (and `DartvelConfig.accessibilityControls`): the opt-in switch for the accessibility button and panel, `DVAccessibilitySettings` (text size, high contrast, reduced motion, stored under `dartvel.accessibility`), and the SSR-first head that reads the stored settings before the first paint (no fade with reduced motion; large text or high contrast shows the reading column in the visitor's size and black and white).

## 3.47.15 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.15.

## 3.47.14 — 2026-11-26

- With SSR-first, every link's painted words are findable text in it (a link whose name is not the words it paints carried only its hidden name), a link takes only words painted over its own box, and `dvSsrFirstTheme` lays a page the build could not capture (a parameterised route's data document) out in the app's fonts, colours and column.

## 3.47.13 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.13.

## 3.47.12 — 2026-11-26

- With SSR-first, what a visitor typed on a sign-in page before the app loaded is no longer lost. The sign-in form of eatingtoday, Elena, Wahala, Tori and Cloud is built after the app's first frame, once the session check says nobody is signed in, so at the handover there was no app field to carry the text into, and the document went away with it. The handover now waits for the app's field: the document stays the page and keeps taking typing, and the text, caret and focus go over as soon as the field is there (or the app goes to another address, or 6 s pass; with nothing typed nothing waits). The app's first frame focusing its view or a node of its semantics behind the document no longer takes the keyboard from the field being typed in.
- With SSR-first, a page whose `DVPageData` document only repeats what the app's page says is laid out in the app's look. On a web-server build the data's document replaced the page the build had captured and laid out, so ChopDesk's sign-in and sign-up pages went out as a plain reading column and jumped at the handover. When every heading, paragraph and link of the document is already in the captured page, the captured page is served, under the data's title, description and structured data; a document with anything more (a job list, a record's page) is served as written.
- A form that reads the server-rendered field as it is built (the sign-in page's `dvTakeOverServerField`) no longer empties it while an SSR-first document is the page. eatingtoday's sign-in emptied the visitor's email field under their fingers, and the form built again after the session check found it taken, so the text was in neither field. The handover carries the fields and then empties each one it carried, so nothing typed is left in the page and a later form does not take it twice.
- A mouse press no longer logs `Exception: Exception` on wasm builds. The browser-click listener read the pointer's `clientX` as an integer (package:web declares it `int`); Chrome gives it as a fraction of a pixel, which dart2wasm refuses, so every press on a button (sigmadev.digital's cookie "Accept all", "To the bottom") threw out of the browser's event dispatch. Pointer and drop positions are read as numbers.

## 3.47.11 — 2026-11-26

- With SSR-first, a page's links and buttons take their clicks before the app loads at every width. On sigmadev.digital at 1366 px every click on the header links and the hero's buttons landed on the page shell's "To the bottom" button, whose box on the semantics host is the whole screen: it paints no words of its own, but everything painted lies inside its box, so it was placed above the page. A control that paints no words of its own and covers half the screen or more is no longer placed; it stays a Tab stop that shows itself when focused.
- With SSR-first, a menu link laid out below the fold of a panel that scrolls on its own no longer takes another link's words. On dartvel.dev's docs pages at 1024 and 1366 px "Privacy and erasure" (low in the side menu, nothing painted) took the footer's "Privacy", which was then drawn as a picture of text under an empty link. Text of a control with nothing painted in its box at a width is matched last at that width.
- With SSR-first, code samples drawn with SelectableText are the document's own text where they are drawn: selectable, and found by Ctrl+F there. They were drawn as pictures of text (CSS content), the document's copy hidden, on every dartvel.dev docs page.
- With SSR-first, a style one width sets and the next does not is undone at the next width. A clip at 1024 px (dartvel.dev's docs menu item at its panel's bottom edge) stayed in force at every wider width and cut the item in half.
- A painter can say the outline it fills: `DVDescribedShape.describeShape` returns a `DVShape` (SVG path data in the box's pixels, even-odd or non-zero) beside `DVDescribedPainter`'s gradients, and the SSR-first document clips the box to it (`clip-path: path(...)`). A logo drawn as a path (dartvel.dev's mark) is there from the first paint instead of appearing at the handover.
- With SSR-first, icons are never drawn as missing-glyph boxes in the first paint. An icon is a private-use character in an icon font (MaterialIcons), and with `font-display: swap` the browser drew the fallback's box until the font arrived (dartvel.dev's menu and scroll icons on a phone). A family only ever painted with icons now loads with `font-display: block`; text keeps `swap`.

## 3.47.10 — 2026-11-25

- With SSR-first, text fields can be typed in before the app takes over. Since 3.47.8 no field of the server-rendered page was placed: the box the app paints for it was drawn, but the document's own input stayed in the reading column underneath, so a tap on the box hit the painting and typing went nowhere until Flutter had loaded (sigmadev.digital's keyword density checker on a phone: 8-15 s and more). Every field is now the document's own `<input>`/`<textarea>` over its box, above everything painted, labelled by its `<label>`: a tap or click focuses it and the phone keyboard opens. An empty field has the app's font, colour and inner padding (top and bottom too for a multi-line field), the hint the app paints in it is its placeholder (gone as the visitor types), and a multi-line field holds the text the app starts it with.
- With SSR-first, a button pressed before the app loads is not dead: it shows it is busy, and once the app has taken over the press is made on the app's button of the same name. Buttons in the server-rendered page are Tab stops and take Enter and Space.
- Nothing pressed on an SSR-first page is dropped during the handover. The document kept fading for 200 ms with `pointer-events: none`, so a press then landed on nothing. It now keeps taking presses while it fades (it lies exactly over the app): a link navigates, a button queues, and any other press is made again on the app's element at that point once it has the page.

## 3.47.9 — 2026-11-25

- With SSR-first there is no white or blank frame before the page. The browser painted its own white canvas, then a half-laid-out page, before the server-rendered document: `html` is now painted in the splash colours (light and dark), the SSR-first head holds the first paint until the whole first screen is in (`<link rel="expect" blocking="render">` naming a `#dv-first-screen` marker written after the document, with the page's own URL because of `<base href="/">`), and only bundled fallback fonts are named (system fallbacks only cost font lookups before the first layout; Flutter web never draws with them). On sigmadev.digital (Fast 3G, 4x CPU) the first paint is now the whole first screen instead of a blank frame at 0.4-0.5 s.
- With SSR-first, what is pinned over the page covers its links. Every link and field was stacked above everything painted, so the hero buttons' labels showed through a consent banner pinned over them until the app took over. A pinned piece painted after the first control, and every pinned control, now sits above all controls in its own order; a pinned page background stays behind.
- Every page of a wildcard host is in a sitemap search engines take. With `dartvel.hosts`, each host's sitemap listed only its own origin, so the host above a wildcard family (`tools.example.com` over `*.tools.example.com`) listed just its own front page and each family member listed only itself: nothing pointed a crawler at the members, and sigmadev.digital's 178 tool hosts were in no sitemap anyone could find. The declared host whose mount contains a wildcard host's mount (the primary when none does) now lists every page of every label, each member keeps its own sitemap, and its robots.txt names both (sitemaps.org cross-submission). Literal hosts are unchanged.
- With SSR-first, a sentence with links looks like the app before the app takes over. The laid-out document placed each piece of such a sentence on its own: the words were drawn by the decoration layer with gaps where the links go, the document's own words were hidden, and each link sat at its own box on top, so sigmadev.digital/about showed "Our , and explain how we handle your data" with "privacy policy", "terms" and "refund policy" floating over the line, and find and a selection could not run across a link. The sentence's `<p>` is now one block at the paragraph's box, in its style and line height, with its links inline in their own colour and underline. The paint snapshot also counts a paragraph's real lines: a link in the line no longer counts as a line of its own (the about page's two 32 px lines were read as three of 21.33 px).

## 3.47.8 — 2026-11-24

- SSR-first closes its last visible gaps. New primitives that paint in Flutter and are read back by the build: `DVRadialGradient` (elliptical radial gradient sized to the box), `DVGradientPainter` / `DVDescribedPainter` (gradients over a box from a `CustomPaint`) and `DVGradientSpan` in a `DVGradientText` (gradient-filled text along its line pieces); the document draws them in CSS, the text as its own selectable text with `background-clip: text`. Text fields get their border and fill before the app starts (worked out from the `InputDecoration` and theme). Each width is also read at a taller screen, so sections sized to the screen fit any screen height (`dvh`). A closed menu's link no longer takes words painted elsewhere and becomes an invisible Tab stop; a control the layout never places shows itself when focused. Linear gradients keep their angle and stops on any box shape, radial ones their radius. On sigmadev.digital the home page's handover pixel difference fell from 8-12 % to 3-5 %, pricing from 3-6 % to 1-4 %.
- **Security:** an application with no accounts can turn its auth API off. `dartvel.auth.pages: false` removed only the account pages: whenever the server had a database, every `/api/auth/*` endpoint was still served over the provider installed for Studio, so anyone could `POST /api/auth/sign-up` and get an account and a session on an app that has no accounts. `dartvel.auth: false` now means no accounts: no account page, every `/api/auth/*` route answers 404, and the client no longer asks for a session at start. `dartvel.auth.signUp: false` closes sign-up alone (page and endpoint) for apps whose accounts are made another way. `pages: false` is unchanged, since apps with their own sign-in pages call those endpoints; an app that uses it to mean "no accounts" should switch to `auth: false`. Studio is unaffected (it signs in on its own mount). `dartvel.telegram` with `auth: false` is refused.
- `Response.json` encodes straight to UTF-8 as it walks the value, rather than building the JSON text and encoding it again: the same bytes, headers and errors, with about 6% less work for a small JSON answer (about 1,900 instructions) on dartvel_shelf. `Response.text` with UTF-8 sets its content type from one string.

## 3.47.7 — 2026-11-20

- With scripting off, the page around the server-rendered document takes its colours edge to edge, light and dark, with no browser margin. Only the 44rem reading column was painted, so a dark page showed as a strip on the browser's white page.

## 3.47.6 — 2026-11-20

- The router hands a route's answer through with two async steps fewer, parses each URL once, and times requests on one shared clock; the recent-records log buffer is a ring, so writing an access line costs about a quarter less.

- `Router.measure` takes a path without closures, a label map or a telemetry scope when neither spans nor semantic metrics are read.

- `Request(peerAddressOf: () => ...)`: the peer address read the first time `peerAddress` is asked for, once. `peerAddress` is now a getter; a request given one outright keeps it.
- Every page document records how far the reader has scrolled it (`window.__dvScrollY`, `dvTakeoverScrollScript`) until the app is in, so the page opens where the reader was.
- `Headers.decodedOnRead(decode)`: headers decoded the first time anything reads or changes them, for a server building a request from raw bytes. `Headers.forEachValue((name, value) => ...)` visits every value without the copy `multiValueMap` makes.
- A route pattern with no parameter is compared with the path rather than run as a regular expression; the router keeps each method and status's metric series between requests (`DVMetrics.generation`, raised by `reset`) and forks its measuring zone once rather than per request.
- `Response.bytes(status, bytes)` and `Response.bufferedBytes`: a body already in memory says so, and `Response.text` and `Response.json` build one, so a server sends it without listening to a stream.
- The router writes access lines one per request only up to `Router.accessLogsPerSecond` (default 100, `DARTVEL_ACCESS_LOGS_PER_SECOND`); the rest of that second is one line with their count. Answers of 500 and above and failures are always written, and `http_requests_total` still counts every request.
- A redirect whose target has its own query now keeps the request's query too: the target's parameters are defaults, a parameter the request also names takes the request's value, and the request's others follow (`dvRedirectLocation`). A tagged short link such as `/w/store: /product/store?utm_source=whatsapp` used to drop an ad's `utm_*` and `fbclid`.
- OpenTelemetry export: `DVOpenTelemetry.install(DVOpenTelemetryConfig)` sends traces, metrics and logs over OTLP/HTTP (protobuf or JSON) through `DVOtlpExporter`; `DVOpenTelemetryConfig.parse` reads `dartvel.openTelemetry` strictly and `withEnvironment` applies the standard `OTEL_*` variables. `DVSpan` gains `kind` (`DVSpanKind`), typed attributes (`setAttribute(String, Object)`), `events` (`DVSpanEvent`, an `exception` event from `recordError`), `updateName`, `startTimeUnixNano`/`endTimeUnixNano`, `statusMessage` and an attribute limit with `droppedAttributes`. `DVTracer.startSpan` takes `kind` and `attributes`; `DVTracer.trace` nests under the current span and makes its span current. `DVTraceSampler.ratio(parentBased:)`. `DVMetrics.collect()` (`DVMetricPoint`, `DVMetricKind`), `setUnit`/`unitOf`, and a Prometheus scrape that turns dots in names into underscores. `Router.measure` opens a server span per request when tracing is on (`DVObservability.requestTracing`) and records `http.server.*` metrics when OpenTelemetry exports metrics; `dvRecordHttpRoute` names it after the matched template. Database adapters (`dvTracedDatabaseCall`, `dvSanitizeSqlForTelemetry`), `DVHttp`, `DVQueues` and `DVScheduler` record spans inside a trace. `DV-TRACE-011`.
- `@DVPage(scroll: false)`: a page the shell never scrolls. Every other page scrolls when it is taller than the screen, with nothing added (see dartvel_flutter).

## 3.47.5 — 2026-11-17

- `dartvel.billing` in pubspec.yaml now configures `DV.Billing` on the server. The generator carries the block into the generated server (every role), and `DV.Billing` builds the declared provider the first time something asks for it, reading its keys through DVSecrets then: a server whose keys are not set still starts, `DV.Billing.isSetUp` is false and checkout says which variable is missing. A block the reader refuses (DV-BILLING-001) fails the build. `DV.Billing` is now in dartvel_core, so backend functions reach it through `package:dartvel_core/dv.dart`, the same object a page reaches. New on it: `providerName`, `isSetUp`, `confirmsOnReturn`, `providerNamed(name)` (a provider built from the same block with its own default keys, for that provider's webhook route), `successUrl`/`cancelUrl`, `checkoutOrder`/`orderStatus` for one-time orders, and `handleWebhook(..., provider:)`. `DVBillingProviderName.confirmsOnReturn` (false for Bachs, which fulfils on its signed webhook only) and `DVBillingProviderName.of(provider)`. Two variables change the block without a rebuild: `DARTVEL_BILLING_PROVIDER` names another official provider (its keys are read from that provider's default variables), and `DARTVEL_BILLING_SITE_URL` moves the declared return addresses to another origin, for a staging copy or a test on a spare port. A provider built from the block sends through DV.Http, over HTTPS, to its own API hosts only.
- `DVPageData.slots({...})` and `dvFillPageSlots`: request-time text in a captured page. A route whose page data answers slots is served as captured, with each `data-dv-slot` span filled from the request and escaped; the head, form fields and other text stay as built. Before, a page the web-server binary served from its build capture kept whatever date the build ran on (EatingToday's today's menu).
- Imports left unused in 3.47.4 are gone, so pub.dev's analysis shows no warnings.

## 3.47.4 — 2026-11-16

- One render path for data-backed pages: `dvRenderPage` takes the route's page entry and renders through `dvRenderRoutePage`, so a data model's page or a Studio page keeps its hreflang links, robots meta and schema type, is minified, and carries one JSON-LD block.
- `DVSessionAuthentication.ofRequest(request)`: one way to ask whether a request is signed in, used by Studio's API, the data-model API and the admin dashboard.
- The `securityHeaders` middleware starts from the framework's default headers and adds only `X-Frame-Options: DENY` and `X-XSS-Protection: 0`. It no longer sends HSTS with `includeSubDomains`.
- `dvJsonLdScript` writes every `<` as `\u003c`.
- `dvHostedSignInLocation`: where a signed-out request for a guarded page goes, at the sign-in page's public URL when the site has hosts.
- `DVSecretServiceAppKeyStore.isAvailable` is true only when the Secret Service opens a session, not whenever there is a session bus.

## 3.47.3 — 2026-11-16

- `DV.Billing` takes one-time orders: `DVOneTimeCheckout` turns an order the application priced (reference, lines in minor units, buyer email, return addresses) into the provider's hosted page, and `orderStatus` asks the provider, with `DVBillingOrderStatus.paidInFull` true only for the exact total and currency. Webhook results name the order. New providers: `DVPaystackBillingProvider` and `DVFlutterwaveBillingProvider` (`dartvel.billing.provider: paystack | flutterwave`); Bachs checks out raw amounts with an idempotency key per order.
- `@DVFunctionalWidget(initServerState:)` names a page's server state.

## 3.47.2 — 2026-11-15

- `dvAddContentSecurityPolicySources` and `dvIsContentSecurityPolicyOrigin`: add a module's origins to a page policy.
- `DVPageViews`: the page on screen, reported by the page shell, for modules that measure page views.
- `DV.Modules.publish` and `subscribe`: topics between modules that do not import each other.
- `DVModuleRpc.request`: the request a carried module operation arrived on.

## 3.47.1 — 2026-11-14

- Version aligned with dartvel_core 3.47.1.

## 3.47.0 — 2026-11-14

- The version now follows Flutter's. From this release a Dartvel version is `<Flutter major>.<Flutter minor>.<Dartvel release>`: 3.47.0 is the first release numbered on Flutter 3.47, and the last number counts Dartvel's own releases on it. The release before this one was 0.13.51. Every published package, the CLI, the npm packages and the Homebrew formula carry the same version.
- Moving from 0.13.x: a caret does not cross the line (`^0.13.51` stops below 0.14.0), so `pub upgrade` alone keeps a project on 0.13.51. Install the 3.47.0 CLI (`npm install -g dartvel_dev@latest`, `dartvel update` or `brew upgrade dartvel_dev`) and run `dartvel upgrade --project` in the project.
- `DVSessionScope` (from `dartvel.hosts` and `dartvel.auth.sessionScope`/`sessionDomain`) and `DVSessionCookie(scope:)`: a host the scope covers gets `__Secure-dv_session; Domain=<registrable domain>`, every other host keeps `__Host-`. `clearHeaders`, `carried` and `migration` clear both names and move a person from the old `__Host-` cookie without signing them out; `DVSessionAuthenticationResult.setCookies` carries them. `DVSessionScope.allowsOrigin` accepts the application's own hosts and nothing else.
- `dvRegistrableDomain` and `dvIsPublicSuffix`, over a bundled copy of the Public Suffix List (both sections; `dart tool/update_public_suffix_list.dart` refreshes it).
- `GET /auth/session` answers the signed-in `user` (id, email, name) with the session.
- `DVHosts.linkFrom(host, location)`: where a link to a route points when it is followed on a host of `dartvel.hosts`. A path without the mount when that host owns the route, the route's public URL on the owning host otherwise. `DVHostedRequest.withLinks(html, isRoute:)` applies it to the links of a page about to be served; files, fragments and full URLs are left as written.

## 0.13.51 — 2026-11-13

- `pageScroll` is now `pageScrollToTop` on `@DVFunctionalWidget`, DVClassWidget and DartvelLayout (a clearer name; 0.13.50 shipped the old one).

## 0.13.50 — 2026-11-13

- `@DVFunctionalWidget(pageScroll: true)`: the annotation takes a `pageScroll` attribute.

## 0.13.45 — 2026-11-12

- `dvReadSitemap`: a sitemap.xml read back as `DVSitemapLink`s (path, last modified, external), for the readable /sitemap page.

## 0.13.44 — 2026-11-12

- Version aligned with dartvel_core 0.13.44.

## 0.13.43 — 2026-11-12

- Version aligned with dartvel_core 0.13.43.

## 0.13.42 — 2026-11-12

- `dvInlineScriptHashes` and `dvPageContentSecurityPolicy`: a page's Content-Security-Policy from the sha256 hashes of its own inline scripts (`'inline-scripts'` source).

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

- `dartvel.hosts`: a host can only redirect (`redirect:` for every path, `redirects:` for exact paths), for a domain whose content moved elsewhere; `DVHostRedirect`, `dvHostRedirectTarget`.

## 0.13.34 — 2026-11-10

- Version aligned with dartvel_core 0.13.34.

## 0.13.33 — 2026-11-10

- Version aligned with dartvel_core 0.13.33.

## 0.13.32 — 2026-11-10

- Version aligned with dartvel_core 0.13.32.

## 0.13.31 — 2026-11-10

- `DVImage.memory(bytes, {mimeType})`: an image from bytes the app holds (an app icon, a photo just taken), kept as a `data:` URI so it serialises; `.bytes` reads it back. Empty bytes are refused.

## 0.13.30 — 2026-11-10

- Version aligned with dartvel_core 0.13.30.

## 0.13.29 — 2026-11-09

- `DVRefusal(message, {status = 422})`: a backend function throws it to refuse a request with a reason the reader can be shown; the route answers that status with `{"error": message}`. `DVBackendFunctionException` is what a generated client function throws for any answer that is not 2xx, with the status and the server's message.

## 0.13.28 — 2026-11-09

- Version aligned with dartvel_core 0.13.28.

## 0.13.27 — 2026-11-09

- Version aligned with dartvel_core 0.13.27.

## 0.13.26 — 2026-11-07

- Version aligned with dartvel_core 0.13.26.

## 0.13.25 — 2026-11-07

- Removed the first-frame picture from the framework. Since 0.13.22 a web build captured each public route in Chrome and the page showed that picture, with an invisible text layer, until the app loaded. It looked finished but did nothing when pressed, so visitors took the site for broken. Now the page shows the splash (logo, pulsing "Loading…" line, loading bar) at every window width until the real app has drawn its first frame, then the app. The build no longer captures pictures (no `dv-first-frame/` files, no picture styles or script in the page, no `firstFrames` in the server manifest), and a web-server binary built earlier renders its pages without the picture. A pubspec that still sets `dartvel.web.firstFrame` (true, false or a map) builds, with one warning that the key is ignored and can be deleted. Removed from the public API: `DVFirstFrame`, `DVFirstFrameText`, `dvFirstFrameHtml` and `DVRoutePage.firstFrames`.

## 0.13.24 — 2026-11-07

- Web splash: a small pulsing "Loading…" line under the logo, in the splash's colours for light and dark, still under reduced motion (`dartvel.splash.loadingText` sets the words, `false` removes it); Studio's splash shows it too. The splash stays until the first-frame picture has fully downloaded and decoded instead of showing a white page that paints in from the top, the head preloads the splash logo before the app, and the loading bar stays above the picture until the app has loaded.

## 0.13.23 — 2026-11-07

- Web builds are WebAssembly by default: `flutter build web --wasm`, so Chromium browsers with WasmGC run skwasm and every other browser gets the dart2js and CanvasKit app. Pages are code-split (dart2wasm deferred loading), Studio's modules stay out of the public files, and a web-server build sends `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: credentialless` so skwasm draws on a worker thread, unless the build finds something those headers would break (it says what). On a throttled phone viewport, main-thread time while scrolling fell about 3x and the first Flutter frame on 4G came about 4 s sooner. `dartvel.web.wasm: false` and `dartvel.web.crossOriginIsolated` opt out.
- Web fonts download a fraction of what they did. Every `web` and `web-server` build serves static weights from a variable font of the same design when it draws them all, drops families nothing in the app names, subsets text fonts to Latin (Yoruba, Igbo and Hausa letters included), common symbols and the characters the project's own code and content use, writes them as WOFF2 under content-hashed names (sent as immutable), and serves Roboto from the Flutter SDK's copy so the engine no longer fetches it from fonts.gstatic.com. The build prints the saving; sigmadev.digital's fonts went from 1.3 MB to 387 KB on the wire. `dartvel.web.fonts: false` turns it off; `dartvel.web.fonts.characters` keeps more.
- The service worker makes a second visit load from the phone and always applies a release. Pages ask for the app's code at `?v=<build>`: a page of a newer build than the worker's gets the network and the worker replaces itself (fresh HTML paired with the previous build's cached code is what kept a released app running its old build), an open tab of the previous build keeps its own files, and a page of the worker's build is served from the cache with no network. Precaching no longer fails the install when one file 404s, a release copies every file whose content did not change instead of downloading it again, Google's renderer and fallback fonts are kept by their versioned URL, and the page hands the worker what its first visit downloaded. The worker registers after the app's first frame, and a first visit saves at most `dartvel.pwa.precacheRoutes` pages (25 by default).

## 0.13.22 — 2026-11-07

- Before the app loads, a web page is the app's own first screen. The build captures each public route in Chrome at `dartvel.web.firstFrame.widths` (default 390, 1366, 1920), light and dark; a visitor at that width sees the picture from the first byte, with the words laid over it to select, find (Ctrl+F) and follow, and Flutter's first frame replaces it with the same pixels (under 0.1% changed in the browser test). Other widths keep the splash. `dartvel.web.firstFrame: false` turns it off.

## 0.13.21 — 2026-11-05

- Version aligned with dartvel_core 0.13.21.

## 0.13.20 — 2026-11-05

- A backend function that returns a `DVExportResult` is answered with the file (its bytes, content type and an RFC 6266 `content-disposition`) instead of failing with a 500; `DVExportResult.fromHttpResponse` and `dvContentDisposition` read and write it, and `DVHttpResponse` carries the response headers.

## 0.13.19 — 2026-11-04

- Offline-store saves and capture file names work on the web: their random ids no longer ask `Random.nextInt(1 << 32)`, which is `nextInt(0)` in JavaScript and threw on every save. A guard test fails on any such call left in package code.

## 0.13.18 — 2026-11-01

- Version aligned with dartvel_core 0.13.18.

## 0.13.17 — 2026-11-01

- SMTP over STARTTLS works: the upgrade no longer shuts the socket's read side mid-handshake, the certificate is checked against the host connected to, and a failed upgrade reports its TLS error instead of "Bad state: Already cancelled". `dvConnectSmtp` takes an optional `SecurityContext`.

## 0.13.16 — 2026-10-22

- Version aligned with dartvel_core 0.13.16.

## 0.13.15 — 2026-10-22

- `DVMediaController.play()` after the end starts again from the start, as a browser's video does. On Linux a finished video stayed on its last frame and Play did nothing. Found in Media-Bits' transport.

## 0.13.14 — 2026-10-22

- `dvAndroidDragDropClass` and `dvIosDragDropClass`: the generated drag and drop bridges' class names, shared by the build and the runtime.

## 0.13.13 — 2026-10-21

- `package:dartvel_core/config.dart`: `DartvelConfig` (Dart form of the `dartvel:` section) and `DVFileAssociation` with one parser and validation for YAML and Dart.
- `DV-WINDOW-016` (warning): `takesFocus: false` not honoured on this target.
- Internal Android media bridge names shared by build generation and JNI runtime. Shared controller contracts retained.

## 0.13.12 — 2026-10-21

- `DVAppShortcut` and `DVAppShortcutsConfig`: the `dartvel.appShortcuts` list as typed configuration, validated the same way in pubspec and in a Dart config class.
- Android media bridge contracts and the native media event decoder shared by Android and Apple targets.


## 0.13.11 — 2026-10-21

- Version aligned with dartvel_core 0.13.11.


## 0.13.10 — 2026-10-21

- Cameras: `DVCameraDevice` and `DVCameraBackend.devices()`; `DVCameraController(device:)` opens a chosen camera. `DVCameraLens.screen` shares the display through the camera calls and asks for the `screen` permission; `switchLens` never lands on it. A controller already open does not reopen its device when a second box shows it.
- `DVMediaController(loop: true)` starts again from the beginning at the end; `attachedBackend` lets a second box draw the player another box attached.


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

- `generatePublicPages` renamed to `generatePages`; model pages can be private through the `view` policy.

## 0.13.1 — 2026-10-15

- `dartvel.hosts`: `DVHosts`, `DVHostEntry` and `DVHostMatch` parse and validate the hosts, match a request's host (exact before a single leftmost-label wildcard) and give each route's public URL (`publicUrl`, longest mount wins). `dvHostedRequest`, `dvHostSiteFileFor` and `dvEffectiveHost` are the decisions the web-server binary and `dartvel dev --release` share; `DVRoutePage.at` takes the origin a page renders on.

## 0.13.0 — 2026-10-15

- `DV.run(args)` entry and boot sequence; middleware annotation fields.
- Inbound host routing (`DVHostRouting`) with per-host SEO and cache keys; minifier fix.

## 0.12.2 — 2026-10-14

- Fix: `DVSitePages.load()` reads the route manifest from a web-server binary's pack; it saw no pages in every deployed binary.
- `dvDocumentField`: a labelled input for a server-rendered document, with the password eye (`aria-pressed`, "Show password"). Studio's sign-in and setup documents carry their fields.
- **Security:** `GET /metrics` answers loopback and private networks, and callers sending `Authorization: Bearer <DARTVEL_METRICS_TOKEN>`; anyone else gets a 404.

## 0.12.1 — 2026-10-14

- Released alongside dartvel_cli 0.12.1 (model field defaults survive reads and migrations); no changes in this package.

## 0.12.0

- **Breaking (paid runtimes):** the XR runtime (`xr/`: `DVXRRuntime`, `DVSpatialSession`, `DVSpatialCapability`, `DVXRConfig` and the rest), `DVTelegramStarsAdapter` and `DVTelegramConfig` moved to the private `dartvel_runtimes_pro` package and need a paid plan from the next release. `DVStoreAdapter` and `DVStoreInvoiceIssuer` are how a package supplies an invoice-writing store. 0.11.5 and earlier remain MIT.

## 0.11.5

- `DVRenderedPageCache` and one content purge hook, called by OTA updates and Studio saves and publishes.

## 0.11.4 — 2026-10-08

- Moves to `hooks` 2 and `code_assets` 2 (needed beside Flutter Scene).
- Orbit cameras take a starting yaw and pitch (`DVSceneCameraData.orbit(yawDegrees:, pitchDegrees:)`), kept in the scene document.

## 0.11.3 — 2026-10-08

- `DVConfiguredRedirect` and `dvConfiguredRedirect`: exact-path redirects declared under `dartvel.redirects`.

## 0.11.2 — 2026-10-07

- `dvSignInLocation`: where a signed-out request for a guarded route is sent.

## 0.11.0 — 2026-10-05

- Device file storage is backed by the platform filesystem, with cache directories, picking and declared access permissions.
- Stripe and Paddle expose subscription lifecycle operations through a separate interface.

## 0.10.0 — 2026-10-02

- **`@DVBackendFunction(aiTool: DVAITool(description: ...))`** adds a backend
  function to the generated AI tool registry, the same registry `@DVAITool`
  feeds, without exposing every backend function as a tool. `@DVAIHidden`
  still wins.

- **Sensitive fields are write-only in Studio, like a password field.**
  Studio used to refuse any write to a `@DVModel.sensitiveField()`. The
  records API now stores a value sent for one, sealed first with
  `DVFieldEncryption` when the field is `encrypted: true`, and treats an
  empty or null value as "keep what is stored". No response carries the
  value, as before. `DVStudioFieldSpec.encrypted` says which fields are
  sealed.
- **`registerDVModelWriteOnlyFields<T>` and `dvModelWriteOnlyFields`**: the
  sensitive fields a generated form draws as write-only inputs.

- **`registerDVModelFormFields<T>` and `dvModelFormFields`**: the fields a
  generated form may show for a model, which leave out its sensitive fields.

- **`DVDocsServer` serves the documentation site at its mount, the way Studio
  is served.** With `access: studio` a person without the Studio grant who
  opens a page of it is sent to Studio's sign-in, and the document, the graph
  and the compiled site answer as a path the application does not serve; with
  `access: public` it is served to anybody. Files are resolved by the same
  rule as Studio's own (`dvAdminAsset`): decoded before they are checked,
  never outside the site, and the site's shell for a path that is no file.
- **`dvDocsMount` is off unless `dartvel.docs.enabled` is `true`**, for every
  application and every build profile, and reads `dartvel.docs.access`
  (`DVDocsAccess.studio`, the default, or `DVDocsAccess.public`).
  `DVDocsMount.requiresAuth` follows from the access rather than being a
  constructor argument, and `dvDocsMount` no longer takes `release:`.

- **The documentation document is here, not in `dartvel_cli`.**
  `DVDocsDocument`, `DVDocsPage`, the five block kinds, the nine span kinds and
  `DVDocsTarget` are the wire format `dartvel docs` writes as `docs.json` and
  `DVDocsApp` reads back. The build that writes it and the application that
  draws it are in packages that do not depend on each other, so the types live
  in the one package both can reach rather than being declared twice: a copy
  is a format one side can change without the other finding out, and this is
  the same reason `dvNotFoundRoute` is here. `dvDocsPayloadFile`,
  `dvDocsGraphFile` and `dvDocsNavigation` come with it, because the file the
  app fetches and the pages it routes are part of the same contract.
- **`dvNotFoundRoute` and `dvOfflineRoute`**: the two paths an application
  serves when a page cannot be shown, as routes rather than as documents the
  build wrote by hand. The strings live here because the CLI declares them and
  redirects to one and does not depend on `dartvel_flutter`, while the widgets
  that draw them need the same two paths, and a rename that missed either side
  would leave a service worker redirecting to a route nothing serves.
- `dvIsErrorPageRoute` answers whether a path is one of the two, so a build
  leaves both out of the sitemap and a page whose own slug is `404` is not
  mistaken for one.
- `dvOfflineReturn` is the `from` a failed navigation carries: a path in this
  application, or `/` for anything that could lead off the site, or that is the
  offline route itself and so would never land.
- `dvSafeInternalPath` is the rule those two `from` parameters share, lifted
  out of `DVPageMfa.safeReturn` so an open redirect is fixed in one place.

- **The first-run setup is a page of the Studio app, at `<mount>/setup`.**
  While an application is still on the password its first run printed, the
  mount answers nothing at all but that page: the app's shell and its own
  code, the four auth endpoints it drives, and a 302 to it from everywhere
  else. A 404 for anything else, rather than a 200 page telling a scanner
  looking for a studio that it found one. The page names nobody and carries
  no data, is never framed, never cached and never a referrer, and stops
  being served the moment the setup is done.
- `dvFirstRunScreen` is gone with the hand-written HTML it returned. The
  setup is drawn by `DVStudioApp`, like Studio's sign-in, and the rate limit,
  the CSRF check and the session rotation it relies on are the application's
  own rather than a second copy of each.
- **Security: Studio's mount serves no files.** `DVAdminServer` answers
  `<mount>` and `<mount>/login` with the application's shell rendered for
  that route by `dvRenderRoutePage` (`webRoot:`, `title:`), `<mount>` only to
  a caller with the Studio grant, and serves Studio's code -- the parts of
  the application's deferred Studio library, `studioParts:` -- from memory,
  by exact path from the site root, to that caller only. Whatever an older
  build left under the admin root is never served.
- `DVRoutePage.robots` puts a robots meta in a route's own head; Studio's
  pages are `noindex, nofollow`.
- `<mount>/api/graph` answers the project graph behind the grant.
- The development grant's cookie is set for the site, since Studio's code
  loads from the site root.
- **Breaking:** `dvAdminAsset`, `DVAdminAsset` and `dvIsDeferredLibraryChunk`
  are removed; `DVDocsServer` resolves the documentation site's files itself.
- The first-run setup is served as `<mount>/setup`, the application's shell
  rendered for that route, and `POST <mount>/api/auth/sign-out` and
  `GET <mount>/api/me` are new.

## 0.9.4

- Studio's sign-in page was blank in 0.9.3: the rule that keeps deferred code
  parts behind the Studio grant also caught the Flutter engine
  (`canvaskit.wasm`), which the sign-in screen needs. Only a deferred
  library's `*.part.*` files need the grant now.

## 0.9.3

- **Security: Studio never renders for a signed-out visitor.** The admin
  mount served `<mount>/index.html` as a file, so a signed-out request for it
  got the Studio app, which drew Studio's screens (its data stayed 404). Every
  document path under the mount now answers 302 to the Studio sign-in without
  the Studio grant, and Studio's deferred code chunks need the grant too.
  Upgrade and redeploy if Studio is enabled.
- **Data models designed in Studio, and model data API:** Studio data models
  are stored beside records and served at `/_dartvel/data/<Model>` governed
  by their access policies. `@DVModel.validate(...)`, `@DVModel.uniqueField()`
  and `@DVModel(indexes:, access:)` declare the same rules in code.

## 0.9.2

- DV-BROWNFIELD-001 to 003 are registered with the other diagnostics, as the
  specification's new Brownfield section lists them.

## 0.9.1

- Studio signs people in itself: a signed-out visit to a Studio page is sent
  to `<mount>/login`, the mount answers the application's sign-in and second
  factor at `<mount>/api/auth/*` and `<mount>/api/access`, and serves the
  Studio app's shell and code to anybody while `graph.json` and the API stay
  behind the grant.
- `dvRenderRoutePage` and `DVRoutePage`: one renderer for a route's page,
  shared by `dartvel build web` and the web-server binary. The minifier, the
  static page head and the structured data move here from dartvel_cli.

- DV-MODULE-021 is registered with the other diagnostics, as the specification
  lists it.

## 0.9.0

- `DVModuleRpc` and `DVModuleRpcRefused`: a module operation carried to the
  backend over generated RPC -- the client half a generated module calls,
  the transport the generated client installs, and bytes across JSON.
  `DVModuleOutcome.parse` reads `{compat: backend}`.

## 0.8.0

- `dvHeadingSlug` and `dvHeadingIds`: the id a link to a heading names, a
  heading's words as a slug, numbered from 2 when a heading repeats.

- `DVModuleEnvironment`, `DVModuleOutcome` and `DVModuleUnavailable`: the
  environment a generated module was compiled for, the four outcomes it
  declares, and the failure an unavailable operation throws (DV-MODULE-013).

## 0.7.1

- Released with dartvel_flutter 0.7.1, which fixes Esc on a web page; no
  changes in this package.

## 0.7.0

- **`dartvel.webhooks` is read.** `DVWebhooksConfig.read` takes `format`
  (`dartvel` | `cloudevents`), `mode` (`structured` | `binary`), `source`,
  `signature` (`dartvel` | `standard`), `allowPrivateAddresses`, `retention`,
  `disableAfter` and `maxAttempts`, and refuses anything else with
  `DV-WEBHOOK-009`. The defaults send exactly what was sent before.
- **`DVCloudEvent`**: CloudEvents 1.0.2 over HTTP. `toHttp` writes structured
  or binary mode; `fromHttp` reads either and refuses what is not a CloudEvent
  with `DV-WEBHOOK-008`.
- **`DVStandardWebhookSignature`**: Standard Webhooks `sign`, `header` and
  `verify`, with the libraries' five-minute window.
- **`DV-WEBHOOK-008` to `010` are in the diagnostics registry.** The
  specification listed them and `DVDiagnostics` did not, so a lookup of any
  of the three found nothing.
- **Fixed: a schedule on a UTC clock fired early east of Greenwich.**
  `DVCronSchedule.nextAfter` answered a UTC instant in the host's zone, so
  02:59:30Z came back as 03:00 local, already past; each tick ran an
  occurrence that was not due, and two processes sharing a schedule lease
  claimed different instants for one run. It now answers in the zone of the
  instant it is given.
- **Fixed: a capture session that fails while finishing an error is
  recorded.** `_run` returned the finishing future from inside its `try`
  without awaiting it, so a failure there escaped the `catch`.

- **Breaking: `@DVModel(generatePages:)` defaults to `true`.** Add
  `generatePages: false` to a model that must have no public pages.
- **`DVPolicyAction.viewSensitive`**: the policy a generated model page asks
  before it shows a record's protected fields. Nothing registered refuses.
- **`DVModelPageSpec` carries `protectedFields`, `personal` and `viewPolicy`.**
  `dvModelPageData` never reads a protected field, and a personal or
  unpublished row answers exactly as a missing one (`dvModelPageNotFound`).
  `dvModelPageResolver` asks the model's `view` policy as nobody and answers a
  refusal as a missing record. `DVModelPageAccess`, in
  `package:dartvel_core/framework.dart`, asks both questions.

- **The browser's own find searches the page-text block.** `dvApplyPageHtml`
  and `dvApplyPageText` write each paragraph inside
  `<section hidden="until-found" data-dv-anchor="N">`, via the new
  `dvFindableHtml`. On screen the block is now a clipped 1px box
  instead of `display:none`, which the browser's find skips. Print and the
  `<noscript>` override still show the whole block, until-found sections
  included. `dvFallbackStyle` is now built from `dvFallbackCss` and
  `dvFallbackNoscriptCss`.

- **`@DVPage(findable: false)`** opts a page out of the browser's find.
  The default is true, next to `selectable`. With it set, the web runtime
  writes none of the page's text into the document, and the sections the
  build wrote for crawlers and printers are no longer searched.
- **`dvFindMatch`, `dvFindMirrorBlocks`, `dvFindMissing`** are the plain-Dart
  half of find in page: which rendered paragraph a browser match means, and
  what the runtime mirror is written from.

- **`DV.Cache` lives here, and is four calls: `get`, `set`, `has` and
  `delete`.** `DVCache` moved from dartvel_flutter. Everything else is a
  named option on the four: `set(key, value, {ttl, tags})`;
  `get<T>(key, {compute, ttl, tags, staleFor})`, where `compute:` reads
  through with one shared compute per key and `staleFor:` serves a stale
  value while one refresh runs behind it; and `delete(target)`, whose one
  positional target is a `String` key, a `DVCacheTag` (a const value naming
  a tag) or `DVCache.all` (a const sentinel), and which throws an
  `ArgumentError` naming the type of anything else. `DVCacheTag` and the
  sealed `DVCacheTarget` are exported with `DVCache`. `ttl:`, `tags:` or `staleFor:` on a `get` without `compute:`,
  and `staleFor:` without `ttl:`, are an `ArgumentError` rather than
  ignored. Backend code reaches it as `DV.Cache` from
  `package:dartvel_core/dv.dart`.
- **`DV.Cache.withAdapter(adapter)` switches store in code.** `dartvel.cache`
  sets the store `DV.Cache` uses; `withAdapter` returns a `DVCacheView` with
  the same four calls on another adapter. Every call goes to that adapter,
  and tags and the shared compute are kept per adapter.
  `DVRedisCacheAdapter.connect(url)` opens Redis from a `redis://` url,
  with `AUTH` and `SELECT`, and is what the configured store uses too.
- **Breaking: the rest of `DVCache` is gone or internal.** Rewrite
  `remember(key, compute, ...)` and `staleWhileRevalidate(...)` as
  `get(key, compute: compute, ...)`, `tag(key, tags)` as
  `set(key, value, tags: tags)`, `revalidateTag(tag)` as
  `delete(DVCacheTag(tag))`, and `clear()` as `delete(DVCache.all)`;
  `delete(key)` is unchanged. `lock`, `purgeExpired`, `keysForTag`, `tags`,
  `configure`, `adapter` and the global cache (`configureGlobal`,
  `globalGet`, `globalSet`, `globalDelete`, `globalTag`,
  `globalRevalidateTag`) moved to `DVCacheRuntime`, exported from
  `framework.dart` for the framework and its tests. `dartvel migrate-code`
  does not rewrite these: its rules swap one name for another, and these
  calls change shape.
- **`DVCacheConfig` reads `dartvel.cache`** for the build and installs the
  store at startup: host, port, `AUTH` and `SELECT` from a `redis://` url held
  in an environment variable, a database table on the shared database, or
  Memcached. `DV-CACHE-001` to `005` are registered.
- **`DVCacheAdapter.remove` is `delete`.** Adapters implement `delete`;
  `remove` stays as a deprecated extension for callers.
- A list or map read back from a JSON store is returned as the type asked
  for, so a read-through `get` hits rather than recomputing on every call.

- **Breaking: the change capture machinery left the application barrel.**
  `DVCapture`, `DVCaptureConsumer`, `DVCaptureSink`, `DVWarehouseSink`,
  `DVCapturePrivacyAdapter`, `DVCaptureDeliveryJob`, `DVCaptureBackfillJob`,
  `DVCapturedChange` and `DVCaptureBatch` are exported from `framework.dart`
  only. Destinations are declared in `dartvel.capture`. `DVCaptureWriteError`
  is still exported from `dartvel.dart`.

- **`DVCaptureRuntime` runs change capture from `dartvel.capture`.** The
  generated server configures it: the log with the declared retention, a
  destination per declared destination (its connection read by secret name;
  `DV-CDC-009` and skipped when unset), delivery and backfill on each
  destination's own queue with retries and a backoff, a backfill for a
  destination or data model never copied and for one left behind retention,
  `dv_capture_lag_seconds`/`dv_capture_lag_changes` gauges (scraped at
  `/metrics` as `dartvel_dv_capture_lag_*`) with
  `DV-CDC-003`, hourly pruning, and the erasure adapter installed into
  `DV.Privacy`.

- **`DVCaptureConfig` parses `dartvel.capture`**, refusing an unknown key, a
  destination type no adapter implements or a malformed duration
  (`DV-CDC-006`), a connection written out instead of named (`DV-CDC-007`),
  and a destination naming a data model that is not captured (`DV-CDC-008`).

- **The capture log and its destination are storage-neutral.** The log, its
  checkpoints and backfill state, and `DVWarehouseSink` are written through
  the `DVRecordAdapter` operations rather than SQL, so they run on a store that
  speaks none. `DVWarehouseSink(fieldType:)` replaces `columnType:` and takes a
  `DVFieldType`; without it a field is typed by its first value. A field the
  source contracts is emptied at the destination rather than dropped. The
  log's flag and version columns are BIGINT; a PostgreSQL or MySQL log from an
  earlier release is widened on start, or refused with its plan when it has
  rows.

- **A captured data model records to its database's log wherever it is
  saved.** `DVCapture.configured` falls back to a log over the configured
  database, so a worker, a script or a desktop app sharing the database is
  captured too.

- **Studio edits and replayed offline writes to a captured model are
  captured.** `DVStudioModelSpec.capture` says a model is captured, through
  the manifest as well.

- **A backfill no longer skips another model's later changes.** A consumer
  with a position is delivered up to the head before a copy moves its
  checkpoint.

- **`DVSqlRecordAdapter.ensure` adds a field a shape gained** since it was
  last ensured in the same process.

- **Breaking: the offline machinery leaves `dartvel.dart`.** `DVOfflineStore`,
  `DVOffline`, `DVOfflineRemote`, `DVMutation`, `DVReplayResult`,
  `DVRemoteOutcome`, `DVOfflineClock` and `DVOfflineStorePrivacyAdapter` are
  exported from `framework.dart` only. An offline data model's own
  `save()`, `destroy()`, reads and `syncState` replace them. `DVSyncState`
  and `DVOfflineQueueFullError` stay public.
- **`DVOfflineSync` runs every offline data model's queue** (framework-only):
  replay at start, after a write, on reconnect and on a doubling backoff, one
  mutation per request, the server's clock taken from each answer, and
  `signedOut()` sending what it can before emptying every store.
- **A device store per platform.** `dvLocalOfflineDatabase` opens a SQLite
  file in the application's data directory, IndexedDB in a browser
  (`DVSnapshotDatabaseAdapter` over `DVIndexedDbSnapshots`), or memory under
  `flutter test`. `MemoryDVDatabaseAdapter` gains `exportTable` and
  `importTable`.
- **Fixed: the replay route prepared none of its tables**, so the first replay
  against a real database was a server error a device retried for ever.
  `DVRecordTableRemote` now ensures its schema on first use, and the route's
  answer carries `serverTime`.
- **Fixed: a replayed write was put to the policy as a map**, which a policy
  written against the model refused. `DVOfflineReplay.forSpecs(resources:)`
  builds the policy's own class; one that cannot be built refuses.
- `DVOfflineStore(onAdopted:)` is called when replay replaces the device's
  copy with the server's.

- **A `@DVHomeWidget` class with a primary constructor is named correctly.**
  `class const NextShiftWidget({super.key}) extends StatelessWidget` was read
  as a widget named `const`.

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

- **`DVStudioDevGrant` opens Studio on a development server to the person
  running it.** A random token, printed as a link: opening it sets an
  HttpOnly, SameSite=Strict cookie scoped to the mount and redirects the
  token out of the address, and `DVAdminServer(devGrant:)` serves the mount
  only to a browser holding that cookie. `DVStudioModelSpec.toManifest` and
  `fromManifest` carry a model's spec to a server without the generated code.

- **`DVPublishedPages` serves Studio's published pages.** It answers
  `GET /_dartvel/pages` (`dvPublishedPagesPath`) with every document in
  `dartvel_pages`, revalidated on each load, and an empty list where nothing
  was published.

- **Studio edits enums, lists, maps and references.** `DVStudioFieldSpec`
  takes `options` (an enum's values) and `relation` (the model a field holds
  the key of). The API refuses a value outside the options, a list or map of
  the wrong shape, and a key no record of the related model has; a list, set
  or map is kept as JSON and read back as one.

- **Studio lists a mounted module's models.** `DVStudioModelSpec` takes
  `module` and `data` (the module's `DVModuleData`); such a model is
  addressed as `<module>.<Model>` and read from the table and database its
  mount gives it.

- **Studio's API shows queues and cache tags.** `GET <mount>/api/queues`
  lists every queue the build's graph names, and `default`, with its pending
  jobs and dead letters (a broker that cannot list says so);
  `POST <mount>/api/queues/jobs/<id>/retry` and `.../discard` act on a dead
  letter and answer 404 for a job that is not one. `GET <mount>/api/cache/tags`
  lists each tag with its keys and `POST <mount>/api/cache/tags/<tag>/revalidate`
  drops them, saying which.

- **Studio grants and revokes access itself.** `POST <mount>/api/grants`
  grants an account named by address (through the new `DVAccountLookup`,
  which `DVDatabaseAuthProvider` implements) or by id, and refuses an address
  nobody signed up with. `DELETE <mount>/api/grants?userId=` revokes, and
  answers 409 (`confirm_self`, `confirm_last`) for the caller's own grant or
  the last one on a tenant until `confirm=true`. Both sit behind the Studio
  grant check and need the CSRF header. The list names each account's
  address and marks the caller.

- **`DVDatabaseAuthProvider` keeps accounts in the application's database.**
  `LocalAuthProvider` holds them in memory, so a server using it forgot every
  account on restart. The new provider keeps an id, the address, a name and a
  PBKDF2 hash in `dv_accounts` over any `DVDatabaseAdapter`, answers a wrong
  password and an unknown address with the same refusal, and lets the table's
  unique key decide between two sign-ups for one address at once. It
  implements `DVAccountProvider` and `DVPasswordProvider`, so the account
  endpoints can change an address or a password and delete an account.

- **A Dartvel Cloud build spec carries `format` and `codesign`.** `aab` is
  accepted for android and `ipa` for ios, and anything else is refused when the
  spec is read.

- **Studio opens only for a person allowed `Studio.access`.** `DVAdminServer`
  served the dashboard on a release mount to any live session, and every
  customer who signs up to an application has one. It now also asks
  `DV.Auth.authorization` whether that person may `Studio.access`
  (`dvStudioAccessAction`), which nobody may by default. `DVStudioGrants`
  keeps the grants in the application's database (`dv_studio_grants`, per
  user and tenant) and `install()` makes them the answer; an application
  that already knows its operators registers its own with
  `registerAction(dvStudioAccessAction, ...)`, which is asked instead.
  `dvAdminSessionAuthenticated` is now `dvAdminAuthorized`.
- **`DVAuthAuthorization.registerAction` and `registerDeclaredAction`**
  register a policy by its `Resource.action` name, for a resource with no
  Dart type. `DVAuthAuthorization.reset()` forgets every policy, for a test.

- **An IP-address host names no tenant.** `DVTenants.resolve` read the first
  label of every host with three or more dots as a subdomain, so a request to
  `127.0.0.1` ran on a tenant called `127`, one to `10.0.0.5` on `10`, and so
  on. IPv4 and IPv6 hosts now resolve to no tenant, and so to the default one.
  **Data written through an IP-address host before this fix is under that
  numeric tenant** (`127`, `0`, `10`, ...), not `default`, and so are sessions
  issued there, which now fail to authenticate. Move or copy those rows to
  the default tenant if they should be kept.

- **`DVShorebirdPatchSource` answers `Request`/`Response`, and publishes.**
  `respond()` serves the updater's check, downloads and events in the shape a
  Dartvel server answers in, builds download URLs from the host the device
  used, and adds publish and rollback endpoints that answer only a source
  given a `publishToken` and a request bearing it.

- **Dev-client TLS.** `DVDevClientSigner.certificate()` is a self-signed
  certificate for the pairing key, `dvCertificateP256PublicKey` reads a
  certificate's key by structure, and `dvDevClientHttpClient` and
  `dvDevClientSecureConnect` trust only a server presenting the key a
  pairing names. A pairing link must name an https server.

- **`package:dartvel_core/cloud.dart` is the Dartvel Cloud protocol.** The
  build spec, build, artifact, event stream and refusal types the CLI and the
  hosted Cloud service share, with no `dart:io`. A spec for a target no worker
  builds, a profile or store that does not exist, or a project name that is a
  path is refused when it is read. Artifact names that climb out of their
  directory are refused. A 402, or the code `plan_required`, is a refusal that
  names the plans page: every cloud build needs a paid plan.

- **`DVAdminServer` serves the admin dashboard from the backend.** The mount
  (`DVAdminMount`), the decision (`dvAdminFor`) and the file resolution
  (`dvAdminAsset`: the mount root is `index.html`, a path that climbs out of
  the admin root is refused however its dots are encoded, and each file goes
  out with its content type and `cache-control: no-store`) moved here from
  dartvel_cli, so the generated backend can use them. `respond` answers null
  for a caller who may not see the admin, and the application answers that
  request as it answers any route it does not serve. A mount that requires a
  sign-in is opened only by a live session of the application's own, read by
  `DVSessionAuthentication` on the request's tenant.

- **`dartvel infra` units give the web-server binary a writable data
  directory.** They set `DARTVEL_DATA_DIR=/var/lib/<app>`, the state
  directory systemd makes writable, because `ProtectSystem=strict` makes
  `/opt/<app>` read-only and the binary's SQLite file could not be created
  beside it.

- **`DVShorebirdPatchSource`: a patch source for Shorebird's updater that
  Dartvel serves.** The updater in Shorebird's engine asks
  `<base_url>/api/v1/patches/check`, with `base_url` read from
  `shorebird.yaml`. This answers that check, serves the patch download
  (resumable) and accepts the install events, from a directory of patches per
  app, release, platform and architecture, with channels and rollback. It is
  the open-source updater's wire format; Shorebird itself offers no
  self-hosting.

- **`dvApplyGeneratedSchema`** makes the generated models' tables and adds
  the columns a table made by an earlier release is missing, on SQLite by
  asking the table what it has. It is what `dartvel db migrate` runs, moved
  here so a web-server binary can run the same thing when it starts.
  `dvTenantColumn`, `dvAddColumnFor` and `dvAddColumnSql` moved with it.

- **Dev-client tunnel primitives.** `dvDevClientTunnelPath`,
  `dvDevClientTunnelProtocol`, `dvDevClientTunnelProof` and
  `dvDevClientTunnelProofValid`, the challenge a dev server signs so a
  development build sends nothing to a server without its paired key; and
  `DVDevServerHost`, the dev machine a paired build reaches its backend on.

- **`dvDevBackendUrl`.** A development web build opened from a phone on the
  LAN called the backend at `localhost`, which on the phone has nothing on it.
  The generated runtime now reaches a loopback backend at the host the page
  was served from, in debug and profile web builds only.

- **`DVProcessStores.install(fallback:)`** names the store to use when
  `DATABASE_URL` is not set. A web-server binary passes its SQLite file,
  which opening creates. `DATABASE_URL` still wins.

- **Files can travel inside a compiled executable.** `DVBinaryPayload`
  (`package:dartvel_core/binary_payload.dart`) splices named sections into
  a `dart compile exe` binary and reads them back from the running one.
  Bytes appended after the binary stop it starting, because the runtime
  finds its snapshot through a trailer at the end of its own file, so the
  sections go between the runtime and the snapshot and the trailer is
  rewritten. `dvPackFiles` and `dvUnpackFiles` carry a directory as one
  section, and `dvExtractFiles` writes it once per build into a directory
  named by its content.

- **`DVRecordTable.prune` logs `DV-HISTORY-004`** with the table, how many
  entries it removed and the declared retention, when it removed any.

- **An erasure on a tenant-scoped table stays on the row's tenant.** The walk
  reads such a table whole, and a key is unique only on its tenant, but it
  deleted or anonymized by key and version alone and purged history by key
  alone. Erasing a subject's order `o1` on one tenant deleted another
  tenant's order `o1` at the same version, belonging to somebody else, and
  removed that record's history. The write, the reread after a conflict and
  the history purge now match the row's `dv_tenant` as well.

- **`DVModel.version` and `DVModel.softDelete`.** `@DVModel(version: false,
  softDelete: true)`, read by `dartvel routes`.

- **A job runs as the tenant it was dispatched under.** `DVJobEnvelope.tenant`
  records the tenant current when `DV.Jobs.dispatch` ran, or null for none.
  Every adapter stores it and reads it back: in-memory, database (a nullable
  `tenant` column, added to a table an earlier release made), Redis, SQS,
  RabbitMQ, Pub/Sub and Kafka. `DVQueues.work`, and so the worker, runs each
  handler inside `withTenant` for it, so `DV.Database`, tenant-scoped models
  and the per-tenant schema or database resolve what the request resolved. A
  job with no tenant runs as the default tenant, never as the worker's process
  tenant or the previous job's. `DVQueueAdapter.enqueue` takes `tenant:`; an
  adapter written outside this package has to accept and store it.
  `dvEnsureFrameworkColumns` adds a column a later release declared to a
  framework table that predates it, through the schema planner.

- **`registerDVModelReadCarrier` and `carryDVModelRead`.** How an edit of a
  model rebuilt from JSON inherits the version the model it edits was read
  at, so its save is checked against that read rather than refused as unread.

- **A browser client sends its credentials to an API on another origin, and
  only to origins named exactly.** `DVCredentialedOrigins.allow` names one
  origin; the browser transport sends a request to it with
  `credentials: 'include'` and every other request with the same-origin
  default. A wildcard, `null`, a path, user information or plain `http` off
  the loopback is refused when named. `allowBackend` names the origin of a
  backend URL and says why when it cannot.

- **Privacy jobs cross a durable queue, and open erasures are tracked to
  their deadline.** `DVPrivacyErasureRequest` and `DVPrivacyRetentionRequest`
  carry codecs, registered by `registerJobs`, so a request dispatched onto a
  database queue no longer throws for want of one; the subject keeps its type.
  `requestErasure` records the request in `dv_privacy_open_erasures` before
  queueing it, and a completed erasure of the subject closes it.
  `DVPrivacy.checkErasureDeadlines` runs every open request older than a day,
  reporting `DV-PRIVACY-004` for one past its deadline; one an adapter missed
  stays open for the next check. `DVPrivacyRuntime.start` creates the walk's
  tables and registers its jobs against the current `DV.Privacy`, and
  `DVPrivacyRuntime.schedules` / `startSchedules` sweep retention daily and
  check deadlines hourly, each occurrence claimed through a schedule lease.

- **`DVGraphQL.executeRequest` and `subscribeRequest`.** They run a decoded
  GraphQL-over-HTTP body, including the persisted-query hash at
  `extensions.persistedQuery.sha256Hash`, which the generated route never
  passed. A hash sent alone runs the document the manifest holds for it. A
  hash sent beside a document has to match it under `prefer` and `require`.
  A body that is not an object counts as an empty request.
  `DVPersistedQueries.withMode` changes the mode and keeps the manifest.

- **`DVHttp.coveringHost`** names the declared host whose base URL a URL is
  under, by the rule a request is sent or refused by, so the build's
  `DV-HTTP-001` check applies the same one.

- **`DVGraphQL.authorizeModel` and `DVGraphQLForbidden`.** A resolver asks
  the policy for `Resource.action` on the record it would touch, through
  `canAction`, and is refused with `DVGraphQLForbidden` unless it allows. The
  caller is the request's API key, OAuth token or session user when a server
  authenticated one, and the `user` it is handed otherwise. An action nothing
  registered, a caller or resource the policy was not written for, and a
  policy that throws all refuse. The executor reports the refusal as
  `Not authorized (Resource.action)` with the `FORBIDDEN` code a declared
  field policy already used.

- **`DV.Http` refuses an absolute URL no declared host covers
  (`DV-HTTP-001`).** Only a name was checked: `DV.Http.host('paystak')` was
  refused while `DV.Http.get('https://api.paystak.co/...')` went out on the
  default policy with nobody's decision about it. A URL is now sent as the
  declared host whose base URL it is under -- same scheme, host and port, a
  path at or below the base path, the longest base URL winning -- with that
  host's credential, timeout, retries, breaker and pool, and anything else
  fails before it is sent, faked or not. `send(allowUndeclaredHost: true)` is
  for a destination that is data rather than configuration: it sends on the
  default policy and never as a declared host, so a URL somebody else
  supplied cannot borrow the application's credential for that host. Webhook
  deliveries use it, and stay pinned to the address their own check approved.
  `DVRangeQueryBreachedPasswords.overHttp` needs its endpoint declared.

- **The `dartvel.http` block is read strictly.** Every key and value the
  reader does not understand throws naming it, where it used to fall back to
  the default (`retry:` for `retries:`, `attempts: many`, `backoff: linear`,
  `jitter: "yes"`). `DVHttp.readConfig` reads a whole block without declaring
  anything.

- **Webhook subscriptions, deliveries and payloads are kept in
  `DV.Database`.** They were maps in process memory, so a restart lost every
  subscription, the record of every delivery, and every retry still owed.
  They are three framework tables now (`dv_webhook_subscriptions`,
  `dv_webhook_deliveries`, `dv_webhook_payloads`), and the job on the queue
  only says which endpoint to work, so a delivery that failed before a
  restart is retried after it as the same delivery, with its earlier
  attempts counted and still ahead of the next event. A queue lost with the
  process is refilled: `drain` queues one job for each pending delivery that
  has none, and `resume()` does it for every endpoint at startup. The drain
  job also has a payload codec now. Before, `DVDatabaseQueueAdapter` refused
  to store it, so webhooks could not run on the durable queue at all.
  Retention deletes the payload row and keeps the record. `subscription`,
  `subscriptions()`, `delivery`, `deliveries` and `purgeExpiredPayloads`
  return futures, and ids are random rather than a counter that restarted
  at 1.

- **A webhook connects to the address its check approved.** The endpoint
  check resolved a customer's host and refused private addresses, and then
  the HTTP client resolved the host again to connect. A name with a short TTL
  could answer a public address to the first lookup and 127.0.0.1 to the
  second. `DVHttpRequest.connectAddress` (and `DV.Http.send(connectAddress:)`)
  now holds a request to one IP: the connection goes there, TLS still sends
  the host name as SNI and verifies the certificate against it, and the Host
  header still names it. Every webhook attempt and every redirect hop is
  pinned to the address its own check passed. On the real wire this also
  stops `package:http` from following a redirect by itself. Before, the
  per-hop check that refuses a redirect onto 169.254.169.254 only ran against
  a test transport, because the default client had already followed the
  redirect. A pinned request is refused where there is no `dart:io`.

- **A meter amount keeps its precision on PostgreSQL.** `dv_meter_records`
  declared `amount REAL`, which PostgreSQL stores in four bytes: a gauge
  reading of 16777217.25 came back as 16777218, with no error. It is
  `DOUBLE PRECISION` now, eight bytes on every server and the same REAL
  affinity on SQLite. An exact `NUMERIC` would add nothing, since amounts are
  Dart `num`s and are aggregated as doubles once read.

- **A framework table a server would refuse is refused everywhere.**
  `dvEnsureFrameworkTable` now checks its statement before running it, on
  every adapter, and throws `DVFrameworkTableError` for a column with no
  type, a `TEXT` column in a primary key or unique constraint (MySQL cannot
  index one without a prefix length), or a `REAL`/`FLOAT` column (four bytes
  on PostgreSQL or MySQL). The in-memory and SQLite suites now catch what only
  a server used to. A test scans every package's `lib` for such a
  `CREATE TABLE`. It found the database queue's `id`, purchase grants and
  notification claims, promotion redemptions and counters, and the meter
  table's keys, which are `VARCHAR` now. The second-factor, crash report and
  3D scene stores make their tables through it too. A column declared
  `DOUBLE PRECISION` is widened from `real` or `float` the way a `BIGINT` is
  widened from `integer`. Unlike an integer, a table of 4-byte floats that
  already holds rows was accepting every write, so it is logged as a warning
  and left as it is rather than stopped.

- **Every framework table can be created on PostgreSQL and MySQL.** Change
  capture, record history's log, the analytics outbox, identity and event
  tables, consent, agreements, privacy tombstones and erasure requests, the
  offline store, schema backfills and expand/contract state, organizations,
  API keys, the OAuth provider and content versions declared columns with no
  type. SQLite accepts that; PostgreSQL and MySQL refuse it at `CREATE TABLE`
  with a syntax error, so none of those surfaces could start against a
  server. Each column now has the type of what is written to it -- `TEXT`
  for ids, JSON and ISO-8601 times, `BIGINT` for sequences, microsecond
  clocks and the capture write order, `INTEGER` for versions, counts and
  flags -- which SQLite reads with the same affinity the values already had.
  `DVRecordTable` takes `types:`, checked against its columns, and makes its
  bookkeeping columns as `dartvel db migrate` does; its history table is
  always typed. A table with no `types:` is still untyped and still
  SQLite-only. `DVWarehouseSink` takes `columnType:`, since a capture carries
  column names and not types. A backfill's chunk boundaries are stored as
  JSON, so a numeric key reads back as a number rather than as text that
  compares greater than every number. `dvEnsureFrameworkTable` reads a
  schema-qualified table name. The `postgres` job runs every one of these
  stores against the server.

- **The framework's tables hold 64-bit timestamps on PostgreSQL and MySQL.**
  Sessions, account deletions, the database queue, purchase grants and
  notification claims, meter records and reports, and promotion redemptions
  declared their millisecond and microsecond timestamps -- and the queue's
  `backoff_ms` and a meter report's `quantity` -- as `INTEGER`, which is 64
  bits on SQLite and 32 on PostgreSQL and MySQL. Every write to them failed on
  a server with `value out of range for type integer`, so signing in could not
  work against PostgreSQL. They are `BIGINT` now. The adapters are unchanged:
  they pass DDL through, and rewriting `INTEGER` in them would change
  applications' own DDL and break SQLite's `INTEGER PRIMARY KEY`. A table an
  earlier release already created keeps its types under `CREATE TABLE IF NOT
  EXISTS`, so each store now makes its table through `dvEnsureFrameworkTable`,
  which asks the catalogue for columns left 32 bits wide, classifies widening
  them through the schema planner, and runs it on an empty table -- which
  every such table is, since no write to it could succeed. A table with rows
  is not rewritten: the store throws a `StateError` carrying the plan and the
  `ALTER TABLE` to schedule. A new `postgres` job in the Tests workflow runs
  the stores against a PostgreSQL service.

- **Account deletion waits out a grace period the project configures.** With
  `DVAuthEndpoints.useDeletionGracePeriod` set, a confirmed deletion answers
  202 with `erasesAt`, ends every session of the person at once, and records
  the request in `dv_account_deletions` beside the erasure's own database;
  the account and its data stay until the window closes. Signing in within
  it -- completely, with the second factor where there is one -- cancels
  the deletion and says `deletionCancelled`; signing in after it is 403
  `account_deleted`. `DVAuthEndpoints.eraseDueDeletions` queues a
  `DVAccountErasureJob` on `accountErasureQueue` for each deletion whose
  window closed and works them, and `eraseScheduledAccount` runs one: it
  claims the deletion by compare-and-set, so a person who cancelled -- even
  after the job was queued -- has nothing erased; runs the erasure with the
  deadline measured from the request; and on an adapter it could not reach
  puts the deletion back, keeps the account, and throws. A claim older than
  `staleErasureClaim` is taken again. With no window, deletion erases at once
  as before.

- **`DVAuthEndpoints.changePassword`, `POST /auth/account/password`.** Takes
  `currentPassword` and `newPassword`, checked through the credential guard so
  a wrong current password counts as one at sign-in does. On an account with
  an authenticator it also takes a `code` or `recoveryCode`, unless a factor
  was presented on the session within `stepUpWindow`; otherwise it is the
  step-up refusal. The new password is breach-checked, the same one is 400
  `password_unchanged`, and the provider's own rules apply. Then the session
  rotates -- recording the factor when one was presented -- and every other
  session of the person is revoked on every tenant, since the password is the
  account's; the answer carries how many. `DVPasswordProvider` is what a
  provider implements to have its password set, separately from
  `DVAccountProvider` so an existing implementation keeps compiling;
  `LocalAuthProvider` implements it.

- **An address change and an account deletion work without application
  wiring, and refuse when they cannot.** `DVAuthEndpoints` used to send a
  verification code only through a `sendEmailVerification` the application
  passed to `install`, and to delete an account with or without a `DVPrivacy`
  -- removing the row a person signs in with, erasing nothing, and answering
  200. Now, with nothing passed, a code goes through `DV.Notifications.mail`
  from `DV.Notifications.useMailSender`, built by
  `install(emailVerificationMail:)`, else the template the generated server
  installs with `useGeneratedEmailVerificationMail`, else
  `defaultEmailVerificationMail`; and deletion runs the `DV.Privacy` the
  generated server configures. Without a mail provider or a sender the change
  is 503 `mail_not_configured`, naming what to configure, before a code is
  minted. A send that throws is 503 and leaves no pending address. Without an
  erasure, deletion is 503 `erasure_not_configured` naming
  `DARTVEL_PRIVACY_KEY`, checked before the password is; an erasure that could
  not reach an adapter (DV-PRIVACY-009) is 503 `erasure_incomplete` with the
  account and its sessions intact, so asking again finishes the walk.
  `DVEmailVerification` is what a template gets: the sender, the new address,
  the code and how long it works. `DVNotificationMail.isConfigured` and
  `DVNotificationsService.mailSender` say whether a mail could leave.

- **A route declares the largest body it reads.** `Router.get`, `post`,
  `put`, `delete`, `head` and `any` take `maxBodyBytes`, and
  `Router.bodyLimits` lists every route in dispatch order with the limit it
  declared, or null for the server's. That list is what dartvel_shelf's
  `serve(routeBodyLimits:)` takes. The native server reads a body before any
  Dart runs, so a limit checked in Dart comes after the body is already in
  memory; the server has to learn a route's limit to enforce it. Every route
  is listed, not only limited ones, because the first route that matches
  decides, and a route with no limit of its own that comes first must keep
  the server's limit. A limit that is not positive is refused at
  registration. `DVRouteBodyLimit` is exported from `http.dart`, and
  `dvDefaultMaxBodyBytes` (1 MiB, the same as `dvDefaultBodyLimitBytes`)
  from the main barrel.

- **Crash ingest limits each client source as well as each install.**
  `DVCrashIngest`'s per-install limit keys on the install id a report names,
  which the client writes, so a client writing a new id per report was never
  limited and could fill `dv_crash_reports`. `accept(body, source:)` now also
  counts stored reports against the client's source: its IPv4 address or
  IPv6 /64, as `DVClientAddress.sourceOf` resolves it. Past
  `perSourcePerHour` a report is refused with the new outcome `sourceLimited`,
  answered 429, and `DV-CRASH-004` is logged once an hour per source without
  the address. The default is ten installs at their full per-install budget
  (300 for 30), so an office or carrier-grade NAT is not refused at the
  second device. 429 rather than 202 means `DVCrashSink.dartvel` keeps what
  it could not deliver and sends it again later. The install limit is checked
  first, so one install in a crash loop still gets the final 202. Only a
  stored report spends either budget. A caller that passes no source counts
  in one unknown source rather than none. `dartvel.crashes.ingest.perSourcePerHour`
  sets the bound; `DVCrashConfig` refuses it below 1 or below
  `perInstallPerHour`, naming the key.

- **An IPv6 client is counted by its /64.** `DVClientAddress.sourceOf`, and
  with it the sign-in and sign-up velocity limits
  (`DVAuthEndpoints.sourceOf`) and `CommonMiddleware.rateLimit`'s default
  identifier, count an IPv6 client's `/64` network, written as a range such
  as `2001:db8:1:2::/64`. Until now each /128 was counted, so a client given
  a /64, which is what subscribers routinely get, was a new source on every
  request from a new address and escaped every per-source limit. IPv4 is
  still counted per address, and an IPv4-mapped address is IPv4, not a member
  of `::ffff:0:0/64`. `DVClientAddress(ipv6SourcePrefix:)`, `.parse` and
  `.fromConfiguration` take the prefix, from 32 to 128. `checkIpv6SourcePrefix`
  refuses anything else, and so does `install`. `DVClientAddress.source`
  gives the key for a request and `DVCidr.containing` gives the network an
  address is in.

- **Changing an account's address, and deleting the account, as endpoints.**
  `DVAuthEndpoints.account` describes the signed-in person's account.
  `requestEmailChange` sends a code to the new address through
  `sendEmailVerification` and changes nothing; its answer is the same whether
  or not another account has the address. `verifyEmailChange` takes the code,
  moves the account, and rotates the session; an address still waiting is
  `pendingEmail`. `deleteAccount` needs `confirm: true`, the password --
  checked through the credential guard, so a wrong one counts as one at
  sign-in does -- and the second factor when the account has one, then runs
  the project's `DVPrivacy` erasure where installed, removes the factors, the
  account and every session, and clears the cookie; a failed erasure answers
  503 with the account intact. `DVAccountProvider` is what a provider
  implements to be changed and deleted, and `LocalAuthProvider` does.

- **A provisioned host's backend believes the client Caddy reports.** With
  `proxy: { adapter: caddy }`, every backend unit `dartvel infra` renders sets
  `DARTVEL_TRUSTED_PROXIES` to the address Caddy dials it on, the same
  constant the Caddyfile's upstreams are written from. Without it every
  request reached the backend from Caddy's address, and every per-source
  limit counted the whole internet as one client. A host with no proxy trusts
  none. Units already provisioned are reported as drifted by `dartvel infra
  check` until the next apply writes the new line.

- **One client address, and a header believed only from a trusted proxy.**
  `DVClientAddress` resolves who a request came from: the connection's peer
  address, unless the peer is in the configured trusted proxies, in which case
  `X-Forwarded-For` (or `Forwarded`, when that is the configured header) is
  walked from the right and the first hop that is not a trusted proxy is the
  client. A hop that does not parse stops the walk and nothing left of it is
  read; a request with no peer address has no client address, never a
  header's. `DVCidr` ranges refuse what is not exactly a range, including
  `10.0.0.1/8`. `DVClientAddress.fromConfiguration` reads the pubspec's list
  plus `DARTVEL_TRUSTED_PROXIES`, and `DVClientAddress.install` sets the
  process's resolver, which trusts no proxy until one is installed.
- **Per-source limits count the client, not what it wrote.** The sign-in and
  sign-up endpoints' `sourceOf` and `CommonMiddleware.rateLimit`'s default
  identifier took the first `X-Forwarded-For` entry -- the rate limit also
  `CF-Connecting-IP`, `X-Real-IP`, `Fastly-Client-IP`, `True-Client-IP` and
  `Forwarded` -- so a client wrote a new one per request and was never
  counted twice, and every request without one shared a bucket. Both use
  `DVClientAddress` now; a request with no peer address counts as `unknown`.
  The rate limit no longer reads `remoteAddress` or `ip` from a map-shaped
  request; `peerAddress` is the key. `DVWaf.countryHeader` believes its
  header only from a trusted proxy, and the country is otherwise unknown.

- **`Request.peerAddress`, and addresses as values.** A request carries the
  address at the other end of its connection when the server that built it
  had one (`dartvel_shelf` sets it from the socket); null otherwise, and never
  a header. `DVIpAddress` compares by meaning rather than spelling -- an
  IPv4-mapped IPv6 address is its IPv4 address, and IPv6 prints in RFC 5952
  form -- and refuses what is not strictly an address, including IPv4 with a
  leading zero. `DVPeerAddress` is an address with an optional port, read from
  `1.2.3.4:80`, `[2001:db8::1]:80` or a bare address.
- **`@DVBackendFunction(mfa:)` and `@DVPage(mfa:)`.** Both annotations take a
  `DVMfa`: `DVMfa.required` for a second factor at some point in the session,
  `DVMfa.recent(Duration(...))` for one within the window.
  `DVAuthEndpoints.requireMfa(policy)` is the gate a generated route runs:
  nobody signed in is a plain 401, a caller on an API key or OAuth token is 403
  (it has no factor to present), and a session without a recent enough factor
  is `stepUpRequired` -- 401 with `insufficient_user_authentication` and
  `max_age`. `DVStepUp.send` is how a generated call answers that: it presents
  `DVStepUp.challenge` and sends the call once more. Only an `mfa_required`
  answer is a step-up, calls refused together share one challenge, and a
  dismissed or failed challenge returns the refusal without sending again.
- **Second factors, as endpoints.** `DVAuthEndpoints` now also handles the
  signed-in person's factors: `factors` (whether an authenticator is active
  and how many recovery codes are left, never a code), `beginTotp` (the secret
  and its `otpauth://` URI), `confirmTotp`, `recoveryCodes` and
  `removeFactor`. Beginning activates nothing -- sign-in asks for no code
  until one from the app confirms it. Recovery codes are answered once and
  kept only as salted HMACs; a new set replaces every earlier code, and
  generating one needs a second factor within `stepUpWindow` (ten minutes by
  default), because a stolen session printing itself recovery codes would
  keep the account after the session was revoked. Removing the authenticator
  takes a code or a recovery code in the same request, however recent the
  session's factor, and removes every recovery code with it. Each change
  rotates the session. `DVAuthEndpoints.stepUpRequired` is the refusal for a
  missing or stale factor: 401 with RFC 9470's
  `insufficient_user_authentication` and `max_age`. `DVAccountDirectory`
  (implemented by `LocalAuthProvider`) lets the authenticator list the account
  under its address.

- **The application's own sign-in, as endpoints.** `DVAuthEndpoints` handles
  sign-up, sign-in, a second factor, sign-out, the current session, the
  signed-in person's sessions, revoking one and revoking the others; the
  generated backend serves them. `DVAuthEndpoints.install(credentials:
  DVCredentialGuard(provider: ...), secondFactors: ...)` names the provider,
  and until then signing in is a 503 saying so. Credentials go through the
  guard, so an unknown account and a wrong password get one answer after the
  same floor of time, velocity limits apply per account and per source, and a
  breached password is refused at sign-up. A session is issued with
  `DVSessions` on the request's tenant and replaces one the request already
  carried. A browser -- a request with `Origin` or `Sec-Fetch-*`, which a
  script cannot remove -- gets it only in the `__Host-dv_session` cookie
  (`HttpOnly`, `Secure`, `SameSite=Lax`, `Path=/`); a native client that asks
  with `x-dartvel-session-delivery: token` gets the `dvs_` token only in the
  body. An account with a second factor gets a session carrying
  `DVSession.mfaPendingClaim`, which the authentication stage refuses on every
  route with `Bearer error="insufficient_user_authentication"`; a TOTP code
  or a recovery code at `/auth/second-factor`, counted against the account's
  velocity limit, completes it through `DVSessions.completeMfa`, and only the
  rotated token carries the person's privilege. Sign-out revokes on the
  server and clears the cookie. The sessions endpoints answer for the
  signed-in person's own sessions on the request's tenant: another person's
  session id is 404, and revoking the others keeps this one. Nothing presented
  is logged or echoed, and every answer is `no-store`. `DVSession.toJson` and
  `DVSession.fromJson` describe a session without its token.

- **A route refused for want of a caller says so.**
  `DVBackendPolicy.checkAction` answers `DVPolicyDecision.allowed`,
  `unauthenticated` or `forbidden`, and `allowsAction` is it answering
  allowed. `unauthenticated` is the one case where signing in would change
  the answer: nobody authenticated, `decide` is not set, and the registered
  policy's user parameter is not nullable
  (`DV.Auth.authorization.requiresCaller`). Every other refusal -- outside a
  key's scopes, an action nothing registered, `decide` saying no, a caller the
  policy cannot take, the policy saying no -- stays `forbidden`.

- **A route's policy is asked about the signed-in person.**
  `DVBackendPolicy.allowsAction` asked a registered policy with the API key
  principal or nobody, so a policy written against the application's user
  refused everybody signed in with a session. `DVBackendPolicy.callerFor`
  now picks the caller: the key or OAuth principal when the platform API
  authenticated the request; otherwise the application's user when the
  policy can take it -- a policy taking `Object?` can, so `user is Account`
  answers for a signed-in account -- then `DVSessionPrincipal` for a policy
  written against that. The choice is made from the types the registry holds
  for the policy (`DV.Auth.authorization.acceptsCaller`) rather than from a
  name the generator assembled. A GraphQL subscription keeps the session
  caller as it keeps a key's, since its stream starts outside the request.

- **The application's own session is a caller.** `DVSessionAuthentication` is
  the authentication stage for a session: a `Bearer dvs_...` token or the
  `__Host-dv_session` cookie (`dv_session` in development) becomes
  `DVSessionPrincipal.current` -- the session, its user id and tenant, the
  application's user from `resolveUser`, and the membership in the
  organization on the request's tenant -- and an injected `DVContext` carries
  it as `context.session` and `context.user`, beside `context.apiPrincipal`.
  A presented session that does not authenticate -- unknown, rotated away,
  revoked, expired, issued on another tenant, or whose user `resolveUser` no
  longer finds -- is one 401 with no reason in it, and one carried by the
  cookie clears the cookie. The user and the membership are read on every
  request rather than kept from sign-in, so a role changed mid-session applies
  to the next request. Any other bearer token, an API key and an OAuth token
  pass through untouched, and a session presented to a process that installed
  no stage is a 503 rather than ignored. `DVSessions` tokens now start with
  `dvs_`, a session records the tenant it was issued on (a `tenant` column in
  `DVDatabaseSessionStore`), and `check(token, tenant:)` refuses one from
  another tenant without recording its use.

- **A GraphQL field runs under the policy of what it resolves through.**
  `DVGraphQLField(policy: 'Order.create')` is asked the way a backend
  function's route asks it -- scopes, then the registry, then `decide` --
  before the resolver runs, on queries, mutations, nested fields and
  subscriptions; a refused field is null with a `FORBIDDEN` error and its
  resolver never runs. A root field declaring no policy answers no API key or
  OAuth token, as a route declaring no policy action already does. A
  subscription captures the caller and the tenant when `DVGraphQL.subscribe`
  is called, because its stream is started wherever somebody listens.

- **`@DVPolicy` registrations are a layer the application's own wins over,
  and a route's `Resource.action` is answered by the registry.**
  `DV.Auth.authorization.registerDeclared` is what the generated client and
  server register policy classes with; `register` is the application's, and
  for the same action and resource it is asked instead, whichever ran first.
  `declaredPolicies` and `overriddenPolicies` say which is which. `Order?` and
  `Order` key the same resource. `canAction(user, 'Order.view', resource:)`
  asks by name, refusing a caller or resource the policy cannot take -- a
  policy taking `Order` asked without an order -- and saying why once, rather
  than throwing a cast error. `DVBackendPolicy.allowsAction` is the gate a
  generated route with a quoted `Resource.action` calls: a principal outside
  its scopes is refused, then an action nothing registered is refused even
  when `decide` says yes, then `decide` answers if the application set one,
  and otherwise the registered policy does, with the principal and no
  resource. `DVBackendPolicy.verifyRegistered` refuses to start a server whose
  routes name an action nothing registered. `DVBackendPolicy.allows` is
  unchanged for a reference such as `DVPolicies.refund`.

- **`DVPlatformApiAuth` manages the current organization's API keys and
  OAuth clients through `DV.Auth.authorization`.** `apiKeys.issue`, `list`,
  `rotate` and `revoke`, and `oauthClients.register`, `list` and `revoke`,
  act on the organization on the current tenant and ask the policy
  registered for `DVApiKeyResource` or `DVOAuthClientResource` (`create`,
  `viewAny`, `update`, `delete`), which sees the organization, the key or
  client, and the scopes asked for. With no policy, or nobody signed in, the
  answer is no and nothing is written. Another organization's key or client
  named by id is answered as not found. A rate plan the declaration does not
  have is refused at issue. A third-party principal is refused by its scopes
  first.

- **`@DVModel(history: DVHistory(keep: ...))`.** The annotation field the
  Record History section designs, read by `dartvel routes`: a generated
  model declaring it writes its change log with every change and reads it
  back with `model.history()`.

- **`DVOAuthEndpoints` serves the OAuth provider over HTTP.** Authorization
  sends a valid request to `/oauth/consent` with its parameters, shows an
  unknown client or unregistered redirect URI without redirecting, and sends
  any other error back to the client with its state; the consent answer
  needs `DVOAuthEndpoints.resolveUser` to name a signed-in person and
  answers the redirect as JSON. The token endpoint serves
  `authorization_code` with PKCE, `refresh_token` and `client_credentials`.
  Token, introspection and revocation take only a form POST, refused before
  anything in a GET or a JSON body is looked at, so a refused exchange spends
  no code; a repeated parameter or a client authenticating two ways is
  `invalid_request`. Introspection answers only a confidential client or a
  key or token whose scopes cover `DVOAuthToken.introspect`, and only for
  tokens on the request's tenant. Every token response and error is
  `no-store` with `Pragma: no-cache`; the token and revocation endpoints and
  the RFC 8414 metadata document allow any origin, the authorization
  endpoint none. `dartvel.platformApi.oauth.issuer` fixes the metadata's
  issuer, which is otherwise the request's origin and then not cacheable.
  `DVOAuthProvider.authenticateClient` is public. Errors are fixed text and
  only an error's type is logged.

- **`DVRecordTable` can hold a tenant's rows in a shared table, and a delete
  holds to the version it read.** `scope: DVRecordScope('dv_tenant', tenant)`
  matches every read, update, delete, restore check and history lookup on
  the column, fills it on a write, and refuses a write naming another value,
  so two tenants can each keep an `o1` without either reading, updating or
  deleting the other's; history and captured changes are recorded under the
  scope's tenant. A schema-qualified table name (`acme.orders`, which
  `schemaPerTenant` resolves to) is accepted, and nothing else that is not
  an identifier. `delete(id, base:)` is refused with `DVConflictError` when
  the row has moved since `base` was read, and a hard delete that matches no
  row because another writer moved it in between now throws instead of
  returning, having logged and captured a deletion that did not happen.
  `DVWriteResult.inserted` says whether a write created the record, which
  `version == 1` cannot, since an update that changed nothing stays at one.

- **`DVPlatformApi` is the authentication stage of a generated backend.**
  `authenticateRequest` resolves a `dvk_` key or `dvat_` access token in an
  `Authorization: Bearer` header on the current tenant, applies the key's
  declared rate plan, and answers `DVApiAuthentication.none` for any other
  header. Every credential refusal is the same 401; a store that fails is a
  503 that logs the error type only; a platform credential reaching a
  process with no platform API installed is a 503 rather than ignored. It
  builds `DVOrganizations`, `DVApiKeys` and, when OAuth is on,
  `DVOAuthProvider` over the application's database on first use.
  `DVApiPrincipal.current` and `DVApiPrincipal.actingAs` carry the caller in
  a zone. `DVBackendPolicy.allows` refuses a policy outside the current
  principal's scopes with `DV-APIKEY-002` before `decide` is asked.

- **`DVPlatformApiConfig` parses `dartvel.platformApi`.** Scopes as a list
  of `Resource.action` or `{actions, description}`, rate plans as
  `{maxRequests, window}` with the window written as `15m`, `1h` or `7d`,
  `requireExpiry`, and `oauth` as `true` or a map of code, access-token and
  refresh-token lifetimes. Anything else throws
  `DVPlatformApiConfigError` naming the key, including a misspelt key, an
  empty scope and a plan with no window, which is never defaulted.

- **A crash reporter no longer stops a web application from starting, and a
  crash has one fingerprint on every platform.** `dvCrashReportId` drew its
  random part below `1 << 32`, which is 0 on the web, where shifts are
  32-bit, so `nextInt(0)` threw. Installation starts a session with a report
  id, so every generated web application threw before its first frame, and
  the site build reported it only as "Captured 0 of N routes". The id now
  draws two 16-bit halves. The fingerprint hash multiplied past 2^53, where
  web integers are doubles and round, so one bug reported from a browser
  and from a phone fell into two groups. Each 32-bit multiply is now done in
  16-bit halves, exact on both; the value the VM computes is unchanged, so
  existing groups keep their names. `crash_web_numbers_test` compiles a probe
  with dart2js and runs it under node, since the VM every other test runs on
  shows neither.

- **A server process records its unhandled errors, with its role.**
  `DVServerCrashes.install` puts the crash runtime in a web, worker or cron
  process, and every report it writes carries `DVCrashContext.role` and the
  device class `server`. `DVServerCrashes.record` records an error as
  unhandled -- never sampled, written before it returns, never throwing and
  never re-entering itself -- and sends soon after, because a server does
  not restart to send; what an earlier process left is sent at install.
  `DVScheduler` takes `onFailure`, told about each task that throws as it
  happens, where a failure used to be appended to a list a served process
  never read. `DVQueues.onJobDeadLettered` is told about the last failed
  attempt of a job only, so one poison job is one report rather than
  `maxAttempts`. `DVCrashSink.repository` keeps a backend's own reports in
  its crash table without a request to itself, and
  `dvServerCrashDirectoryFor` puts records in `DARTVEL_CRASH_DIR`, else
  `.dartvel/crashes` beside the application, and never at `/`.

- **`@DVModel` declares a subject path and retention.** `subject:` takes
  `DVSubject.self`, `#field`, `DVSubject.field('column')` or
  `DVSubject.through('column', parent: 'Model')`; `retain:` takes
  `DVRetention.days(n)` or `DVRetention.indefinite`. `@DVModel.retain(years:,
  because:)` marks the field whose row a law requires to keep, and
  `@DVModel.sensitiveField(onErase: DVErase.anonymize)` says an erasure
  replaces the field and keeps the row. `DVRetention.days` takes `from`
  optionally, with `DVRetention.delete` and `DVRetention.anonymize` for
  `then:`, and `DVPrivacyModel` refuses a dated retention with no `from`
  column: no sweep could ever find such a row expired.

- **Crash reports can go to the deployment's own backend.**
  `DVCrashSink.dartvel(endpoint:)` posts a report and returns when the
  backend has it or has refused it for good (400, 413, 422), so a report the
  backend will never accept is not sent again on every launch; a 5xx, a 404
  or no answer throws and leaves the record for the next launch. On the
  backend, `DVCrashIngest` accepts a body, refuses one over `maxBytes` (413)
  or one that is not a whole report with a usable id, install id and release
  (400), treats a resend as delivered (200) without storing it twice or
  spending the install's budget, counts rather than stores past
  `perInstallPerHour` (202, with `DV-CRASH-004` once an hour), and answers
  503 when the store fails, without the failed attempt spending the budget.
  Nothing a report carries is logged or answered on any of those paths, and
  a store's error is logged by its type alone, because a database error
  quotes the values it could not insert. `DVDatabaseCrashReportRepository`
  keeps reports in `dv_crash_reports`, and `.application()` asks the
  application's `DV.Database` on each call. `dartvel.crashes` accepts
  `sink: dartvel` and `ingest: {perInstallPerHour, maxBytes}`, read as
  strictly as the rest.

- **`dartvel.crashes` is read strictly.** `DVCrashConfig.parse` reads
  `enabled`, `disabledIn` (debug, profile, release), `sink`,
  `nonFatalSampleRate` (0 to 1), `breadcrumbs`, `fullReportsPerRelease` and
  `identity.consent`, and refuses anything it cannot honour with an
  `ArgumentError` naming the key: a string where a boolean belongs, a sample
  rate of 25, a misspelt or unknown key, a sink this build does not have.
  Every setting has a default, which is why none is defaulted when it is
  wrong -- a replaced setting looks exactly like an honoured one.
  `toDeclaration` writes back what `parse` reads, so a generated runtime
  parses the rules its build checked.

- **A crash report's user id is bound to consent, and its flags are the ones
  in force.** `DVCrashIdentity` holds the account an install is signed in as
  and hands a report the id only through `DVConsent.boundIdentity`, read when
  the report is written: no grant, no id, and the report still arrives; a
  withdrawal takes effect on the next crash. A consent policy that does not
  declare the category is no identity rather than an exception inside the
  crash handler. `DVCrashContext.userId` carries it, and is absent from the
  JSON when null. `dvCrashFlagsSnapshot()` is every declared flag's answer
  when the report is written, through the new `DVFlags.peek`: no exposure is
  recorded (a crash must not count somebody into an experiment), no
  diagnostic reported and nothing pinned, and a flag settled on next launch
  answers with the value this process kept, which is what the crashing code
  was running on. A context that cannot be read is an empty snapshot, not a
  lost report.

- **Crash records have somewhere to go in a browser.** `DVFileCrashStore`
  throws on the web by design, so a web build had no store a crash handler
  could write to before the page went away. `DVKeyValueCrashStore` keeps
  records, sent notes and the per-release count in any synchronous
  `DVCrashKeyValue` -- `localStorage` in dartvel_flutter -- under a prefix,
  so it shares the page's storage without reading other keys as records,
  and the count survives a reload loop the way the file store's survives a
  restart.

- **`DV.Analytics` and `DV.Privacy` have a runtime to be.**
  `DVAnalyticsRuntime.start` builds consent and the pipeline over one
  database, keeps an install id in it across launches, reads the stored
  consent, connects Feature Flags' exposure when
  `DVAnalyticsSettings.flagExposureCategory` names a category, and installs
  the analytics privacy adapters -- and an event tracked before all that has
  finished waits for it. Judged at the call instead, an event tracked in the
  first milliseconds of a launch was checked against the declared default,
  so a category defaulting to granted recorded somebody who had withdrawn
  it. A pipeline that cannot start drops events with the reason.
  `DVPrivacyRuntime` holds the configured `DVPrivacy`, from
  `DARTVEL_PRIVACY_KEY` (hex or base64, at least 32 bytes, no default) or
  `configure`, and adds every installed adapter to it whichever is
  configured first. `DVAnalyticsSettings.fromConfig` reads `dartvel.analytics`
  (`store`, `consent`, `flags.category`, `sessionCap`) and
  `DVConsentPolicy.fromConfig` now refuses what it does not understand: an
  unknown key, a category body that is not a map, and a `required` or
  `tracking` that is not a boolean, each of which used to be read as absent
  or false. `dvLocalAnalyticsDatabase` opens a device's own SQLite file for
  consent in the per-user data directory each platform keeps
  (`dvAnalyticsDirectoryFor`, `DARTVEL_ANALYTICS_DIR` wins), and holds it in
  memory on the web, under `flutter test`, and where there is no such
  directory.

- **Sign-ups that hit a taken address count against the source.** A sign-up
  that signs somebody in cannot hide that an address was free, so
  `DVCredentialGuard.signUp` makes probing for accounts through it expensive
  instead: each `accountExists` refusal is recorded against the source that
  sent it, and a source over its `perSource` budget is refused with
  `DV-EDGE-005` before the challenge, the breach check or the provider runs.
  Nothing is counted against the address itself -- a sign-in lockout that
  only taken addresses could trip would be the same oracle again -- and a
  sign-up that creates an account counts for nothing. `DVVelocityLimiter`
  gains `checkSource` and `recordSourceFailure` for limits of that shape.

- **An LDAP username the directory does not hold costs a bind.**
  `DVLdapAuthenticator.authenticate` returned as soon as the user search came
  back empty, skipping the password bind, so a miss answered a whole round
  trip to the directory sooner than a wrong password and the difference
  listed the usernames that exist. A miss now binds the supplied password to
  a random DN under no entry, and discards the answer: RFC 4513 asks for
  invalidCredentials there, and a directory answering noSuchObject has still
  refused a sign-in rather than failed. The stand-in DN is never the typed
  username, because a failed bind against a real entry counts toward its
  lockout.

- **A sign-in no longer says whether the account exists.**
  `LocalAuthProvider.signIn` threw `AuthFailure.unknownAccount` with "No
  account exists for that e-mail address." for a missing account and
  `AuthFailure.invalidPassword` with "That password is incorrect." for a
  wrong password, which let anyone test which e-mail addresses had accounts;
  only an application that wrapped its provider in `DVCredentialGuard` was
  spared. Both are now `AuthException.invalidCredentials`
  (`AuthFailure.invalidCredentials`, "That e-mail address and password do
  not match an account."), the same refusal the guard gives. The work is the
  same too: a miss verifies the password against a dummy hash made once, by
  the provider's own hasher, when the provider is constructed. It used to
  hash the password and then verify it, which is twice the work of a wrong
  password and answered a miss measurably slower. `signUp` hashes the
  password before looking the address up, so a taken address no longer
  answers before the hash. `AuthFailure.unknownAccount` and
  `AuthFailure.invalidPassword` are deprecated rather than removed, so
  existing switches compile; no Dartvel provider throws them, and
  `DVCredentialGuard` still collapses a provider that does, behind its
  refusal floor, which remains the defence for a provider whose lookup
  itself takes time.

- **The processes of a deployment share a store, from `DATABASE_URL`.**
  `DVProcessStores.install` puts `DVQueues` on a database with
  `DVDatabaseQueueAdapter`, unless an adapter was already configured. Outside
  a preview that database is `DATABASE_URL` alone, read through `DV.Secrets`
  -- environment, then systemd credentials, then `.env` -- on a connection of
  its own: `DV.Database` is left for the application to configure, and
  `DARTVEL_DATABASE`, a preview's variable, is ignored, so a production deploy
  copied from a preview's settings does not put its jobs on the preview's
  database. In a preview it is the adapter `DVPreviewServer.start` already
  configured with the preview's own database. Without a store it installs
  nothing; a `DATABASE_URL` it cannot read throws
  `DVProcessConfigurationError` without repeating the URL.
  `scheduleLeaseFor(process)` is a `DVDatabaseScheduleLease` on that database
  for any process that ticks the schedules, and null for one that ticks none
  or was told `DARTVEL_SCHEDULE_LEASE=none`. A declared `cron` process with no
  shared store throws instead of starting: nothing in the process can tell
  whether it is the only cron process, and a second one fires every schedule
  again rather than failing.
- **`DVDatabaseScheduleLease` claims an occurrence in the application's
  database.** A row keyed to the task and the occurrence's instant in UTC in
  `dartvel_schedule_leases`, so the database's uniqueness decides between two
  processes on Postgres, MySQL or a SQLite file; an insert that fails is a
  lost claim only when the row is there afterwards, and otherwise rethrows, so
  the scheduler records it and runs nothing. Held for `hold` (two days) and
  never released.
- **`DVProcessHealth.serve` is the health endpoint of a worker or cron
  process.** `GET` and `HEAD /healthz` answer `200 {"status": "ok", "role":
  ...}`; every other path is 404 and every other method 405, so the port
  serves nothing of the application.
- **`DVProcessConfiguration` reads `DARTVEL_HEALTH_PORT`,
  `DARTVEL_SCHEDULE_LEASE` and `--max-jobs`.** `healthPort` is validated like
  `DARTVEL_PORT` and refused for a web process, which answers on its own
  port. `scheduleLeaseWaived` takes only `none`, and is refused for a process
  that ticks nothing. `maxJobs` is a worker's `--max-jobs`, at least 1, and is
  refused for any other role.
- **`DVQueueWorker.run` returns how many jobs completed and takes `maxJobs`,**
  returning once that many completed or a pass completed none.
- `DVDatabase.configuredAdapter` is the adapter `configure` was given, or
  null, without resolving a tenant's database or throwing.
  `DVTestHarness.unconfigureQueues` returns `DVQueues` to a process that
  configured nothing.
- **Two workers on one database queue no longer run a job twice.**
  `DVDatabaseQueueAdapter.reserve` read the next queued row and then marked
  it by id, so two workers polling one table both read the row before either
  marked it and both ran the job. It now claims the row with an `UPDATE` that
  only matches while the row is still queued and counts the claim only when
  it changed a row; a worker that loses a row reads the next one rather than
  reporting an empty queue.
- **`SqliteDVDatabaseAdapter.file` waits for another connection's write
  lock.** It sets `PRAGMA busy_timeout` (`busyTimeoutMilliseconds`, 5000 by
  default) before anything else, so a web process, a worker and a cron
  process sharing one file wait the milliseconds another write takes instead
  of failing at once with "database is locked".
- **`dartvel.infra` provisions several backend instances, workers and a cron
  unit.** `DVInfraBackendCapabilities` now defaults every flag to true,
  because the generated backend reads `DARTVEL_PORT` and `DARTVEL_ROLE`; a
  flag set false still refuses the declaration, for a backend generated
  before. Backend units bind `dartvel.server.port`, `+1`, `+2`... through
  `DARTVEL_PORT`. With `cron: { enabled: true }` every backend unit is
  `DARTVEL_ROLE=web` and `<app>-cron.service` is `DARTVEL_ROLE=cron`; with
  `enabled: false` every backend unit is `web`, no unit ticks the schedules
  and a note says so (this was refused); with cron unstated the first
  backend unit keeps no role and ticks and the rest are `web`. Worker units
  are `DARTVEL_ROLE=worker` with `DARTVEL_QUEUE`. A unit that used to say
  `DARTVEL_ROLE=backend`, which the backend refuses as unknown, no longer
  does. The Caddyfile balances every instance in one `reverse_proxy` with
  `lb_policy round_robin`, `lb_try_duration 5s` and `fail_duration 30s`, so
  a stopped instance leaves the rotation. `logs.ship` and the container and
  onprem adapters are still refused.
- **A backend process is told its role and port, and refuses what it cannot
  honour.** `DVProcessConfiguration.resolve` reads `DARTVEL_ROLE` (or
  `--role`) as `web`, `worker` or `cron`, `DARTVEL_PORT`, and a worker's
  `DARTVEL_QUEUE` (a comma-separated list, `default` when unset). A port that
  is not a whole number from 1 to 65535 -- empty, signed, padded, hex, out of
  range -- throws `DVProcessConfigurationError` instead of falling back to
  the generated port, and so does an unknown role, a `--role` that disagrees
  with the variable, or a queue named for a process that works none.
  `ticksSchedules` is true for `cron` and for a process given no role, which
  is the whole deployment; a process declared `web` leaves them to the cron
  process.
- **`DVQueueWorker` is the loop a worker process runs.** It works each named
  queue in turns of `batch` jobs, waits `idle` when a pass found nothing, and
  stops when `until` completes. It refuses to start on the process-local
  default queue, which no other process can dispatch to, and with no job
  handler registered, which would dead-letter everything it reserved.
  `DVQueues.adapterConfigured` and `DVQueues.hasHandlers` are new.
- **A schedule can fire once across several processes.** `DVScheduler` takes
  a `lease`, claimed for each occurrence before it runs; `DVCacheScheduleLease`
  claims it with `writeIfAbsent` on any `DVAtomicCacheAdapter` (Redis,
  Memcached), keyed to the occurrence's instant in UTC so timers that land
  seconds apart claim one key. An occurrence another process claimed is
  skipped; a store that cannot be reached runs nothing and records the
  failure rather than running unguarded.

- **What an alert writes reads its value the way Studio shows it.** A firing
  rule's summary -- the first line of its incident, the notification body,
  the pager summary and `DV-ALERT-001` -- printed the raw reading, so an
  incident read "errorBudgetBurn catalog-search is 6.703703703703697, above 6".
  `DVSignalRef.format(value)` is new and writes a burn rate as `6.7×`, a
  latency in milliseconds to a tenth, a crash rate or fleet health as a
  percentage, and a count or metric with at most two decimals, never rounding
  a real value to `0`. The summary uses it for the reading and the threshold
  alike, so a latency threshold keeps its fraction of a millisecond. Only the
  text changed; readings keep their numbers.

- **A service level whose window saw no requests has no budget reading, not
  a full one.** `DVServiceLevels.status` reported `budgetConsumed: 0` when
  samples were read and no request arrived between them, so a service that
  stopped answering showed its whole budget left. It is now null, like
  `errorRate` and `burnRate` already were, and `hasData` is false.
  `DVServiceLevelStatus.requests` is new: the requests the window saw, 0 for
  this case and null with fewer than two samples. `DVErrorBudgetDecision`
  gains `unmeasured`, the levels whose budget could not be read; `hold` is
  unchanged and still holds only on an exhausted budget.
  `DVErrorBudgetReleaseGate` already held a rollout on an unread budget and
  now holds on this one too, saying the level saw no requests rather than
  that it has no samples (`evidence['noTraffic']`).

- **An incident an alert opened is never published under the alert's name.**
  An alert titles its incident after its rule (`Alert catalog-search-burn`)
  and a crash spike after its release, and `DVStatusSnapshot.build` published
  that title the moment anyone posted a public update without renaming the
  incident first. `DVIncident.titleSource` (`alert`, `crash` or `human`, kept
  through storage) records who wrote the title, and `DVIncident.publicTitle`
  is what the snapshot and `DVStatusSubscribers.announce` now use: the title
  as given when a person wrote it, otherwise `Issue affecting <components>`,
  or `Service issue` when none are named. The public update is still
  published; holding it back until a rename would leave the page reading as
  operational during a declared incident. `openIncident` attributes the title
  to its `source`, and `update(title:)` to the update's. An incident stored
  before this change is read as titled by whatever opened it, so an alert
  incident a person renamed before upgrading shows the neutral title until it
  is renamed again.

- **On Android and iOS the application key is in the keyring or it is
  refused; it is never kept in a file.** `DVAppKeyStores.choose` used to hand
  both platforms `DVFileAppKeyStore` under the home directory, which no
  platform key store protects. iOS now gets the Keychain, and Android gets
  the Android Keystore store passed as the new `androidKeystore:` factory
  (`dvAppKeyStoreFor` in dartvel_flutter supplies it). Without one, the store
  is `DVUnavailableAppKeyStore`, and every call on it refuses. Both are
  wrapped in `DVMigratingAppKeyStore`, which moves a key an earlier version
  left at the old file path into the keyring the first time it reads. The
  file is removed only after the keyring copy reads back equal. A keyring
  that refuses, drops or alters the write leaves the file in place and
  throws, and writes go to the keyring alone. A keyring that cannot answer
  throws the new typed `DVAppKeyStoreUnavailable` (store, reason, platform
  status) rather than falling back. `DVAppKeyStores.platform` takes
  `platform:` and `androidKeystore:`, and asks for a Secret Service only on
  Linux. `DVAppKeyStores.legacyFilePath` names the old path.
  `DVDescribedAppKeyStore` lets a store defined elsewhere say where it keeps
  the key.

- **The Keychain store works on iOS, keeps its item on this device, and
  refuses with a reason.** `DVKeychainAppKeyStore` is available on iOS as
  well as macOS. Its item is written
  `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and not synchronizable,
  so it never syncs to iCloud Keychain or restores onto another device.
  Replacing a key updates the item in place: the old delete-then-add could
  lose the key when the add was refused. A failing `OSStatus` is a
  `DVAppKeyStoreUnavailable` from `dvKeychainRefusal`, which names a device
  not unlocked since boot (`errSecInteractionNotAllowed`), a missing
  entitlement, and an absent keychain. `debugItemAttributes()` reads back the
  item's accessibility class and sync flag.

- **An alert's state says who it reached, who it missed and whether it is
  resolving; an incident entry says who wrote it.** `DVAlertState` gains
  `deliveredTo`, `missed` (each unreached user, pager or unresolvable team
  with the reason from the latest attempt), `resolvingSince` and
  `lastNotifiedAt`, all read-only; `DVAlerting.pendingResolves(rule)` names
  the pagers still owed a resolve. `DVIncidentEntry.actor` is kept through
  storage and set by `update(actor:)` and `resolve(actor:)`; the public
  snapshot never carries it.

- **Consent to keep world anchors comes from the application's consent
  records.** `DVConsentSpatialConsent(consent, category:, anchors:)` answers
  `DVSpatialConsent` from `DVConsent`: keeping a world anchor is agreed to
  while the declared category is granted under the policy version in force,
  so a grant recorded under an older version does not count, and sharing an
  anchor is never agreed to here. A category that is required or granted by
  default is refused at construction, since either is a grant nobody gave.
  Its `anchors` store is the one to hand the runtime: a write runs only while
  the agreement holds (`DVSpatialAnchorNotStored` otherwise), and a token read
  after the agreement lapsed is deleted rather than returned. A withdrawal --
  including one `DVConsent` could not record -- deletes every kept token, not
  only the ones an open scene names; `enforce()`, called after `load()`,
  deletes tokens kept under an agreement that lapsed while nothing was
  listening. `privacyAdapter()` is the Data Compliance adapter `xr:anchors`:
  an erasure of the install, or of a user its consent records name, deletes
  the tokens, including when Product Analytics' consent adapter has already
  replaced those ids with the pseudonym; an export lists the anchor ids and
  never a token.

- **A world anchor token that was not stored is not marked stored.** A
  session wrote the token the OS handed back and marked the anchor persisted
  before the write had succeeded, and the session's queue swallowed the
  failure: `isPersisted` said true, nothing was on disk, and the mark stopped
  every later attempt. A failed write now leaves the anchor unpersisted and
  logs an error naming the anchor and, for a `DVSpatialAnchorNotStored`, the
  store's reason -- never the token. Consent is asked again once the OS hands
  the token over, so a withdrawal made while the OS was persisting stops that
  token too. `DVSpatialAnchorStore` gains `ids()`, so a withdrawal or an
  erasure can reach tokens no open scene names; an implementation outside
  Dartvel has to add it.

- **XR: the platform-independent runtime for presenting a scene in space.**
  `DVSpatialCapability` (with `headset()` and `glasses()`) reads a
  capability report strictly: a field not reported is false, and a member
  this version does not know is dropped. `DVSpatialConvention.poseToWorld`
  converts a device pose into the scene's world by change of basis through
  the same matrix a document in that convention gets, and refuses a
  non-unit orientation. Scene nodes carry a typed `DVAnchor` (plane, image,
  hand, world) that round-trips in the document; the graph places an
  anchored node at a rigid frame, hides it, or leaves it at the origin, and
  refuses a mirrored frame. `DVXRDevice` is the adapter contract, one method
  per binding the specification names, with `DVXRFakeDevice` as a strict
  headless device. `DVXRRuntime.present` opens a volume or immersive space or
  says why not (`DV-WINDOW-014`/`015`, `DV-XR-006`, `DV-WINDOW-004`), keeps
  immersive spaces exclusive, and a `DVSpatialSession` asks for the camera
  before passthrough, falls back to a full space lit by the studio with
  `DV-XR-001`, closes the space and the session when the application leaves
  the screen, the camera permission is revoked, the event stream breaks or
  the session ends, persists a world anchor only with consent and only as the
  OS token (`DV-XR-003` when it does not re-localize), delivers hand and
  controller rays in world space and gaze only as a selected node, applies
  the comfort policy (`DV-XR-005`) and reports a sustained frame-rate drop
  once (`DV-XR-007`). No pose, anchor position or light probe reaches a
  report. Presented flat, a scene with anchors or the passthrough environment
  still renders and says so once (`DV-XR-002`, `DV-XR-001`). No native
  binding exists yet on any target.

- **A flag resolution names the rule that decided it, and a debug override
  can reach the whole process.** `DVFlagResolution.rule` is the index of the
  rule that served the value or held the default (`DV-FLAGS-005`/`006`), null
  for a default or an override. `DVFlags.setDebugOverride(flag, value)` and
  `clearDebugOverride` put an override in force for every read in a debug
  build, under any `withOverrides` zone, notify `DVFlags.changes`, refuse a
  value the flag cannot read, and do nothing in a release build.
  `DVFlags.overridesInForce` and `overridesAllowed` are what `resolve` hands
  `evaluate`, so a tool evaluating another context answers as the app does.

- **A preview process starts as a preview or not at all.**
  `DVPreviewServer.start(environment)` returns null and installs nothing
  outside `DARTVEL_ENVIRONMENT=preview`. In a preview it switches capture on
  first, then refuses to start (`DVPreviewStartupException`) when the preview
  settings cannot be read, when `DARTVEL_QUEUE_NAMESPACE` is not
  `preview-<name>`, when `DARTVEL_DATABASE` is missing, does not carry the
  preview's digest or equals `DARTVEL_PRODUCTION_DATABASE`, when
  `DATABASE_URL` cannot be read, or when a members preview has no membership
  check. Only after every check passes are the queues namespaced and
  `DV.Database` configured from `DATABASE_URL` aimed at the preview's own
  database; `DV.Database.configure` then refuses a server adapter naming any
  other database. `wrap(handler)` puts a handler behind the preview's access
  gate. Capture no longer waits for a startup call either: a process whose
  environment says preview captures mail and notifications, and runs no
  undeclared schedule, from its first send, including a job worker that never
  starts a server. Preview deployments now also write
  `DARTVEL_PRODUCTION_DATABASE`, on create and on redeploy.

- **`DVDatabaseConnection` resolves a database from the environment.**
  `DATABASE_URL` (postgres, mysql, sqlite, with `sslmode`) gives the server
  and credentials and `DARTVEL_DATABASE` names the database on it, so one
  preview secret with no database in it serves every branch.
  `DVDatabaseConnection.parse` refuses a server URL that names no database,
  `open()` returns the matching adapter, and printing a connection never
  prints its password.

- **Queues live under `DARTVEL_QUEUE_NAMESPACE`.** `DVQueues` dispatches,
  works, lists and flushes `<namespace>.<queue>` when `useNamespace` sets a
  namespace or, in a process whose environment says preview,
  `DARTVEL_QUEUE_NAMESPACE` names one; outside a preview the variable is
  ignored. A preview therefore never reserves a
  production job and production never reserves a preview's. A process with no
  namespace cannot name a queue under a `preview-` namespace, and a process in
  a preview with no namespace uses no queue at all. Applied in `DVQueues`
  rather than in each adapter, so every adapter gets it. `retry` and
  `discard` still take a job id as given.

- **3D Scenes: the platform-independent runtime.** `DV3DSceneDocument`
  states its units, up axis and handedness, keeps node ids, child order and
  keys a newer version wrote, encodes canonically, and refuses a duplicate id,
  an undeclared asset or a non-finite or zero-scale transform at decode.
  `DVSceneGraph` converts that basis into right-handed Y-up metres and picks
  against each node's true local shape. `DVSceneAssetPolicy` refuses a stored
  key under another tenant, an unlisted host or an undigested asset before any
  request; `DVSceneAssetLoader` verifies the digest and reads models with
  `DVGltf`, which counts triangles and bounds through the node hierarchy
  without decoding geometry. `DVSceneRuntime` drives a `DVSceneRenderer`
  adapter -- one upload per asset, every resource released once, the previous
  scene kept on screen while an update loads, and `DV-3D-001` reported once
  per boot per cause -- and `DV.Test.fake3D()` substitutes the headless
  `DVSceneRecordingRenderer`. No renderer is configured by default: until a
  Flutter GPU adapter exists, every scene presents its poster.

- **A media player and capture runtime that report what the device did.**
  `DVMediaController` is the platform-independent player behind
  `DVBox.video`/`DVBox.audio`: `state`, `position`, `duration`, `buffered` and
  `error` are read-only `DVMediaSignal`s moved only by backend reports. Play is
  not `playing` until the backend says so; a backend that says playing while
  the position stops advancing is reported `stalled`; a position measured
  before a seek completed never moves the scrubber back. Protected content
  with no `DVDrmAdapter` for its scheme is refused before the backend sees it
  (`DV-MEDIA-102`); an adaptive stream on a backend without streaming falls
  back to the source's progressive rendition (`DV-MEDIA-101`) or is refused.
  Background audio requested without the capability declared warns
  (`DV-MEDIA-103`) and pauses with the application. Audio focus
  (`DVAudioFocus`) is taken on play and given back on pause, completion,
  failure, platform loss and dispose.
  `DVMediaCapture` records audio and video into a `DVFile`: the capability
  report is checked before permission is asked, a refusal is
  `DVCapturePermissionRefused` (`DV-MEDIA-104`), `capturing` follows the
  device's confirmations, and backgrounding, a revoked permission or a lost
  device end the session as `DVCaptureInterrupted` with the partial file.
  Recordings are created 0600 in a 0700 directory before the device writes.
  Backends, focus, DRM, permissions and timers are interfaces with fakes.

- **`@DVModel.model3dField(poster:, maxSizeMb:, maxTriangles:)`.** A model
  field that holds a `DVSceneAsset`. `DVModel3DFieldPolicy.validate` refuses
  an upload that is over the size (before parsing it), is not a glTF model, or
  draws more triangles than the budget, with every reason;
  `DVModel3DFieldPolicy.accept` turns a valid upload into the field value,
  pinned to its bytes by SHA-256 and under the tenant's storage key.

- **Scene documents are content.** `DV3DSceneContent` runs scene documents
  through the content workflow as the `scene` kind, and only a published
  version reaches `DV3DSceneStore`; a withdrawal removes it. A
  `DV3DSceneBundle` carries published scenes and their approvals to installed
  applications, decodes every scene before anything is applied, and refuses a
  scene shipped twice or shipped and removed at once; `DV3DSceneBundleInstaller`
  applies a version once and rolls back by forgetting and re-shipping the
  previous bundle. A document's keys from a newer version now encode in sorted
  order, so a scene read back from the workflow encodes to the same bytes.

- **Schema Evolution's tracker and Backend Release Management agree on where
  a migration stands and whether it may contract.** Verification is now its
  own recorded state: `DVSchemaEvolution.verify` records that every chunk
  agrees for the whole window, a discrepancy recorded afterwards takes it
  away, and the tracker reports `DVReleaseMigrationPhase.verified` while it
  stands. Reads then move with `switchReads`, in a release of their own,
  while both shapes are still written (`readSwitched`). The contract, which
  stops writing the old shape, now reports `contracted` rather than
  `readSwitched`. Before, a rollback planned against the tracker could restore
  a release that reads a column nobody writes any more. The contract and the
  later drop are decided by `DVContractDecision`, the same decision
  `DVContractStepGate` makes, so a contract the gate holds because the release
  being replaced still reads the old shape is refused by the tracker too.
  Before, the tracker contracted straight from verify. A saved state that has
  no verification recorded reads as not verified.

- **A Platform Memory arena can be lent to a worker.** `DVPlatformMemory` is
  a `DVWorkerLendable`, so `DV.Workers.run(task, input: slice.addresses,
  lend: [arena])` hands a worker an arena's addresses and the worker writes
  in place, which the caller reads through the slice without a copy. While
  lent, `reset()`, `dispose()` and lending it again throw. An address is not
  a Dart view, and the native backing frees a segment when its last view is
  collected, so an arena disposed under a worker was a use-after-free, and
  one reset under it handed the worker's bytes out again. The pool keeps the
  arena reachable until it gives it back: with the worker's answer, or, for a
  cancelled or timed-out run, only once the isolate has exited. A disposed
  arena cannot be lent.

- **Expand/contract runs as phases with gates, and its backfill is a
  verified, throttled job.** `DVSchemaEvolution` walks expand, dual-write,
  backfill, verify and contract, and refuses a release that already ran a
  phase, because each phase is its own deploy. The read switch needs every
  chunk backfilled, every chunk verified, and no dual-write discrepancy inside
  the whole verification window (`DV-SCHEMA-004`, `DV-SCHEMA-007`); the
  contract, and the later drop of the old column, are refused while a client
  on a protocol older than the expand's still calls (`DV-SCHEMA-005`), and a
  missing client histogram is refused rather than read as none.
  `DVSchemaEvolutionStore` keeps the state in the database, and its
  `phaseSource` answers Backend Release Management's `DVMigrationPhaseSource`
  through `DVSchemaEvolution.releasePhase`. `DVBackfill` copies a column in
  chunks by key and records each chunk after writing it, so a restart resumes
  after the last one and a pause holds across restarts; `verify` hashes each
  recorded chunk on both shapes -- a swapped pair of values is caught where a
  count agrees -- names a mismatched chunk (`DV-SCHEMA-004`) and reports a
  chunk that verified and then diverged as a dual-write discrepancy
  (`DV-SCHEMA-007`). `DVBackfillThrottle` starts at the
  `dartvel.database.tier` rate (500, 2,000 or 10,000 rows/s), halves when
  replica lag or write latency crosses `dartvel.database.backfill`'s budget,
  steps back up by a tenth of the starting rate while under it, and reports
  staying below its floor past its patience once (`DV-SCHEMA-003`).
  `DVSchemaBackfills` runs a backfill as slices on `DVQueues`, each queueing
  the next, and a paused one stops queueing itself.

- **Platform memory: a budget reserved once and handed out arena-style.**
  `DVPlatformMemory` reserves its budget up front in power-of-two segments
  (native heap through FFI on native targets, typed data on web) and hands
  out `DVInt`/`DVDouble`/`DVBool` scalars and `MemorySlice` lists over
  int8..int64, float32 and float64 storage. A list larger than a segment is
  chunked with shift-and-mask indexing and never split when it fits one.
  `reset()` makes the arena reusable and invalidates every handle given out
  before it, including a `transformAsync` that was waiting to resume;
  `dispose()` releases it. `securedBytes` reports what was granted, and less
  than asked is recorded as `DV-MEMORY-001`; an exhausted arena throws
  `DV-MEMORY-002` without consuming anything, `int64` on web-js throws
  `DV-MEMORY-003`, and `touchPages` on a mobile or embedded target is refused
  as `DV-MEMORY-004`. `DVMemory.allocate` applies `dartvel.memory` defaults,
  per-target ceilings and device-profile overrides, and registers each arena
  for aggregate usage. The four codes are registered, and the registry check
  now reads codes the specification lists in a text block as well as tables.

- **A sweep or erasure no longer removes a row rewritten after it was read.**
  `DVPrivacy.sweepRetention` read the expired rows, then deleted or
  anonymized each by key alone, so a session renewed between the read and
  the write was removed anyway, and its history and captured changes with it.
  An erasure had the same gap: a row moved to another customer after the walk
  was deleted as the subject's, and a kept row anonymized from a stale read
  took the version the rewrite already held, so the writer that raced it
  could save the erased value back without a conflict. Each write now applies
  only at the version read (a sweep also requires the retention timestamp it
  read), and history purge and capture follow only a write that applied. A
  sweep leaves a contended row for the next run, reports it in the new
  `DVRetentionSweep.skipped`, and counts it in `remaining` while it is still
  expired. An erasure, `replayErasures` and `DVOfflineStorePrivacyAdapter`
  read the row again and erase it at its new version while it still belongs
  to the subject; a row that no longer does is left alone and kept out of
  what record adapters are handed.

- **`DV.Workers` runs on web workers in a browser.** A web build now picks a
  web worker per task wherever the page has `Worker`, and runs inline only
  where it does not. The page sends the task's registered name and its input
  to a worker script -- `DVWorkerTasks.script`, compiled from an entry that
  registers the same tasks and calls `dvWebWorkerMain` from
  `package:dartvel_core/web_worker.dart` -- and a task that is not registered
  or an input that cannot be cloned fails by name before a worker is started.
  Cancelling or timing out terminates the worker, and a script that fails to
  load, or an error nothing in the worker caught, is a crash rather than a
  page waiting forever. The pool is sized from `navigator.hardwareConcurrency`.
  Exercised end to end by compiling a page and a worker with dart2js and
  running them under Node with a `Worker` built on `worker_threads`; that
  proves the runner through dart2js's real interop and says nothing about any
  one browser. It found that reading a task through the pool's erased types
  was a covariance TypeError in dart2js on the first run.

- **What a web worker and its page say to each other.** A web worker is a
  separately loaded script that cannot be handed a Dart function, so a task
  crosses by a name registered on both sides with `DVWorkerTasks.register`,
  and one name for two functions is refused. `dvWorkerUnportable` names the
  first value structured clone would refuse and where it sits -- a class
  instance, a function, a map keyed by something other than a string --
  where a browser throws a `DataCloneError` naming nothing.
  `dvWorkerHandle` is the worker's side of a request: progress, then a value
  or a failure, always a final answer, including for a task the worker does
  not have, a result that cannot be cloned back, and a request it cannot
  read. `dvWebWorkerCapability` reports a web worker as supported with
  limitations and shared memory only on a cross-origin-isolated page, and
  `DV-WORKER-004` is logged once when bytes were copied because it is not.

- **Native memory lent to a worker by address.** `DVWorkerBuffer.allocate`
  gives zero-filled memory outside the Dart heap, and
  `DV.Workers.run(task, input: buffer.lease, lend: [buffer])` hands a worker
  its address: the worker, or native code it calls, reads and writes it in
  place, and the caller sees the writes without a byte copied either way. A
  buffer is passed, not shared -- while it is lent the caller cannot read it,
  free it or lend it to a second run, which throws in the caller's frame. It
  comes back with the worker's answer, but a run that was cancelled or timed
  out keeps it until its isolate has actually exited, because that isolate
  may still be writing and memory freed under it would crash somewhere else,
  later. A blocking native call made on a worker leaves the caller its event
  loop. Web builds get the same names, which refuse, and
  `capability.zeroCopyNative` is false there.

- **`DV.Workers`: declared offloadable work on a bounded pool.**
  `DVWorkers.run(task, input: ..., onProgress:, cancellation:, timeout:)`
  runs a top-level or static `DVWorkerTask` on its own isolate on the VM, and
  its future always completes exactly once -- with the value, with what the
  task threw, cancelled, timed out, or as a crash when the worker ended
  without answering, including a worker that exited, died of an uncaught
  asynchronous error, or awaited something nothing could complete. Input,
  result or captured state that cannot cross the boundary fails by name
  (`DV-WORKER-002` for a capture) and frees its slot. Cancelling or timing
  out kills the isolate rather than forgetting it, and the slot is held until
  the isolate has actually exited, so the bound counts threads that are
  really running. The pool is sized from a `DVWorkerProfile` -- one core left
  for the UI, never more than eight -- rather than from a number the
  application sets, and saturation is logged once per episode as
  `DV-WORKER-005`. `DVCancellation.until(signal, ended)` binds a run to a
  lifecycle so no progress or result reaches an owner that has gone. Where
  there are no threads the pool runs work inline and says so once through
  `DV.log` as `DV-WORKER-001`; `DVWorkers.capability` reports which mechanism
  carries the work and whether memory is shared or copied.

- **A retention sweep's deletes reach the capture log and the warehouse.**
  `DVPrivacy.sweepRetention` removed and anonymized expired rows with SQL of
  its own beside `DVRecordTable`, so no change was captured: a warehouse fed
  by `DVCaptureConsumer` kept exactly the rows the source removed for
  retention, an anonymizing sweep left the personal values standing there,
  and the capture log kept every earlier value of both. The same was true of
  an erasure with no `DVCapturePrivacyAdapter` registered, of
  `replayErasures` after a restore, and of `DVOfflineStorePrivacyAdapter`
  over a captured table. Each removal now purges the log's values for the
  row and captures an erased delete, or the anonymized row, through the new
  `DVCapture.recordErasure` -- once per row, since the walk leaves a record
  to the capture adapter when one is registered -- while sweeps stay batched
  and resumable and `planRetention` still captures nothing. Separately, an
  erasure captured the delete of a row already gone at version 0, which
  `DVWarehouseSink` rightly ignores as older than the row it holds, so an
  erasure only reached the sinks the adapter erased directly; the delete is
  now one version past the newest the log or the removed row knows of.

- **A transaction belongs to the flow that opened it.** The active
  transaction was a static field, so two requests served by one isolate found
  each other's: a `DV.transaction` in one joined the other's open transaction,
  one request's failure ran the other's compensations, and `afterCommit` work
  fired on the wrong commit or not at all. The transaction now lives in the
  zone its body runs in, so nesting within one flow still joins -- through
  every await, timer and microtask the body schedules -- and an unrelated flow
  never does. `DVTransactionRunner.activeContext` is null once the transaction
  has committed or rolled back, including to work the body left unawaited, and
  `afterCommit` callbacks and compensations run outside the transaction: a
  `DV.transaction` opened from one is a new transaction rather than a join onto
  one that is over, whose callbacks were silently dropped. `isolated: true` is
  unchanged.

- **Schema changes are classified by the adapter, and planned.** A schema
  change is described (`DVAddColumn`, `DVAddIndex`, `DVAddNotNull`,
  `DVChangeColumnType`, `DVRenameColumn`, `DVDropColumn`, `DVCreateTable`,
  `DVRawSchemaChange`) and `DVDatabaseAdapter.classify(change)` answers
  `instant`, `online` or `blocking` for the server the adapter is connected
  to, version included: PostgreSQL (a default is a rewrite before 11,
  `NOT NULL` is online from 12), MySQL 8 (with the point releases that brought
  `INSTANT`), and SQLite/Turso from the library actually linked. A MariaDB or
  pre-8 MySQL server, the in-memory adapter and hand-written SQL classify
  nothing. `DVSchemaPlanner` treats an unclassifiable change as blocking
  (`DV-SCHEMA-006`), refuses a blocking type change as written and plans its
  expand/contract instead -- only when the expand itself does not block, and
  saying what the contract step will cost (`DV-SCHEMA-001`). `DVSchemaDeployGate`
  refuses a blocking change against production without an override that
  carries a reason, and returns the record to log (`DV-SCHEMA-002`).
  `DVSchemaSnapshot` carries a production server's provider, version, columns
  and row counts, so a plan rehearsed against it classifies as production
  would. `classify` is an extension over the adapter contract rather than a new
  abstract member, so adapters written elsewhere keep compiling; one that
  implements `DVSchemaClassifier` teaches the planner.

- **Alerting, service levels and status pages, as a runtime.** A
  `DVServiceLevel` samples cumulative counts from a source that already exists
  and reports burn rate over a trailing window and budget consumed scaled by
  how much of the window was observed, so ten minutes of history is ten
  minutes of the month; a restart in either count restarts both, and
  `DV-ALERT-003` is raised once per exhaustion. `DVErrorBudgetGate` reads
  exhausted levels before a deploy. `DVSignalRef` resolves metrics (missing
  when unregistered, no data when quiet), nearest-rank trace percentiles,
  crash rate from release health, a level's two-window burn, and
  application-registered queue, kiosk and quota readers. `DVAlerting` moves a
  `DVAlertRule` through pending and firing only after a positive
  `forDuration`, resolves after the signal has stayed clear (five minutes at
  least, so a hovering signal pages once), delivers through
  `DV.Notifications` to users and teams and through `DVAlertPager` adapters
  (`DVPagerDutyPager`, Events API v2) under one dedup key per episode, retries
  only the targets that missed a firing and keeps a refused resolve queued
  until the pager takes it (`DV-ALERT-001`, `002`, `006`), opens a
  `DVIncident`, and reports rules with no target or that fire on most days
  with no action taken (`DV-ALERT-005`). `DVStatusSnapshot` publishes
  component health without check detail and only public incident updates;
  `DVStatusPageClient` serves the last snapshot marked stale with the time it
  was true when the application is unreachable, errors or hangs
  (`DV-ALERT-004`); `DVStatusSubscribers` announces public updates.

- **Erasure, subject-access export and retention, as a runtime (`DVPrivacy`).**
  Each model declares how its rows reach the person they belong to —
  `DVSubject.self`, `.field(column)`, or `.through(column, parent:)` for a row
  that belongs to somebody through another row — and the walk over those
  declarations is resolved before anything is changed, so a row reached
  through a parent the same erasure deletes is still found. Personal data no
  subject path reaches is refused at construction (`DV-PRIVACY-001`); personal
  data with no retention is a warning (`DV-PRIVACY-002`). `erase` removes a row
  outright even from a soft-delete table, because a row marked deleted still
  holds everything it held; deletes the change log of every erased or
  anonymized row, because a log entry holds earlier values and a revert would
  put them back; and removes a sensitive field's ciphertext rather than
  trusting a key it cannot destroy. A row kept under `DVRetain(years:,
  because:)` is anonymized, names the subject by pseudonym, bumps its version
  so a writer holding the old row conflicts instead of re-saving it, and is
  reported with its `because:` (`DV-PRIVACY-003`). An adapter the erasure could
  not reach makes it incomplete (`DV-PRIVACY-009`), never a quiet success. The
  signed receipt names the subject by pseudonym and stops verifying the moment
  a field of it is edited. A tombstone log lets `replayErasures` erase a
  subject again when a backup is restored (`DV-PRIVACY-005`). `export` walks
  the same graph and leaves out another subject's identifier
  (`DV-PRIVACY-006`). Retention sweeps run in resumable batches, preview with
  `planRetention`, and let a longer retention hold what a shorter one would
  delete (`DV-PRIVACY-007`, `DV-PRIVACY-008`). Erasures and sweeps run on
  `DVQueues`; every export and erasure is recorded through Record History by
  pseudonym. `DVOfflineStorePrivacyAdapter` erases a device's copy, queued
  writes included.


- **Semantic search, as a runtime (`DVSemanticIndex`).** Search over a
  model's records by meaning, built on what already exists: writes enqueue an
  embedding job on `DVQueues` and embed nothing inline, keyword and hybrid
  modes use the model's `DVSearchProvider`, and `DVAIEmbedder` wraps any
  `DVAIAdapter`. Keyword stays the default mode. There is no default
  embedder (`DV-SEMANTIC-001`): vectors from two models are not comparable,
  so an index is a generation named after its embedder, dimensions and
  chunking. A new embedder builds its generation alongside the old one
  (`DV-SEMANTIC-003`); writes land in both, queries keep answering from the
  old one, embedded with the old model, until `backfill(complete: true)`
  switches over, and a backfill that fails part-way resumes rather than
  re-embedding what it already did. Vectors of another length are refused.
- **Scope goes into the vector query.** A k-nearest query filtered afterwards
  shows one tenant another's rows or none of their own, so a tenant- or
  policy-scoped model on an adapter that cannot filter is refused
  (`DV-SEMANTIC-002`), and
  expressible predicates are pushed down. Every loaded row is still checked
  against the caller's tenant and policy, whatever the adapter was asked to
  do. What only a policy can decide is post-filtered with refill up to a
  bound, and a page cut short by that bound says so (`bounded`,
  `DV-SEMANTIC-005`) rather than looking complete. Long fields are chunked,
  a record is returned once with the chunk that matched, and `retrieve`
  hands an AI feature rows without sensitive fields; a sensitive field cannot
  be embedded at all. A record whose embedding job dead-lettered is reported
  by `absentRecords()` (`DV-SEMANTIC-004`), since nobody reports a result
  they never saw. Embedding costs are recorded on a `DVMeters` counter, and a
  tenant past a blocking limit is refused (`DV-SEMANTIC-007`) before the
  query is embedded, not quietly answered by keyword search.
  `DVInMemoryVectorAdapter` is the reference adapter for development and
  tests; pgvector and the search services' vector APIs are not built yet.

- **Organizations, memberships and invitations, as a runtime
  (`DVOrganizations`).** A tenant stays the data boundary and an organization
  is the group of people on it: one organization per tenant, refused a second
  (`DVTenantAlreadyOrganized`), and a tenant with none is a personal tenant, on
  which resolving a membership is `DV-ORG-006` rather than a quiet "no role".
  Renaming, transferring and closing never touch the tenant, so a personal
  tenant becomes an organization by creating one on it. Roles are typed
  (`DVOrgRole`), ordered by declaration, and refuse to compare across two
  declarations; an undeclared name is `DV-ORG-001`. `DVMembership.grants`
  checks the organization as well as the rank, so an owner of one organization
  is nobody in another, and it is what an `authorization` policy calls.
  Invitations are `DVAuthTokens` magic links or passcodes: single use,
  expiring by the organization's clock as well as the token store's, never
  stored, bound to the invited address (a forwarded link is refused and spent,
  and the invitation stays pending to resend), refused for an existing member
  (`DV-ORG-002`) and for a role above the inviter's own. Seats are a query over
  memberships under a declared rule (every member, at roles, active within a
  period) and a `DVLevelLimit` for `DV.Meter`; a refused acceptance is
  `DV-METER-004`. Counting and joining run under one lock per organization, so
  five acceptances racing for two seats admit two. The last owner cannot leave
  or be demoted, including by two owners demoting each other at once
  (`DV-ORG-003`). Transfer promotes the successor before demoting the owner and
  rolls back with an enclosing `DV.transaction`; closing is restorable within a
  grace period and refuses work meanwhile (`DV-ORG-004`). Verified SSO domains
  join at their declared role, exact domain only (`DV-ORG-005`). Every
  membership change carries its actor and transaction in Record History.

- **Crash reporting and release health, as a runtime (`DVCrashReporting`).**
  A crash is written to disk by the handler, synchronously and with nothing
  awaited, and sent by the next launch: a handler runs in a process that is
  already going down, and a write that waits for a round trip finishes after
  the process does. Recovery marks a report sent before deleting it, so a
  process that dies between the two does not send it twice, and a record cut
  short by the crash that wrote it is dropped and named (`DV-CRASH-005`) rather
  than sent half-read. Breadcrumbs are a ring buffer redacted on the way in —
  the logger's key list as substrings, fields declared sensitive as exact names,
  and resolved secret values in every string — so a card number in a backend
  call's payload never reaches the stored bytes. Reports group by error type
  and the top application frames with framework frames trimmed, never by
  message or line, so an id in a message does not split one bug and the same
  message from two places does not merge two; an override fingerprint wins
  where the default is wrong. Past a per-release limit a device's crashes are
  counted but not written (`DV-CRASH-004`), and the count is kept in the store
  because a crash loop is a sequence of restarts. Non-fatal errors are sampled
  (`DV-CRASH-008`); crashes never are. `DVHangWatchdog` files one hang per
  freeze (`DV-CRASH-007`). `DVReleaseHealth` counts crash-free sessions and
  users from sessions that started — a device offered a release that never
  opened it is in its cohort and not its denominator — and
  `DVReleaseHealthGate` holds a rollout when any cohort falls below threshold,
  even inside a healthy release average (`DV-CRASH-010`). Reports stored as
  files on `dart:io` targets and in memory elsewhere.
- **Outbound webhooks (`DVWebhooks`, `DV.Webhooks`).** Events are declared
  (`DVWebhookEvent`) and emitting a name that is not declared is refused
  (`DV-WEBHOOK-006`), so the catalog a customer reads cannot drift from what
  the code sends. A payload is serialized once at emit: a model through
  `toPublicJson`, so its sensitive fields are absent by construction, with the
  event's declared sensitive fields removed wherever they appear in a map.
  Each delivery is signed with HMAC-SHA256 over `timestamp.body`, the key read
  from `DVSecrets` at every attempt, and a rotation sends both signatures only
  until its overlap ends (`DV-WEBHOOK-007`) — a retry after that is not signed
  with the rotated-out key. Delivery rides the job layer and goes out through
  `DV.Http`, one queue per subscription, and a job always attempts the oldest
  undelivered delivery for its endpoint: the queue re-queues a failed job at
  the back, so a job that named its own delivery would have let event 2
  overtake a failing event 1. Subscriptions drain concurrently, so an endpoint
  that takes thirty seconds to answer delays its own deliveries and nobody
  else's. A delivery that exhausts its attempts is dead-lettered
  (`DV-WEBHOOK-004`) and the next proceeds; an endpoint that keeps failing is
  disabled, its owner told through `onDisabled`, and its queue flushed
  (`DV-WEBHOOK-003`). The endpoint address is untrusted input: it must be
  HTTPS, and it is refused when it resolves to a private, loopback,
  link-local, carrier-grade NAT, reserved or cloud-metadata address — IPv4
  mapped or embedded in IPv6 is judged as the IPv4 address it is — both at
  subscribe time and again at every attempt, since DNS can change in between,
  and every redirect hop is checked the same way (`DV-WEBHOOK-002`). Every
  delivery is recorded; the payload is dropped after `retention` while the
  record is kept, and a replay past the window is refused (`DV-WEBHOOK-005`)
  rather than sent with an empty body.


- **Sessions, as a runtime (`DVSessions`).** A session is a record of a
  signed-in device, and its token is a bearer credential, so the store holds
  only the token's hash: a dump of the session table is not a list of working
  sessions. The token is reissued on every privilege boundary — `rotate`,
  `elevate` (claims) and `completeMfa` (second factor) — and the old one stops
  authenticating in the same write, because a stable identifier across a
  boundary is session fixation. Revocation is checked on the next request, so
  `revoke(id)` and `revokeOthers(token)` sign a device out at once rather than
  at expiry (`DV-SESSION-002`). Idle and absolute timeouts both apply, and
  rotation keeps the original sign-in time, so a session kept alive by
  rotating still ends. `list(userId, currentToken:)` shows every live device,
  newest first, by a listed id that is never the token. Memory and
  `DVDatabaseSessionStore` drivers; the database one issues only the SQL the
  in-memory adapter runs, so it works with no database configured and on
  SQLite alike.
- **`DVMfa` is a policy, not a sign-in method.** `DVMfa.required` needs a
  second factor at some point in the session and `DVMfa.recent(window)` needs
  one within the window — step-up, which is what a payout wants.
  `requireMfa(token, policy)` answers with the session, `DVMfaRequired`
  (`DV-SESSION-001`) when the factor is missing or stale, or `DVSessionInvalid`
  when there is no live session to ask about.
- **Second factors: TOTP and recovery codes (`DVSecondFactors`).** TOTP per
  RFC 6238, checked against the RFC's own test vectors, with a provisioning
  URI for a QR code. Every account records the last time step it accepted and
  advancing it is a compare-and-set in the store, so the same six digits
  cannot sign in twice — not inside their window, and not from two requests
  racing. The secret is sealed with `DVFieldCipher` and never stored as the
  base32 an app is shown; enrollment stays pending until a code proves the app
  has it, and that code cannot then sign in. Recovery codes are kept only as
  salted HMACs, shown once, spent on use, and replaced wholesale on
  regeneration; a `DVRecoveryCodes` printed into a log prints a count.
- **`DVSessionCookie` sets the session cookie with attributes an application
  cannot weaken:** `HttpOnly`, `SameSite=Lax` or `Strict`, and `Secure` with a
  `__Host-` name outside development. `SameSite=None` is refused as a
  configuration error naming the setting (`DV-SESSION-003`) rather than set as
  a quietly cross-site cookie.
- **Offline-first stores, as a runtime (`DVOfflineStore`).** A model's writes
  go to a local `DVRecordTable` at once — so the same read and write calls
  work in a tunnel as on Wi-Fi — and to an ordered mutation log that `replay`
  sends to the server. The failures it exists for are the silent ones, and
  each has a test that fails when the guard is removed: two replays started
  by one reconnect share one run instead of sending the log twice; a mutation
  whose acknowledgement was lost is resent with the same id and the server
  side (`DVRecordTableRemote`) applies it once; a transient failure stops
  replay rather than sending later writes ahead of an earlier one; a write at
  the log's bound — by count or by the age of the oldest queued write — is
  refused with `DVOfflineQueueFullError` (`DV-OFFLINE-002`) and nothing
  queued is dropped; a permanent refusal moves to the dead letters
  (`DV-OFFLINE-003`) and replay continues. Conflicts use the `DVConflict`
  vocabulary record history already has, and `DVConflict.ask` is refused for
  an offline model (`DV-HISTORY-002`), since offline there is nobody to ask.
  `lastWriteWins` compares the declared clock rather than arrival order, and
  `DVOfflineClock` stamps writes with the offset the server last reported, so
  a device with the wrong date does not win every conflict
  (`DV-OFFLINE-004`, once). Each record has a `DVSyncState` — pending,
  syncing, synced, conflicted or rejected — readable and watchable. A
  memory-backed store says it will not survive the application closing
  (`DV-OFFLINE-001`). Not yet generated from `@DVModel(offline:)`: see the
  specification's status for what is absent.

- **Feature flags, as a runtime: `DVFeatureFlag` and `DVFlags`.** A flag
  answers from one pure function of a rule set and an evaluation context —
  identity, tenant, device, organization role, app version, platform, locale
  and declared attributes — so a phone and a backend function given the same
  two reach the same answer. A read resolves a debug-only override, then the
  synced `DVFlagRules`, then the default compiled into the build; with nothing
  synced it answers the default and says so once (`DV-FLAGS-001`). A
  percentage rollout buckets on the first eight bytes of
  `SHA-256("key:subject")` mod 10,000, so a person keeps their answer across
  devices and reinstalls, two 10% flags pick different tenths, and raising a
  percentage only adds people; a rollout with no subject holds the default
  rather than rolling a die (`DV-FLAGS-005`). A rule value of the wrong type
  holds the default instead of being coerced (`DV-FLAGS-006`) — `"true"` is not
  a bool and `2.5` is not an int. Stale rules stay in force and report past
  `maxAge` (`DV-FLAGS-009`), because a kill switch that expires back to on is
  worse than one a day old. `onNextLaunch` pins a flag for the process,
  `withOverrides` scopes overrides to a zone so a test's flags never leak, and
  an exposure is recorded once per flag per context per session, or reported
  as withheld when consent is (`DV-FLAGS-007`). `@DVFlags()` and `@DVFlag` are
  the declarations the generator reads.

- **`DV.Http`: outbound HTTP with the failure paths built in.** Declared hosts
  (`DV.Http.declare`, or the `dartvel.http.hosts` block through
  `declareFromConfig`) carry a base URL, a bearer credential named by secret
  and resolved through Secrets when the request is sent, a timeout, a retry
  policy, a circuit breaker and a concurrency limit. Requests and responses are
  the same WinterCG `Response` and `Headers` the inbound side uses. Retries are
  idempotency-aware: `GET`, `HEAD`, `PUT` and `DELETE` retry on 429, 5xx and
  transport failures; a `POST` retries only with an idempotency key, sending
  the same key each time, and asking to retry one without a key sends it once
  and logs `DV-HTTP-003`. An open breaker fails fast with a typed error naming
  the host and when it will try again (`DV-HTTP-002`), and lets exactly one
  probe through after its cooldown. A timed-out request keeps its pool slot
  until it really finishes, and its later failure is observed rather than
  escaping as an uncaught error. A call inside a span sends a `traceparent`
  for a child span. `DV.Test.fakeHttp` answers by host name, refuses any
  request no stub answers (`DV-HTTP-004`), and replays fixtures recorded from
  real responses.

- **Usage metering, as a runtime (`DVMeters`).** A `DVMeterDefinition`
  records against the current tenant — never the process — so each customer's
  total is theirs, and two instances on one database see one number. Every
  recording carries an idempotency key, from the call or from a
  `DVMeters.withIdempotencyKey` scope (the request or job id), and a key seen
  before is discarded (`DV-METER-002`) — including a late retry that would
  otherwise land in the next period; a recording with no key is refused
  rather than given a generated one that differs on the retry. A limit needs
  a declared behaviour (`DV-METER-005`): `block` refuses and does not count,
  `throttle` counts and admits, `allowAndBill` counts and reports the overage,
  each raising `DV-METER-004`. Enforcement is serialised per tenant and meter,
  so ten simultaneous calls against a limit of three admit three. `notifyAt`
  thresholds are announced once, as they are crossed (`DV-METER-003`). Usage
  lands in the tenant's billing period, falling back to the calendar month
  and saying so (`DV-METER-010`); periods are half-open, a resolver answering
  a period that does not contain the instant is refused, and a late record is
  accepted into its closed period within the grace (`DV-METER-007`) or counted
  in the open one after it (`DV-METER-008`). Gauges bill on their average or
  peak. `DVLevelLimit` checks a level such as seats by querying it and writes
  nothing. `DVMemoryMeterStore` and `DVDatabaseMeterStore`, tested on the
  in-memory adapter and SQLite.

- **Metered usage reaches the billing provider (`DVMeterReporter`).** A
  closed period's usage is sent through `DVBillingProvider.recordUsage` under
  a key made of the tenant, the meter and the period, so a report sent twice —
  or retried after a response was lost — is billed once. A period is refused
  while it can still receive usage, before its end plus the grace, because a
  report sent then leaves out whatever arrives late. A gauge is billed as a
  whole number rounded up. A period with no usage sends nothing; a meter with
  no price on the tenant's plan is counted and not billed (`DV-METER-009`). A
  report that fails, or a tenant with no billing customer, is queued rather
  than dropped (`DV-METER-006`), and `retryPending` sends the queue again;
  `DVDatabaseMeterReportQueue` keeps it across restarts and instances.
  `reconcile` lists where Dartvel's figure and the provider's differ, per
  tenant per meter, and changes nothing.

- **Versioned writes, record history and soft delete, as a runtime
  (`DVRecordTable`).** A write carries the version it read and lands through a
  conditional `UPDATE ... WHERE _dv_version = ?`, so a write against a row that
  moved is refused with `DVConflictError` (`DV-HISTORY-001`) holding what this
  session wrote, what the row holds and what was read — instead of silently
  replacing the change that moved it, which is the lost update both writers
  would have seen as success. A write to an existing row with no version read
  is refused for the same reason. `DVConflict` resolves a conflict when the
  caller says how: `ask` (the default, and not a legal offline strategy),
  `serverWins`, `lastWriteWins`, `fieldMerge` and a typed `resolver`.
  `history: DVHistory(keep: ...)` records each change's actor, tenant,
  transaction and changed fields, with `sensitive` fields recorded as changed
  and never as values — the history table is checked for the plaintext, not
  just the returned object. A change whose entry cannot be written is undone
  (`DV-HISTORY-005`). `revert(to:)` adds a change rather than rewinding, keeps
  every entry in between, reports the sensitive fields it could not put back
  (`DV-HISTORY-003`) and takes the same version check as any write.
  `softDelete` marks rather than removes; `restore` is refused when a live
  record holds a unique field (`DV-HISTORY-006`). Inside `DV.transaction` every
  write registers its own inverse, so a later failure takes the write and its
  entry with it. Tested on the in-memory adapter and SQLite; the statements are
  the subset Postgres and MySQL already run.

- **A transaction has an identifier: `DVContext.transactionId`.** The same
  for every context in one unit of work — a nested call joins the outer one —
  and different between two, so a history entry can name the transaction that
  wrote it.

- **A Postgres server that declines TLS no longer breaks the connection that
  asked.** `sslMode: prefer` is the default and its whole purpose is to ask
  for TLS and carry on without it — the ordinary shape of a local or
  containerised Postgres that was never given a certificate. Asking means
  listening to the socket for the single byte the server answers with, and a
  `Socket` is a single-subscription stream. When the answer is `S` the socket
  is replaced by a `SecureSocket`, which is a new stream, so the adapter could
  listen to it; when the answer is `N` the code carried on with the *same*
  socket and the adapter's first act — `connection.input.listen(...)` — threw
  `Bad state: Stream has already been listened to`. The mode whose job is
  falling back to plaintext could not produce a usable connection at all, and
  the state error masked whatever the server had really said, so every
  failure in that path reported the same Dart-level symptom instead of its
  cause. The subscription that read the answer now stays and feeds the stream
  the adapter reads, which is what the MySQL adapter had already been doing
  for the same reason. Bytes the server sends in the same segment as its
  refusal are relayed rather than dropped.

- `MemoryDVDatabaseAdapter` runs the SQL Dartvel itself issues, so the
  framework can be run and tested without a database. It understood four
  statement shapes -- `select 1`, `select * from t`, an unscoped insert and an
  unscoped delete -- and threw `ArgumentError` on everything else, which meant
  the development adapter could not back the framework's own surfaces:
  `DVPageStore`, `DVDatabaseCacheAdapter` and `DVDatabaseQueueAdapter` all
  failed on their first statement. Studio rendered "Could not read pages"
  where the pages should have been, and `DVTest.fakeDatabase()` was a fake no
  Dartvel code could use. It now interprets `CREATE TABLE`/`DROP TABLE`,
  `INSERT` (including an explicit `rowid`), `UPDATE ... SET ... WHERE`,
  `DELETE ... WHERE`, and `SELECT` with `DISTINCT`, a column subset,
  `COUNT(*) AS alias`, `WHERE` conditions joined by `AND` over
  `= != <> < <= > >= IS NULL IS NOT NULL`, multi-key `ORDER BY` with `rowid`
  and `ASC`/`DESC`, `LIMIT` and `OFFSET` -- binding `?` in the order the
  statement writes it, and following SQL's rule that a comparison against
  null never matches. The cache and queue adapters are now held to the same
  shared contracts on it that they are on SQLite.

  Anything outside that subset -- a join, a subquery, `OR`, SQLite's FTS5
  `MATCH`, `ALTER TABLE` -- still throws, and the message now names the
  statement it refused. An in-memory adapter that guessed at a query it had
  not parsed would be worse than one that cannot run it: wrong rows look
  exactly like right ones.

- A kiosk says when it blocks a route. `routes.allow` was parsed, scanned by
  doctor and given `DV-KIOSK-006` for a route being blocked, and the redirect
  that did the blocking reported nothing -- so a kiosk sending `/admin` back
  to its home page looked exactly like a link that was wrong.
  `DVKioskDegradation.routeBlocked` is the member that names it, and it was
  assigned nowhere until now. The block is logged at `debug`, the level the
  registry gives that code, with the route and where it went.
- An exit result carries the degradation rather than a code spelled out
  beside it. `DVKioskExitResult.degradation` is `lockedOut` after
  `maxAttempts`, `noPolicy` in a build with no kiosk policy, and `none`
  otherwise; `code` derives from it. The codes were string literals written
  next to the enum members that mean the same thing -- two places to change
  and one of them silently stale -- and `DVKioskDegradation.lockedOut` was
  assigned nowhere at all, so a caller could only learn what had happened by
  matching the text of a code.

- Diagnostic codes for the sections the third pass added: `DV-STORE` (store
  publishing and privacy declarations), `DV-RELEASE` (backend release
  management), `DV-HISTORY` (record history and optimistic concurrency),
  `DV-ORG` (organizations and invitations), `DV-ANALYTICS` (product analytics
  and consent) and `DV-APIKEY` (platform API keys, scopes and the OAuth
  provider). Specified, not built; `dartvel explain` can answer them.

- The diagnostic registry carries the codes the specification added for
  protocol versioning, offline-first models, schema evolution, client
  schedules, 3D scenes and PDF export. `dartvel explain` answered "unknown
  code" for twenty codes the document publishes, and the test that exists to
  catch exactly that disagreement was failing. Its row pattern also skipped
  any family with a digit in it, so the whole `DV-3D` family was outside the
  check in both directions; it is inside it now.

- `dvKioskLocksWindows` reports whether a running kiosk policy holds the
  surface to one window -- true in `device` scope, which the specification
  defines as one application with no windows. The windowing capability reads
  it, so `open()` under a device kiosk names the kiosk (`DV-WINDOW-002`)
  rather than reporting the target as incapable of windows.

## 0.5.0

- The `DV.Database` docs say whose code generation the `build_runner` step
  they describe is: drift's. Dartvel's own generation is `dart run
  dartvel_cli:dartvel routes`, and the build_runner path through
  `dartvel_generator` is retired, so a step that just said "run code
  generation" now reads as the retired one.
- `DVImageVariants`: the widths images are resized to (Next.js's defaults
  unless `dartvel.images.widths` says otherwise), the one address a variant
  is asked for by, and the checks a server applies to a request for one -- a
  width outside the set, a path out of the site, a host not in
  `dartvel.images.remoteHosts`, credentials in an address. The widget, the
  link prefetch and the server all call it, so all three name the same file:
  a prefetch of a slightly different address is a second download, not a
  cache hit.
- `dartvel.web.server.streaming: shell` -- `DVPageStreaming.shell`, alongside
  `head` (`true`) and `off` (`false`), which read and write exactly as
  before. `DVWebServerSettings.streaming` stays, now true for either kind of
  streaming; `streamingMode` says which.
- `dvHeadParts` splits a page's head into what no render of its shell
  changes and what page data writes -- the SEO block, a stray title or
  description, the icon, the structured data. The first part is identical in
  every render of one shell, which is what makes it safe to send before the
  data exists.
- `DVRoutePreloads` reads the prefetch manifest a web-server build writes
  and gives a served route its own `<link rel="preload">` list, by the
  pattern the request matched: its deferred parts as scripts, its images as
  they are fetched, nothing the shell already names and no image drawn
  through a variant, since which file that is depends on the screen.
- `dvShellFirstChunks` is shell-first streaming as one function, the route's
  preloads in its first write, and both servers stream through it -- the
  deployed one and `dartvel preview`, which had only the older head-after-data
  split, so the page previewed was not the page served.

## 0.4.0

Breaking: `DVFieldCipher` takes its randomness through a named constructor.
`DVFieldCipher.secure(keyring)` is what an application wants; the unnamed
constructor is `@visibleForTesting` and exists so a test can supply a
deterministic source. A cipher that silently accepted a seeded `Random` in
production was a key generator with no entropy.

- The Android permission table gained the names the capture bridge resolves at
  run time, so a request can never name a permission the manifest lacks --
  Android refuses an undeclared permission instantly, with no dialog, and the
  answer is indistinguishable from a person tapping Deny.
- Billing gained usage meters, trials, invoices and a webhook receiver, with
  every grant keyed by a real customer identity rather than `toString()`. The
  default `toString()` of an ordinary object is the same constant for every
  instance, so passing a logged-in user filed every user under one key.
- Webhooks are applied newest-wins per subscription. Providers do not
  guarantee order, and a stale `active` arriving behind a cancellation handed
  a cancelled customer their entitlement back with a valid signature.

## 0.3.2

- Corrected the constraints on sibling Dartvel packages, which named the
  previous release rather than the one published alongside them. A caret on a
  0.x version stops at the next minor, so `dartvel_core: ^0.2.1` excluded the
  0.3.1 published beside it -- a user installing the 0.3.1 set resolved 0.2.x
  for every sibling and got none of what that release contained. `dart pub
  publish --dry-run` could not see it, because it resolves against
  pubspec_overrides.yaml and every sibling points at a local path.

## 0.3.1

- Kept web-compatible: the distributed cache hashes in 32-bit arithmetic, and
  the LDAP client is behind a conditional export. Both broke `flutter build web`
  outright.
- The main barrel exports Request, Response and Headers again; the full wire
  type set moved to `package:dartvel_core/http.dart`.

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

- Read bundled site and protected Studio assets through a shared asset source
  and indexed pack, with configurable public HTTP cache policies.
