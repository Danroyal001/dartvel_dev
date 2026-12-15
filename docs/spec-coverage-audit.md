# NEW_SPEC.md against the code: what the spec promises that is not built

Audited 10 Dec 2026 at `main` b729b02bd (release 3.50.4). Code and tests are the source of truth; the README and the older docs were not trusted. Nothing here was built or changed except the status index and its checker (PR 398).

## Why this file exists

`docs/spec-status.json` labelled whole h1 sections Shipped from a list of evidence files, and `tool/spec_status_check.dart` only proved those files exist. A promised sub-feature that was never written could not change that. Reading the sections against the code found 19 of the 24 Shipped sections had a promise with nothing behind it, and 7 of the index entries (Routing, Models, Authorization, Database, SEO, Admin, Deployment) carried an "Absent:" or "Not built:" sentence under the Shipped label. PR 398 relabels those 19 as Partial with the exact missing list, and makes the checker fail on the three ways the old label hid a gap: an absence sentence under Shipped, a Designed or Partial subsection under a Shipped h1, and a `symbol:` evidence entry naming an API that is not declared.

## How deep this audit went

- **Read against the code, one promise at a time:** 22 of the 24 sections that were Shipped (Accessibility and Static Web Generation only through their index text and a search for unbuilt wording), plus Middleware, Sessions, Search, Queues, Scheduling, Cache, Model Sync, Mail, File Storage, Media Pipeline, AI, Testing and the rest of the rows in the table below. 107 promises were checked individually.
- **Symbol sweep over all 119 sections:** every class, annotation, `DV.x.y` member, CLI command, flag, diagnostic code and YAML key named in a sample or in backticks was searched for in the sources. It finds absent names. It cannot say a present name does what the section says.
- **Index text trusted, not re-audited:** the long exotic Partial sections (Kiosk Mode, XR, 3D Scenes, Desktop and Qt-critical capabilities, Home Widgets, Crash Reporting, Billing, Platform and the rest) already carry long, specific absent lists in the index. Those lists were read and spot-checked, not re-derived. A section marked Partial in the index may still hold an unlisted gap.

## Counts

Sections in the index, before and after PR 398:

| Status | Before | After |
|---|---|---|
| Shipped | 24 | 5 (APIs, PWA, SEO, Accessibility, Static Web Generation) |
| Partial | 83 | 102 |
| Designed | 2 | 2 |
| Narrative (no labels) | 10 | 10 |

Promises checked one by one: **30 Built, 12 Partial, 43 Missing, 22 Spec-only** (the spec itself says "designed and not built", so the label is honest and the work is not done). Of the 43 Missing, 7 are being built now by the data-layer, validation and auth helpers.

The five that stay Shipped have no missing promise found, and their evidence now names symbols the checker verifies. Accessibility and Static Web Generation were checked by reading the index text and sampling, not promise by promise.

## Ranked: missing and partial promises

Size for a real application. Small = a toy or a brochure site, medium = a SaaS or an internal tool, large = multi-tenant, multi-instance, regulated.

### Already being built by the three helpers (not counted as new findings)

| Area | Promise | Spec line |
|---|---|---|
| Data layer | Model query API (`where`, `orderBy`, `count`, `sum`, pagination) | 2308, 13755 |
| Data layer | Type-based relationships | 4134 |
| Data layer | Native database transactions under `DV.transaction` | 16385 |
| Data layer | Migrations and pagination of database reads | 4224 |
| Validation, middleware, events, sessions | Model validation beyond min, max, length, pattern, unique | 2316 |
| Validation, middleware, events, sessions | Application middleware, events, session key/value | 3335 |
| Auth | Password reset by emailed link | 5410 |
| Auth | Email verification at sign-up | 5410 |
| Auth | `DV.FileStorage.signedRoute(...)` | 5416 |

### New findings, top 25 by importance

| # | Missing or partial promise | Spec line | Needed by | Evidence |
|---|---|---|---|---|
| 1 | ~~Backend parameters validated by type with generated, customisable messages.~~ Built 11 Dec 2026: a missing or mistyped `int`, `double`, `bool`, `DateTime`, `String` or number list is a 422 naming the parameter; nullable and defaulted parameters may be left out. Not covered: enum parameters. | 2734 | small, medium, large | `backend_parameter_types_backend_test.dart` |
| 2 | Keyword search indexing: model lifecycle signals enqueue index, update and delete jobs. Hosted providers can only query, so Meilisearch, Algolia and OpenSearch have no way to receive a document. | 7889 | medium, large | `DVSearchProvider` has `query` only |
| 3 | ~~`@DVBackendFunction(background: true, durable: true, retries: 5)`~~ Built 11 Dec 2026 (route queues the call and answers 202, worker runs it, durable refused on a process-local queue, timeout, queue, backoff). Not built: `durable: true` alone. | 16429 | medium, large | `backend_background_function_test.dart` |
| 4 | Queue behaviour the spec lists. Built 11 Dec 2026 on the in-memory and database queues: delayed execution, retry-until, an exponential backoff schedule, pause and resume, uniqueness and idempotency keys. Still missing: replay, concurrency limits, progress, cancellation, checkpoints, debounce, and every option on the five broker adapters | 3187 | medium, large | `queue_scheduling_test.dart` |
| 5 | ~~Automatic inverses in `DV.transaction` for file writes and cache changes~~ built 11 Dec 2026 (see the Reversible Transactions row); relationship changes and model-sync writes. Only record history and content workflow register compensations; the spec's own example puts `DV.FileStorage.put` inside a transaction and it does not roll back. | 16379 | medium, large | `activeContext` used in 3 files |
| 6 | Cross-process and cross-device model sync: WebSocket carrier, reconnect, backpressure, Redis, NATS or Kafka fanout. A change on one instance does not reach another. | 4771 | medium, large | spec says designed, not built |
| 7 | Redis session driver; multi-instance deployments need a shared session store | 3692 | large | spec says not built |
| 8 | Read replicas and connection pool settings (`dartvel.database.pool`, `replicas`) | 12845 | large | no key read |
| 9 | Policies on storage objects, and on model sync channels without hand registration; `export`, `forceDelete`, `impersonate` have no enforcement point | 3309 | medium, large | storage has no policy hook |
| 10 | Upload side of Media Pipeline: validation, byte and dimension ceilings, scan hook, variants for uploaded images, signed transformation URLs | 5311 | medium, large | sweep: `DVUploadScanner` not declared |
| 11 | `@DVBackendCron` time zones (`DVCronTimezone.tenant`), daylight-saving rules, `DV.Schedules.capability`, `DV-CRON-001..004` | 3033 | medium, large | spec says designed, not built |
| 12 | `DV.FileStorage.putStream` and `getStream` | 5228 | medium | spec says designed, not built |
| 13 | Cache: model query cache, backend function cache by annotation, invalidation from model writes, `cacheTags` middleware key, device-to-server cache | 5733 | medium, large | index absent text |
| 14 | Middleware scopes: layout, model and storage scopes; page middleware that preloads data, sets SEO context or defers a bundle; global middleware config; `rateLimitCheckout` | 3335 | medium | index absent text |
| 15 | Feature flags: nothing publishes rules per environment; `status`, `set`, `rollout`, `off` commands do not exist | 6131 | medium, large | spec line 6131 |
| 16 | Generated `==`, `hashCode` and `.merge` on models | 2311 | small, medium | spec says designed, not built |
| 17 | `DVForm(autosave: true)` | 2617 | small, medium | `DVForm` has no argument |
| 18 | Signals without a `BuildContext` (`DV.signal`, `DVContext.builder`) | 2174 | medium | spec says designed, not built |
| 19 | `User.Table` filtering, pagination, resizing; `User.Grid()`, `User.Masonry()` | 1311 | small, medium | spec says designed, not built |
| 20 | Relative-time formatting; missing translations failing `dartvel build` | 8880 | small, medium | no `formatRelative` |
| 21 | AI: `DVToolApproval` (a tool that spends money asks first), searchable MCP catalog, per-step middleware, classification helpers | 6529 | medium, large | spec says unbuilt |
| 22 | Testing: composable factory states and sequences, `--impacted`, `--evals`, module tests in the parent suite | 7762 | medium | spec and index say unbuilt |
| 23 | CLI: `@DVCommand` (PR 367 open), `hotreload`, `bench`, `benchmark`, `ci init`, `conformance`, `eject`, `agent skills sync`, `reindex` | 13317 | small, medium | sweep: not registered |
| 24 | Studio admin views: logs, metrics, traces, queues, cache tags, search index status, local request recorder | 12120 | medium | spec says Designed |
| 25 | Studio parity with Figma, Webflow, Bubble, Power Apps | 11625 | all | `docs/studio/PARITY.md` |

Next, below the top 25: inbound mail (`DVInboundMail`), real FCM and APNS runs, `DVPgVectorAdapter`, `@DVWebhookEvents`, `DVOfflineManager`, Content Workflow (`DVContent`, `DVOrganizations`), PDF reports (`DVPdfOptions`), Home Widgets, the Native Binding Graph classes, XR, 3D scenes, kiosk customer display, terminal build targets, Module Health, the `.dv` language and `dartvel conformance`. Each is listed in the promise table or the sweep table.


## Promise table

107 promises checked individually: 31 Built, 11 Partial, 43 Missing, 22 Spec-only (the spec itself says designed or not built). Rows marked "Being built" overlap the three helpers working now.

| Section | Promise | Spec line | Status | Evidence | Gap |
|---|---|---|---|---|---|
| UI | DVBox.twoPane, masonry, scrollableList, onSwipe*, onGesture, DV.Navigation.onBack | 1123-1160 | Built | dv_primitives_test.dart; symbol grep in dartvel_flutter | none |
| UI | User.Form, user.Form, User.List, User.Card, User.Page.fromId/.async/.signal | 1282-1312 | Built | model_generator.dart (Form, List, Table, Card, PageBody, fromId, signal) | none |
| UI | User.Table filtering, pagination, column resizing, virtualization | 1311 | Spec-only | spec says designed and not built | no code |
| UI | User.Grid(), User.Masonry() | 1314 | Spec-only | spec says designed and not generated | no code |
| Pages | @DVPage options title, shell, safeArea, scroll, selectable, policy, mfa, sitemap | 1554-1600 | Built | page tests listed in index | none |
| Pages | App bar actions, leading widget, other scaffold options on the annotation | 1576 | Spec-only | spec says designed and not yet on the annotation | no code |
| Routing | Pages by file, config routes, DVRoutes, typed targets, DV-ROUTE-001..005 | 1634-2150 | Built | 17 evidence files; DVShellNavigation, startRoutes, withQuery tests | none |
| Routing | Typed targets for routes inside DVGoRoutes; routers other than go_router/auto_route | index | Missing | index absent text | not built |
| State | context.signal, signal(context), DV.global, context.global, derived signals | 2151-2242 | Built | derived_signal_test.dart | none |
| State | Signals outside Flutter: DV.signal(), DVContext.builder | 2174 | Spec-only | subsection prints Designed | no code |
| Models | @DVModel generates schema, CRUD, serialization, copyWith, forms, pages | 2290-2310 | Built | model_generator.dart; model_json_round_trip_test | none |
| Models | Queries: where, orderBy, count, sum, exists, first, pagination | 2308 and 13755 | Missing | generated members are all, find, save, restore, destroy only | no query API at all. Being built by the data-layer helper |
| Models | Validation: @DVModel.validate rules checked by generated save() (DVModelRuleError) | 2316-2335 | Partial | annotations.dart, model_rules.dart, studio_model_schema.dart | min, max, length, pattern, unique only; uniqueness not checked by generated save(); no cross-field or custom rules. Being extended by the validation helper |
| Models | Generated ==, hashCode, merge | 2311 | Spec-only | spec says designed and not built | no code |
| Models | Type-based relationships | 4134 | Missing | grep: no hasMany, belongsTo or relation declaration in code models | nothing models them. Being built by the data-layer helper |
| Forms | DVForm<User>(), DVForm.builder, controls.<field>, <field>IsValid, submit, reset | 2537-2590 | Built | form_edit_test.dart; model_generator.dart line 2489 | IsValid is a blank or "@" check only |
| Forms | DVForm(autosave: true) draft recovery | 2597-2617 | Spec-only | subsection prints Designed; DVForm has no autosave argument | no code |
| Forms | Keyboard form, DVFormScope, show-password toggle | 2619-2720 | Built | form tests, DVFormScope, DVVisibilityToggle | DVVisibilityToggle has no test file |
| Backend | @DVBackendFunction typed call, same from client and server, OpenAPI generated, DVRefusal, DVExportResult | 2723-2830 | Built | backend_client_generation_test, wire_contract_test, openapi_generator_test | none |
| Backend | Parameters validated by type with generated, customisable messages | 2734 | Built | backend_parameter_types_backend_test.dart (real generated server), parameter_type_validation_test.dart | enum parameters still unchecked |
| Backend | Stream<DVExportResult> as a download | 2818 | Spec-only | spec says not yet | no code |
| Backend | Flat-buffer request bodies sent by the client | 2857 | Partial | dvFlatEncode and server decode exist; client sends JSON | client half missing |
| Streaming | SSE for Stream<T> | 2830-2850 | Built | http_streaming_test.dart | none |
| Streaming | WebSocket transport and polling fallback | 2850 | Spec-only | spec says designed and not generated | no code |
| Authorization | @DVPolicy registry, policy on pages and backend functions, default deny | 3283-3333 | Built | policy_classes.dart; 11 evidence files | none |
| Authorization | Policies on storage objects | 3309 | Missing | packages/dartvel_core/lib/src/storage has no policy hook | not built |
| Authorization | Policies on model queries | 3309 | Missing | no model query layer; GraphQL model fields registered in the client only | not built |
| Authorization | Policies on model sync channels, automatically | 3309 | Partial | DVModelSync.registerPolicy by hand | not generated from @DVPolicy |
| Authorization | export, forceDelete, impersonate actions | 3302 | Partial | names declared in DVPolicyAction | no enforcement point calls them |
| Middleware | Nine of nineteen DVMiddlewares keys run; page scope: auth and maintenance only | 3335-3386 | Partial | index absent text; middleware_runtime_test | rateLimitCheckout and cacheTags have no code; preload data, SEO context, defer bundle, layout, model and storage scopes, global config missing |
| Authentication | signInWithEmailAndPassword, signUp, signOut, sessions, MFA, OAuth presets | 3541-3600 | Built | auth_credentials_test, oauth2_test | none |
| Authentication | LDAP, SAML, WebAuthn verifier, SIWE (Web3), magic link, OTP | 3620-3632 | Built | ldap.dart, saml.dart, webauthn.dart, web3.dart with tests | none |
| Authentication | Password reset by emailed link | 5410 | Missing | no reset route or token flow; spec names it only as a signed-URL use | Being built by the auth helper |
| Authentication | Email verification at sign-up | 5410 | Missing | only email-change verification exists (auth_endpoints.dart emailVerifyPath) | Being built by the auth helper |
| Authentication | DVLocalAuthProvider.signInWithPasskey / Web3 / RawOAuth | 3556 | Partial | set a user with no check; no tests | development adapter only; passkey registration endpoints missing |
| Authentication | Apple sign-in preset | 3624 | Spec-only | spec says designed | no code |
| Authentication | Server-rendered autocomplete hint for AskForCodePage | 3647 | Spec-only | spec says designed, not built | no code |
| Database | SQLite, PostgreSQL, MySQL adapters; in-memory SQL subset | 4098-4175 | Built | database/*.dart and adapter tests | none |
| Database | Automatic relationships | 4134 | Missing | none | Being built by the data-layer helper |
| Database | MongoDB / document engine | 4108 | Spec-only | spec says coming; no driver | DVRecordAdapter steps 3 to 5 not built |
| Database | Read replicas and pool settings (dartvel.database.pool, replicas) | 12845 | Missing | no pool or replica key read | not built |
| Reversible Transactions | DV.transaction, afterCommit, compensate, nested join | 16363-16415 | Built | transaction_test.dart | none |
| Reversible Transactions | Native database begin/execute/commit/rollback | 16385 | Missing | no BEGIN or COMMIT in database/ or transaction.dart | compensation log only. Being built by the data-layer helper |
| Reversible Transactions | Automatic inverse for files and cache (built 11 Dec 2026; relationships and model-sync writes ride the database transaction and the commit hook) | 16379 | Missing | only record_history.dart and content_workflow.dart call activeContext.compensate | storage and cache writes do not join the transaction |
| Background and Durable Work | @DVBackendFunction(background: true, durable: true, retries: 5) | 16429 | Built | backend_background_function_test.dart (real generated server), background_function_test.dart | durable without background (the fulfilOrder example) is refused at build time |
| Search | Providers and Model.search; useSearchProvider | 7867-7915 | Built | search tests; model_generator.dart | none |
| Search | Lifecycle signals enqueue index, update, delete jobs | 7889 | Missing | DVSearchProvider has only query(); Meilisearch/Algolia/OpenSearch cannot write a document | only semantic search enqueues |
| Internationalization | typed keys, plurals, formatNumber/Currency/Date, locale negotiation | 8827-8880 | Built | i18n tests | none |
| Internationalization | Relative-time formatting | 8880 | Missing | no formatRelative in DV.I18n | not built |
| CSRF Protection | Backend functions and forms | 14186 | Built | wire_contract_test, middleware_builtins_test | none |
| CSRF Protection | Model queries, DB queries, model sync events | 14190 | Missing | no such transport to carry a check; tests cover functions only | unverifiable until those surfaces exist |
| Dartvel Studio | Page builder, models, workflows, free tier | 11625-11822 | Partial | docs/studio/PARITY.md | file itself says it is not a design tool or visual site builder |
| Admin | dartvel admin generate/grant/revoke/list; admin mount; data API | 11993-12118 | Built | admin_command.dart; DVAdminServer tests | none |
| Admin | Logs, metrics, traces views; search index status; local request recorder | 12120 | Spec-only | subsection prints Designed | no code |
| Admin | Queues and cache tags in Studio; grant and revoke in Studio | 12118 | Missing | spec says not built yet | no code |
| Deployment | Single web-server binary with Studio | 12561-12637 | Built | deployment tests listed in index | none |
| Deployment | Cross-building, notarized macOS binary, auto migration of PostgreSQL/MySQL on start | index | Missing | index absent text | not built |
| SEO | Meta, OG, Twitter, structured data, link cards, llms.txt, sitemap tuning | 5795-5877 | Built | DVSeoCard, DVPageSitemap, llms.txt tests | none |
| PWA | manifest, worker, install prompt, background sync, precache | 5878-5920 | Built | 19 evidence files | none |
| APIs | RPC, REST, GraphQL, OpenAPI and Swagger | 4367-4381 | Built | openapi_generator_test, graphql tests | none |
| File Storage | DV.FileStorage.putStream / getStream | 5228 | Spec-only | spec says designed and not built | no code |
| File Storage | DV.FileStorage.signedRoute(route, expires, once) | 5416 | Missing | no such member | being built by the auth helper |
| Media Pipeline | Upload-side image variants, validation, scan hook (DVUploadScanner), AVIF | 5311-5390 | Missing | index absent text; sweep: DVUploadScanner, DVImageFormat not declared | not built |
| Sessions | Redis session driver | 3692 | Missing | spec says not built | no code |
| Sessions | DV.Session.*, DV.Auth.sessions/revoke/revokeOthers, device records | 3666-3700 | Built | 47 evidence files | none |
| Cache | get, set, has, delete with tags, ttl, compute, staleFor; stores | 5638-5766 | Built | cache tests | none |
| Cache | Model query cache, backend function cache by annotation, invalidation from model writes | 5733 | Missing | index absent text | not built; cacheTags middleware key has no code |
| Queues | Named queues, priorities, max attempts, dead letters, seven adapters | 3112-3210 | Built | queue_adapters_test | none |
| Queues | Delayed execution, retry-until, backoff schedule, pause/resume, uniqueness, idempotency keys | 3187 | Built (in-memory and database queues) | queue_scheduling_test.dart | the five broker adapters refuse the options |
| Queues | Replay, concurrency limits, progress, cancellation, checkpoints, debounce | 3187 | Spec-only | no code | not built |
| Scheduling | @DVBackendCron / @DVClientCron with catchUp | 3005-3110 | Built | scheduling tests | none |
| Scheduling | timezone: DVCronTimezone.tenant, DV.Schedules.capability, DV-CRON-001..004 | 3033 | Spec-only | spec says designed and not built | no code |
| Mail and Notifications | DVMailMessage, providers, push (Web Push exercised, FCM not) | 5010-5170 | Partial | 27 evidence files | inbound mail (DVInboundMail), real FCM/APNS runs missing |
| Model Sync | Hub inside one process, Model.watch, DVPresence | 4722-4770 | Built | sync tests | none |
| Model Sync | WebSocket carrier, reconnect policy, backpressure, collaborative editing, Redis/NATS/Kafka fanout | 4771 | Spec-only | spec says designed and not built | no code |
| AI | Chat, embeddings, agents, MCP both ways, transcription, structured output | 6483-6640 | Built | ai tests | none |
| AI | DVToolApproval (DV-AI-010), searchable MCP catalog (DV-AI-011), per-step middleware, classification helpers | 6529-6562 | Spec-only | spec says newly specified and unbuilt | no code |
| Testing | generated factories (UserFactory().admin().create()), DV.Test.asUser | 7835 | Partial | model_generator.dart has factory create(); no composable states | states and sequences missing |
| Testing | dartvel test --impacted, --evals, module tests in parent suite | 7762 | Spec-only | spec and index say unbuilt | no code |
| CLI | @DVCommand custom commands | 910, 13497 | Spec-only | DVCommand not declared in code | PR 367 open (CLI in Dartvel) |
| CLI | dartvel hotreload, benchmark/bench, ci init, conformance, agent skills, reindex | 13317-13633 | Missing | sweep: command names not registered | not built |
| Specification Status | dartvel conformance list/run | 18574 | Spec-only | spec says none of this is built | no code |
| Lifecycle Signals | DV.lifecycle.app and .build; DVService | 213, 14565 | Partial | lifecycle.dart has app and build | DVService not declared |
| Backend Function Request Lifecycle | DVRawRoute, DVHostMessage, DVTransactionMode, DVAuthentication annotations | 14712-14776 | Missing | sweep: names not declared | not built |
| Modules | DV.Modules.<id> namespace, lifecycle, config, manifest, assets, global | 14934-15060 | Partial | DVModuleRegistry exists; sweep: DV.Modules.store.* are illustrative names | generated per-module getters unverified |
| Native Binding Graph | DVBindingGraph, DVNodeJsBinding, DVSwiftBinding, DVRustBinding, DVJvmBinding | 15643-15714 | Missing | sweep: 8 of 12 names not declared | not built |
| Home Widgets | DVHomeWidgetSize, DVHomeWidgetRender, DVHomeWidgetAction | 14006-14087 | Missing | sweep: names not declared | not built |
| Content Workflow | DVContent, DVOrgRole, DVOrganizations | 11865-11929 | Missing | sweep: names not declared | not built |
| Data Import, Export, Reporting | DVPdfOptions, DVPaper, DVInsets, DVPdfRunning | 12211-12215 | Missing | sweep: names not declared | not built |
| Generated Model Pages | @DVModel.featuredImage/pageTitle/mainContent/pageOrder/hideFromPage | 16228-16229 | Built | constructors exist in annotations.dart (755-784); sweep matched the DV-prefixed spelling | spec spelling DVFeaturedImage differs from code spelling |
| 3D Scenes | DVEnvironments, DVScenes, DVAnimations, DVMaterials, DVPhysics, dartvel inspect scene3d | 10181-10429 | Missing | sweep: 5 of 20 classes and 1 command not declared | not built |
| XR | DVVolumeOptions, DVImmersion, DVMarkers, DVSpatialPersistence, DVXRConfig, DV.XR.open | 10507-10805 | Missing | sweep: 7 of 19 classes not declared | not built |
| Terminal Rendering | dartvel build linux-tui, windows-tui, macos-tui, fuchsia-tui | 10017-10020 | Missing | sweep: commands not registered | not built |
| Kiosk Mode | DV.Window.kiosks, DV.lifecycle.kiosk, DV.Test.fakeKiosk, DVKioskExitOutcome, customerDisplay key | 9582-9936 | Missing | sweep | not built |
| Multi-Window | DV.Window.byRoute, closeAll, DVWindowTarget, DVVolumeOptions, DVImmersion | 10902-10910 | Missing | sweep | not built |
| Semantic Search | DVPgVectorAdapter | 7994 | Missing | sweep: not declared | only DVInMemoryVectorAdapter exists |
| Outbound Webhooks | @DVWebhookEvents, DVModelLifecycle events | 4528-4533 | Missing | sweep: not declared | index says not generated |
| Offline-First Models | DVOfflineManager | 4999 | Missing | sweep: not declared | not built |
| Monitoring | DV.log.warn, export, clear, share | 6862-6897 | Built | log.dart; dartvel_flutter.dart DV.log | none |
| AI Operations | dartvel ai eval, --framework | 6756 | Missing | sweep: command not registered | not built |
| Usage Metering | dartvel meters reconcile | 8605 | Missing | sweep: command not registered | not built |
| Compute | dartvel bench | 9456 | Missing | sweep: command not registered | not built |
| Unified Development | dartvel benchmark --report | 17653 | Missing | sweep: command not registered | not built |
| Generated Code Determinism | dartvel eject | 17769 | Missing | sweep: command not registered | not built |
| Coding Agent Documentation | dartvel agent skills sync | 17988 | Missing | sweep: command not registered | not built |
| Agent Driver | DV-DRIVER-001, 005, 006, 007, 008; DV.Test.scenario | 18093-18105 | Missing | sweep: codes not in code | not built |
| .dv Language | dartvel compile | 18287 | Spec-only | status Designed | no code |
| Module Health | dartvel modules health | 15852 | Spec-only | status Designed | no code |

## Symbol sweep over every section

Every `DV...` class, annotation, `DV.x.y` member, `dartvel` command, `--flag`, `DV-XXX-nnn` code and YAML key named in a code sample or backticks in NEW_SPEC.md was searched for in `packages/*/lib`, `modules/` and `lib/`. Names the spec says must not exist (DVRow, DVColumn, DVGrid, DVList, DVMasonry, DVWrap, DVRealtime) and illustrative names in samples (DVTest, DVSpace, DVColor, DV.Modules.store.*) are left out. A name found by the sweep proves only that the word exists, so the sweep finds absent names and proves nothing about built ones.

| Section | Named in the spec, not found in code |
|---|---|
| Application Entry | DV.runServer, DV.runHeadless, DV.Schedules.capability, DV.Platform.launchedAtLogin, dartvel build mcu, DVCommand, --dartvel-launched-at-login, --enable-wasm-deferred-loading, --web-content-hash, --deferred-map, --source-maps, --no-deprecated-js-interop |
| Styling | --tailwind, --dtcg |
| Scheduling | DVCronTimezone, DVCronTimezone.tenant, DV.Schedules.capability |
| Queues, Jobs, and Signals | DVJobProgress, DV.Jobs.dispatch |
| Theme | DVText.heading1 |
| Platform | DV.Platform.launchedAtLogin, DV.Platform.browserExtension.getManifest, DV.Platform.browserExtension.sendMessage, DV.Platform.browserExtension.tabsCreate, DV.Platform.browserExtension |
| Outbound Webhooks | DVWebhookEvents, DVModelLifecycle, DVModelLifecycle.created |
| Offline-First Models | DVOfflineManager |
| Mail and Notifications | DVInboundMail, DVInboundMessage |
| File Storage | DV.FileStorage.putStream, DV.FileStorage.getStream |
| Media Pipeline | DVImageFormat, DVUploadScanner, DVVideoEncoder, DVImageFormat.webp, DVImageFormat.avif, DV.FileStorage.signedRoute |
| Media Playback and Capture | DVAudio, DVAudio.chime, DV.Player |
| OTA Updates | --allow-dirty |
| AI | DVToolApproval, DVToolApproval.required |
| AI Operations | dartvel ai eval, --framework |
| Crash Reporting and Release Health | --split-debug-info |
| Testing | --impacted, --evals |
| Semantic Search and Embeddings | DVPgVectorAdapter |
| Usage Metering and Quotas | dartvel meters reconcile |
| Desktop, Embedded, and Qt-Critical Capabilities | DVAsset.trayOff, DVAsset.trayOn |
| Compute: Workers and Native Offload | dartvel bench |
| Kiosk Mode | DV.Window.kiosks, DV.lifecycle.kiosk, DV.Test.fakeKiosk, DV.Test.kioskAuditEvents.last.outcome, DVKioskExitOutcome, DVKioskPolicies.customerDisplay, DVPolicyAction.exitKiosk, DVKioskExitOutcome.rejected |
| Terminal Rendering | dartvel build linux-tui, dartvel build windows-tui, dartvel build macos-tui, dartvel build fuchsia-tui, DVTerminalGraphics.kitty |
| 3D Scenes | DVEnvironments, DVScenes, DVAnimations, DVMaterials, DVPhysics, DVEnvironments.studio, DVScenes.espressoM3, DVAnimations.espressoM3, DVMaterials.brushedSteel, DVEnvironments.showroom, DVScenes.kart, DVPhysics.enabled, DVScenes.crate, dartvel inspect scene3d |
| XR — Spatial Presentation | DV.Test.fakeXR, DV.XR.open, DVVolumeOptions, DVImmersion, DVScenes, DVMarkers, DVEnvironments, DVSpatialPersistence, DVXRConfig, DVImmersion.passthrough, DVScenes.priceTag, DVScenes.demoUnit, DVMarkers.counterTag, DVScenes.sign, DVEnvironments.passthrough, DVXRConfig.parse, DVSpatialCapability.glasses, dartvel build android-xr |
| Multi-Window | DV.Window.kiosks, DV.Window.byRoute, DV.Window.closeAll, DV.Platform.browserExtension.tabsCreate, DVVolumeOptions, DVImmersion, DVWindowTarget, DVWindowTarget.newWindow, DVWindowTarget.current, DVKioskPolicies.customerDisplay, DVDisplay.kioskOwner, DVPolicyAction.exitKiosk, --enable-windowing |
| Content Workflow | DVContent, DVOrgRole, DVOrganizations, DVContent.draft, DVContent.submit, DVContent.approve, DVContent.schedule, DVContent.publish, DVOrgRole.admin, DVOrganizations.hasRole |
| Data Import, Export, and Reporting | DVPdfOptions, DVPaper, DVInsets, DVPdfRunning, DVPaper.a4, DVInsets.mm, DVPdfRunning.title, DVPdfRunning.pageNumbers |
| Backend Release Management | dartvel ci init |
| CLI | dartvel build mcu, dartvel hotreload, dartvel reindex acme, dartvel ci init, dartvel benchmark, dartvel conformance list, dartvel ci, dartvel bench, DVCommand, --no-capture-in-app, --optimization-level, --dart2js-optimization, --no-wasm-dry-run, --report, --impacted, --evals |
| Server State (`initServerState`) | DVSendsToClient, DV.cache.invalidate |
| Home Widgets | DVHomeWidgetSize, DVHomeWidgetRender, DVHomeWidgetAction, DVHomeWidgetSize.small, DVHomeWidgetSize.medium, DVHomeWidgetRender.snapshot, DVHomeWidgetRender.auto, DVHomeWidgetAction.call, DVHomeWidgetAction.set, DVHomeWidget.liveNotification |
| Lifecycle Signals | DVService |
| Backend Function Request Lifecycle | DVRawRoute, DVHostMessage, DVTransactionMode, DVAuthentication, DVTransactionMode.auto, DVAuthentication.required, DV.Host.popToHost, --integrated |
| Module Sources | dartvel add grpc, dartvel bind |
| Native Binding Graph | DVBindingGraph, DVNodeJsBinding, DVSwiftBinding, DVRustBinding, DVAppleBinding, DVWindowsBinding, DVLinuxBinding, DVJvmBinding |
| Generated Model Pages | DVFeaturedImage, DVPageTitle, DVMainContent, DVPageOrder, DVHideFromPage |
| Web Server Rendering | DVSuspense, DV-PAGE-010 |
| Embedded, Television, and Extension Build Targets | DVTerminalSurface, DVBrowserExtension, dartvel build android-xr, --delete-conflicting-outputs, DV-ELINUX-004 |
| Unified Development, Transparency, and Contracts | dartvel benchmark, --report |
| Generated Code Determinism | dartvel eject |
| Coding Agent Documentation | dartvel agent skills |
| Agent Driver | DV-DRIVER-001, DV-DRIVER-007, DV-DRIVER-005, DV-DRIVER-006, DV-DRIVER-008, DV.Test.scenario |
| Roadmap | dartvel agent skills, DVPreferredRenderingMode, DVHomeWidget.liveNotification |
| The `.dv` Language | dartvel compile |
| Specification Status | dartvel conformance list, dartvel conformance run, --suite-version |
| App Store Deployment and Privacy Manifests | --phased |
| Dartvel Cloud | --auto-submit |

## Is there a service container? Does Modules cover it?

**No service container exists in the spec, and the spec says so on purpose.** A search of NEW_SPEC.md for `container`, `autowire`, `inject` and `DV.bind` finds no feature of that kind. What the spec has is `DV.global`:

- Lines 2192-2242 (State, Global): "`DV.global<Cart>(Cart());` registers, `DV.global<Cart>();` reads", "Internally powered by Riverpod", "`DV.global` tracks by data type, so each type must be unique. Setting the same type replaces the previous value for that type." One instance per type, registered by hand, read by type.
- Lines 258-264 (Application Entry, `@DVBoot`): `DV.global<PaymentGateway>(...)` registered in a boot hook before the app runs. That is the closest thing to a service provider.
- Line 15053 (Modules, Module globals): "Modules receive scoped `DV.global` registries -- **Dartvel does not add a separate DI/service-container primitive.** Globals are isolated by default between independently deployed modules; sharing is deliberate." With `DV.global<Cart>(Cart(), 'store')` and `DV.Modules.store.global<Cart>()`.

**The Modules section does not cover the need.** Lines 14898-14912 define a module as "a complete, composable Dartvel application boundary" holding pages, models, backend functions, assets, cron, config and migrations, deployable embedded, split, federated or backend-only. That is a packaging and deployment unit. It adds namespacing for globals (the scoped registry) and nothing else toward dependency injection. There is no lazy factory, no scoped or per-request lifetime, no contextual binding, no interface-to-implementation binding, no autowiring of constructor arguments, no tagging, no resolving events. The code matches the spec: `DV.global<T>([instance, namespace])` is a map keyed by type and namespace (`dartvel_flutter.dart`, `_globals`), and `DVModuleRegistry` registers modules, not services.

So the 19 service-container rows in the Laravel audit (`bind`, `singleton`, `scoped`, contextual binding, tagging, `make`, `call`, providers) are real design gaps, not unfinished spec. The owner has to decide whether Dartvel wants one. The spec has already decided against a general one for modules, and the cheapest honest extension is the lazy factory form of `DV.global` (`DV.global<T>.lazy(() => ...)`) plus a request-scoped variant on `DVContext`, which fits the existing Riverpod-backed registry.

## Laravel gaps that disappear if the spec is finished

The owner's claim: "more than half of the Laravel gaps would not be gaps if the spec was finished". **Disproved by the numbers.**

The numbers in this section are from the first pass of the parity audit (`main` at `7aaf35cfe`). `docs/laravel-parity.md` was refreshed on 15 Dec 2026 against `7c1a5f691` and now counts 391 Missing and 328 Partial rows; the buckets have not been redone.

Every Missing and Partial row of `docs/laravel-parity.md` (PR 396) was compared with NEW_SPEC.md: 786 rows (466 Missing, 320 Partial; the parity summary counts 785). Each was marked:

- **(a)** the spec promises it and it is not built, so it closes when the spec is finished;
- **(b)** the spec promises a weaker form, and the row says how;
- **(c)** not in the spec at all.

| Bucket | Missing rows | Partial rows | All | Share of 786 |
|---|---|---|---|---|
| (a) promised, not built | 48 | 62 | **110** | **14%** |
| (b) promised in a weaker form | 28 | 47 | **75** | **9.5%** |
| (c) not in the spec | 390 | 211 | **601** | **76.5%** |

Finishing the spec removes **110 rows, 14%**. If every (b) row were also counted as closed, it removes **185 rows, 23.5%**. Reaching half (393) would need 208 of the 601 (c) rows to turn out to be promised by the spec. The method was strict: a row is (a) only when a line of NEW_SPEC.md promises the capability the row names. A reader who accepts a looser match (for example "Automatic relationships" covering every Eloquent relation kind, 502 to 515) moves tens of rows, not hundreds.

The reading is different if rows are weighted by importance. Of the eight headline gaps in the parity summary: the model query API (a), relationships (a, the basic kinds only), native transactions (a) and the Redis session driver (a) are in the spec; password reset and email verification are (b), the spec only names them as uses of signed URLs; request validation rules, pagination and hand-written migrations, key/value session and flash data, application middleware with parameters and an event dispatcher are (c). So the finished spec closes about half of the week-one gaps by importance, and about a seventh of the rows by count.

Where the (a) rows are, by Laravel area: Database (getting started, query builder, migrations, MongoDB) 21, Mail and Notifications 9, Cashier (Stripe and Paddle: trials, coupons, tax, webhooks) 8, Queues 7, the Telescope-style request recorder 6, Artisan app commands 4, and the rest spread thinly (Scout, Reverb, Pennant, AI SDK 3 each).

### Bucket (c): a real design gap the owner has to decide on, ranked by how much real apps need it

Counts are rows; themes group row ranges and overlap slightly. The full list with row numbers is `docs/spec-coverage-laravel-rows.md`.

| Rank | Gap | Rows | Needed by |
|---|---|---|---|
| 1 | Request validation as a layer: rule set (`in`, `between`, dates, files, `exists`, conditional rules, wildcards), error bag, 422 body keyed by field, form request objects, validate-as-you-type (Precognition) | ~29 | every form app |
| 2 | Session key/value, flash data and old input (a "saved" message after a redirect) | 9 | small and up |
| 3 | Application events and observers: event classes, listeners, model events (creating, saving), observers, auth events (Login, Failed, Registered) | 13 | medium and up |
| 4 | Auth beyond sign-in: remember me, multiple guards, `login(user)`, redirect signed-in users away from login, password hashing drivers (bcrypt, Argon2), general encrypt and decrypt, authorization `before` and `after` hooks, `denyAsNotFound` | 23 | medium and up |
| 5 | Application-defined middleware: custom keys, parameters (`role:admin`), groups and aliases, exclusion | 5 | medium and up |
| 6 | Eloquent conveniences: scopes (local and global), `firstOrCreate`, `updateOrCreate`, casts and mutators, timestamps, UUID and ULID keys, primary key options, API resources and serialization control | 46 | medium and up |
| 7 | Query builder beyond the spec's filter tree: joins, unions, `groupBy`, `having`, `whereIn`, `like`, `between`, JSON where, subqueries; pagination classes, cursor pagination, `?page=` binding; schema introspection and a connection registry | 27 | medium and up |
| 8 | Queue extras: job middleware, chaining, batching, `failed()` callback, job events, `Queue::route`; rate limiter API (`attempt`, `tooManyAttempts`, named limiters) | 18 | medium and up |
| 9 | Config and environment API: `App::environment`, `config('a.b')`, per-environment env files, encrypted env files, typed env values | 8 | medium and up |
| 10 | HTTP surface: error rendering and reporting per exception type, per-status pages, debug error page, uploaded-file object, content negotiation, cookies, cache-control middleware, markdown and streamed responses, response macros | 20 | medium and up |
| 11 | Mail conveniences: cc and bcc, named mailers, mailable classes, preview in the browser, mail events, global `from` | 13 | small and up |
| 12 | Testing helpers: an HTTP test client (`get`, `post`, `assertJson`, status assertions), `assertDatabaseHas`, mail and queue assertions beyond the spec's "fake" providers, console tests, browser test API (Dusk) | 29 | medium and up |
| 13 | Service container: `bind`, `singleton`, `scoped`, contextual binding, tagging, `make`, `call`, providers, custom facades (see above) | 19 | medium and up |
| 14 | Storage, cache and Redis extras: named disks, visibility, copy and move, `Cache::add`, `pull`, increment, failover store, Redis TLS, pipelines, pub/sub, HTTP client pool, basic auth and macros | 29 | medium and up |
| 15 | Developer tooling: `make:*` generators, command output helpers and prompts, tinker REPL, starter kits, Laravel Prompts equivalents | 19 | all |
| 16 | AI SDK breadth: token streaming, conversation memory, attachments, image generation, text to speech, providers beyond the five listed, sub-agents, Converse (chat platforms), reranking | 47 | medium and up |
| 17 | Operations dashboards: Pulse cards, Telescope filters and tags, Horizon metrics and tags, Reverb tuning and monitoring | 29 | large |
| 18 | Helpers: collection, string and array utility libraries, `retry`, `sleep`, timebox, `Number` helpers | 30 | low; Dart already has most |

Seven of the (c) rows are things the spec rejects on purpose: the realtime facade (`DV.Realtime`, line 4726), and resource controllers and the routes they generate ("No controllers", lines 99 and 2746).

## Known limits of this audit

- 107 promises were checked individually. The spec has about 560 h2 subsections; the exotic ones were checked through the index and the sweep, not line by line.
- The sweep produced false positives in nested namespaces (`DV.lifecycle.app`, `DV.log.warn` exist and were removed by hand). The reverse is more likely: a name that exists in an unrelated file passes the sweep.
- A promise that the code satisfies in a different shape from the spec's wording (for example the spec's `DVFeaturedImage` and the code's `@DVModel.featuredImage()`) is recorded as Built with a note.
- The Laravel bucket decisions are judgments against lines of the spec; the line is recorded with every (a) and (b) so each can be challenged.
- Disk on the server was 11 GB free, below the 15 GB threshold for `heavy.sh`, so the new unit tests (about a second of work) ran directly in a scratch package rather than through the heavy queue.

