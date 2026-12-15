# Laravel parity rows against NEW_SPEC.md

Generated from the Missing and Partial rows of `docs/laravel-parity.md` (PR 396). Bucket: **a** the spec promises it and it is not built, **b** the spec promises a weaker form, **c** not in the spec. The summary and the method are in `docs/spec-coverage-audit.md`. Spec line is the line in NEW_SPEC.md that carries the promise.

These rows come from the first pass of the parity audit (`main` at `7aaf35cfe`). `docs/laravel-parity.md` was refreshed on 15 Dec 2026 against `7c1a5f691`: many of these rows are now Covered or Partial there, and the buckets below have not been redone.

| # | Area | Status | Laravel feature | Bucket | Spec line | Gap in the parity audit |
|---|---|---|---|---|---|---|
| 1 | Release Notes | Missing | Support policy (18 mo bug fixes, 2 y security) | c |  | No supported-versions table or fix windows |
| 2 | Release Notes | Partial | AI SDK: audio (speech) | c |  | No text-to-speech / audio generation |
| 3 | Release Notes | Missing | AI SDK: image generation | c |  | No image generation API |
| 4 | Release Notes | Missing | JSON:API resources | c |  | No JSON:API serialiser, sparse fieldsets, includes, headers |
| 5 | Release Notes | Partial | Request forgery protection with origin verification | c |  | Origin check only active where hosts are declared; no Sec-Fetch-Site; token not bound to session in generated prelude |
| 6 | Release Notes | Partial | Job attributes (Tries, Backoff, Timeout, FailOnTimeout) | c |  | No timeout or fail-on-timeout |
| 7 | Release Notes | Missing | `Cache::touch` (extend TTL) | c |  | No TTL-extend call |
| 8 | Release Notes | Partial | Semantic / vector query clause (`whereVectorSimilarTo`) | a | 8084 | No query-builder clause on `DV.DB` |
| 9 | Installation | Partial | Start dev server, queue, Vite together (`composer run dev`) | a | 136 | Does not start a queue worker alongside; not run |
| 10 | Installation | Partial | IDE support / LSP | b | 17450 | No Dartvel language server or editor extension in this repo |
| 11 | Installation | Missing | Starter kits at `new` time | c |  | See Starter Kits section |
| 12 | Configuration | Partial | `about` command | c |  | Reports problems, not an overview of drivers and config |
| 13 | Configuration | Missing | `config:show` | c |  | Nothing prints a config section |
| 14 | Configuration | Missing | Env var types (true, null, empty) | c |  | No bool/null parsing |
| 15 | Configuration | Partial | Per-environment files (`.env.staging`) | c |  | No automatic `.env.<env>` pick; no public environment API |
| 16 | Configuration | Missing | Determine current environment (`App::environment`) | c |  | No app-facing API |
| 17 | Configuration | Missing | Encrypt env files (`env:encrypt/decrypt`, readable mode) | c |  | No encrypted `.env` committed to git workflow |
| 18 | Configuration | Partial | `config('a.b')` dot access, set at runtime, typed getters | c |  | No runtime dot-syntax config repository or typed getters |
| 19 | Configuration | Partial | Debug mode (`APP_DEBUG`) | c |  | No debug error page with stack and context |
| 20 | Configuration | Missing | Maintenance mode: `down` / `up` commands | b | 3367 | No `dartvel down/up` |
| 21 | Configuration | Partial | Maintenance: bypass secret | c |  | No secret URL plus bypass cookie |
| 22 | Configuration | Partial | Maintenance: shared across servers (cache driver) | c |  | No built-in file/cache driver |
| 23 | Configuration | Partial | Maintenance: pre-rendered view, redirect, Refresh/Retry-After | c |  | No render/redirect/retry options on server |
| 24 | Configuration | Missing | Maintenance and queues | c |  | \| Workers keep running while down |
| 25 | AI Assisted Development | Partial | MCP server with app-introspection tools | a | 18155 | 6 read-only graph tools; no DB query, log reading, browser logs, run-code or command discovery |
| 26 | AI Assisted Development | Missing | Custom guidelines directory (`.ai/guidelines`) | c |  | No merge of user guideline files |
| 27 | AI Assisted Development | Missing | Agent skills | a | 17988 | \| No skills output |
| 28 | AI Assisted Development | Partial | Documentation search API | c |  | No version-matched searchable ecosystem docs exposed to agents |
| 29 | AI Assisted Development | Partial | Tinker / run code in app context | c |  | Not exposed to MCP; not a REPL over app container |
| 30 | Directory Structure | Partial | `database/` (migrations, factories, seeds) | c |  | No model factories found |
| 31 | Directory Structure | Partial | `routes/channels.php` | b | 3316 | No channel authorisation file or Echo-style API found |
| 32 | Directory Structure | Partial | `storage/` and `storage:link` | c |  | No public-link command (not applicable on a binary) |
| 33 | Directory Structure | Partial | `Broadcasting/` classes | b | 3316 | See above |
| 34 | Directory Structure | Partial | `Console/` commands | a | 910 | No `make:command` style generator found |
| 35 | Directory Structure | Missing | `Events/` and `Listeners/` | c |  | \| No application event dispatcher (observability events are logs) |
| 36 | Directory Structure | Partial | `Notifications/` | a | 5074 | No database / Slack / SMS channels found |
| 37 | Directory Structure | Partial | `Rules/` | c |  | No standalone custom rule objects |
| 38 | Directory Structure | Partial | `make:*` generators | c |  | Only 4 kinds (no job, policy, middleware, mail) |
| 39 | Frontend | Missing | Starter kits for each frontend | c |  | \| See Starter Kits section |
| 40 | Starter Kits | Missing | Choose a kit at project creation | c |  | No kit/template flag |
| 41 | Starter Kits | Missing | Forgot / reset password flow | b | 5410 | No reset link flow |
| 42 | Starter Kits | Partial | Email verification on registration (`MustVerifyEmail`, `verified` middleware) | b | 5410 | Not at sign-up; no `verified` route middleware |
| 43 | Starter Kits | Partial | WorkOS-style hosted auth (magic auth, SSO) | c |  | No hosted-provider kit |
| 44 | Starter Kits | Partial | Teams (members, invitations, switch team) | a | 8547 | No team membership, invitations or switcher UI found |
| 45 | Starter Kits | Partial | Layout variants (sidebar/header, auth split/card) | c |  | No prebuilt layout variants |
| 46 | Starter Kits | Partial | Community kits (`--using`) | c |  | Modules, not project kits |
| 47 | Starter Kits | Partial | Agent Kit (Slack/Telegram/GitHub agents) | c |  | No Slack or GitHub agent scaffold |
| 48 | Starter Kits | Missing | Customise email template | c |  | \| No publishable mail theme |
| 49 | Deployment | Missing | `reload` long-running services | c |  | No restart-workers command |
| 50 | Deployment | Partial | Debug off in production | c |  | \| See Configuration |
| 51 | Deployment | Partial | Zero-downtime deploy | c |  | Not verified in this audit |
| 52 | Request Lifecycle | Partial | Response travels back through middleware | b | 3350 | No after-middleware (response modification) stage |
| 53 | Request Lifecycle | Missing | Terminable work after response | c |  | \| No terminate hook |
| 54 | Service Container | Missing | `bind` / factory bindings | c |  | \| No `DV.bind(factory)` |
| 55 | Service Container | Partial | `singleton` / instance binding | c |  | Instances only; no lazy factory |
| 56 | Service Container | Partial | `scoped` bindings | c |  | Not a general scoped binding |
| 57 | Service Container | Missing | `bindIf` / `singletonIf` | c |  | \| |
| 58 | Service Container | Partial | Interface to implementation | c |  | Per framework service only |
| 59 | Service Container | Missing | `#[Bind]` / `#[Singleton]` / `#[Scoped]` attributes | c |  | \| |
| 60 | Service Container | Missing | Contextual binding and contextual attributes | c |  | \| |
| 61 | Service Container | Missing | Binding primitives, typed variadics | c |  | \| |
| 62 | Service Container | Missing | Tagging | c |  | \| |
| 63 | Service Container | Missing | Extending bindings | c |  | \| |
| 64 | Service Container | Partial | `make` / `makeWith` / `bound` | c |  | No make-with-parameters, no `bound` check |
| 65 | Service Container | Missing | `call()` method injection | c |  | \| |
| 66 | Service Container | Missing | Resolving / rebinding events | c |  | \| |
| 67 | Service Providers | Partial | `register()` | c |  | No separate bind-only phase |
| 68 | Service Providers | Missing | `bindings` / `singletons` properties | c |  | \| |
| 69 | Facades | Partial | Helper functions (`config()`, `app()`, `view()`) | c |  | Few helpers |
| 70 | Facades | Partial | Facade swapping for tests (`shouldReceive`, `fake`) | b | 968 | Per-service fakes; no generic mock or spy; no assertions API |
| 71 | Facades | Missing | Real-time facades | c |  | \| |
| 72 | Facades | Missing | Custom facades (extend `Facade`) | c |  | \| App cannot add a `DV.Something` |
| 73 | Facades | Partial | Facade class reference table | c |  | \| Events, Gate, Pipeline, Process (`DV.$` exists), Schedule (`core/scheduling`), Redis, Session (`DV.Session`) differ; no Event, Pipeline |
| 74 | Routing | Partial | Basic routes, verbs (get/post/put/patch/delete/options) | c |  | Generator accepts `patch` and `options` suffixes and emits `router.patch(...)` but `Router` defines no `patch` or `options` (code reading only, not ru |
| 75 | Routing | Missing | Optional params | c |  | \| No page syntax; config routes pass path to go_router, untested |
| 76 | Routing | Partial | Regex constraints, global patterns | c |  | Not exposed to pages or backend functions |
| 77 | Routing | Partial | Inspect current route | c |  | Only for config routes |
| 78 | Routing | Partial | Route model binding (implicit) | c |  | No generic binding in routes or backend functions |
| 79 | Routing | Partial | Binding: soft deleted, custom key, scoping, missing-model handler | c |  | No `withTrashed`, key or scope on route |
| 80 | Routing | Missing | Enum binding, explicit binding | c |  | \| |
| 81 | Routing | Partial | Rate limiting (named limiters, per-user) | b | 3392 | Per-route limits, multiple limits, user-keyed in annotations not available; no Retry-After found |
| 82 | Middleware | Partial | Before / after middleware | b | 2824 | Chain cannot modify the response |
| 83 | Middleware | Partial | Global middleware | a | 3361 | `MiddlewareManager` has no caller in cli, shelf or flutter (grepped); generated routes run only declared keys |
| 84 | Middleware | Missing | Exclude middleware | c |  | \| |
| 85 | Middleware | Partial | Groups, aliases | c |  | No user-defined named groups or custom keys |
| 86 | Middleware | Missing | Custom middleware in app code | c |  | App cannot register its own key |
| 87 | Middleware | Missing | Parameters (`role:admin`) | c |  | No per-use arguments |
| 88 | Middleware | Missing | Terminable middleware | c |  | \| |
| 89 | CSRF Protection | Partial | Origin verification | c |  | Only when hosts are declared |
| 90 | CSRF Protection | Partial | Exclude URIs | c |  | No explicit except list |
| 91 | CSRF Protection | Missing | `X-XSRF-TOKEN` cookie pairing | c |  | \| |
| 92 | Controllers | Partial | Resource controllers (7 actions) | c |  | No REST resource routing generated for custom routes |
| 93 | Controllers | Missing | Partial / API resource routes | c |  | \| |
| 94 | Controllers | Missing | Nested, shallow, scoped resources | c |  | \| |
| 95 | Controllers | Missing | Naming resource routes and params | c |  | \| |
| 96 | Controllers | Missing | Localised resource URIs | c |  | \| |
| 97 | Controllers | Missing | Singleton resources | c |  | \| |
| 98 | Controllers | Partial | Form request injection | c |  | No FormRequest class |
| 99 | HTTP Requests | Missing | Trusted hosts | c |  | \| Only `dartvel.hosts` routing |
| 100 | HTTP Requests | Partial | Content negotiation | c |  | No `expectsJson`/`accepts` |
| 101 | HTTP Requests | Missing | Old input / flash | c |  | \| No flash or old-input |
| 102 | HTTP Requests | Partial | Cookies on request | c |  | No general cookie accessor |
| 103 | HTTP Requests | Missing | Trimming / normalisation | c |  | \| |
| 104 | HTTP Requests | Partial | Uploaded files | b | 5543 | No UploadedFile (mime, extension, hash name) |
| 105 | HTTP Requests | Partial | Store uploads | a | 5385 | Upload validation lives in media pipeline; not checked |
| 106 | HTTP Responses | Partial | Cache-control middleware | c |  | None for dynamic routes |
| 107 | HTTP Responses | Missing | Attach cookies, encryption | c |  | No cookie helper or encrypted cookies |
| 108 | HTTP Responses | Missing | Redirect with flashed data / input | c |  | \| |
| 109 | HTTP Responses | Missing | Markdown responses | c |  | \| |
| 110 | HTTP Responses | Missing | File response inline | c |  | \| |
| 111 | HTTP Responses | Missing | Streamed JSON, streamed download | b | 2826 | \| |
| 112 | HTTP Responses | Missing | Response macros | c |  | \| |
| 113 | Blade | Partial | Fonts directive | c |  | `packages/dartvel_cli/lib/src/build/web_fonts.dart`, `packages/dartvel_cli/test/web_fonts_test.dart` \| |
| 114 | Vite | Missing | Secure dev server / Sail / WSL | c |  | \| |
| 115 | Vite | Missing | Inline assets | c |  | \| |
| 116 | Vite | Partial | Fonts and providers | c |  | No font provider API |
| 117 | Vite | Partial | Custom base URLs | c |  | Not verified for CDN base |
| 118 | Vite | Missing | Subresource integrity | c |  | \| |
| 119 | Vite | Missing | Arbitrary tag attributes | c |  | \| |
| 120 | Vite | Missing | Dev server CORS and URLs | c |  | \| |
| 121 | URL Generation | Partial | Current and previous URL | c |  | No previous-URL helper |
| 122 | URL Generation | Missing | Model to URL param | c |  | \| |
| 123 | URL Generation | Missing | Signed URLs, temporary signed URLs, validation | a | 5409 | No signed route URLs |
| 124 | URL Generation | Missing | Default values (`URL::defaults`) | c |  | \| |
| 125 | HTTP Session | Partial | Session drivers (file, cookie, database, redis, memcached, dynamodb, array) | a | 3692 | No Redis, Memcached, cookie, file or DynamoDB session store |
| 126 | HTTP Session | Missing | Retrieve data: get with default, all, only, except, has, exists, missing | c |  | No general per-visitor key/value session |
| 127 | HTTP Session | Missing | Store data: put, push, pull, increment, decrement | c |  | Same |
| 128 | HTTP Session | Missing | Global `session()` helper | c |  | Same |
| 129 | HTTP Session | Missing | Flash data (flash, reflash, keep, now) | c |  | Needed for "saved" messages after a redirect |
| 130 | HTTP Session | Missing | Delete data (forget, flush) | c |  | Key-level delete absent because there is no key/value store |
| 131 | HTTP Session | Missing | Session cache (cache scoped to session) | c |  | No session-scoped cache |
| 132 | HTTP Session | Missing | Session blocking (`->block()`) | c |  | Concurrent writes to one session not serialized |
| 133 | Validation | Partial | `$request->validate()` / `Validator::make` for arbitrary input | c |  | No validator object for ad hoc input |
| 134 | Validation | Missing | `email`, `url`, `uuid`, `ulid`, `ip`, `mac_address`, `json`, `hex_color`, `timezone`, `active_url` | c |  | Only a regex `pattern` is available |
| 135 | Validation | Missing | `alpha`, `alpha_num`, `alpha_dash`, `ascii`, `lowercase`, `uppercase`, `starts_with`, `ends_with` | c |  | Written by hand as regex |
| 136 | Validation | Partial | `in`, `not_in`, `enum`, `between`, `gt`, `lt`, `multiple_of`, `digits`, `decimal` | c |  | No `in`/`digits`/`decimal`/`multiple_of` |
| 137 | Validation | Missing | `confirmed`, `same`, `different`, `current_password` | c |  | Password-confirm is by hand |
| 138 | Validation | Missing | Date rules (`date`, `after`, `before`, `date_format`) | c |  | Date range checks by hand |
| 139 | Validation | Missing | File rules (`file`, `image`, `mimes`, `mimetypes`, `dimensions`, `max` size) | c |  | No upload validation rule set |
| 140 | Validation | Missing | `exists` (database rule) | c |  | Existence check by hand |
| 141 | Validation | Missing | Conditional rules (`required_if`, `required_with`, `prohibited`, `exclude_if`, `sometimes`, `bail`, `Rule::when`) | c |  | No cross-field rules |
| 142 | Validation | Missing | Array validation (`users.*.email`, `Rule::forEach`, `array:keys`) | c |  | No wildcard rules |
| 143 | Validation | Missing | Rule builders (`Rule::unique()->ignore()`, `Rule::dimensions()`) | c |  | as the row above \| |
| 144 | Validation | Missing | Custom rule objects, closures, implicit rules | c |  | No extension point for custom field rules |
| 145 | Validation | Missing | Form request classes | c |  | Closest is a typed backend function |
| 146 | Validation | Partial | Error messages and MessageBag (first, get, all, has, wildcard) | c |  | No multi-error bag |
| 147 | Validation | Missing | Custom messages, attribute names, language-file messages | a | 2734 | Not translatable |
| 148 | Validation | Partial | Validation error response (422 + JSON errors keyed by field) | b | 2734 | One message, not a per-field map |
| 149 | Validation | Partial | Displaying errors (`@error`), old input, repopulating forms | c |  | No per-field error list across redirect; no `old()` |
| 150 | Validation | Missing | Named error bags | c |  | searched \| |
| 151 | Validation | Missing | Manual validators: `after()`, stop on first failure, fail on unknown fields | c |  | searched \| |
| 152 | Validation | Partial | Password rule (`Password::min()->mixedCase()->uncompromised()`) | c |  | No complexity rule builder (length, case, symbols) found |
| 153 | Validation | Missing | Rules from JSON Schema | c |  | Rarely used |
| 154 | Error Handling | Partial | Debug flag controls error detail | c |  | No dev error page with trace |
| 155 | Error Handling | Missing | `report()` per exception type, `stop()` | c |  | Single global path |
| 156 | Error Handling | Missing | Global and per-exception log context | c |  | `packages/dartvel_core/lib/src/observability/logging.dart` \| |
| 157 | Error Handling | Missing | Deduplicate reported exceptions | c |  | searched \| |
| 158 | Error Handling | Missing | Exception log levels per type | c |  | searched \| |
| 159 | Error Handling | Missing | `dontReport`, `ShouldntReport`, `stopIgnoring` | c |  | searched \| |
| 160 | Error Handling | Missing | Render per type (`render()`), `respond()`, `shouldRenderJsonWhen` | c |  | `packages/dartvel_shelf/lib/src/server.dart` \| |
| 161 | Error Handling | Partial | Reportable/renderable exception classes | c |  | Only 4xx; no custom render/report methods |
| 162 | Error Handling | Missing | Throttle reported exceptions (Lottery, Limit) | c |  | `packages/dartvel_core/lib/src/observability/log_shipping.dart` (`DVLogIngestOutcome.limited`) \| |
| 163 | Error Handling | Partial | `abort(404)` and friends | c |  | 4xx only; no `abort_if`/`abort_unless` |
| 164 | Error Handling | Missing | Per-status pages (403, 419, 429, 500, 503) and 4xx/5xx fallbacks | c |  | `packages/dartvel_core/test/error_routes_test.dart` (`dvNotFoundRoute`, `dvOfflineRoute`) \| |
| 165 | Logging | Partial | `daily`/`monthly` rotation, `max_files` | c |  | No calendar-based rotation |
| 166 | Logging | Partial | `errorlog`, `syslog` drivers | c |  | Native sink code not read in detail |
| 167 | Logging | Missing | `slack`, `papertrail` channels | c |  | `packages/dartvel_core/lib/src/observability/log_shipping.dart`, `packages/dartvel_core/lib/src/observability/otlp.dart`, `packages/dartvel_core/lib/s |
| 168 | Logging | Partial | Log levels (RFC 5424, 8 levels) | c |  | No emergency/alert/critical/notice |
| 169 | Logging | Partial | Per-channel minimum level | c |  | One floor, not per sink |
| 170 | Logging | Partial | `withContext`, `shareContext` | c |  | No ambient context |
| 171 | Logging | Partial | `Log::channel()`, `stack()`, `build()` on-demand | c |  | No named channels |
| 172 | Logging | Partial | Tail logs (Pail) with filters | a | 12925 | Not live follow; level/message/user filters not checked |
| 173 | Artisan Console | Missing | Tinker REPL | c |  | `packages/dartvel_cli/lib/src/commands/shell_command.dart` \| |
| 174 | Artisan Console | Partial | `make:*` generators | c |  | No command/job/event/listener/policy/request/middleware generators |
| 175 | Artisan Console | Partial | App-defined commands (class, signature, `handle`) | a | 13497 | No Dart command classes with typed args |
| 176 | Artisan Console | Partial | Closure commands (`routes/console.php`) | a | 910 | as the row above \| |
| 177 | Artisan Console | Missing | Isolatable commands (`--isolated`) | c |  | searched \| |
| 178 | Artisan Console | Partial | Arguments, options, arrays, shortcuts, descriptions | a | 13497 | Not available to app commands |
| 179 | Artisan Console | Missing | Prompting for missing input, Laravel Prompts | c |  | searched \| |
| 180 | Artisan Console | Partial | Output helpers (info, error, table, progress bar) | c |  | Not exposed to app commands |
| 181 | Artisan Console | Partial | Register commands (`withCommands`) | a | 13497 | Not checked in depth |
| 182 | Artisan Console | Missing | Call commands programmatically, queue commands | c |  | searched \| |
| 183 | Artisan Console | Missing | Signal handling (`trap`) | c |  | searched \| |
| 184 | Artisan Console | Missing | Stub customisation (`stub:publish`) | c |  | searched `stub` in `packages/dartvel_cli/lib` \| |
| 185 | Artisan Console | Missing | Command events | c |  | searched \| |
| 186 | Broadcasting | Partial | Drivers: Reverb, Pusher, Ably, Mercure | b | 4741 | No Pusher/Ably/Mercure adapters |
| 187 | Broadcasting | Partial | Event classes with `ShouldBroadcast`, name, data, queue, conditions | c |  | Models only; no arbitrary broadcast events |
| 188 | Broadcasting | Partial | Private channel authorization callbacks, channel classes | b | 3316 | No per-channel authorize for rooms |
| 189 | Broadcasting | Partial | Client library (Echo): listen, leave, connection status | b | 4741 | No general channel client |
| 190 | Broadcasting | Missing | Client events (whisper) | c |  | searched \| |
| 191 | Broadcasting | Missing | Broadcast after DB commit, rescue failures | c |  | searched \| |
| 192 | Cache | Missing | File, DynamoDB, MongoDB, null drivers | c |  | searched `core/cache` \| |
| 193 | Cache | Partial | `pull`, `forget`, `flush` | c |  | No pull |
| 194 | Cache | Partial | `add` (store if absent), `forever`, extend lifetime | c |  | No add, no touch |
| 195 | Cache | Partial | Increment/decrement | c |  | Not exposed on `DV.Cache` |
| 196 | Cache | Missing | Cache memoization | c |  | searched \| |
| 197 | Cache | Partial | Lock across processes, owner token, refresh | a | 5740 | `packages/dartvel_core/lib/src/cache/dv_cache.dart` doc \| |
| 198 | Cache | Missing | Concurrency limiting | c |  | searched \| |
| 199 | Cache | Missing | Cache failover store | c |  | searched `failover` \| |
| 200 | Cache | Missing | Cache events | c |  | searched \| |
| 201 | Collections | Missing | `pluck`, `keyBy`, `groupBy`, `chunk`, `partition`, `zip`, `unique`, `duplicates`, `pad`, `sliding`, `countBy` | c |  | Add as a small extension set |
| 202 | Collections | Partial | `sortBy`, `sortKeys`, `where*` family, `only`/`except`, `pull`, `forget` | c |  | No keyed helpers |
| 203 | Collections | Missing | `when`, `unless`, `pipe`, `tap`, `macro` | c |  | Dart extensions can do `macro` |
| 204 | Concurrency | Partial | Named results | c |  | No map-of-tasks form |
| 205 | Concurrency | Missing | Task timeouts | c |  | searched `packages/dartvel_core/lib/src/compute/workers.dart` \| |
| 206 | Concurrency | Missing | `Concurrency::defer` (after response) | c |  | searched \| |
| 207 | Context | Missing | `Context::add`/`get`/`has`/`forget`, stacks, hidden data | c |  | Internal zone keys only |
| 208 | Context | Partial | Context flows into log records | c |  | No user data |
| 209 | Context | Missing | Context flows into queued jobs | c |  | searched \| |
| 210 | Context | Missing | Scoped context, conditional, events (dehydrating, hydrated) | c |  | searched \| |
| 211 | Events | Missing | Define event classes, dispatch, listeners, discovery | c |  | Dart `Stream`/signals used inside apps |
| 212 | Events | Partial | Analytics and lifecycle events | c |  | Not general events |
| 213 | Events | Partial | Queued listeners (connection, delay, backoff, tries, unique, middleware, failed) | c |  | `core/queues/*`; `packages/dartvel_core/test/queue_worker_test.dart` \| |
| 214 | Events | Missing | Closure and wildcard listeners | c |  | searched \| |
| 215 | Events | Missing | Subscribers | c |  | searched \| |
| 216 | Events | Missing | Dispatch after commit, deferred events | c |  | searched \| |
| 217 | Events | Missing | Faking events in tests | c |  | searched \| |
| 218 | File Storage | Missing | Other drivers: FTP, SFTP | c |  | `packages/dartvel_core/lib/src/storage/gcs.dart`, `packages/dartvel_core/lib/src/storage/azure_blob.dart` (live tests); searched `ftp` \| |
| 219 | File Storage | Missing | Scoped, read-only, read-through disks | c |  | searched \| |
| 220 | File Storage | Partial | Obtain disk, on-demand disks | c |  | One active default, no named disks |
| 221 | File Storage | Missing | Download, stream, file URLs, temporary URLs, upload URLs | a | 5228 | searched `presign`, `signedUrl` \| |
| 222 | File Storage | Partial | Metadata (size, mime, last modified) | c |  | `packages/dartvel_core/lib/src/storage/file.dart` \| |
| 223 | File Storage | Missing | Prepend, append, copy, move | c |  | `DVFileStorageAdapter` has 5 methods \| |
| 224 | File Storage | Partial | File uploads, store with name or disk | b | 5543 | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` \| |
| 225 | File Storage | Missing | Visibility (public/private) | c |  | searched \| |
| 226 | File Storage | Partial | Directories (list, create, delete) | c |  | `packages/dartvel_core/lib/src/storage/adapters.dart` \| |
| 227 | Helpers | Missing | `Arr::` (get, set, has, only, except, pluck, flatten, dot, wrap ...) | c |  | Dart collection literals only |
| 228 | Helpers | Missing | `data_get`, `data_set`, `data_fill`, `data_forget` | c |  | searched \| |
| 229 | Helpers | Partial | `Number::format`, `currency`, `percentage`, locale | c |  | No `fileSize`, `abbreviate`, `forHumans`, `ordinal`, `spell` |
| 230 | Helpers | Missing | URL helpers (`route`, `url`, `asset`, `to_route`) | c |  | Not audited under Routing slice |
| 231 | Helpers | Partial | `abort`, `abort_if`, `abort_unless` | c |  | 4xx only |
| 232 | Helpers | Partial | `config()`, `env()` | c |  | `packages/dartvel_core/lib/src/secrets/`; `packages/dartvel_core/lib/src/observability/log_config.dart` \| |
| 233 | Helpers | Partial | `dispatch`, `event`, `broadcast`, `dispatch_sync` | c |  | `core/queues/*` \| |
| 234 | Helpers | Missing | `old`, `session`, `redirect`, `back`, `response`, `view`, `request`, `auth`, `cookie`, `validator`, `policy`, `fake` | c |  | `packages/dartvel_core/lib/src/web/page_data.dart` (`DVConfiguredRedirect`); `packages/dartvel_core/test/host_redirects_test.dart` \| |
| 235 | Helpers | Partial | `retry` helper | c |  | No generic `retry()` |
| 236 | Helpers | Missing | Deferred functions (run after response) | c |  | searched \| |
| 237 | Helpers | Missing | Lottery | c |  | searched \| |
| 238 | Helpers | Partial | Sleep (with fakes) | c |  | `packages/dartvel_core/lib/src/http/outbound.dart` \| |
| 239 | Helpers | Missing | Timebox | c |  | searched \| |
| 240 | HTTP Client | Partial | Query parameters | c |  | No query builder |
| 241 | HTTP Client | Missing | Form URL-encoded, multipart, `attach` | c |  | searched `multipart` in `packages/dartvel_core/lib/src/http/outbound.dart` \| |
| 242 | HTTP Client | Missing | Basic/digest auth | c |  | searched \| |
| 243 | HTTP Client | Partial | Concurrent requests, pool, batch | c |  | No `Http::pool()` |
| 244 | HTTP Client | Missing | Macros | c |  | searched \| |
| 245 | HTTP Client | Missing | Events (request sending/response received) | c |  | searched \| |
| 246 | Image Manipulation | Partial | Read images from uploads, storage, other sources | b | 5241 | No programmatic read API |
| 247 | Image Manipulation | Partial | Resize (scale, cover, fit) | c |  | Width and quality only |
| 248 | Image Manipulation | Missing | Other transformations (crop, rotate, blur, ...) | c |  | searched \| |
| 249 | Image Manipulation | Missing | Conditional transformations | c |  | \| |
| 250 | Image Manipulation | Missing | Store the result | c |  | \| |
| 251 | Image Manipulation | Partial | Inspect (width, height, format) | b | 5241 | `packages/dartvel_shelf/lib/src/image_codec.dart` \| |
| 252 | Image Manipulation | Missing | Drivers (GD, Imagick), custom | c |  | \| |
| 253 | Localization | Partial | Short-key vs string-as-key choice | c |  | \| |
| 254 | Localization | Missing | Override package language files | c |  | searched \| |
| 255 | Localization | Missing | Object replacement formatting | c |  | \| |
| 256 | Mail | Partial | Mailer configuration, default mailer | c |  | No named mailers, no config file, no per-message mailer choice |
| 257 | Mail | Missing | Failover and round-robin mailers | a | 5081 | Notifications fall back push to web push only; mail has no multi-provider |
| 258 | Mail | Partial | Generating mailables / mailable class | c |  | No mailable class, no generator (`dartvel generate` has page, model, backend-function, form only) |
| 259 | Mail | Partial | Configure sender (`from`, global from) | c |  | No global default `from` for direct sends |
| 260 | Mail | Missing | Recipients: cc, bcc, replyTo | c |  | Real gap for support and transactional mail |
| 261 | Mail | Missing | Attachments (disk, raw data, `Attachable`) | a | 5044 | Large for invoices and receipts |
| 262 | Mail | Missing | Inline attachments (CID) | b | 5044 | Same |
| 263 | Mail | Missing | Tags and metadata (Mailgun/Postmark tags) | a | 5044 | Small |
| 264 | Mail | Missing | Markdown mailables, components, CSS themes | a | 5046 | Medium; pairs with a mail template layer |
| 265 | Mail | Missing | Send via a specific mailer | c |  | Depends on named mailers |
| 266 | Mail | Missing | Queueing mail (queue, later, onQueue, ShouldQueue, afterCommit, failure handling) | a | 5048 | An app can dispatch its own job that sends, by hand |
| 267 | Mail | Missing | Render or preview a mailable in the browser | c |  | Small |
| 268 | Mail | Partial | Testing mail content and sending | b | 7810 | No `assertSent`, `assertQueued`, no fake facade |
| 269 | Mail | Partial | Local development (log driver, Mailpit, global `to`) | c |  | No log driver, no global `to` override |
| 270 | Mail | Missing | Mail events (MessageSending, MessageSent) | c |  | Small |
| 271 | Notifications | Missing | Queueing, delay, queue connection, afterCommit, shouldSend, afterSending | a | 5080 | Medium; needs queued mail and notification jobs |
| 272 | Notifications | Missing | Mail notifications: MailMessage builder (greeting, lines, action, error) | c |  | No builder, no HTML |
| 273 | Notifications | Partial | Mail sender, recipient, subject, mailer customization | c |  | No per-notification sender, subject, or mailer |
| 274 | Notifications | Missing | Mail attachments, tags, metadata, Symfony hook, using Mailables | a | 5044 | Follows mail gaps |
| 275 | Notifications | Missing | Previewing mail notifications | c |  | Small |
| 276 | Notifications | Missing | Markdown mail notifications | a | 5046 | Follows mail gap |
| 277 | Notifications | Missing | Database notifications (store, read/unread, `markAsRead`) | a | 5057 | No table, no read state, no inbox API. Big for a real app |
| 278 | Notifications | Missing | Broadcast notifications (realtime) | b | 5079 | Medium |
| 279 | Notifications | Missing | Slack notifications (Block Kit, interactivity) | c |  | Small to medium |
| 280 | Notifications | Partial | Testing (`Notification::fake`, `assertSentTo`) | b | 7810 | No assertion helpers |
| 281 | Notifications | Partial | Notification events (Sending, Sent, Failed) | b | 5081 | No event hooks |
| 282 | Notifications | Partial | Custom channels | c |  | `kind` is the fixed enum `DVNotificationProviderKind`, so a new channel type needs framework change |
| 283 | Package Development | Partial | Creating a package (skeleton, `laravel package`) | c |  | No scaffold command for a new module |
| 284 | Package Development | Missing | Testing a package inside a host app (Testbench) | c |  | Small |
| 285 | Package Development | Missing | Language files | c |  | Medium if modules need localized strings |
| 286 | Package Development | Partial | "About" command hook | c |  | A module cannot add rows to `doctor` output |
| 287 | Package Development | Missing | Registering CLI commands from a package | c |  | Small |
| 288 | Processes | Partial | `Process::run` and result inspection | c |  | No `command()`, no `seeInOutput`; `dart:io` only, unsupported on web |
| 289 | Processes | Missing | `throw` / `throwIf` | c |  | Small |
| 290 | Processes | Missing | Input (stdin) | c |  | Small |
| 291 | Processes | Missing | Timeout, idleTimeout, forever | c |  | Small to medium; a hung child hangs the caller |
| 292 | Processes | Missing | TTY mode | c |  | Small |
| 293 | Processes | Missing | Real-time output callback, `quietly` | c |  | Small |
| 294 | Processes | Missing | Pipelines | c |  | Small |
| 295 | Processes | Missing | Asynchronous processes (`start`, `running`, `wait`, `id`, `signal`, `latestOutput`, `waitUntil`) | c |  | Medium |
| 296 | Processes | Missing | Process pools, `concurrently` | c |  | Small |
| 297 | Processes | Missing | Faking, sequences, `describe`, assertions, `preventStrayProcesses` | c |  | Medium for testable code |
| 298 | Queues | Partial | Connections and queues | c |  | No multiple named connections |
| 299 | Queues | Missing | Model serialization in jobs | c |  | Small |
| 300 | Queues | Missing | Unique jobs, debounced jobs | a | 3177 | Medium |
| 301 | Queues | Missing | Encrypted jobs | c |  | Small; field cipher exists to reuse |
| 302 | Queues | Missing | Job middleware (rate limited, overlap, throttle exceptions, release, skip) | c |  | Medium |
| 303 | Queues | Missing | Delayed dispatch | a | 3173 | Medium; common first-week need |
| 304 | Queues | Missing | Sync, deferred and background dispatch | c |  | Small |
| 305 | Queues | Missing | Bulk dispatch | c |  | Small |
| 306 | Queues | Partial | Jobs and DB transactions (`afterCommit`) | a | 16396 | Dispatch inside a transaction can run before commit |
| 307 | Queues | Missing | Job chaining | c |  | Medium |
| 308 | Queues | Missing | Job batching (progress, cancel, callbacks, pruning) | b | 3180 | Large |
| 309 | Queues | Partial | Queue and connection selection, queue routing | c |  | No `Queue::route` |
| 310 | Queues | Missing | Time-based retries, max exceptions, timeout, failOnTimeout | a | 3174 | Medium; a stuck handler blocks the worker |
| 311 | Queues | Partial | Backoff | a | 3174 | Stored by DB, memory and Redis adapters but retry is immediate there (fail() requeues at once); applied only by SQS visibility. Not checked for AMQP,  |
| 312 | Queues | Missing | Manually release, fail, `FailOnException` | c |  | Small |
| 313 | Queues | Missing | SQS FIFO and fair queues, queue failover | c |  | Small |
| 314 | Queues | Missing | Queueing closures | c |  | Small |
| 315 | Queues | Partial | Queue worker (`queue:work`) | a | 3176 | Queue order is round-robin by batch, not strict priority; no `--timeout`, `--memory`, `--max-time`, `--tries` |
| 316 | Queues | Missing | Restart, pause, continue, signals (`queue:restart`, `Interruptible`) | a | 3176 | Small to medium |
| 317 | Queues | Partial | Job `failed()` callback | c |  | Not per job |
| 318 | Queues | Missing | Ignore missing models, DynamoDB failed store, disable failed storage | c |  | Small |
| 319 | Queues | Partial | Monitoring queues (`queue:monitor`, QueueBusy) | c |  | No depth threshold alert |
| 320 | Queues | Partial | Testing (`Queue::fake`, `Bus::fake`, assertions) | b | 7809 | No assertion helpers |
| 321 | Queues | Missing | Job events (before, after, failing, looping, WorkerIdle) | c |  | Small |
| 322 | Rate Limiting | Missing | `RateLimiter::attempt(key, max, callback, decay)` | c |  | Only an HTTP middleware exists |
| 323 | Rate Limiting | Missing | `tooManyAttempts`, `remaining`, `availableIn` | c |  | Small; building block `DVCountingCacheAdapter.increment` exists |
| 324 | Rate Limiting | Partial | `clear` | c |  | No general clear |
| 325 | Rate Limiting | Partial | Named limiters (`RateLimiter::for`), per-route limits | c |  | One setting for all routes; a route cannot pick its own budget except by building the middleware by hand |
| 326 | Search | Partial | Full-text indexes on columns (`$table->fullText`) | c |  | Postgres only. No MySQL or MariaDB full-text. No migration-level full-text index, because migrations are declarative (see Database: Migrations). |
| 327 | Search | Partial | `whereFullText` queries, relevance order | b | 8084 | Reached only through the generated `Model.search(...)`, not as a clause on a general query. There is no query builder (see Database: Query Builder). |
| 328 | Search | Partial | Storing and indexing vectors (`vector` column, HNSW index, `AsVector` cast) | a | 7994 | The only implementation in the repo is `DVInMemoryVectorAdapter` (grep for other implementers found none). The doc comment names pgvector, but there i |
| 329 | Search | Partial | Querying by similarity (`whereVectorSimilarTo`, `minSimilarity`) | a | 8084 | Works against the in-memory store. No similarity threshold clause on a model query; no `whereVectorDistanceLessThan`, `selectVectorDistance` or `order |
| 330 | Search | Missing | Reranking (`Reranking::of`, collection `rerank`) | c |  | No reranker API or provider. |
| 331 | Search | Partial | Combining techniques (full-text then rerank, vector plus filters) | c |  | No rerank stage; see rows above. |
| 332 | Strings | Missing | `Str::` helpers (camel, snake, kebab, studly, title, slug, plural, singular, limit, mask, after/before, between, contains, replace*, start/finish, wrap, uuid, ulid, random, words, excerpt...) | c |  | Dartvel exposes no string utility library |
| 333 | Strings | Missing | Fluent `Str::of()` chain | c |  | searched \| |
| 334 | Strings | Missing | Markdown, inline markdown | c |  | searched \| |
| 335 | Strings | Partial | Encrypt/decrypt strings, hash | c |  | Field-level, not general |
| 336 | Task Scheduling | Missing | Fluent frequency helpers (`everyFiveMinutes`, `dailyAt`, weekdays, between) | c |  | Small |
| 337 | Task Scheduling | Missing | Sub-minute tasks | c |  | Small |
| 338 | Task Scheduling | Missing | Scheduling Artisan commands, jobs, shell | c |  | Small |
| 339 | Task Scheduling | Missing | Timezones | a | 3033 | Small |
| 340 | Task Scheduling | Partial | Preventing overlaps | a | 3102 | Not across processes except via the lease |
| 341 | Task Scheduling | Missing | Maintenance mode, pause, `evenWhenPaused` | c |  | Small |
| 342 | Task Scheduling | Missing | Schedule groups | c |  | Small |
| 343 | Task Scheduling | Missing | `schedule:list` | c |  | Small |
| 344 | Task Scheduling | Partial | Task output, hooks (before, after, onSuccess, onFailure, ping URLs) | c |  | No before, after, success, output, or ping hooks |
| 345 | Task Scheduling | Missing | Scheduler events | c |  | Small |
| 346 | Authentication | Partial | Guards and providers | c |  | One provider, no multi-guard config |
| 347 | Authentication | Partial | Redirect unauthenticated and authenticated users | c |  | No "redirect signed-in users away from login" |
| 348 | Authentication | Missing | Specify a guard on a route | c |  | Follows multi-guard gap |
| 349 | Authentication | Missing | Extra credential conditions, `attemptWhen` | c |  | Small |
| 350 | Authentication | Partial | Remember me | c |  | No per-login remember choice, no `viaRemember` |
| 351 | Authentication | Partial | `login(user)`, `loginUsingId` | c |  | No one-line facade |
| 352 | Authentication | Missing | `once` (stateless single request) | c |  | Small |
| 353 | Authentication | Missing | HTTP Basic authentication of users | c |  | Small |
| 354 | Authentication | Partial | Custom guards, `viaRequest` | c |  | No guard registry |
| 355 | Authentication | Partial | `Authenticatable` contract | c |  | Concrete class, not an interface |
| 356 | Authentication | Missing | Automatic password rehashing | c |  | Small |
| 357 | Authentication | Missing | Auth events (Login, Failed, Lockout, Registered, Logout ...) | c |  | Medium; no hook for audit or welcome mail |
| 358 | Authorization | Missing | `denies`, `any`, `none` | c |  | Small |
| 359 | Authorization | Partial | `authorize` throwing | a | 3330 | No typed 403 exception |
| 360 | Authorization | Missing | Gate responses with messages, `inspect` | c |  | Small to medium |
| 361 | Authorization | Partial | Custom denial status (`denyAsNotFound`) | c |  | No 404 option |
| 362 | Authorization | Missing | `before` and `after` hooks | c |  | Small; needed for super-admin pattern |
| 363 | Authorization | Missing | Inline `allowIf` and `denyIf` | c |  | Small |
| 364 | Authorization | Missing | Policy `before` filters | c |  | Small |
| 365 | Authorization | Missing | Via templates (`@can`) | c |  | Small |
| 366 | Authorization | Partial | Extra context arguments | c |  | Small |
| 367 | Email Verification | Missing | `MustVerifyEmail` and `email_verified_at` | b | 5410 | Large for a Laravel-style app |
| 368 | Email Verification | Missing | Send verification on registration | b | 5410 | Same |
| 369 | Email Verification | Partial | Verification notice and handler (signed link, `EmailVerificationRequest`) | b | 5410 | Code, not link; only for changing address; token store is memory-only |
| 370 | Email Verification | Partial | Resend | c |  | No dedicated route |
| 371 | Email Verification | Missing | `verified` middleware | c |  | Small once the flag exists |
| 372 | Email Verification | Missing | Signed URLs (`signed` middleware) | a | 5409 | Medium |
| 373 | Email Verification | Missing | Verified event | c |  | Small |
| 374 | Encryption | Partial | `Crypt::encryptString` / `decryptString` | c |  | No general-purpose facade; server cipher is tied to a model field |
| 375 | Encryption | Partial | `APP_KEY` and `key:generate` | c |  | Two key stores, no single app key |
| 376 | Hashing | Partial | Bcrypt and Argon2 drivers | c |  | No bcrypt, no Argon2, no driver choice |
| 377 | Hashing | Missing | `HASH_DRIVER` config, `config:publish hashing` | c |  | Small |
| 378 | Resetting Passwords | Missing | Reset driver config (database or cache, expire, throttle) | b | 5410 | No reset config |
| 379 | Resetting Passwords | Partial | `CanResetPassword`, `Notifiable` on the model | b | 5410 | No broker |
| 380 | Resetting Passwords | Partial | Trusted hosts | c |  | Not tied to reset links |
| 381 | Resetting Passwords | Missing | Forgot-password request route (`sendResetLink`) | b | 5410 | Large, expected on day one |
| 382 | Resetting Passwords | Missing | Reset form and `Password::reset` (token, email, confirmed) | b | 5410 | Building blocks exist: `DVAuthTokens`, `DVOneTimeCode`, `DV.Auth.askForCode`, `changePassword` |
| 383 | Resetting Passwords | Missing | Status translations (`passwords.php`) | c |  | Follows reset flow |
| 384 | Resetting Passwords | Missing | `auth:clear-resets` | c |  | Follows reset flow |
| 385 | Resetting Passwords | Missing | Reset link and email customization | b | 5410 | Follows reset flow |
| 386 | Database: Getting Started | Missing | SQL Server | c |  | No adapter |
| 387 | Database: Getting Started | Missing | MongoDB | a | 4108 | No driver, no adapter |
| 388 | Database: Getting Started | Missing | Read and write connections, sticky | a | 12845 | No read replica routing |
| 389 | Database: Getting Started | Missing | PreventStaleDatabaseReads middleware, usingWritePdo, withoutAffectingStickiness | a | 12845 | Depends on read/write split |
| 390 | Database: Getting Started | Missing | Pooled PostgreSQL (PgBouncer) with direct connection | a | 12845 | Single connection per adapter, no pool |
| 391 | Database: Getting Started | Missing | Connection pool in general | a | 12845 | No pool |
| 392 | Database: Getting Started | Missing | `DB::scalar` | c |  | Use `query` and read first cell |
| 393 | Database: Getting Started | Missing | `selectResultSets` (multi result sets) | c |  | Stored procedures not supported |
| 394 | Database: Getting Started | Missing | Named bindings (`:id`) | c |  | adapters bind lists only \| |
| 395 | Database: Getting Started | Partial | Multiple connections (`DB::connection('x')`) | c |  | No named connection registry on `DV.Database` |
| 396 | Database: Getting Started | Missing | Vitess `olap` / `isVitess` | c |  | Niche |
| 397 | Database: Getting Started | Partial | Query events (`DB::listen`) | b | 12131 | No in-process `listen(callback)` with bindings and time; no `toRawSql` |
| 398 | Database: Getting Started | Missing | `whenQueryingForLongerThan` cumulative time monitor | c |  | none \| |
| 399 | Database: Getting Started | Missing | `beginTransaction/commit/rollBack` | a | 16385 | Biggest data-layer gap |
| 400 | Database: Getting Started | Missing | `artisan db` CLI shell | c |  | `packages/dartvel_cli/lib/src/commands/db_command.dart` has migrate, push, pull, seed only \| |
| 401 | Database: Getting Started | Missing | `db:show`, `db:table`, `Schema::getTables/getColumns/getIndexes/getForeignKeys` | c |  | No schema introspection API or command |
| 402 | Database: Getting Started | Missing | `db:monitor` / DatabaseBusy event | c |  | none \| |
| 403 | Database: Query Builder | Partial | Fluent builder `DB::table()` | a | 13860 | Not fluent, no joins, grouping, aggregates other than count |
| 404 | Database: Query Builder | Missing | Typed model query (`Model::where(...)`) | a | 13860 | Whole surface |
| 405 | Database: Query Builder | Partial | get / first / find / pluck / value | b | 4195 | No first, value, pluck, `findOrFail` |
| 406 | Database: Query Builder | Missing | Chunking (`chunk`, `chunkById`) | b | 3135 | `packages/dartvel_core/lib/src/data/import_chunking.dart` is import only \| |
| 407 | Database: Query Builder | Missing | Lazy streaming (`lazy`, `cursor`) | b | 3135 | \| `all()` loads everything |
| 408 | Database: Query Builder | Partial | Aggregates (count, max, min, avg, sum) | a | 13860 | rest via raw SQL |
| 409 | Database: Query Builder | Missing | exists / doesntExist | c |  | \| |
| 410 | Database: Query Builder | Partial | select / distinct / addSelect | a | 4195 | No distinct, aliases |
| 411 | Database: Query Builder | Missing | Joins (inner, left, right, cross, subquery, lateral) | c |  | Raw SQL only |
| 412 | Database: Query Builder | Missing | Unions | c |  | \| |
| 413 | Database: Query Builder | Partial | Basic where (`=`, `<>`, `<`, `>`, like) | b | 4201 | No `LIKE`, no `in`, no `between`, no `not` (proposal says so) |
| 414 | Database: Query Builder | Missing | whereNot, whereAny/All/None | c |  | \| |
| 415 | Database: Query Builder | Missing | whereIn / whereBetween / whereDate / whereColumn | c |  | \| |
| 416 | Database: Query Builder | Missing | JSON where clauses | c |  | \| Structured fields are stored as JSON text, not queryable |
| 417 | Database: Query Builder | Missing | whereExists / subquery where | c |  | \| |
| 418 | Database: Query Builder | Partial | orderBy / latest / oldest | a | 4195 | no inRandomOrder, reorder |
| 419 | Database: Query Builder | Missing | groupBy / having | c |  | \| |
| 420 | Database: Query Builder | Missing | Conditional clauses (`when`) | c |  | \| Dart `if` in builder code would do it once a builder exists |
| 421 | Database: Query Builder | Partial | Insert, insertOrIgnore, insertGetId | b | 4197 | No bulk insert, no auto-increment id |
| 422 | Database: Query Builder | Missing | Update JSON columns | c |  | \| |
| 423 | Database: Query Builder | Missing | increment / decrement | c |  | not for table columns |
| 424 | Database: Query Builder | Partial | delete / truncate | b | 4199 | no truncate |
| 425 | Database: Query Builder | Missing | Reusable query components / pipes | c |  | \| |
| 426 | Database: Query Builder | Missing | Debugging (`dd`, `toSql`, `dump`) | c |  | \| |
| 427 | Database: Pagination | Missing | `paginate(n)` on query builder / model | b | 1311 | grep paginate/perPage in `packages/*/lib`: only search results \| |
| 428 | Database: Pagination | Missing | `simplePaginate` | c |  | \| |
| 429 | Database: Pagination | Missing | `cursorPaginate` | c |  | \| |
| 430 | Database: Pagination | Partial | Paginator classes (`LengthAwarePaginator`, items, total, currentPage, lastPage, hasMorePages, url...) | c |  | No generic paginator, no URLs |
| 431 | Database: Pagination | Missing | Page from `?page=` request value | c |  | \| |
| 432 | Database: Pagination | Missing | Multiple paginators per page (`pageName`) | c |  | \| |
| 433 | Database: Pagination | Missing | Manual paginator over an in-memory list | c |  | \| |
| 434 | Database: Pagination | Missing | `withPath`, `appends`, `withQueryString`, `fragment` | c |  | \| |
| 435 | Database: Pagination | Missing | `links()` view, Tailwind/Bootstrap views, `onEachSide` | c |  | Virtualized lists (`DVLazyListView`, `packages/dartvel_flutter/lib/src/lists/lazy_lists.dart`) are render-time laziness, not data paging |
| 436 | Database: Pagination | Missing | Paginator to JSON (`total`, `per_page`, `data`...) | c |  | \| |
| 437 | Database: Pagination | Missing | Paginated GraphQL / API lists | c |  | Edge pricing knows page-size args (`packages/dartvel_core/lib/src/graphql/limits.dart`) but models offer none |
| 438 | Database: Migrations | Missing | Migration class with `up` / `down` | c |  | \| Hand-written data migrations not possible except seeds or raw SQL |
| 439 | Database: Migrations | Missing | Squash migrations / schema dump | c |  | \| Not needed in declarative mode |
| 440 | Database: Migrations | Missing | Migration status (`migrate:status`) | c |  | \| No migrations table |
| 441 | Database: Migrations | Missing | Isolated execution (`--isolated`) | c |  | \| |
| 442 | Database: Migrations | Missing | Rollback / reset / refresh / fresh (`migrate:rollback`...) | c |  | \| Owner rule: roll forward. Expand/contract phases give a safe-rollback model instead |
| 443 | Database: Migrations | Partial | `Schema::table` update | a | 4235 | MySQL never alters existing tables |
| 444 | Database: Migrations | Missing | Rename / drop table | c |  | \| |
| 445 | Database: Migrations | Missing | `hasTable` / `hasColumn` | c |  | \| |
| 446 | Database: Migrations | Missing | Table options (engine, charset, temporary, comment) | c |  | \| |
| 447 | Database: Migrations | Partial | Column types (string, integer, decimal, json, uuid, timestamp, etc., ~60 types) | a | 4235 | No typed columns: no decimal, no date types, DB cannot sort numbers numerically. `DVRecordTable(types:)` exists but generator does not pass it |
| 448 | Database: Migrations | Missing | Auto-increment `id()`, `foreignId`, `uuid`, `ulid` | c |  | grep uuid/ulid in generators: none \| |
| 449 | Database: Migrations | Partial | `timestamps()`, `softDeletes()`, `rememberToken()` | c |  | timestamps absent |
| 450 | Database: Migrations | Partial | Modify column (`change`) | a | 4235 | Never alters or drops |
| 451 | Database: Migrations | Partial | Rename / drop column | a | 4235 | No simple command |
| 452 | Database: Migrations | Partial | Indexes: index, unique, primary, fulltext, spatial | a | 2318 | Declared indexes feed Studio and app-level unique check; model migration does not create them |
| 453 | Database: Migrations | Missing | Rename / drop index | c |  | \| |
| 454 | Database: Migrations | Missing | Foreign key constraints (`constrained`, onDelete) | a | 4134 | Referential integrity not in DB |
| 455 | Database: Migrations | Partial | Toggle FK constraints | c |  | `packages/dartvel_core/lib/src/database/sqlite_adapter_ffi.dart` \| |
| 456 | Database: Migrations | Missing | Migration events | c |  | \| |
| 457 | Database: Seeding | Missing | `make:seeder` | c |  | \| |
| 458 | Database: Seeding | Missing | `--class` to run one seeder | c |  | \| Runs every discovered file |
| 459 | Database: Seeding | Partial | `$this->call([...])` ordering | c |  | no explicit ordering API |
| 460 | Database: Seeding | Partial | Seeding via model factories | c |  | Factory does not persist; no `count().hasPosts()` |
| 461 | Database: Seeding | Missing | `migrate:fresh --seed` | c |  | \| |
| 462 | Database: Seeding | Missing | `--force` production prompt | c |  | \| |
| 463 | Redis | Partial | Redis config in `config/database.php`, URL | c |  | URL only; no config object |
| 464 | Redis | Missing | TLS (`rediss://`, scheme tls) | c |  | `packages/dartvel_core/lib/src/cache/redis.dart` "has no TLS" \| |
| 465 | Redis | Missing | Clusters, client-side sharding | c |  | \| |
| 466 | Redis | Missing | Retry / backoff, command retries | c |  | \| |
| 467 | Redis | Missing | Unix socket | c |  | `packages/dartvel_core/lib/src/cache/redis_socket_io.dart` host/port only \| |
| 468 | Redis | Partial | Multiple connections (`Redis::connection('x')`) | c |  | \| no registry |
| 469 | Redis | Missing | Transactions (MULTI/EXEC) | c |  | \| Only raw `command(['MULTI'])`, untested |
| 470 | Redis | Partial | Lua `eval` | c |  | \| untested |
| 471 | Redis | Missing | Pipelining | c |  | \| |
| 472 | Redis | Missing | Pub/Sub `publish`, `subscribe`, `psubscribe` | b | 4743 | `packages/dartvel_core/lib/src/sync/model_sync.dart` ("Redis pub/sub" appears only in a comment) \| |
| 473 | Redis | Partial | Redis as session / lock store | a | 3692 | `packages/dartvel_core/lib/src/scheduling/scheduler.dart` \| |
| 474 | MongoDB | Missing | MongoDB connection (`dsn`, database) | a | 4108 | No driver |
| 475 | MongoDB | Missing | Eloquent models in MongoDB collections | a | 4213 | Generated models do not go through `DVRecordAdapter` yet (proposal step 3 not done) |
| 476 | MongoDB | Partial | Embedded relationships | a | 4108 | works on SQL, not a document store |
| 477 | MongoDB | Missing | Query builder, raw queries, aggregation pipelines | a | 13869 | \| |
| 478 | Eloquent: Getting Started | Partial | Primary keys | c |  | No auto-increment, no composite keys, no custom key name option |
| 479 | Eloquent: Getting Started | Missing | UUID / ULID keys | c |  | \| |
| 480 | Eloquent: Getting Started | Missing | Timestamps (`created_at`, `updated_at`) | c |  | grep: only a label helper \| |
| 481 | Eloquent: Getting Started | Partial | Database connections per model | c |  | no `connection` option |
| 482 | Eloquent: Getting Started | Missing | Building queries on a model (`where`, `orderBy`...) | a | 13860 | see query-builder section \| |
| 483 | Eloquent: Getting Started | Missing | Refresh / fresh a model | c |  | \| |
| 484 | Eloquent: Getting Started | Missing | Chunk, lazy collections, cursors | b | 3135 | \| |
| 485 | Eloquent: Getting Started | Missing | Subquery selects / ordering | c |  | \| |
| 486 | Eloquent: Getting Started | Missing | firstOrCreate / updateOrCreate | c |  | \| |
| 487 | Eloquent: Getting Started | Missing | Aggregates (count, sum, max) | a | 13860 | \| |
| 488 | Eloquent: Getting Started | Partial | Delete model / by key / by query | b | 4199 | no `destroy(id)` or delete by query on models |
| 489 | Eloquent: Getting Started | Partial | `withTrashed`; `onlyTrashed`; `forceDelete` | b | 2459 | `onlyTrashed`, `forceDelete` missing |
| 490 | Eloquent: Getting Started | Partial | Pruning models (`Prunable`, `model:prune`) | c |  | Time-based only, no custom prune query |
| 491 | Eloquent: Getting Started | Partial | Global scopes | c |  | custom global scopes missing |
| 492 | Eloquent: Getting Started | Missing | Local scopes | c |  | \| |
| 493 | Eloquent: Getting Started | Missing | Pending attributes, after-query callbacks | c |  | \| |
| 494 | Eloquent: Getting Started | Missing | Compare models (`is`, `isNot`) | a | 2311 | grep operator == in generator: none \| |
| 495 | Eloquent: Getting Started | Partial | Model events (creating, saving, updated...) | c |  | No before-save hooks, no cancel |
| 496 | Eloquent: Getting Started | Missing | Observers | c |  | \| |
| 497 | Eloquent: Getting Started | Partial | Observers and DB transactions (`afterCommit`) | c |  | not tied to model events |
| 498 | Eloquent: Getting Started | Missing | Muting events / saveQuietly | c |  | \| |
| 499 | Eloquent: Relationships | Missing | One to one / has one | a | 4134 | \| |
| 500 | Eloquent: Relationships | Missing | One to many / has many | a | 4134 | \| |
| 501 | Eloquent: Relationships | Partial | Belongs to (inverse), default models | a | 4134 | Studio data API only; code `@DVModel` has no relation declaration; no accessor, no join |
| 502 | Eloquent: Relationships | Missing | Has one of many | c |  | \| |
| 503 | Eloquent: Relationships | Missing | Has one / many through | c |  | \| |
| 504 | Eloquent: Relationships | Missing | Scoped relationships | c |  | \| |
| 505 | Eloquent: Relationships | Missing | Many to many, pivot table, pivot columns | b | 4134 | \| |
| 506 | Eloquent: Relationships | Missing | Custom pivot models | c |  | \| |
| 507 | Eloquent: Relationships | Missing | Polymorphic (one/many/many-to-many) | c |  | \| |
| 508 | Eloquent: Relationships | Missing | Dynamic relationships | c |  | \| |
| 509 | Eloquent: Relationships | Missing | Querying relations (`has`, `whereHas`, `doesntHave`) | c |  | \| |
| 510 | Eloquent: Relationships | Missing | Aggregating related (`withCount`, `withSum`) | c |  | \| |
| 511 | Eloquent: Relationships | Missing | Eager loading (`with`), nested, constrained | c |  | \| |
| 512 | Eloquent: Relationships | Missing | Lazy eager loading (`load`) | c |  | \| |
| 513 | Eloquent: Relationships | Missing | Automatic eager loading, prevent lazy loading | c |  | \| |
| 514 | Eloquent: Relationships | Missing | Save / create related, `associate`, `attach`, `sync`, `toggle` | c |  | \| |
| 515 | Eloquent: Relationships | Missing | Touching parent timestamps | c |  | \| |
| 516 | Eloquent: Relationships | Missing | Foreign keys in the database | b | 4134 | \| |
| 517 | Eloquent: Collections | Missing | `load`, `loadMissing` | c |  | \| needs relations |
| 518 | Eloquent: Collections | Missing | `fresh` | c |  | \| |
| 519 | Eloquent: Collections | Missing | `makeVisible`, `makeHidden`, `mergeVisible/Hidden`, `setVisible/Hidden` | c |  | per-instance visibility changes |
| 520 | Eloquent: Collections | Missing | `toQuery` | c |  | \| |
| 521 | Eloquent: Mutators and Casting | Partial | Mutators (set transforms) | c |  | no setter hook that transforms on write |
| 522 | Eloquent: Mutators and Casting | Missing | `timestamp`, `decimal:n` | c |  | \| no decimal casting or money type in models |
| 523 | Eloquent: Mutators and Casting | Missing | `hashed` cast | c |  | grep: no hashed cast \| |
| 524 | Eloquent: Mutators and Casting | Missing | Stringable / Uri / Vector / Binary casts | c |  | \| |
| 525 | Eloquent: Mutators and Casting | Missing | Query-time casting (`withCasts`) | c |  | \| |
| 526 | Eloquent: Mutators and Casting | Missing | Custom casts (`CastsAttributes`), value objects, inbound, parameters, comparing, Castable | c |  | \| |
| 527 | Eloquent: API Resources | Missing | `make:resource` | c |  | \| |
| 528 | Eloquent: API Resources | Missing | Resource collections, `toResource`, `UseResource` | c |  | \| |
| 529 | Eloquent: API Resources | Missing | Preserve keys, `Collects` | c |  | \| |
| 530 | Eloquent: API Resources | Missing | Data wrapping (`data`), `withoutWrapping` | c |  | \| |
| 531 | Eloquent: API Resources | Missing | Pagination meta/links in response | c |  | \| |
| 532 | Eloquent: API Resources | Partial | Conditional attributes (`when`, `mergeWhen`, `whenHas`, `whenNotNull`) | c |  | Policy-driven, not arbitrary per-field conditions |
| 533 | Eloquent: API Resources | Missing | Conditional relationships / counts / pivot | c |  | \| needs relations |
| 534 | Eloquent: API Resources | Missing | Meta, links, `additional`, `with` | c |  | \| |
| 535 | Eloquent: API Resources | Missing | JSON:API resources (sparse fieldsets, includes) | c |  | GraphQL is the field-selection answer |
| 536 | Eloquent: Serialization | Missing | Visible allow-list | c |  | \| |
| 537 | Eloquent: Serialization | Missing | `makeVisible`/`makeHidden` at runtime | c |  | \| |
| 538 | Eloquent: Serialization | Missing | Appends (computed attributes in JSON) | c |  | \| |
| 539 | Eloquent: Serialization | Partial | Date serialization format, `serializeDate`, per-attribute | c |  | no custom format |
| 540 | Eloquent: Factories | Partial | Factory class with `definition()` | a | 7806 | Defaults are generated from types; no Faker-style data |
| 541 | Eloquent: Factories | Missing | `create()` persisted | a | 7806 | `packages/dartvel_cli/lib/src/generators/model_generator.dart` factory `create()` \| |
| 542 | Eloquent: Factories | Partial | States (`state`, named state methods) | a | 7806 | no composable state callbacks |
| 543 | Eloquent: Factories | Partial | Sequences (`Sequence`, `sequence`) | c |  | no user-defined sequence of values |
| 544 | Eloquent: Factories | Missing | `trashed` state | c |  | \| |
| 545 | Eloquent: Factories | Missing | Callbacks (`afterMaking`, `afterCreating`) | c |  | \| |
| 546 | Eloquent: Factories | Partial | Relationships: `has`, `for`, `hasAttached`, magic `hasPosts`, `recycle` | c |  | No relation-aware factories (no relations exist) |
| 547 | Eloquent: Factories | Missing | Faker | c |  | grep faker: none \| |
| 548 | AI: Getting Started | Partial | Package map: SDK, Converse, MCP, Boost | c |  | No Converse equivalent (see Converse) |
| 549 | AI: Getting Started | Partial | Add AI to an existing app via the SDK | c |  | Surface is much smaller than the SDK (see AI SDK) |
| 550 | AI: Getting Started | Partial | Expose app to ChatGPT/Claude via MCP | b | 6501 | No generated HTTP MCP endpoint, no auth for MCP clients |
| 551 | AI: Getting Started | Partial | Agents calling external MCP servers | c |  | Tools only; stdio/stream transport only, no HTTP transport |
| 552 | AI: Getting Started | Missing | Starter kit for a new agent (Agent Kit) | c |  | No agent starter |
| 553 | AI: Getting Started | Partial | Coding agents get guidelines and tools (Boost) | b | 17878 | See Boost |
| 554 | Laravel AI SDK | Partial | Install and `config/ai.php` provider config | c |  | No config file with named connections and a default |
| 555 | Laravel AI SDK | Partial | Providers: OpenAI, Anthropic, Gemini, etc | c |  | No xAI, Groq, Mistral, Cohere, DeepSeek, Azure, ElevenLabs, Jina, Voyage adapters (OpenAI base URL override may cover some, not tested as a feature) |
| 556 | Laravel AI SDK | Partial | Custom base URLs, OpenAI-compatible provider driver | c |  | No generic "openai-compatible" driver with header/model maps |
| 557 | Laravel AI SDK | Partial | Per-call provider/model/timeout | c |  | No per-call model or timeout |
| 558 | Laravel AI SDK | Partial | Agent classes (`make:agent`) | c |  | No agent class, no `instructions()` pattern, no generator |
| 559 | Laravel AI SDK | Partial | Prompting and raw responses | c |  | No raw response, steps, usage or token counts |
| 560 | Laravel AI SDK | Missing | Conversation context and remembered conversations | c |  | No message history, no conversation store, no participants |
| 561 | Laravel AI SDK | Partial | Attachments (images, documents) | c |  | No Document/Image attachment API on `DV.AI` |
| 562 | Laravel AI SDK | Missing | Streaming responses | c |  | No token streaming from providers |
| 563 | Laravel AI SDK | Missing | Stream protocols (Vercel data protocol), frontend integration | c |  | Large frontend helper set absent |
| 564 | Laravel AI SDK | Missing | Broadcasting AI streams | c |  | Depends on streaming |
| 565 | Laravel AI SDK | Partial | Tool argument validation, repair, runtime overrides | c |  | No validation helper, no repair |
| 566 | Laravel AI SDK | Partial | Similarity search tool, deferred tool loading (ToolSearch) | a | 6545 | Not packaged as an agent tool; no deferred tool loading |
| 567 | Laravel AI SDK | Missing | File storage tools, provider tools (web search, web fetch, file search, code execution) | c |  | Not found |
| 568 | Laravel AI SDK | Missing | Skills for agents | c |  | Not found |
| 569 | Laravel AI SDK | Missing | Sub-agents, middleware, stop conditions | b | 6555 | Only iteration cap |
| 570 | Laravel AI SDK | Partial | Anonymous agents, attribute config (MaxSteps, Temperature, etc) | c |  | No temperature/topP/timeout config |
| 571 | Laravel AI SDK | Missing | Human tool approval | a | 6524 | Not found |
| 572 | Laravel AI SDK | Missing | Image generation | c |  | Not found |
| 573 | Laravel AI SDK | Missing | Audio (text to speech) | c |  | Not found |
| 574 | Laravel AI SDK | Partial | Transcription | c |  | No diarization, no storage/upload sources; Anthropic/others unsupported |
| 575 | Laravel AI SDK | Partial | Vector similarity queries on models | a | 8084 | No `whereVectorSimilarTo` on the database layer or pgvector column type found |
| 576 | Laravel AI SDK | Missing | Reranking, classification | b | 6564 | Not found |
| 577 | Laravel AI SDK | Missing | Files and vector stores (provider APIs) | c |  | Not found |
| 578 | Laravel AI SDK | Partial | Testing fakes (Agent::fake, assertPrompted) | b | 7812 | No prompt/response faking or assertions |
| 579 | Laravel AI SDK | Partial | Events | c |  | No event dispatch API |
| 580 | Laravel Converse | Missing | Slack, Telegram, GitHub, Teams platforms | c |  | Not found |
| 581 | Laravel Converse | Missing | `converse:setup`, `converse:chat`, `converse:list` | c |  | Not found |
| 582 | Laravel Converse | Missing | Bots and agent bots, handlers (mentions, DMs, commands, actions) | c |  | Not found |
| 583 | Laravel Converse | Missing | Threads, cards, buttons, attachments | c |  | Not found |
| 584 | Laravel Converse | Missing | Web chat component, streaming/polling | c |  | Not found |
| 585 | Laravel Converse | Missing | Custom drivers, pruning, testing | c |  | Not found |
| 586 | Laravel MCP | Partial | Web and local server registration | b | 6501 | No `Mcp::web` HTTP route; server class not mounted by generated backend (no use found outside mcp.dart) |
| 587 | Laravel MCP | Missing | Tool output schema, annotations, structured and streaming responses | c |  | Not found |
| 588 | Laravel MCP | Missing | Prompts primitive | c |  | Not found |
| 589 | Laravel MCP | Missing | Resources and resource templates | c |  | Not found |
| 590 | Laravel MCP | Missing | MCP Apps (UI resources) | c |  | Not found |
| 591 | Laravel MCP | Missing | Skills, metadata, icons, client capabilities | c |  | Not found |
| 592 | Laravel MCP | Missing | Searchable tool catalogs | a | 6545 | Not found |
| 593 | Laravel MCP | Partial | OAuth 2.1 / Sanctum auth for MCP | c |  | No MCP-specific auth wiring |
| 594 | Laravel MCP | Partial | MCP client: connect, named clients, auth | c |  | One transport, no named config, no auth, no web client |
| 595 | Laravel MCP | Missing | Client prompts and resources | c |  | Not found |
| 596 | Laravel MCP | Partial | Testing servers, inspector | c |  | No test API or inspector |
| 597 | Laravel Boost | Partial | MCP server for the app | b | 18102 | No database query/schema, logs, last error, URL or docs search tools |
| 598 | Laravel Boost | Missing | Auto-register MCP in each editor | c |  | Manual config |
| 599 | Laravel Boost | Partial | Docs search API for agents | c |  | Not a hosted semantic search tool |
| 600 | Laravel Boost | Missing | Custom guidelines, overrides, package guidelines | c |  | Not found |
| 601 | Laravel Boost | Missing | Agent Skills (SKILL.md) | a | 17988 | Not found |
| 602 | Laravel Boost | Missing | Project rules / record-rule | c |  | Not found |
| 603 | Laravel Agent Kit | Missing | Starter project with SDK, Converse, MCP, Boost | c |  | Not found |
| 604 | Laravel Agent Kit | Partial | Agent class and tool scaffolding | c |  | No agent scaffold |
| 605 | Laravel Agent Kit | Missing | Terminal chat with agent | c |  | Not found |
| 606 | Laravel Agent Kit | Partial | Evals (`--evals`) | a | 7791 | No CLI flag, no model-graded `toSatisfy` |
| 607 | Laravel Agent Kit | Missing | Deploy and connect to Slack | c |  | Not found |
| 608 | Testing: Getting Started | Partial | Feature vs unit directories, example tests | c |  | No feature/unit split, no HTTP feature template |
| 609 | Testing: Getting Started | Missing | `make:test` generator | c |  | No test generator |
| 610 | Testing: Getting Started | Partial | Parallel tests | b | 7857 | No local multi-process runner or per-process databases |
| 611 | Testing: Getting Started | Missing | Coverage with minimum threshold | c |  | Use `dart test --coverage` by hand |
| 612 | Testing: Getting Started | Missing | Profiling slowest tests | c |  | Not found |
| 613 | Testing: Getting Started | Missing | Parallel testing hooks and token | c |  | Not found |
| 614 | HTTP Tests | Missing | `get/post/put/patch/delete/json` into the app | c |  | No `DV.Test.get('/x')` |
| 615 | HTTP Tests | Partial | Custom headers, cookies, session, `actingAs` | a | 7841 | Not applied to HTTP requests |
| 616 | HTTP Tests | Missing | Debugging responses (`dump`) | c |  | Not found |
| 617 | HTTP Tests | Missing | Exception handling toggles | c |  | Not found |
| 618 | HTTP Tests | Missing | JSON assertions (`assertJson`, structure, paths, counts) | c |  | Use `package:test` matchers |
| 619 | HTTP Tests | Missing | Fluent JSON testing | c |  | Not found |
| 620 | HTTP Tests | Missing | File upload fakes | c |  | Not found |
| 621 | HTTP Tests | Missing | Status assertions (assertOk, NotFound, ...) | c |  | Plain `expect(response.statusCode, ...)` |
| 622 | HTTP Tests | Missing | Redirect, header, cookie, download, streamed assertions | c |  | Not found |
| 623 | HTTP Tests | Missing | Session and validation assertions | c |  | Not found |
| 624 | HTTP Tests | Missing | Auth assertions (assertAuthenticated, guest) | c |  | Not found |
| 625 | Console Tests | Partial | Define app commands (`Artisan::command`) | a | 910 | No command API with arguments, options, prompts |
| 626 | Console Tests | Missing | `artisan()` runner with exit code assertions | c |  | Not found |
| 627 | Console Tests | Missing | `expectsQuestion`, output, table, confirmation, search | c |  | Not found |
| 628 | Laravel Dusk | Partial | Browser tests driving a real browser | b | 7848 | Headless test host only; no real Chrome driver for app authors |
| 629 | Laravel Dusk | Partial | Capture/screenshot in Chrome | c |  | Framework tooling, not an author-facing test API |
| 630 | Laravel Dusk | Partial | Forms: type, select, check, attach, press, click link | c |  | No select/check/attach helpers |
| 631 | Laravel Dusk | Partial | Keyboard, mouse, drag and drop | c |  | Not in driver API |
| 632 | Laravel Dusk | Partial | Waits | c |  | No wait for text, selector, route |
| 633 | Laravel Dusk | Missing | Assertions (title, URL, text, input value, checked) | c |  | Not found |
| 634 | Laravel Dusk | Missing | Pages and components classes | c |  | Not found |
| 635 | Laravel Dusk | Missing | Auth in browser, cookies, JS execution | c |  | Not found |
| 636 | Laravel Dusk | Missing | JS dialogs, iframes | c |  | Not found |
| 637 | Laravel Dusk | Partial | Console log / page source capture | c |  | Logs only |
| 638 | Laravel Dusk | Partial | CI recipes | c |  | Not browser-test specific |
| 639 | Database Testing | Partial | DatabaseMigrations / Truncation | a | 7807 | No test traits for migrate-fresh or truncate |
| 640 | Database Testing | Missing | Model factories | a | 7806 | No faker-style factories |
| 641 | Database Testing | Partial | Seeders | c |  | No `seed()` call in tests, no seeder classes, no auto-seed attribute |
| 642 | Database Testing | Missing | assertDatabaseHas/Missing/Count/Empty | c |  | Not found |
| 643 | Database Testing | Missing | assertSoftDeleted, assertModelExists | c |  | Not found |
| 644 | Database Testing | Missing | expectsDatabaseQueryCount | c |  | core/observability/database_telemetry.dart is runtime, not a test assertion |
| 645 | Mocking | Partial | Fake mail | b | 7810 | No `assertSent` helpers |
| 646 | Mocking | Partial | Fake queue / notifications | b | 7809 | No assertion helpers |
| 647 | Mocking | Missing | Fake events, bus, cache, schedule | b | 7811 | Outside this slice for events |
| 648 | Mocking | Missing | Time travel and freezing | b | 264 | No `travel`, `freezeTime` |
| 649 | Laravel Cashier (Stripe) | Partial | Currency, tax configuration | a | 8673 | No Stripe Tax pass-through on checkout |
| 650 | Laravel Cashier (Stripe) | Partial | One-off product checkout | c |  | Stripe has no one-time path |
| 651 | Laravel Cashier (Stripe) | Missing | Retrieve/create/update customers, balances, tax IDs | b | 8164 | Not found |
| 652 | Laravel Cashier (Stripe) | Missing | Payment methods (store, list, default, delete) | c |  | Not found |
| 653 | Laravel Cashier (Stripe) | Partial | Create subscriptions with quantity, trial, coupon, anchor | a | 8741 | No coupon/promotion code or quantity on Stripe |
| 654 | Laravel Cashier (Stripe) | Partial | Check status: subscribed, trial, grace, canceled, ended | c |  | No onTrial/onGracePeriod helpers |
| 655 | Laravel Cashier (Stripe) | Missing | Subscription quantity | c |  | Not found |
| 656 | Laravel Cashier (Stripe) | Missing | Multiple products / multiple subscriptions per customer | c |  | Not found |
| 657 | Laravel Cashier (Stripe) | Missing | Subscription taxes | a | 8673 | Not found |
| 658 | Laravel Cashier (Stripe) | Partial | Trials, extend trial | a | 8741 | No extend/end trial |
| 659 | Laravel Cashier (Stripe) | Partial | Webhook handling and signature verification | a | 8167 | No auto-mounted route (app calls `DVBilling.handleWebhook`); no `cashier:webhook`; only subscription events handled; no WebhookReceived/Handled events |
| 660 | Laravel Cashier (Stripe) | Missing | Single charges, payment intents | c |  | Not found |
| 661 | Laravel Cashier (Stripe) | Partial | Refunds | b | 8673 | Not Stripe |
| 662 | Laravel Cashier (Stripe) | Missing | Upcoming invoice, preview, generate PDF | a | 8157 | Not found |
| 663 | Laravel Cashier (Stripe) | Missing | Failed payments, SCA confirmation pages | c |  | Not found |
| 664 | Laravel Cashier (Stripe) | Partial | Guest checkout | c |  | Not explicit |
| 665 | Laravel Cashier (Paddle) | Partial | Billable model, customers | b | 8164 | No customer retrieve/create API |
| 666 | Laravel Cashier (Paddle) | Partial | Checkout sessions (overlay, inline, guest) | c |  | No Paddle.js overlay/inline components |
| 667 | Laravel Cashier (Paddle) | Missing | Price previews, discounts | b | 8741 | Not found |
| 668 | Laravel Cashier (Paddle) | Partial | Status checks, scopes | c |  | No scopes/queries |
| 669 | Laravel Cashier (Paddle) | Missing | Quantity, multiple products, multiple subscriptions | c |  | Not found |
| 670 | Laravel Cashier (Paddle) | Partial | Trials | a | 8160 | No extend/activate |
| 671 | Laravel Cashier (Paddle) | Partial | Webhooks and signature verification | a | 8167 | No route, no events, subscription events only |
| 672 | Laravel Cashier (Paddle) | Missing | Single charges, refunds, credits | b | 8673 | Not found |
| 673 | Laravel Cashier (Paddle) | Partial | Transactions list (past/upcoming payments) | c |  | No upcoming payments |
| 674 | Laravel Envoy | Partial | Named servers, multiple, parallel | c |  | No parallel flag |
| 675 | Laravel Envoy | Missing | Local tasks, imports, setup PHP blocks | c |  | Not found |
| 676 | Laravel Envoy | Partial | Variables passed on CLI | c |  | No arbitrary variables |
| 677 | Laravel Envoy | Missing | Stories (task groups) | c |  | Not found |
| 678 | Laravel Envoy | Missing | Notifications Slack/Discord/Telegram/Teams | c |  | Not found |
| 679 | Laravel Fortify | Missing | Password reset (link by email, reset form) | b | 5410 | No reset token flow |
| 680 | Laravel Fortify | Partial | Email verification (verify route, resend, `verified` middleware) | b | 5410 | No `verified` guard, no resend endpoint found |
| 681 | Laravel Fortify | Partial | Passkeys: register, login, confirm, delete | a | 3558 | No registration, endpoints or JS client |
| 682 | Laravel Folio | Partial | Page paths and URIs (multiple dirs, base URI) | a | 85 | No multiple mounts with base URI (modules mount separately: cli/graph/module_mounts.dart) |
| 683 | Laravel Folio | Partial | Subdomain routing | c |  | No domain-to-pages-directory mapping |
| 684 | Laravel Folio | Partial | Route model binding `[User]`, custom key, soft deletes | c |  | No binding of an arbitrary page param to a model, no `withTrashed` |
| 685 | Laravel Head | Partial | Robots directives | c |  | Not exposed as a per-page annotation field found |
| 686 | Laravel Head | Partial | Theme colors, application metadata, icons | c |  | No media-specific theme colors, no per-page values |
| 687 | Laravel Head | Partial | Preload, prefetch, preconnect | c |  | No author API; no dns-prefetch found |
| 688 | Laravel Head | Missing | Pagination links, feed discovery | c |  | Not found |
| 689 | Laravel Head | Partial | Custom meta/link tags | c |  | Meta only, no link |
| 690 | Laravel Head | Partial | JSON-LD schemas | b | 5812 | No Product/Article/Offer/FAQ builders (FAQPage not found) |
| 691 | Laravel Head | Partial | Error page metadata | c |  | No per-status head metadata API |
| 692 | Laravel Horizon | Partial | Queue dashboard | c |  | No throughput, runtime, wait-time or failure-rate graphs |
| 693 | Laravel Horizon | Partial | Config-driven workers per environment | c |  | No environments/supervisors file |
| 694 | Laravel Horizon | Partial | Supervisors and balancing (auto, simple, none) | a | 3176 | No auto-scaling by queue load, no min/max processes |
| 695 | Laravel Horizon | Partial | Job timeout, memory limit, max jobs, max time, sleep | c |  | No timeout, memory, maxJobs, maxTime |
| 696 | Laravel Horizon | Partial | Pause/continue/terminate/status | a | 3176 | No pause or status commands |
| 697 | Laravel Horizon | Missing | Tags on jobs | c |  | No tags |
| 698 | Laravel Horizon | Missing | Silenced jobs | c |  | Not found |
| 699 | Laravel Horizon | Partial | Long-wait notifications | c |  | Not tied to queue wait time |
| 700 | Laravel Horizon | Missing | Metrics snapshots | c |  | Not found |
| 701 | Laravel Octane | Partial | Serve over HTTPS / HTTP2 / HTTP3 | c |  | No HTTP/3; no test for TLS found; owner's prod terminates TLS in nginx |
| 702 | Laravel Octane | Partial | Worker count (`--workers`) | b | 12672 | No `--workers` flag or config key found; caller starts the isolates |
| 703 | Laravel Octane | Missing | Max requests per worker (recycle) | c |  | Only API-key rate plans use the name; no worker recycling |
| 704 | Laravel Octane | Missing | Reload workers gracefully (`octane:reload`) | c |  | No in-process graceful reload command |
| 705 | Laravel Octane | Partial | Ticks and intervals (`Octane::tick`) | c |  | Cron is minute-grained; sub-minute ticks are plain `Timer`, no framework API |
| 706 | Laravel Octane | Partial | Octane cache (fast in-memory cache shared by all workers) | c |  | Memory adapter is not shared across isolates |
| 707 | Laravel Octane | Missing | Cache intervals (self-refreshing keys) | c |  | Build with scheduler + cache by hand |
| 708 | Laravel Octane | Missing | Swoole tables (shared-memory tables across workers) | c |  | No cross-isolate shared table |
| 709 | Laravel Passport | Partial | Override default models / routes | c |  | Fixed route paths; storage tables not swappable |
| 710 | Laravel Passport | Partial | Managing tokens (list a user's tokens) | c |  | No per-user token listing API found |
| 711 | Laravel Passport | Missing | Purging tokens (`passport:purge`) | c |  | Expired rows stay |
| 712 | Laravel Passport | Missing | Device authorization grant | c |  | Needed for TV/CLI clients |
| 713 | Laravel Passport | Missing | Default scope | c |  | Client must request scopes |
| 714 | Laravel Passport | Missing | Events | c |  | Audit exists on API keys only (`DVApiKeys.audit`) |
| 715 | Laravel Pennant | Partial | Install, config, storage drivers (array, database) | a | 5975 | Nothing stores or publishes rule sets; Studio itself says "no rule publisher yet", an edit lives in one process (`packages/dartvel_flutter/lib/src/stu |
| 716 | Laravel Pennant | Partial | Check a feature (`active`, `inactive`, `allAreActive`, `someAreActive` ...) | c |  | No multi-flag all/some helpers |
| 717 | Laravel Pennant | Missing | Route middleware requiring features | a | 3366 | Guard routes by hand |
| 718 | Laravel Pennant | Partial | Updating values: activate, deactivate, forget, for everyone | a | 6099 | No per-scope stored activation; edits not persisted or published (above) |
| 719 | Laravel Pennant | Partial | Purging features (`pennant:purge`) | c |  | Reports only, nothing stored to purge |
| 720 | Laravel Pennant | Partial | Custom drivers (Redis, external flag service) | c |  | No driver interface and no sync source shipped |
| 721 | Laravel Pint | Partial | Framework-specific rules (Blade formatting etc.) | c |  | Checks report; no auto-fix for convention findings |
| 722 | Laravel Precognition | Missing | Precognitive request: run middleware and validation, skip the controller | c |  | No dry-run request mode |
| 723 | Laravel Precognition | Partial | Form object: `validate(field)`, `errors`, `valid/invalid`, `processing`, debounce | c |  | No per-field debounced validate-as-you-type against the server |
| 724 | Laravel Precognition | Missing | Validate wizard steps (`only`) | c |  | Needs per-field server validation first |
| 725 | Laravel Precognition | Missing | Array wildcard validation | c |  | none |
| 726 | Laravel Precognition | Missing | Customise rules for precognitive vs final (`isPrecognitive`) | c |  | none |
| 727 | Laravel Precognition | Missing | File uploads skipped during validation | c |  | none |
| 728 | Laravel Precognition | Missing | Skip side-effects in middleware for precognitive requests | c |  | none |
| 729 | Laravel Precognition | Missing | Testing (`withPrecognition`, `assertSuccessfulPrecognition`) | c |  | none |
| 730 | Laravel Prompts | Missing | Text, textarea, number, password prompts with placeholder, default, hint, required, validate | c |  | No reusable prompt API for a Dartvel CLI app |
| 731 | Laravel Prompts | Missing | Confirm, select, multiselect, suggest, search, multisearch, autocomplete, pause | c |  | none |
| 732 | Laravel Prompts | Missing | Transform input before validation, forms with back navigation | c |  | none |
| 733 | Laravel Prompts | Missing | Notes, info, warning, error, alert, callouts, tables | c |  | none |
| 734 | Laravel Prompts | Missing | Spinner, progress bar, task with streaming log, stream, terminal title, clear | c |  | none |
| 735 | Laravel Prompts | Partial | Fallbacks for unsupported terminals | c |  | Decides where to start; draws no terminal widgets I could find |
| 736 | Laravel Prompts | Missing | Testing prompts (`expectsPrompts*`) | c |  | none |
| 737 | Laravel Pulse | Partial | Install, dashboard at `/pulse`, authorization gate | b | 2468 | Studio screen shows SLOs, alerts, incidents, status page only |
| 738 | Laravel Pulse | Partial | Servers card (CPU, memory, disk via `pulse:check`) | c |  | No built-in server-resource dashboard; scrape with Prometheus |
| 739 | Laravel Pulse | Partial | Application usage (top users by requests, jobs, slow requests) | c |  | Not per-user top lists; no card |
| 740 | Laravel Pulse | Partial | Queues card (queued, processing, failed throughput) | c |  | No throughput stats or dashboard |
| 741 | Laravel Pulse | Partial | Slow requests / slow jobs / slow queries / slow outgoing requests cards with thresholds | c |  | Data is emitted; no threshold list or per-route card in the product |
| 742 | Laravel Pulse | Missing | Cache hits / misses card | c |  | none |
| 743 | Laravel Pulse | Partial | Recorders: sampling, ignore patterns, grouping regex, per-path thresholds | c |  | Per-pattern thresholds and grouping not found |
| 744 | Laravel Pulse | Missing | Filtering entries | c |  | none |
| 745 | Laravel Pulse | Partial | Custom cards and `Pulse::record` aggregates | c |  | No pre-aggregated bucket store |
| 746 | Laravel Reverb | Partial | First-party WebSocket server | a | 4771 | `WsManager` not referenced by any test; generated backend says "The server has no WebSocket" (`packages/dartvel_cli/lib/src/generators/backend_generat |
| 747 | Laravel Reverb | Partial | Broadcasting events and channels (public, private, presence) | a | 4771 | Tests use a loopback transport; no shipped network transport found |
| 748 | Laravel Reverb | Missing | Pusher-protocol compatibility / Echo | c |  | none |
| 749 | Laravel Reverb | Missing | Installation / `reverb:install` / `install:broadcasting` | c |  | none |
| 750 | Laravel Reverb | Missing | Application credentials, multiple apps | c |  | none |
| 751 | Laravel Reverb | Partial | SSL for WebSocket | c |  | none beyond HTTPS |
| 752 | Laravel Reverb | Missing | Monitoring (connections, messages in Pulse) | c |  | none |
| 753 | Laravel Reverb | Missing | Production tuning: open files, event loop, ports, nginx proxy | c |  | none |
| 754 | Laravel Reverb | Missing | Horizontal scaling (Redis pub/sub between servers) | a | 4772 | Interface only |
| 755 | Laravel Reverb | Missing | Events (channel created/removed, message sent/received) | c |  | none |
| 756 | Laravel Sail | Missing | Bundled services (MySQL, Redis, Meilisearch, Mailpit, S3-compatible store, Selenium) | c |  | You start your own services |
| 757 | Laravel Sail | Partial | Mail preview (Mailpit) | c |  | No web inbox UI |
| 758 | Laravel Sail | Missing | Shell, tinker | c |  | No tinker-style REPL with the app loaded |
| 759 | Laravel Sail | Partial | PHP / Node version switching | c |  | none |
| 760 | Laravel Sail | Partial | Share site publicly (`sail share`) | b | 13210 | LAN pairing, no public tunnel |
| 761 | Laravel Sanctum | Partial | Token expiration and pruning (`sanctum:prune-expired`) | c |  | No prune command |
| 762 | Laravel Sanctum | Missing | Private broadcast channel auth for SPAs | c |  | Depends on the Reverb row |
| 763 | Laravel Sanctum | Missing | Overriding the token model | c |  | none |
| 764 | Laravel Scout | Missing | Install, queueing index updates, unique jobs | a | 7889 | No model observer keeps a hosted index synced |
| 765 | Laravel Scout | Partial | Algolia, Meilisearch (and OpenSearch) | a | 7889 | Provider interface has only `query`; no indexing/import calls |
| 766 | Laravel Scout | Missing | Typesense, Turbopuffer | c |  | none |
| 767 | Laravel Scout | Missing | Batch import, add, update, remove records, pause indexing, conditional searchability | b | 7889 | SQL providers search live tables so need none |
| 768 | Laravel Scout | Missing | Soft deletes, customising engine queries | a | 7891 | none |
| 769 | Laravel Socialite | Partial | Providers: Facebook, X, LinkedIn, Google, GitHub, GitLab, Bitbucket, Slack | a | 18197 | No Facebook, X, LinkedIn, Slack, Apple presets |
| 770 | Laravel Socialite | Partial | Stateless auth | c |  | No explicit stateless mode found |
| 771 | Laravel Socialite | Missing | Slack bot tokens | c |  | none |
| 772 | Laravel Socialite | Partial | Community driver ecosystem | c |  | none |
| 773 | Laravel Socialite | Partial | Testing (`Socialite::fake`) | b | 7832 | No `fake()` helper |
| 774 | Laravel Telescope | Missing | Debug dashboard at `/telescope` with entry browser | a | 12128 | Studio has no logs or traces viewer |
| 775 | Laravel Telescope | Partial | Filtering entries and batches | c |  | No entry filter closure |
| 776 | Laravel Telescope | Partial | Tagging entries | c |  | none |
| 777 | Laravel Telescope | Partial | Request watcher | a | 12128 | No request/response body capture |
| 778 | Laravel Telescope | Partial | Query watcher (SQL, time, slow tag) | a | 12128 | Bindings deliberately not recorded; no slow tag |
| 779 | Laravel Telescope | Partial | Job, batch, schedule, command watchers | a | 12128 | No recorded history browser |
| 780 | Laravel Telescope | Partial | Mail, notification watchers | a | 12128 | Test aid, not a browsable log |
| 781 | Laravel Telescope | Missing | Cache, Redis, event, gate, model, view, HTTP client, dump watchers | a | 12128 | none |
| 782 | Laravel Valet | Missing | `park`, `link`, `unlink`, `links`, `forget`, `paths` | c |  | none |
| 783 | Laravel Valet | Partial | Secure sites with TLS (`secure`) | c |  | For device pairing, not browser trust |
| 784 | Laravel Valet | Partial | Share sites (ngrok, Expose, cloudflared) | c |  | No public tunnel |
| 785 | Laravel Valet | Partial | Proxy services (`proxy`) | c |  | Different purpose |
| 786 | Laravel Valet | Partial | Other commands (`start`, `stop`, `restart`, `log`, `diagnose`, `trust`) | c |  | none |
