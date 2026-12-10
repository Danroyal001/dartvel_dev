# Laravel parity audit

Audited against **Laravel 13.x** (laravel.com/php/docs, the current stable line; docs read on 10 Dec 2026). Dartvel checked at `main` commit `7aaf35cfe` (release 3.50.4). laravel.com now also lists Laravel Rust and Laravel Go (both 0.x); they are not audited here.

## Summary

**Question: have we covered every single Laravel feature? No.**

1464 Laravel features were checked, one table row each, against the code and tests in this repo (not the README):

| Status | Rows | Share |
|---|---|---|
| Covered (shipped, evidence in code) | 432 | 30% |
| Partial (some of it exists) | 320 | 22% |
| Different by design (Dartvel's own equivalent) | 185 | 13% |
| Missing | 465 | 32% |
| Not applicable (for example Blade, PHP tooling) | 62 | 4% |

Covered plus Different by design is about 42% of rows. About a third is Missing. A row is one Laravel feature, so rows are not equal in weight: a missing model query API counts as one row but blocks most real apps.

The strong areas are the ones a Flutter-first framework would build for itself: auth (sessions, MFA, OAuth, passkeys verifier, SAML, API keys), cache, file storage, localization, scheduling, queues with several brokers, HTTP client, AI adapters, search providers, billing providers, observability, build and deploy.

The honest weak spot is the classic server-side application core a Laravel developer reaches for in week one:

1. No query API on models. Generated models have `all()` and `find(key)`; a design exists in `docs/proposals/2026-09-model-queries.md` and says nothing is built.
2. No relationships or eager loading.
3. No request validation layer (rules, error bag, 422 body).
4. No password-reset flow and no email verification at sign-up.
5. `DV.transaction` is a compensation saga, not a database BEGIN/COMMIT.
6. No pagination of database reads, no hand-written migrations or rollback.
7. No key/value session, flash data or old-input repopulation.
8. No app-defined middleware with parameters, and no application event dispatcher.

Dartvel also has features Laravel does not (offline-first models, sync, native and embedded targets, Studio). This document counts Laravel's side only.

### Rows per area

| Area | Covered | Partial | Different by design | Missing | Not applicable | Rows |
|---|---|---|---|---|---|---|
| Getting started and architecture | 49 | 41 | 31 | 32 | 5 | 158 |
| The basics | 68 | 39 | 35 | 60 | 15 | 217 |
| Digging deeper | 92 | 65 | 22 | 108 | 11 | 298 |
| Security | 33 | 16 | 4 | 24 | 1 | 78 |
| Database | 24 | 25 | 14 | 67 | 3 | 133 |
| Eloquent | 25 | 16 | 17 | 54 | 8 | 120 |
| AI | 15 | 27 | 10 | 33 | 0 | 85 |
| Testing | 10 | 15 | 6 | 26 | 5 | 62 |
| First-party packages | 116 | 76 | 39 | 61 | 13 | 305 |
| Laravel products (not framework features) | 0 | 0 | 7 | 0 | 1 | 8 |
| **All** | 432 | 320 | 185 | 465 | 62 | 1464 |

### What matters most: ranked gaps for building real apps

Ordered by what a Laravel developer reaches for in week one. Size: small = days, medium = 1 to 3 weeks, large = a month or more.

| # | Gap | Status | Size | Why it matters |
|---|---|---|---|---|
| 1 | Model query API: `where`, `orderBy`, `limit`, `first`, `count`, `exists`, aggregates | Missing | large | A page loads every row and filters in Dart. Design is written, nothing built. |
| 2 | Request validation: rule set, custom rules, per-field error bag, 422 response | Missing | large | Every form app needs it. Today only model-field min, max, length, pattern and unique exist. |
| 3 | Relationships: hasMany, belongsTo, many-to-many, polymorphic, eager loading, foreign keys | Missing | large | Nothing models them; nested models are stored as JSON text. |
| 4 | Password reset by emailed link, email verification at sign-up, signed URLs | Missing | medium | Every app with passwords needs both. Only change-email verification exists. |
| 5 | Real SQL transactions: BEGIN/COMMIT/ROLLBACK, savepoints, deadlock retry | Partial | medium | Multi-write units are not atomic in the database. |
| 6 | Pagination of database reads (`paginate`, `simplePaginate`, `cursorPaginate`) | Missing | medium | Only search results are paged; the generated GraphQL list returns `all()`. |
| 7 | Migrations as files with rollback and status, typed columns, indexes and foreign keys | Partial | medium to large | Declarative sync creates tables and adds columns; every model column is TEXT; declared indexes are not created; MySQL never alters existing tables. |
| 8 | Key/value session, flash data, old input, cookie helper | Missing | medium | The post-then-redirect flow has no state carrier. |
| 9 | App-defined middleware with arguments (`role:admin`) and response-side stage | Partial | medium | Key set is closed: 19 keys, 10 built. |
| 10 | Application events and listeners (queued, after-commit) and model lifecycle observers | Missing | medium | Only model sync, presence and post-write change streams exist. |
| 11 | Queue basics: delayed dispatch, applied retry backoff, per-job timeout, afterCommit; queued mail and notifications | Partial | medium | Backoff is stored but only SQS applies it. Chains, batches and unique jobs are also missing (large). |
| 12 | HTTP test client and database test tooling (factories that persist, `assertDatabaseHas`, rollback refresh) | Missing | medium | Every Laravel feature test starts here. |
| 13 | Mail attachments, cc, bcc, reply-to, template layer; database notification inbox | Partial | medium | `DVMailMessage` has none of them; the in-app notification channel is an in-memory list. |
| 14 | Service container: factory, scoped, contextual and tagged bindings, autowiring | Missing | large | `DV.global` is an instance registry only. |
| 15 | Realtime in production: transport, Redis fan-out, per-room authorisation | Partial | large | `DVModelSync` and `DVPresence` have only loopback transports in tests. |

Smaller gaps worth a day or two each: general rate-limiter API (`attempt`, `availableIn`), auth events (Login, Failed, Lockout), exception report and render hooks, app-defined CLI commands and more `make:*` generators, string and collection helpers, hosted-search index sync from model saves, feature-flag rule publishing, CLI prompt toolkit, `dartvel format`.

### Things found while auditing

These were found by reading code, not by running it. They are not parity gaps, but the owner should know.

- `Router` (`packages/dartvel_core/lib/src/http/router.dart`) has `get`, `post`, `put`, `delete`, `head`, `any`, but no `patch` or `options`. The backend generator (`packages/dartvel_cli/lib/src/generators/backend_generator.dart`, `methodSet` near l.607) accepts `.patch.dart` and `.options.dart` files and emits `router.$method(...)`. A generated `router.patch(...)` would not compile. Not run; verify first.
- `MiddlewareManager` (`packages/dartvel_core/lib/src/middleware/middleware.dart` l.606) has no caller anywhere else in `packages` or `apps`.
- `DVCSRF.validate` (`packages/dartvel_core/lib/src/annotations/annotations.dart` l.1193) checks that the token is 32 or more characters of `[A-Za-z0-9_-]` and, if a body token is given, that it equals the header token. It does not compare against a server-side or session value. Protection comes from the required custom header.
- The doc comment of `DVVectorAdapter` (`packages/dartvel_core/lib/src/search/semantic_search.dart` l.221) says vectors live in pgvector. The only implementation in the repo is `DVInMemoryVectorAdapter`.

## How this was done, and its limits

- Laravel side: every page of the 13.x table of contents was fetched from `https://laravel.com/php/docs/13.x/<page>.md` and broken into its sections. Six long pages (AI SDK, Converse, MCP, Cashier Stripe, HTTP Tests, Dusk) were read in part, with later sections taken from the page's table of contents; Passport and Scout were read by heading list. The product pages (Cloud, Forge, Vapor, Nova, Herd, Nightwatch, Inertia, Spark) are one row each from their official sites.
- Dartvel side: code and tests under `packages/`, `modules/`, `tool/`, `docs/` at the commit above. README, NEW_SPEC and docs were used only as pointers to look for code. A row is Covered only if the implementing code was read; the evidence column names the file and, where one exists, the test.
- Nothing was built or run. "Covered" means the code exists and, where a test file is named, that a test exists. It does not mean the test passes today.
- All 1254 repo paths named in the evidence column were checked to exist at the commit above. Several of the biggest findings were re-checked by hand: no validator class, no event dispatcher or flash data in `packages/*/lib`; the model-queries proposal states nothing is built; no BEGIN or SAVEPOINT in `packages/dartvel_core/lib/src/database`; the `Router` verbs; the `MiddlewareManager` callers; the CSRF check; the single vector adapter.
- Laravel Breeze and Jetstream are covered in the Starter Kits table. Laravel Scout appears once, under First-party packages; the Search page's own topics (full-text, vector, rerank) are in the Search table.
- Status calls are judgments. "Different by design" is used only when Dartvel solves the same need another way and the row says how.

## Area tables

Columns: Laravel feature, Dartvel equivalent, status, evidence (repo-relative paths, test files), gap. Section names follow the Laravel docs.

## Getting started and architecture


### Release Notes

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Semantic versioning, annual major | Version tracks the Flutter major.minor plus own patch (3.50.4), bumped by tool script | Different by design | `packages/dartvel_cli/lib/src/templates/project_templates.dart` (dartvelPackageVersion), `tool/bump_version.dart`, `docs/releasing.md` | Not semver-by-major; no yearly cadence promise |
| Support policy (18 mo bug fixes, 2 y security) | Alpha: fixes land on main, older minors not patched | Missing | `SECURITY.md` "Supported versions" | No supported-versions table or fix windows |
| Minimum language version (PHP 8.3) | Dart >= 3.13 / Flutter >= 3.47 floor | Covered | `docs/getting-started.md` Prerequisites | none |
| Upgrade guide / breaking-change notes | CHANGELOG plus `dartvel upgrade`, `dartvel migrate-code` | Covered | `CHANGELOG.md`, `packages/dartvel_cli/lib/src/commands/upgrade_command.dart`, `packages/dartvel_cli/lib/src/commands/migrate_code_command.dart` | Not checked that every release has upgrade notes |
| AI SDK: text generation, providers | `DVAIAdapter` with Anthropic, OpenAI, OpenRouter, Gemini, Ollama, local adapters | Covered | `packages/dartvel_core/lib/src/ai/ai.dart`, `packages/dartvel_core/test/ai_providers_test.dart` | none |
| AI SDK: tool-calling agents | `DVAIToolRegistry`, `DVAIAgentRequest/Result`, `@DVAITool`, `DVAIFeatures` with fallbacks and budgets, MCP server and client | Covered | `packages/dartvel_core/lib/src/ai/ai.dart`, `packages/dartvel_core/lib/src/ai/ai_features.dart`, `packages/dartvel_core/lib/src/ai/mcp.dart`, `packages/dartvel_core/test/ai_features_test.dart`, `packages/dartvel_core/test/mcp_test.dart` | none |
| AI SDK: embeddings | `DVAIAdapter.embed`, `DVAIEmbedder`, chunking | Covered | `packages/dartvel_core/lib/src/ai/ai.dart`, `packages/dartvel_core/lib/src/search/semantic_search.dart`, `packages/dartvel_core/test/semantic_search_test.dart` | none |
| AI SDK: audio (speech) | Only speech-to-text `transcribe` on the adapter | Partial | `packages/dartvel_core/lib/src/ai/ai.dart` (transcribe) | No text-to-speech / audio generation |
| AI SDK: image generation | Nothing found (grepped ai.dart for image/audio/speech) | Missing | `packages/dartvel_core/lib/src/ai/ai.dart` | No image generation API |
| AI SDK: vector-store integrations | `DVVectorAdapter` (upsert, filter, match), pgvector and search-service backends | Covered | `packages/dartvel_core/lib/src/search/semantic_search.dart`, `packages/dartvel_core/lib/src/search/postgres_search.dart`, `packages/dartvel_core/test/postgres_search_test.dart` | none |
| JSON:API resources | Searched for jsonapi / vnd.api in core and cli | Missing | none | No JSON:API serialiser, sparse fieldsets, includes, headers |
| Request forgery protection with origin verification | CSRF token plus Origin check against `dartvel.hosts` and cors origins | Partial | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` (`_dvValidateCsrf`), `packages/dartvel_core/lib/src/http/credentialed_origins.dart` | Origin check only active where hosts are declared; no Sec-Fetch-Site; token not bound to session in generated prelude |
| Queue routing by class (`Queue::route`) | Queue and priority declared on the job class | Different by design | `packages/dartvel_core/lib/src/annotations/annotations.dart` (`DVJob(queue:)`), `packages/dartvel_core/test/queue_adapters_test.dart` | No central route table; no per-job connection routing |
| Expanded attributes (Middleware, Authorize) | `@DVPage(middleware:, policy:)`, `@DVBackendFunction(middleware:, policy:, mfa:)` | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_core/test/middleware_runtime_test.dart`, `packages/dartvel_flutter/test/page_middleware_test.dart`, `packages/dartvel_flutter/test/page_policy_test.dart` | none |
| Job attributes (Tries, Backoff, Timeout, FailOnTimeout) | `@DVJob(maxAttempts, backoffSeconds)` | Partial | `packages/dartvel_core/lib/src/annotations/annotations.dart` | No timeout or fail-on-timeout |
| `Cache::touch` (extend TTL) | Searched cache/*.dart for touch/extend TTL | Missing | `core/cache/` | No TTL-extend call |
| Semantic / vector query clause (`whereVectorSimilarTo`) | Vector search via `DVVectorAdapter`, not a query-builder clause | Partial | `packages/dartvel_core/lib/src/search/semantic_search.dart` | No query-builder clause on `DV.DB` |

### Installation

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Install runtime and CLI | `dartvel` CLI via pub, npm wrapper, binaries; `dartvel ensure-path` | Covered | `npm/dartvel_cli`, `packages/dartvel_cli/lib/src/commands/ensure_path_command.dart`, `docs/releasing.md` | Homebrew tap lives in another repo; not checked here |
| Create application (`laravel new`) | `dartvel init` (aliases create), flags web/mobile/desktop/ssr/org | Covered | `packages/dartvel_cli/lib/src/commands/init_command.dart`, `packages/dartvel_cli/test/create_is_init_test.dart`, `packages/dartvel_cli/test/adoption_init_test.dart` | none |
| Start dev server, queue, Vite together (`composer run dev`) | `dartvel dev` (backend plus hot reload) | Partial | `packages/dartvel_cli/lib/src/commands/dev_command.dart` | Does not start a queue worker alongside; not run |
| Config directory and options | `dartvel:` section in pubspec.yaml (dirs, backend host/port, envFiles, seo...) | Different by design | `packages/dartvel_cli/lib/src/config/dartvel_config.dart` | Not a config folder of PHP-like files |
| `.env` and `.env.example` | `.env` and `.env.local` read; scaffold writes `.env` and `.env.example` | Covered | `packages/dartvel_core/lib/src/secrets/env_format.dart`, `packages/dartvel_cli/lib/src/templates/project_templates.dart`, `packages/dartvel_core/test/secrets_dotenv_test.dart` | none |
| Default database plus migrations | `dartvel db migrate/push/pull/seed`; SQLite and others | Covered | `packages/dartvel_cli/lib/src/commands/db_command.dart` | Not checked that a fresh project ships a migrated SQLite DB |
| Serve from the web root only | Single web-server binary with embedded asset pack | Different by design | `docs/web-server-binary.md` | none |
| Herd / local dev environment | `dartvel dev`, `dartvel preview`, `dartvel doctor` | Different by design | `packages/dartvel_cli/lib/src/commands/dev_command.dart`, `packages/dartvel_cli/lib/src/commands/doctor_command.dart` | No vhost / .test domain helper |
| IDE support / LSP | `dartvel doctor --conventions`, analysis rules; VS Code extension is a separate repo | Partial | `packages/dartvel_cli/lib/src/commands/doctor_command.dart` | No Dartvel language server or editor extension in this repo |
| Laravel Boost install | Agent docs written at init and refreshed by dev | Covered | `packages/dartvel_cli/lib/src/agents/agent_docs.dart`, `packages/dartvel_cli/test/init_agent_docs_test.dart` | See AI section |
| Starter kits at `new` time | None; `dartvel init` has no template or kit option | Missing | `packages/dartvel_cli/lib/src/commands/init_command.dart` | See Starter Kits section |
| Agent-readiness prompt page | `AGENTS.md` and friends generated | Covered | `packages/dartvel_cli/lib/src/agents/agent_docs.dart` | none |

### Configuration

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `about` command | `dartvel doctor`, `dartvel version` | Partial | `packages/dartvel_cli/lib/src/commands/doctor_command.dart` | Reports problems, not an overview of drivers and config |
| `config:show` | Searched cli commands | Missing | `cli/commands/` | Nothing prints a config section |
| `.env` file, example file | `.env` and `.env.local`, `export KEY=v` form, quotes | Covered | `packages/dartvel_core/lib/src/secrets/env_format.dart`, `packages/dartvel_core/test/secrets_dotenv_test.dart` | none |
| Env var types (true, null, empty) | Values are strings; empty value is dropped | Missing | `packages/dartvel_core/lib/src/secrets/env_format.dart` | No bool/null parsing |
| `env()` with default | `DV.Secrets.get`, `getOr`, `maybeGet`, `has` | Covered | `packages/dartvel_core/lib/src/secrets/secrets.dart`, `packages/dartvel_core/test/secrets_test.dart` | none |
| Per-environment files (`.env.staging`) | `envFiles` list in pubspec; `DARTVEL_ENVIRONMENT` variable read in a few places | Partial | `packages/dartvel_cli/lib/src/config/dartvel_config.dart`, `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | No automatic `.env.<env>` pick; no public environment API |
| Determine current environment (`App::environment`) | No `DV.Environment.is(...)` found | Missing | grep DARTVEL_ENVIRONMENT shows internal reads only | No app-facing API |
| Encrypt env files (`env:encrypt/decrypt`, readable mode) | `dartvel infra` delivers secrets as encrypted credentials; key store | Missing | `packages/dartvel_core/lib/src/secrets/secrets_io.dart`, `packages/dartvel_cli/lib/src/commands/key_command.dart` | No encrypted `.env` committed to git workflow |
| `config('a.b')` dot access, set at runtime, typed getters | Build-time `dartvel:` config baked into generated code | Partial | `packages/dartvel_cli/lib/src/config/dartvel_config.dart` | No runtime dot-syntax config repository or typed getters |
| Config caching | Not needed: config is resolved at build | Different by design | `packages/dartvel_cli/lib/src/generators/routes_generator.dart` | none |
| Config publishing | Not applicable: no vendor config files | Not applicable | | PHP package publishing |
| Debug mode (`APP_DEBUG`) | `DARTVEL_ENVIRONMENT=development` flag; production 500s carry no detail | Partial | `packages/dartvel_cli/lib/src/generators/backend_generator.dart`, `packages/dartvel_core/lib/src/http/refusal.dart` | No debug error page with stack and context |
| Maintenance mode: `down` / `up` commands | Middleware and settings only, no commands | Missing | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` (`DVMiddlewareSettings.maintenanceIsDown`) | No `dartvel down/up` |
| Maintenance: bypass secret | Header `x-dartvel-maintenance-bypass` | Partial | `packages/dartvel_core/lib/src/middleware/middleware.dart`, `packages/dartvel_core/test/middleware_builtins_test.dart` | No secret URL plus bypass cookie |
| Maintenance: shared across servers (cache driver) | `isDown` is a code hook; app can read a shared store | Partial | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` | No built-in file/cache driver |
| Maintenance: pre-rendered view, redirect, Refresh/Retry-After | Page-side redirect to `/maintenance` route while down | Partial | `packages/dartvel_flutter/lib/src/routing/page_middleware.dart`, `packages/dartvel_flutter/test/page_middleware_test.dart` | No render/redirect/retry options on server |
| Maintenance and queues | Not found | Missing | | Workers keep running while down |

### AI Assisted Development

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| MCP server with app-introspection tools | `dartvel mcp` over stdio: inspect graph, routes, models, model, functions, jobs | Partial | `packages/dartvel_cli/lib/src/mcp/framework_mcp_server.dart`, `packages/dartvel_cli/lib/src/commands/mcp_command.dart`, `packages/dartvel_cli/test/mcp_server_test.dart` | 6 read-only graph tools; no DB query, log reading, browser logs, run-code or command discovery |
| Install flow (`boost:install`) | Agent docs generated at `init`, refreshed by `dev` | Covered | `packages/dartvel_cli/lib/src/agents/agent_docs.dart`, `packages/dartvel_cli/test/init_agent_docs_test.dart`, `packages/dartvel_cli/test/dev_agent_docs_test.dart` | No interactive installer |
| AI guidelines per tool | One source writes AGENTS.md, CLAUDE.md, GEMINI.md, AGENT.md, CONVENTIONS.md, cursor, windsurf, cline, kiro, copilot, aider files | Covered | `packages/dartvel_cli/lib/src/agents/agent_docs.dart`, `packages/dartvel_cli/test/agent_docs_test.dart` | Guidelines cover Dartvel only, not ecosystem packages |
| Custom guidelines directory (`.ai/guidelines`) | Searched agent_docs for user-supplied guideline files | Missing | `packages/dartvel_cli/lib/src/agents/agent_docs.dart` | No merge of user guideline files |
| Agent skills | Nothing found | Missing | | No skills output |
| Documentation search API | `dartvel docs` builds a site from the project graph; `dartvel explain` | Partial | `packages/dartvel_cli/lib/src/commands/docs_command.dart`, `packages/dartvel_cli/lib/src/commands/explain_command.dart` | No version-matched searchable ecosystem docs exposed to agents |
| Tinker / run code in app context | `dartvel sh` / `DV.$` shell | Partial | `packages/dartvel_cli/lib/src/commands/shell_command.dart` | Not exposed to MCP; not a REPL over app container |
| Export codebase context | `dartvel ai context`, `ai doctor`, `ai generate` | Covered | `packages/dartvel_cli/lib/src/commands/ai_command.dart`, `packages/dartvel_cli/test/ai_command_test.dart` | none |
| App-side AI tools registry | `@DVAITool`, generated `ai_tools.g.dart`, WebMCP | Covered | `packages/dartvel_cli/test/ai_tool_generation_test.dart`, `packages/dartvel_cli/test/web_mcp_generation_test.dart` | none |

### Directory Structure

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Free class placement | Folders configurable: pagesDir, modelsDir, backendDir, componentsDir, stylesDir, servicesDir | Covered | `packages/dartvel_cli/lib/src/config/dartvel_config.dart` | none |
| `app/` code | `lib/` | Covered | `packages/dartvel_cli/lib/src/config/dartvel_config.dart` | none |
| `bootstrap/app.php` | Generated entry plus `@DVBoot` steps | Different by design | `packages/dartvel_core/lib/src/run/boot.dart`, `packages/dartvel_cli/test/boot_every_entry_test.dart` | none |
| `config/` | `pubspec.yaml` `dartvel:` section | Different by design | `packages/dartvel_cli/lib/src/config/dartvel_config.dart` | none |
| `database/` (migrations, factories, seeds) | `dartvel db migrate/seed`; model schema generated from `@DVModel` | Partial | `packages/dartvel_cli/lib/src/commands/db_command.dart`, `packages/dartvel_cli/lib/src/generators/model_generator.dart` | No model factories found |
| `public/` | Web assets served from an embedded asset pack | Different by design | `docs/web-server-binary.md`, `packages/dartvel_core/lib/src/web/asset_http_policy.dart` | none |
| `resources/` (views, raw assets) | `lib/pages`, `lib/components`, `assets/` | Different by design | `packages/dartvel_cli/lib/src/generators/assets_generator.dart` | none |
| `routes/web.php`, `console.php` | File-based pages and backend functions; config routes in `lib/routes.dart` | Different by design | `packages/dartvel_cli/lib/src/generators/route_utils.dart`, `packages/dartvel_flutter/lib/src/routing/config_routes.dart` | none |
| `routes/api.php` | `lib/backend/functions/*.get.dart` etc, served under `apiBasePath` | Different by design | `packages/dartvel_cli/lib/src/generators/route_utils.dart` | none |
| `routes/channels.php` | `packages/dartvel_core/lib/src/websocket/ws.dart`, `core/sync/` | Partial | `packages/dartvel_core/lib/src/websocket/ws.dart`, `packages/dartvel_core/lib/src/sync/model_sync.dart` | No channel authorisation file or Echo-style API found |
| `storage/` and `storage:link` | `DV.Storage`, data dir outside releases | Partial | `core/storage/` | No public-link command (not applicable on a binary) |
| `tests/` and `php artisan test` | `test/` and `dartvel test` | Covered | `packages/dartvel_cli/lib/src/commands/test_command.dart` | none |
| `vendor/` | pub packages | Not applicable | | Composer-specific |
| `Broadcasting/` classes | Not found as a class type | Partial | `packages/dartvel_core/lib/src/websocket/ws.dart` | See above |
| `Console/` commands | `dartvel` subcommands; app commands via `DVCommandEntry` | Partial | `packages/dartvel_core/lib/src/run/entry.dart` | No `make:command` style generator found |
| `Events/` and `Listeners/` | Searched core and flutter for event bus / listener types | Missing | | No application event dispatcher (observability events are logs) |
| `Exceptions/` | `DVRefusal`, error pages (`DVNotFoundPage`) | Covered | `packages/dartvel_core/lib/src/http/refusal.dart`, `packages/dartvel_flutter/lib/src/routing/page_errors.dart` | none |
| `Http/` controllers, middleware, requests | `lib/backend/functions`, middleware keys, typed params | Different by design | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` | none |
| `Jobs/` | `@DVJob` classes and `@DVJob.handler()` | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_cli/lib/src/generators/job_generator.dart` | none |
| `Mail/` | `DV.Notifications` mail provider, SMTP | Covered | `packages/dartvel_core/lib/src/mail/smtp.dart`, `packages/dartvel_core/test/smtp_test.dart` | No mailable class convention |
| `Models/` | `lib/models` with `@DVModel` | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart` | none |
| `Notifications/` | Push, web push, mail channels | Partial | `packages/dartvel_core/lib/src/notifications/push_notifications.dart` | No database / Slack / SMS channels found |
| `Policies/` | `@DVPolicy`, `DVBackendPolicy`, generated policy classes | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_cli/lib/src/generators/policy_classes.dart` | none |
| `Providers/` | Modules and `@DVBoot` steps | Different by design | `packages/dartvel_core/lib/src/modules/modules.dart`, `packages/dartvel_core/lib/src/run/boot.dart` | none |
| `Rules/` | Model field rules | Partial | `packages/dartvel_cli/lib/src/generators/model_rules.dart` | No standalone custom rule objects |
| `make:*` generators | `dartvel generate page/model/backend/form` | Partial | `packages/dartvel_cli/lib/src/commands/generate_command.dart` | Only 4 kinds (no job, policy, middleware, mail) |

### Frontend

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| PHP and Blade templating | Flutter widgets (`DVBox`, `DVText`) | Different by design | `packages/dartvel_flutter/lib/src/primitives/modifier_chain.dart` | UI is widgets, not templates |
| Livewire (server-driven components) | Generated typed client calls to backend functions; signals | Different by design | `packages/dartvel_cli/lib/src/generators/client_generator.dart` | No server-driven partial render |
| Inertia (routes return page plus props) | `@DVFunctionalWidget(initServerState:)` runs a backend function before the page, `context.serverState`; `DVPageData` for server HTML | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_core/lib/src/web/page_data.dart` | none |
| React/Vue/Svelte frontends | Not applicable: frontend is Flutter | Not applicable | | |
| Inertia SSR | SSR-first: web-server renders the document, Flutter takes over in place | Covered | `packages/dartvel_core/lib/src/web/ssr_first.dart`, `packages/dartvel_cli/test/ssr_first_layout_capture_test.dart` | none |
| Starter kits for each frontend | None | Missing | | See Starter Kits section |
| Bundling assets (Vite) | `dartvel build` | Different by design | `packages/dartvel_cli/lib/src/commands/build_command.dart` | See Vite section |

### Starter Kits

Laravel 13 kits (React, Svelte, Vue, Livewire, Agent Kit) use Fortify; Breeze and Jetstream are the older equivalents (not on the 13.x page, covered by the same rows).
| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Choose a kit at project creation | Searched init options and templates | Missing | `packages/dartvel_cli/lib/src/commands/init_command.dart` | No kit/template flag |
| Login, register, logout pages and routes | Prebuilt `DV.Auth.SignInWithEmailAndPasswordPage`, `SignUpPage`; endpoints `/auth/sign-in`, `/auth/sign-up`, `/auth/sign-out` | Covered | `packages/dartvel_flutter/lib/src/routing/account_pages.dart`, `packages/dartvel_core/lib/src/auth/auth_endpoints.dart`, `packages/dartvel_flutter/test/account_pages_test.dart` | none |
| Profile, password change, email change | `ProfilePage`, `SecurityPage`, email change with verification code | Covered | `packages/dartvel_flutter/lib/src/routing/account_pages.dart`, `packages/dartvel_core/lib/src/auth/account_mail.dart` | none |
| Forgot / reset password flow | Searched auth and flutter for forgot / reset-password | Missing | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` (no such path) | No reset link flow |
| Email verification on registration (`MustVerifyEmail`, `verified` middleware) | Code verification only for changing address | Partial | `packages/dartvel_core/lib/src/auth/account_mail.dart`, `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` | Not at sign-up; no `verified` route middleware |
| Confirm password (step-up) | `DVStepUp` for `mfa:` functions, `packages/dartvel_core/lib/src/auth/step_up.dart` | Covered | `packages/dartvel_core/lib/src/auth/step_up.dart`, `packages/dartvel_core/test/step_up_test.dart` | none |
| Two-factor (TOTP, recovery codes) | TOTP, recovery codes, device list | Covered | `packages/dartvel_core/lib/src/auth/second_factor.dart`, `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` | none |
| Rate limiting login | Sign-in velocity limits per client source | Covered | `packages/dartvel_core/lib/src/auth/auth.dart`, `packages/dartvel_core/lib/src/http/client_address.dart`, `packages/dartvel_core/test/client_address_test.dart` | none |
| Sessions / devices page, account deletion | `SessionsPage`, `DeletePage`, grace-period erasure | Covered | `packages/dartvel_flutter/lib/src/routing/account_pages.dart`, `packages/dartvel_flutter/test/account_deletion_grace_test.dart` | none |
| Social login | OAuth2 PKCE presets (Google, GitHub, GitLab, Bitbucket, Microsoft), SAML, LDAP, passkeys | Covered | `packages/dartvel_core/lib/src/auth/oauth2.dart`, `packages/dartvel_core/lib/src/auth/webauthn.dart`, `packages/dartvel_core/lib/src/auth/saml.dart` | No Apple preset found |
| WorkOS-style hosted auth (magic auth, SSO) | One-time code, SAML | Partial | `packages/dartvel_core/lib/src/auth/one_time_code.dart`, `packages/dartvel_core/lib/src/auth/saml.dart` | No hosted-provider kit |
| Teams (members, invitations, switch team) | `DVTenants` multi-tenancy | Partial | `packages/dartvel_core/lib/src/tenancy/tenants.dart` | No team membership, invitations or switcher UI found |
| Layout variants (sidebar/header, auth split/card) | App shell modes on `@DVPage` | Partial | `packages/dartvel_core/lib/src/annotations/annotations.dart` (`DVPageShellMode`) | No prebuilt layout variants |
| Customisation (code lives in your app) | Account pages are framework widgets, configured not copied | Different by design | `packages/dartvel_flutter/lib/src/routing/account_pages.dart` | Cannot eject and edit |
| Inertia SSR build (`build:ssr`) | `dartvel build web-server` | Covered | `docs/web-server-binary.md` | none |
| Community kits (`--using`) | `dartvel add <source>` mounts modules | Partial | `packages/dartvel_cli/lib/src/commands/add_command.dart` | Modules, not project kits |
| Agent Kit (Slack/Telegram/GitHub agents) | Telegram config key, AI features | Partial | `packages/dartvel_cli/lib/src/config/dartvel_config.dart` (telegram), `packages/dartvel_core/lib/src/ai/ai_features.dart` | No Slack or GitHub agent scaffold |
| Customise email template | Mail via provider; no template theming found | Missing | | No publishable mail theme |

### Deployment

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Server requirements and extensions | One compiled binary; no runtime extensions | Different by design | `docs/web-server-binary.md`, `packages/dartvel_shelf/test/compiled_executable_test.dart` | none |
| Nginx / web server config | Binary serves itself; run behind a proxy with `trustedProxies` | Different by design | `packages/dartvel_cli/lib/src/build/server_options.dart`, `packages/dartvel_cli/test/server_options_test.dart` | No sample proxy config shipped |
| FrankenPHP / Octane (long-running server) | Native server with Dart handlers, always long-running | Different by design | `packages/dartvel_shelf/lib/src/server.dart`, `packages/dartvel_shelf/test/concurrent_serve_test.dart` | none |
| Directory permissions | Data dir set outside releases | Not applicable | | PHP-specific |
| `optimize`, `config:cache`, `event:cache` | Done at build | Different by design | `packages/dartvel_cli/lib/src/commands/build_command.dart` | none |
| `route:cache` | Generated router | Different by design | `packages/dartvel_cli/lib/src/generators/routes_generator.dart` | none |
| `view:cache` (precompile views) | Prerender/capture at build | Different by design | `packages/dartvel_cli/lib/src/commands/prerender_command.dart` | none |
| `reload` long-running services | Worker run by `dartvel queue run`; no reload command | Missing | `packages/dartvel_cli/lib/src/commands/queue_command.dart` | No restart-workers command |
| Debug off in production | See Configuration | Partial | | See Configuration |
| Health route `/up` | `GET <apiBasePath>/health` and router-level `/health`; checks registered with `DVObservability.health.register` | Covered | `packages/dartvel_core/lib/src/http/router.dart`, `packages/dartvel_core/lib/src/observability/health.dart`, `packages/dartvel_core/test/health_endpoint_test.dart` | 200/503 body format differs; default path differs |
| `DiagnosingHealth` event hook | `DVHealth.register(name, check)` | Covered | `packages/dartvel_core/lib/src/observability/health.dart` | none |
| Managed deploy (Cloud/Forge) | `dartvel deploy` (provider, store, preview), Dartvel Cloud, `dartvel infra` | Covered | `packages/dartvel_cli/lib/src/commands/deploy_command.dart`, `packages/dartvel_cli/test/deploy_command_test.dart` | Not run |
| Zero-downtime deploy | Atomic release switch described in deploy tooling | Partial | `packages/dartvel_cli/lib/src/commands/deploy_command.dart` | Not verified in this audit |

### Request Lifecycle

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Single entry point | Generated backend `main` with a `Router` | Covered | `packages/dartvel_core/lib/src/http/router.dart`, `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | none |
| HTTP/console kernels | Entry kinds: app, server, command, worker, background | Covered | `packages/dartvel_core/lib/src/run/entry.dart`, `packages/dartvel_cli/test/application_entry_generation_test.dart` | none |
| Bootstrappers (env, logging, errors) | Boot steps run once per entry | Covered | `packages/dartvel_core/lib/src/run/boot.dart`, `packages/dartvel_cli/test/boot_every_entry_test.dart` | none |
| Service provider register then boot | `@DVBoot` steps in path order; modules | Different by design | `packages/dartvel_core/lib/src/run/boot.dart`, `packages/dartvel_core/lib/src/modules/modules.dart` | No two-phase register/boot |
| Routing then route middleware | Prelude: tenant scope, privacy, CSRF, body, mfa, policy, middleware chain, handler | Covered | `packages/dartvel_cli/lib/src/generators/backend_generator.dart`, `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` | none |
| Observable request stages | `DVRequestLifecycle` signals (received to completed) | Covered | `packages/dartvel_core/lib/src/lifecycle/lifecycle.dart`, `packages/dartvel_core/test/lifecycle_test.dart` | none |
| Response travels back through middleware | Chain runs before handler; wrapping only for tracing | Partial | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` | No after-middleware (response modification) stage |
| Terminable work after response | Not found | Missing | | No terminate hook |

### Service Container

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Zero-config autowiring of classes | No runtime reflection; generator wires backend function parameters only | Different by design | `packages/dartvel_cli/lib/src/generators/backend_parameter_types.dart` | Arbitrary class constructors are not resolved |
| `bind` / factory bindings | Searched core and flutter for container types | Missing | | No `DV.bind(factory)` |
| `singleton` / instance binding | `DV.global<T>(instance, namespace)` registry; Riverpod container on client | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart` (`DV.global`), `packages/dartvel_flutter/test/global_across_scopes_test.dart` | Instances only; no lazy factory |
| `scoped` bindings | Per-request tenant and privacy scope via zones | Partial | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` (`dvWithRequestTenant`) | Not a general scoped binding |
| `bindIf` / `singletonIf` | Not found | Missing | | |
| Interface to implementation | Adapter slots: `DV.Queues.useAdapter`, `DV.Cache.withAdapter`, mail/storage providers | Partial | `packages/dartvel_core/test/queue_adapters_test.dart`, `packages/dartvel_core/test/cache_adapters_test.dart` | Per framework service only |
| `#[Bind]` / `#[Singleton]` / `#[Scoped]` attributes | Not found | Missing | | |
| Contextual binding and contextual attributes | Not found | Missing | | |
| Binding primitives, typed variadics | Not found | Missing | | |
| Tagging | Not found | Missing | | |
| Extending bindings | Not found | Missing | | |
| `make` / `makeWith` / `bound` | `DV.global<T>()` returns a registered instance, throws if missing | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart` | No make-with-parameters, no `bound` check |
| Automatic injection into controllers, listeners, middleware | Backend function params: `Request`, `DVContext`, decoded model classes | Different by design | `packages/dartvel_cli/lib/src/generators/backend_generator.dart`, `packages/dartvel_cli/test/backend_parameter_parsing_test.dart` | No constructor injection |
| `call()` method injection | Not found | Missing | | |
| Resolving / rebinding events | Not found | Missing | | |
| PSR-11 | Not applicable | Not applicable | | PHP standard |

### Service Providers

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `register()` | Module registration, `DV.global` calls in boot steps | Partial | `packages/dartvel_core/lib/src/modules/modules.dart` (`DVModuleRegistry`) | No separate bind-only phase |
| `boot()` | `@DVBoot(entries:)` functions, awaited in order | Covered | `packages/dartvel_core/lib/src/run/boot.dart`, `packages/dartvel_cli/test/boot_every_entry_test.dart` | none |
| `bindings` / `singletons` properties | Not found | Missing | | |
| Boot dependency injection | `DVBoot` object argument | Different by design | `packages/dartvel_core/lib/src/run/entry.dart` | |
| Provider list (`bootstrap/providers.php`) | Modules mounted via `dartvel.modules`, generated registry | Different by design | `packages/dartvel_core/lib/src/modules/manifest.dart`, `packages/dartvel_cli/lib/src/commands/modules_command.dart` | |
| Deferred providers | Deferred (lazy) page loading; not service deferral | Different by design | `packages/dartvel_flutter/test/load_deferred_pages_test.dart` | No deferred service registration |
| Per-entry providers | Boot steps limited to entry kinds | Covered | `packages/dartvel_core/lib/src/run/boot.dart` | none |
| Package auto-discovery | `dartvel add`, module manifests | Covered | `packages/dartvel_cli/lib/src/commands/add_command.dart`, `packages/dartvel_core/lib/src/modules/manifest.dart` | none |

### Facades

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Static facade access to services | `DV.Cache`, `DV.Queues`, `DV.Storage`, `DV.Http`, `DV.Secrets`, `DV.Auth`, `DV.AI`, `DV.Notifications`, `DV.DB` ... | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` (class DV), `packages/dartvel_core/lib/src/dv.dart` (server-side DV) | Server-side `DV` has only 4 members |
| Helper functions (`config()`, `app()`, `view()`) | `DV.api(path)`, `DV.baseUrl`, `DV.log` | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart` | Few helpers |
| Facade swapping for tests (`shouldReceive`, `fake`) | `DV.Test.fakeHttp`, `fakeQueue`, `fakeMail`, `fakeNotifications`, `withSecrets`, `fake3D` | Partial | `packages/dartvel_core/lib/dartvel.dart` (`DVTestHarness`), `packages/dartvel_core/test/queue_adapters_test.dart` | Per-service fakes; no generic mock or spy; no assertions API |
| Facades vs injection guidance | Static `DV.*` over adapters | Different by design | | |
| Real-time facades | Not found | Missing | | |
| Custom facades (extend `Facade`) | Not found | Missing | | App cannot add a `DV.Something` |
| Facade class reference table | Many map to DV members | Partial | | Events, Gate, Pipeline, Process (`DV.$` exists), Schedule (`core/scheduling`), Redis, Session (`DV.Session`) differ; no Event, Pipeline |

## The basics


### Routing

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Basic routes, verbs (get/post/put/patch/delete/options) | File name suffix `name.get.dart`; `Router` has get/post/put/delete/head/any | Partial | `packages/dartvel_cli/lib/src/generators/route_utils.dart`, `packages/dartvel_core/lib/src/http/router.dart` | Generator accepts `patch` and `options` suffixes and emits `router.patch(...)` but `Router` defines no `patch` or `options` (code reading only, not run): likely build break |
| Routes by file (pages) | `lib/pages/**` becomes routes; `index` handling; group folders | Covered | `packages/dartvel_cli/lib/src/generators/route_utils.dart`, `packages/dartvel_cli/test/page_group_index_route_test.dart` | none |
| Redirect routes | `dartvel.redirects` config (status, query carried), `DVRoute(redirect:)` | Covered | `packages/dartvel_core/lib/src/web/page_data.dart`, `packages/dartvel_cli/test/config_redirects_test.dart`, `packages/dartvel_flutter/test/config_routes_test.dart` | none |
| View routes | An index page file is the route | Different by design | | |
| Route list (`route:list`) | `dartvel inspect routes [--json]` | Covered | `packages/dartvel_cli/lib/src/commands/inspect_command.dart` | Not run |
| Routing customisation (route files, API prefix) | `apiBasePath`, config routes file | Covered | `packages/dartvel_cli/lib/src/config/dartvel_config.dart` | none |
| Required params | `[id]` folder/file names; typed `DVRoutes.x(id:)` | Covered | `packages/dartvel_cli/lib/src/generators/route_utils.dart`, `packages/dartvel_cli/lib/src/generators/client_generator.dart` | none |
| Optional params | Searched for `[[x]]` / `:x?` in generators and tests | Missing | | No page syntax; config routes pass path to go_router, untested |
| Regex constraints, global patterns | `URLPattern` supports `:id(\d+)`; file routes cannot declare it | Partial | `packages/dartvel_core/lib/src/http/wintercg.dart`, `packages/dartvel_core/test/url_pattern_literal_test.dart` | Not exposed to pages or backend functions |
| Catch-all | `[...rest]` | Covered | `packages/dartvel_cli/lib/src/generators/route_utils.dart` | none |
| Named routes and URL generation | Generated `DVRoutes` typed targets; `withQuery`; config routes take `name:` | Covered | `packages/dartvel_cli/lib/src/generators/client_generator.dart`, `packages/dartvel_flutter/lib/dartvel_flutter.dart` (`DVRouteTarget`) | none |
| Inspect current route | `DVRouteState` (pattern, params, query) on config routes | Partial | `packages/dartvel_flutter/lib/src/routing/config_routes.dart` | Only for config routes |
| Route groups: middleware | `_layout.dart` and `_guard.dart` per folder; `middleware:` on page | Covered | `packages/dartvel_cli/lib/src/generators/client_generator.dart`, `packages/dartvel_cli/test/layout_guard_discovery_test.dart` | none |
| Route groups: controllers | Not applicable | Not applicable | | |
| Subdomain routing | `dartvel.hosts` with wildcard host mounted at a path, `{label}` | Covered | `packages/dartvel_core/lib/src/web/host_routing.dart`, `packages/dartvel_core/test/host_routing_test.dart`, `packages/dartvel_flutter/test/host_mount_test.dart` | none |
| Prefix / name prefix | Folder path is the prefix; shells `DVShellRoute` | Covered | `packages/dartvel_flutter/lib/src/routing/config_routes.dart` | none |
| Route model binding (implicit) | `Model.Page(id)` loads by id or route param | Partial | `packages/dartvel_core/lib/src/annotations/annotations.dart` (`DVModelPageDataMode`), `packages/dartvel_core/lib/src/web/page_data.dart` | No generic binding in routes or backend functions |
| Binding: soft deleted, custom key, scoping, missing-model handler | Soft delete and restore on models; missing handling not generic | Partial | `README` claim only; `packages/dartvel_core/lib/src/data/record_history.dart` | No `withTrashed`, key or scope on route |
| Enum binding, explicit binding | Not found | Missing | | |
| Fallback route (404) | `DVNotFoundPage`, `errorRoutes` | Covered | `packages/dartvel_flutter/lib/src/routing/page_errors.dart`, `packages/dartvel_core/lib/src/web/error_routes.dart`, `packages/dartvel_core/test/error_routes_test.dart` | none |
| Rate limiting (named limiters, per-user) | `DVMiddlewares.rateLimit` with one global budget; `CommonMiddleware.rateLimit(clientIdentifier:)`, shared store | Partial | `packages/dartvel_core/lib/src/middleware/middleware.dart`, `packages/dartvel_core/test/rate_limit_shared_test.dart` | Per-route limits, multiple limits, user-keyed in annotations not available; no Retry-After found |
| Form method spoofing | Not applicable: no HTML forms posting | Not applicable | | |
| CORS | `dartvel.server.cors` (origins, credentials) | Covered | `packages/dartvel_cli/lib/src/build/server_options.dart`, `packages/dartvel_cli/test/server_options_test.dart` | none |
| Route caching | Not needed: generated router | Different by design | | |
| Route ordering (static before dynamic) | `dvOrderRoutes`, build refuses unsatisfiable overlap | Covered | `packages/dartvel_core/lib/src/routing/route_order.dart`, `packages/dartvel_core/test/route_order_test.dart` | none |
| Route preload/prefetch | `DVNavLink` preload and preview | Covered | `packages/dartvel_flutter/lib/src/routing/nav_link.dart`, `packages/dartvel_flutter/test/route_prefetch_test.dart` | Extra beyond Laravel |

### Middleware

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Define middleware | `Middleware` function over context; `MiddlewareChain` | Covered | `packages/dartvel_core/lib/src/middleware/middleware.dart`, `packages/dartvel_core/test/middleware_test.dart` | none |
| Before / after middleware | Before only | Partial | `packages/dartvel_core/lib/src/middleware/middleware.dart` | Chain cannot modify the response |
| Global middleware | `MiddlewareManager.useGlobal` | Partial | `packages/dartvel_core/lib/src/middleware/middleware.dart` | `MiddlewareManager` has no caller in cli, shelf or flutter (grepped); generated routes run only declared keys |
| Route middleware | `middleware:` on `@DVPage` and `@DVBackendFunction` | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_core/test/middleware_runtime_test.dart` | none |
| Exclude middleware | Not found | Missing | | |
| Groups, aliases | Fixed key set (`DVMiddlewares.*`), 19 keys, 10 built | Partial | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` | No user-defined named groups or custom keys |
| Custom middleware in app code | Keys are a closed set; unbuilt keys refuse the build | Missing | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` (`dvMiddlewareKeysUnbuiltReason`) | App cannot register its own key |
| Sorting / priority | Declared order | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart` | none |
| Parameters (`role:admin`) | Not found; `rateLimit` configured by static settings | Missing | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` | No per-use arguments |
| Terminable middleware | Not found | Missing | | |
| Built-ins: auth, CORS, rate limit, CSRF, headers, CSP, locale, idempotency, flags, maintenance, tenant | Present | Covered | `packages/dartvel_core/lib/src/middleware/middleware.dart`, `packages/dartvel_core/test/middleware_builtins_test.dart`, `packages/dartvel_core/test/security_headers_one_set_test.dart` | none |
| Page-side guards | `RouteGuards`, `DVPageMiddleware` | Covered | `packages/dartvel_flutter/lib/src/routing/page_middleware.dart`, `packages/dartvel_flutter/test/page_middleware_test.dart` | none |

### CSRF Protection

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| CSRF token on state-changing requests | Header `x-dartvel-csrf-token` required on non-GET; the generated client makes up a random token per app run and the server checks only its shape (and equality with `_dv_csrf` if sent) | Different by design | `packages/dartvel_core/lib/src/annotations/annotations.dart` (`DVCSRF`), `packages/dartvel_cli/lib/src/generators/backend_generator.dart` (`_dvValidateCsrf`, `_dvCsrfToken`) | Protection is the required custom header (forces a CORS preflight), not a server-issued session token; session-bound `issuedToken` exists only as an option of the `csrf` middleware function |
| Origin verification | Origin vs configured hosts and cors origins | Partial | `packages/dartvel_cli/lib/src/generators/backend_generator.dart`, `packages/dartvel_core/lib/src/auth/session_scope.dart` | Only when hosts are declared |
| Exclude URIs | `rawPath` functions skip the prelude check (webhooks) | Partial | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` (`rawExposure`), `packages/dartvel_core/lib/src/annotations/annotations.dart` | No explicit except list |
| CSRF in SPA / API | Session cookie `SameSite` Lax plus header token | Covered | `SECURITY.md`, `packages/dartvel_core/lib/src/auth/sessions.dart` | none |
| `X-CSRF-TOKEN` header | `x-dartvel-csrf-token` | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart` | none |
| `X-XSRF-TOKEN` cookie pairing | Not found | Missing | | |
| `@csrf` form field | Client adds the header itself; no form field | Different by design | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` (`_dvHeadersWithCsrf`) | none |

### Controllers

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Basic controllers | One file per function in `lib/backend/functions` | Different by design | `packages/dartvel_cli/lib/src/generators/route_utils.dart` | No grouped controller classes |
| Single action controllers | Every backend function file is one route and one handler | Covered | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | none |
| Controller middleware | `middleware:` on function | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart` | none |
| Authorization attributes | `policy:` on function | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_cli/lib/src/generators/page_policy.dart` | none |
| Resource controllers (7 actions) | `@DVModel` gives `all`, `find`, `save`, `destroy` plus Page, Form, Table | Partial | `packages/dartvel_cli/lib/src/generators/model_generator.dart` | No REST resource routing generated for custom routes |
| Partial / API resource routes | Not found | Missing | | |
| Nested, shallow, scoped resources | Not found | Missing | | |
| Naming resource routes and params | Not found | Missing | | |
| Localised resource URIs | Not found | Missing | | |
| Supplementing resource controllers | Add extra function files | Different by design | | |
| Singleton resources | Not found | Missing | | |
| Resource middleware (per method) | Per-function middleware | Different by design | | |
| Constructor injection | Not supported; function params typed | Different by design | `packages/dartvel_cli/test/backend_parameter_parsing_test.dart` | |
| Method injection (Request, models) | `Request`, `DVContext`, model classes by `fromJson` | Covered | `packages/dartvel_cli/lib/src/generators/backend_parameter_types.dart`, `packages/dartvel_cli/test/backend_typed_model_test.dart` | none |
| Form request injection | Not found; model rules | Partial | `packages/dartvel_cli/lib/src/generators/model_rules.dart` | No FormRequest class |

### HTTP Requests

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Access the request object | `Request` (method, url, headers, body, params) | Covered | `packages/dartvel_core/lib/src/http/wintercg.dart` | none |
| Path, URL, method | `req.url`, `req.method` | Covered | `packages/dartvel_core/lib/src/http/wintercg.dart` | No `is()` helpers |
| Headers, bearer token | `Headers`; bearer in auth | Covered | `packages/dartvel_core/lib/src/http/wintercg.dart`, `packages/dartvel_core/lib/src/auth/api_keys.dart` | none |
| Client IP, trusted proxies | Proxy-aware resolver, IPv6 prefix grouping | Covered | `packages/dartvel_core/lib/src/http/client_address.dart`, `packages/dartvel_core/test/client_address_test.dart` | none |
| Trusted hosts | Searched for trustedHosts | Missing | | Only `dartvel.hosts` routing |
| Content negotiation | Accept-Language for locale only | Partial | `packages/dartvel_core/lib/src/middleware/middleware.dart` | No `expectsJson`/`accepts` |
| PSR-7 | Not applicable | Not applicable | | |
| Retrieve all input / one value / query / JSON | Typed parameters merge query, JSON, form and multipart | Different by design | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | No dynamic `input()` access |
| Typed input (int, bool, date, enum, array) | Dart parameter types decoded | Covered | `packages/dartvel_cli/lib/src/generators/backend_parameter_types.dart`, `packages/dartvel_cli/test/backend_parameter_parsing_test.dart` | none |
| Presence helpers (`has`, `filled`) | Nullable types | Different by design | | |
| Merge input, only/except | Not applicable | Not applicable | | |
| Old input / flash | Searched for session flash | Missing | | No flash or old-input |
| Cookies on request | Session cookie only | Partial | `packages/dartvel_core/lib/src/auth/sessions.dart` | No general cookie accessor |
| Trimming / normalisation | Not found | Missing | | |
| Uploaded files | Multipart parsed to bytes with size cap | Partial | `packages/dartvel_cli/test/backend_flat_transport_test.dart`, `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | No UploadedFile (mime, extension, hash name) |
| Store uploads | `DV.Storage`, `DVFile` | Partial | `packages/dartvel_core/lib/src/storage/file.dart` | Upload validation lives in media pipeline; not checked |
| Body size limits | `bodyLimit`, `uploadLimit`, `maxBodyBytes` | Covered | `packages/dartvel_core/lib/src/middleware/body_limit.dart`, `packages/dartvel_core/test/middleware_runtime_test.dart` | Extra beyond Laravel |

### HTTP Responses

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Strings, arrays, models become responses | Return String, object (JSON), model; `dvToEncodable` | Covered | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | none |
| Response objects | `Response(status, headers, body)`, `Response.text/json` | Covered | `packages/dartvel_core/lib/src/http/wintercg.dart` | none |
| Headers | `Headers.set/append` | Covered | `packages/dartvel_core/lib/src/http/wintercg.dart` | none |
| Cache-control middleware | `asset_http_policy` for assets; no route-level middleware | Partial | `packages/dartvel_core/lib/src/web/asset_http_policy.dart` | None for dynamic routes |
| Attach cookies, encryption | Session cookie only; no cookie jar | Missing | `packages/dartvel_core/lib/src/auth/sessions.dart` | No cookie helper or encrypted cookies |
| Redirects (to route, URL, action) | `Response.redirect`, `DV.Navigation`, `DVRoutes` targets | Covered | `packages/dartvel_core/lib/src/http/wintercg.dart`, `packages/dartvel_flutter/lib/dartvel_flutter.dart` | none |
| Redirect with flashed data / input | Not found | Missing | | |
| View responses | Pages (client) | Different by design | | |
| JSON responses | Auto JSON; `Response.json` | Covered | `packages/dartvel_core/lib/src/http/wintercg.dart` | none |
| Markdown responses | Not found | Missing | | |
| File downloads | `DVExportResult` with RFC 6266 `content-disposition` | Covered | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | none |
| File response inline | Not found | Missing | | |
| Streamed responses | Return `Stream<List<int>>`; `Response.stream` | Covered | `packages/dartvel_cli/lib/src/generators/backend_generator.dart`, `packages/dartvel_shelf/test/stream_test.dart` | none |
| Event streams (SSE) | A function returning `Stream<T>` becomes `text/event-stream`; generated client consumes | Covered | `packages/dartvel_cli/lib/src/generators/backend_generator.dart`, `packages/dartvel_shelf/example/streaming.dart` | none |
| Streamed JSON, streamed download | Not found as helpers | Missing | | |
| Response macros | Not found | Missing | | |
| Refusal responses (abort) | `DVRefusal(message, status)` | Covered | `packages/dartvel_core/lib/src/http/refusal.dart` | none |

### Views

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Create and render views | Pages and widgets | Different by design | `packages/dartvel_flutter/lib/src/routing/router.dart` | |
| Nested view directories | Nested folders under `lib/pages` | Covered | `packages/dartvel_cli/lib/src/generators/route_utils.dart` | none |
| First available / view exists | Not applicable | Not applicable | | |
| Pass data to views | Constructor args, `serverState`, signals | Different by design | `packages/dartvel_core/lib/src/annotations/annotations.dart` | |
| Share data with all views | `DV.global`, theme, signals | Different by design | `packages/dartvel_flutter/lib/dartvel_flutter.dart` | |
| View composers / creators | Not applicable | Not applicable | | Widgets read state directly |
| Optimising views | Build-time capture and compile | Different by design | `packages/dartvel_cli/lib/src/commands/prerender_command.dart` | |
| Views in React/Svelte/Vue | Not applicable | Not applicable | | |

### Blade

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Echo, escaping, raw output | Widgets render text; no template escaping layer | Different by design | `packages/dartvel_flutter/lib/src/primitives/modifier_chain.dart` | |
| JS framework interop (`@verbatim`) | Not applicable | Not applicable | | |
| Directives: `@if @switch @foreach @isset` | Dart control flow | Different by design | | |
| Auth / env / session directives | Widgets plus `DV.Auth`, `DV.Session` | Different by design | `packages/dartvel_flutter/lib/dartvel_flutter.dart` | |
| Loop variable | Not applicable | Not applicable | | |
| Conditional classes/styles | `DVModifier` chains | Different by design | `packages/dartvel_flutter/lib/src/primitives/modifier_chain.dart` | |
| Subviews / `@include` | Widgets | Different by design | | |
| `@once`, raw PHP, comments | Not applicable | Not applicable | | |
| Fonts directive | Web font handling in build | Partial | `packages/dartvel_cli/lib/src/build/web_fonts.dart`, `packages/dartvel_cli/test/web_fonts_test.dart` | |
| Components, slots, scoped slots, attributes merge | Widgets with children; `@DVFunctionalWidget` | Different by design | `packages/dartvel_core/lib/src/annotations/annotations.dart` | |
| Anonymous / inline components | Functional widgets | Different by design | | |
| Dynamic components | Dart expressions | Different by design | | |
| Layouts (components or inheritance) | `_layout.dart` nested layouts, shell modes | Covered | `packages/dartvel_cli/lib/src/generators/client_generator.dart`, `packages/dartvel_cli/test/layout_guard_discovery_test.dart` | none |
| Forms: CSRF, method field, validation errors | Generated `Model.Form()` with validation, accessible errors | Covered | `packages/dartvel_flutter/test/form_accessibility_test.dart`, `packages/dartvel_flutter/test/form_edit_test.dart` | none |
| Stacks | Not applicable | Not applicable | | |
| Service injection | `DV.*` statics | Different by design | | |
| Inline templates and fragments | Page slots for per-request text in server HTML | Different by design | `packages/dartvel_flutter/test/page_slot_test.dart`, `packages/dartvel_core/lib/src/web/document_slots.dart` | |
| Extending Blade (directives, echo handlers) | Not applicable | Not applicable | | |

### Vite

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Installation, plugin, `vite.config` | `dartvel build`, pubspec `dartvel:` | Different by design | `packages/dartvel_cli/lib/src/commands/build_command.dart` | |
| Dev server with HMR | `dartvel dev` with Flutter hot reload | Covered | `packages/dartvel_cli/lib/src/commands/dev_command.dart` | Not run |
| Secure dev server / Sail / WSL | Not found | Missing | | |
| Load scripts and styles (`@vite`) | Build injects them; asset pack | Covered | `packages/dartvel_core/lib/src/web/asset_source.dart` | none |
| Inline assets | Not found | Missing | | |
| JS aliases, Vue, React, Svelte, Inertia | Not applicable | Not applicable | | |
| Static asset processing and URLs | `assets` pubspec, generated asset map, hashed names, immutable cache | Covered | `packages/dartvel_cli/lib/src/generators/assets_generator.dart`, `packages/dartvel_cli/test/assets_generation_test.dart`, `packages/dartvel_core/lib/src/web/asset_http_policy.dart` | none |
| Stylesheets | Theme, no CSS | Different by design | | |
| Fonts and providers | Web fonts compression | Partial | `packages/dartvel_cli/lib/src/build/web_fonts.dart` | No font provider API |
| Image variants | Built | Covered | `packages/dartvel_cli/lib/src/build/image_variants_build.dart`, `packages/dartvel_cli/test/image_variants_build_test.dart` | none |
| Refresh on save | Hot reload | Covered | `packages/dartvel_cli/lib/src/commands/dev_command.dart` | |
| Asset prefetching | Route and chunk prefetch | Covered | `packages/dartvel_flutter/lib/src/routing/route_prefetch.dart`, `packages/dartvel_cli/test/web_server_prefetch_test.dart` | none |
| Custom base URLs | Hosted path support (`dvHostedPath`) | Partial | `packages/dartvel_cli/lib/src/generators/client_generator.dart` | Not verified for CDN base |
| Env vars exposed to client (`VITE_`) | `PUBLIC_` prefix emitted into `env.g.dart` | Covered | `packages/dartvel_core/lib/src/secrets/public_env_library.dart`, `packages/dartvel_core/test/public_env_library_test.dart` | none |
| Disable in tests | Not applicable | Not applicable | | |
| SSR | web-server build | Covered | `docs/web-server-binary.md` | none |
| CSP nonce | Per-page script hashes (`'inline-scripts'`), not nonces | Different by design | `packages/dartvel_core/lib/src/web/inline_script_csp.dart` | |
| Subresource integrity | Searched integrity attributes | Missing | | |
| Arbitrary tag attributes | Not found | Missing | | |
| Dev server CORS and URLs | Not found | Missing | | |

### URL Generation

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `url()` and asset URLs | `DV.baseUrl`, `DV.api(path)`, generated asset map | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` | none |
| Current and previous URL | `GoRouter` state; `DVRouteState.uri` | Partial | `packages/dartvel_flutter/lib/src/routing/config_routes.dart` | No previous-URL helper |
| Named route URLs and parameters | `DVRoutes.x(id: ...)`, `withQuery` | Covered | `packages/dartvel_cli/lib/src/generators/client_generator.dart` | none |
| Model to URL param | Not found | Missing | | |
| Signed URLs, temporary signed URLs, validation | Searched signed/presign: only AWS SigV4 | Missing | `packages/dartvel_core/lib/src/http/aws_sigv4.dart` | No signed route URLs |
| Controller action URLs | Generated client functions | Different by design | | |
| Fluent URI objects | Dart `Uri` | Different by design | | |
| Default values (`URL::defaults`) | Not found | Missing | | |
| Other-host URL generation | `dvHostedPath`, `dartvel.hosts` siteUrl | Covered | `packages/dartvel_core/lib/src/web/host_routing.dart`, `packages/dartvel_core/test/host_routing_test.dart` | none |

### HTTP Session

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Session drivers (file, cookie, database, redis, memcached, dynamodb, array) | `DVSessionStore` with memory and database stores | Partial | `packages/dartvel_core/lib/src/auth/sessions.dart` (`DVMemorySessionStore`, `DVDatabaseSessionStore`); `packages/dartvel_core/test/auth_sessions_test.dart` | No Redis, Memcached, cookie, file or DynamoDB session store |
| Session config file (lifetime, cookie options) | `DVSessions(idleTimeout, absoluteTimeout)`, `DVSessionCookie` (name, SameSite, `__Host-` prefix) | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart`; `packages/dartvel_core/test/session_cookie_local_http_test.dart`, `packages/dartvel_core/test/session_policy_test.dart` | None for auth sessions |
| Sessions table migration (`make:session-table`) | Table created on demand | Different by design | `packages/dartvel_core/lib/src/auth/sessions.dart` (`dvEnsureFrameworkTable`) | None |
| Retrieve data: get with default, all, only, except, has, exists, missing | None. `DVSession` holds identity and server-issued claims, "no way for a client to write one" | Missing | `packages/dartvel_core/lib/src/auth/sessions.dart` `DVSession`; searched `session.put`, `sessionData`, `DVSessionData` | No general per-visitor key/value session |
| Store data: put, push, pull, increment, decrement | None (same reason) | Missing | same search | Same |
| Global `session()` helper | None | Missing | same search | Same |
| Flash data (flash, reflash, keep, now) | None | Missing | searched `flash(`, `DVFlash`, `flashMessage` in `packages/*/lib` (only camera-flash hits) | Needed for "saved" messages after a redirect |
| Delete data (forget, flush) | None for key/value; sessions themselves can be revoked | Missing | `DVSessions.revoke`, `revokeOthers` revoke whole sessions only | Key-level delete absent because there is no key/value store |
| Regenerate session ID (`regenerate`) | `DVSessions.rotate`, `elevate`, `completeMfa` reissue the token and keep sign-in time | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart`; `packages/dartvel_core/test/auth_sessions_test.dart` | None |
| Invalidate (`invalidate`, regenerate and clear) | `DVSessions.revoke(id)`, `revokeOthers(token)` | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart` | None |
| Session cache (cache scoped to session) | None. `DV.Cache` is tenant scoped, not session scoped | Missing | `packages/dartvel_core/lib/src/cache/dv_cache.dart` `_scoped` uses tenant only | No session-scoped cache |
| Session blocking (`->block()`) | None. `DVCache.lock` exists but is not tied to sessions | Missing | `packages/dartvel_core/lib/src/cache/dv_cache.dart` `lock`; no route-level hook found | Concurrent writes to one session not serialized |
| Custom session drivers | Implement `DVSessionStore`, pass to `DVSessions(store:)` | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart` lines 282-300, 548 | No named driver registry, passed in code |

### Validation

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `$request->validate()` / `Validator::make` for arbitrary input | None general. Typed backend-function parameters are parsed and coerced; model writes are checked against field rules | Partial | `packages/dartvel_core/lib/src/admin/studio_model_schema.dart` `dvCheckModelRules`; `packages/dartvel_cli/test/backend_parameter_parsing_test.dart` | No validator object for ad hoc input |
| Rules on model fields: min, max, size, string length, regex | `@DVModel.validate(min, max, minLength, maxLength, pattern)`; checked in generated `save()`, Studio and data API | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart` (`DVModel.validate`); `packages/dartvel_core/lib/src/admin/studio_model_schema.dart` (`dvStudioValueProblem`); `packages/dartvel_core/test/studio_model_design_test.dart` | Model fields only; ReDoS guard on patterns exists |
| `unique` rule | `@DVModel.uniqueField()` creates a unique index and refuses repeats | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`; `packages/dartvel_core/lib/src/admin/studio_model_schema.dart` `dvStudioIndexesOf`; `packages/dartvel_core/test/studio_model_design_test.dart` | Single-column, no `ignore`/`where` variants |
| `required`, `nullable`, `string`, `integer`, `numeric`, `boolean`, `array` | Dart static types: non-nullable `required` fields, typed parsing | Different by design | `packages/dartvel_core/lib/src/admin/studio_model_schema.dart`; generated models | Type mismatches become parse errors, not per-field messages |
| `email`, `url`, `uuid`, `ulid`, `ip`, `mac_address`, `json`, `hex_color`, `timezone`, `active_url` | None | Missing | searched `isEmail`, `validateEmail`, `emailPattern` in `packages/*/lib` | Only a regex `pattern` is available |
| `alpha`, `alpha_num`, `alpha_dash`, `ascii`, `lowercase`, `uppercase`, `starts_with`, `ends_with` | None (use `pattern`) | Missing | as the row above | Written by hand as regex |
| `in`, `not_in`, `enum`, `between`, `gt`, `lt`, `multiple_of`, `digits`, `decimal` | Enum typed fields; `min`/`max` only | Partial | `packages/dartvel_core/lib/src/annotations/annotations.dart` | No `in`/`digits`/`decimal`/`multiple_of` |
| `confirmed`, `same`, `different`, `current_password` | None | Missing | searched `confirmed` rule in core | Password-confirm is by hand |
| Date rules (`date`, `after`, `before`, `date_format`) | None | Missing | searched `DVRule`, `DVValidator`, `validation rule` | Date range checks by hand |
| File rules (`file`, `image`, `mimes`, `mimetypes`, `dimensions`, `max` size) | None as rules. Image endpoint decodes images and refuses unknown formats | Missing | `packages/dartvel_shelf/lib/src/image_codec.dart` (format sniffing only) | No upload validation rule set |
| `exists` (database rule) | None | Missing | searched | Existence check by hand |
| Conditional rules (`required_if`, `required_with`, `prohibited`, `exclude_if`, `sometimes`, `bail`, `Rule::when`) | None | Missing | searched | No cross-field rules |
| Array validation (`users.*.email`, `Rule::forEach`, `array:keys`) | None | Missing | searched | No wildcard rules |
| Rule builders (`Rule::unique()->ignore()`, `Rule::dimensions()`) | None | Missing | as the row above | |
| Custom rule objects, closures, implicit rules | None | Missing | as the row above | No extension point for custom field rules |
| Form request classes | None | Missing | searched `FormRequest` | Closest is a typed backend function |
| `authorize()` on requests | Policies on backend functions and pages | Different by design | `packages/dartvel_core/lib/src/auth/backend_policy.dart`; `packages/dartvel_cli/test/backend_policy_test.dart` (read header, not full tests) | Policy is per function, not per request class |
| `prepareForValidation`, `passedValidation`, `validated()`, `safe()` | Typed parameters and generated models are the validated shape | Different by design | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | No hook to normalise before checks |
| Error messages and MessageBag (first, get, all, has, wildcard) | `DVModelRuleError(model, field, message)` carries one field error | Partial | `packages/dartvel_core/lib/src/admin/studio_model_schema.dart` | No multi-error bag |
| Custom messages, attribute names, language-file messages | Messages fixed in English in code | Missing | `dvStudioValueProblem` strings | Not translatable |
| Validation error response (422 + JSON errors keyed by field) | `DVRefusal` default 422 with `{"error": message}` | Partial | `packages/dartvel_core/lib/src/http/refusal.dart`; `packages/dartvel_core/test/refusal_test.dart` | One message, not a per-field map |
| Displaying errors (`@error`), old input, repopulating forms | `DVForm` shows the refusal in a live region and names the field; edits live in widget state | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart` (`DVForm`, `_problem`); `packages/dartvel_flutter/test/form_accessibility_test.dart`, `packages/dartvel_flutter/test/form_edit_test.dart` | No per-field error list across redirect; no `old()` |
| Named error bags | None | Missing | searched | |
| Manual validators: `after()`, stop on first failure, fail on unknown fields | None | Missing | searched | |
| Password rule (`Password::min()->mixedCase()->uncompromised()`) | Breached-password check by k-anonymity range query; hashing | Partial | `packages/dartvel_core/lib/src/edge/credentials.dart` (`DVBreachedPasswordRefusal`); `packages/dartvel_core/lib/src/auth/password.dart`; `packages/dartvel_core/test/edge_credentials_test.dart` | No complexity rule builder (length, case, symbols) found |
| Rules from JSON Schema | None | Missing | searched | Rarely used |

### Error Handling

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Debug flag controls error detail | Diagnostics endpoints gated by `DVObservability.diagnosticsEndpoints`; server never sends exception text | Partial | `packages/dartvel_core/lib/src/http/router.dart` lines 423, 432; `packages/dartvel_shelf/lib/src/server.dart` (answers 500 empty) | No dev error page with trace |
| Report exceptions to log or service | `DV.ObservabilityAndLogging.captureError`, crash reporting with symbolication | Covered | `packages/dartvel_core/lib/src/dv.dart`; `packages/dartvel_core/lib/src/crashes/crash_reporting.dart`; `packages/dartvel_core/test/crash_reporting_test.dart` | None |
| `report()` per exception type, `stop()` | None | Missing | searched `errorHandler`, `onError` | Single global path |
| Global and per-exception log context | None for exceptions; log context per call | Missing | `packages/dartvel_core/lib/src/observability/logging.dart` | |
| `report()` helper | `captureError` | Covered | `packages/dartvel_core/lib/src/dv.dart` | |
| Deduplicate reported exceptions | None | Missing | searched | |
| Exception log levels per type | None | Missing | searched | |
| `dontReport`, `ShouldntReport`, `stopIgnoring` | None | Missing | searched | |
| Render per type (`render()`), `respond()`, `shouldRenderJsonWhen` | Backend functions answer JSON, pages answer HTML; no hook | Missing | `packages/dartvel_shelf/lib/src/server.dart` | |
| Reportable/renderable exception classes | `DVRefusal(message, status)` renders itself as a 4xx JSON body | Partial | `packages/dartvel_core/lib/src/http/refusal.dart`; `packages/dartvel_core/test/refusal_test.dart` | Only 4xx; no custom render/report methods |
| Throttle reported exceptions (Lottery, Limit) | None for exceptions. Ingest side of log shipping rate limits | Missing | `packages/dartvel_core/lib/src/observability/log_shipping.dart` (`DVLogIngestOutcome.limited`) | |
| `abort(404)` and friends | `throw DVRefusal(..., status: 404)` | Partial | `packages/dartvel_core/lib/src/http/refusal.dart` | 4xx only; no `abort_if`/`abort_unless` |
| Custom 404 page | `/404` route rendered as a real Dartvel page | Covered | `packages/dartvel_core/test/error_routes_test.dart`; `packages/dartvel_shelf/test/ssr_not_found_status_test.dart` | |
| Per-status pages (403, 419, 429, 500, 503) and 4xx/5xx fallbacks | Only `/404` and `/offline` exist | Missing | `packages/dartvel_core/test/error_routes_test.dart` (`dvNotFoundRoute`, `dvOfflineRoute`) | |

### Logging

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Stack of channels | `DVFanoutLogSink`, `DVLogger.sinks` | Covered | `packages/dartvel_core/lib/src/observability/logging.dart`; `packages/dartvel_core/test/logging_test.dart` | |
| `single` file channel | `DVLogFile` (device file, capped) | Covered | `packages/dartvel_core/lib/src/observability/log_file.dart`; `packages/dartvel_core/test/dv_log_file_test.dart` | |
| `daily`/`monthly` rotation, `max_files` | Size-based rotation: `maxBytes`, `files`, `retentionDays` | Partial | `packages/dartvel_core/lib/src/observability/log_config.dart`; `packages/dartvel_core/test/dv_log_file_test.dart` | No calendar-based rotation |
| `errorlog`, `syslog` drivers | `native: true` sends to logcat, unified log, journald, console; JSON lines to stdout | Partial | `packages/dartvel_core/lib/src/observability/log_config.dart` (doc comment), `DVJsonLinesSink` in `logging.dart` | Native sink code not read in detail |
| `slack`, `papertrail` channels | None for logs. Log shipping to own backend; OpenTelemetry export | Missing | `packages/dartvel_core/lib/src/observability/log_shipping.dart`, `packages/dartvel_core/lib/src/observability/otlp.dart`, `packages/dartvel_core/lib/src/observability/open_telemetry.dart`; searched `slack` in core (no hits) | |
| `custom` / `monolog` driver, tap, formatters, processors | Implement `DVLogSink` | Covered | `packages/dartvel_core/lib/src/observability/logging.dart` | No formatter/processor chain |
| Log levels (RFC 5424, 8 levels) | trace, debug, info, warn, error, fatal (6) | Partial | `packages/dartvel_core/lib/src/observability/logging.dart` `DVLogLevel` | No emergency/alert/critical/notice |
| Per-channel minimum level | Global `level` floor, `useLogging(level:)` | Partial | `packages/dartvel_core/lib/src/observability/log_config.dart`, `packages/dartvel_core/lib/src/dv.dart` | One floor, not per sink |
| Write messages with context array | `DV.log('msg', tag:, context: {...})`, `.warn`, `.error` | Covered | `packages/dartvel_core/lib/src/observability/log.dart`; `packages/dartvel_core/test/dv_log_test.dart` | |
| `{id}` placeholder interpolation | Deliberately not done: structured context map | Different by design | `packages/dartvel_core/lib/src/observability/logging.dart` header | |
| `withContext`, `shareContext` | Trace and span ids attach to records; no user-set persistent context | Partial | `packages/dartvel_core/lib/src/observability/logging.dart` (`traceId`, `spanId`) | No ambient context |
| `Log::channel()`, `stack()`, `build()` on-demand | `DV.ObservabilityAndLogging.useLogging(sinks:)` swaps sinks globally | Partial | `packages/dartvel_core/lib/src/dv.dart` | No named channels |
| Deprecation logging | Not applicable | Not applicable | PHP runtime concern | |
| Sensitive-field redaction | `redactedKeys` default set | Covered | `packages/dartvel_core/lib/src/observability/logging.dart` | Not in Laravel |
| Tail logs (Pail) with filters | `dartvel logs` reads the recent buffer of a running server | Partial | `packages/dartvel_cli/lib/src/commands/observability_commands.dart`; `packages/dartvel_cli/test/observability_commands_test.dart` | Not live follow; level/message/user filters not checked |

## Digging deeper


### Artisan Console

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| CLI entry, list, help | `dartvel` CLI (args `CommandRunner`) with ~60 commands | Covered | `packages/dartvel_cli/lib/src/commands/` | |
| Tinker REPL | None. `dartvel sh` runs a cross-platform shell command, not a REPL | Missing | `packages/dartvel_cli/lib/src/commands/shell_command.dart` | |
| `make:*` generators | `dartvel generate page`, `model`, `backend-function`, `form` | Partial | `packages/dartvel_cli/lib/src/commands/generate_command.dart`; `packages/dartvel_cli/test/generate_command_test.dart` | No command/job/event/listener/policy/request/middleware generators |
| App-defined commands (class, signature, `handle`) | None. `dartvel task` runs named shell tasks from `pubspec.yaml dartvel.tasks` | Partial | `packages/dartvel_cli/lib/src/commands/shell_command.dart` (`TaskCommand`); `packages/dartvel_cli/test/shell_command_test.dart` | No Dart command classes with typed args |
| Closure commands (`routes/console.php`) | Tasks in pubspec | Partial | as the row above | |
| Isolatable commands (`--isolated`) | None | Missing | searched | |
| Arguments, options, arrays, shortcuts, descriptions | CLI args for built-ins only; tasks take none seen | Partial | `packages/dartvel_cli/lib/src/commands/shell_command.dart` | Not available to app commands |
| Prompting for missing input, Laravel Prompts | None | Missing | searched | |
| Output helpers (info, error, table, progress bar) | Internal `Logger` | Partial | CLI source | Not exposed to app commands |
| Register commands (`withCommands`) | `dartvel plugin` / modules | Partial | `packages/dartvel_cli/lib/src/commands/plugin_command.dart` | Not checked in depth |
| Call commands programmatically, queue commands | None | Missing | searched | |
| Signal handling (`trap`) | None | Missing | searched | |
| `dev` command (server + queue + logs + vite) | `dartvel dev` | Covered | `packages/dartvel_cli/lib/src/commands/dev_command.dart`; `packages/dartvel_cli/test/dev_diagnostics_env_test.dart` | Process list not customisable per project (not found) |
| Stub customisation (`stub:publish`) | None found | Missing | searched `stub` in `packages/dartvel_cli/lib` | |
| Command events | None | Missing | searched | |
| Built-in ops commands (cache, queue, db migrate/seed, i18n, logs) | `dartvel cache clear/purge/inspect`, `queue work/failed/retry/flush`, `db migrate/push/pull/seed`, `i18n extract/check` | Covered | `packages/dartvel_cli/test/cache_command_test.dart`; `packages/dartvel_cli/test/i18n_extract_test.dart` | |

### Broadcasting

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Drivers: Reverb, Pusher, Ably, Mercure | Built-in WebSocket server in the web-server binary; no hosted-service adapters | Partial | `packages/dartvel_shelf/lib/src/web_socket.dart`; `packages/dartvel_core/lib/src/websocket/ws.dart` | No Pusher/Ably/Mercure adapters |
| Event classes with `ShouldBroadcast`, name, data, queue, conditions | None generic. Model changes publish through `DVModelSync` | Partial | `packages/dartvel_core/lib/src/sync/model_sync.dart`; `packages/dartvel_core/test/model_sync_test.dart` | Models only; no arbitrary broadcast events |
| Public channels, rooms, broadcast to others | `WsRoom.join/leave/broadcast(except:)`, `WsManager` | Covered | `packages/dartvel_core/lib/src/websocket/ws.dart` | No test for `packages/dartvel_core/lib/src/websocket/ws.dart` found; origin allow-list in `web_socket.dart` |
| Private channel authorization callbacks, channel classes | `DVModelSync.registerPolicy<T>` decides who sees a model change | Partial | `packages/dartvel_core/lib/src/sync/model_sync.dart` | No per-channel authorize for rooms |
| Presence channels (who is here, join, leave) | `DVPresence` with members, state, tenant, liveness | Covered | `packages/dartvel_core/lib/src/sync/presence.dart`; `packages/dartvel_core/test/presence_test.dart` | |
| Cross-process fanout | `DVModelSyncTransport`, `DVPresenceTransport` (WebSocket, Redis pub/sub) | Covered | `packages/dartvel_core/lib/src/sync/model_sync.dart` | |
| Client library (Echo): listen, leave, connection status | Model `watch`/`changes<T>()` streams generated | Partial | `packages/dartvel_core/lib/src/sync/model_sync.dart`; `packages/dartvel_cli/lib/src/generators/model_generator.dart` | No general channel client |
| Client events (whisper) | None | Missing | searched | |
| Model broadcasting (conventions, listen for model events) | `DVModelChange` created/updated/deleted/restored/synced | Covered | `packages/dartvel_core/lib/src/sync/model_sync.dart`; `packages/dartvel_core/test/model_sync_test.dart` | |
| Notifications broadcast channel | Push and notifications modules, not via WebSocket | Different by design | `core/notifications/` | |
| Broadcast after DB commit, rescue failures | None found | Missing | searched | |
| Encrypted private channels | Not applicable beyond TLS | Not applicable | | |

### Cache

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Drivers: array, database, memcached, redis | Memory, database, Redis/Valkey, Memcached | Covered | `packages/dartvel_core/lib/src/cache/adapters.dart`, `packages/dartvel_core/lib/src/cache/redis.dart`, `packages/dartvel_core/lib/src/cache/memcached.dart`, `packages/dartvel_core/lib/src/cache/cache_config.dart`; `packages/dartvel_core/test/cache_adapters_test.dart`, `packages/dartvel_core/test/redis_cache_test.dart`, `packages/dartvel_core/test/memcached_adapter_test.dart` | |
| File, DynamoDB, MongoDB, null drivers | None | Missing | searched `core/cache` | |
| Multiple stores (`Cache::store()`) | `DV.Cache.withAdapter(adapter)` | Covered | `packages/dartvel_core/lib/src/cache/dv_cache.dart`; `packages/dartvel_core/test/dv_cache_test.dart` | |
| `get` with default, `has`, `put`/`set` with TTL | `get<T>`, `set(ttl, tags)`, `has` | Covered | `packages/dartvel_core/lib/src/cache/dv_cache.dart` | |
| `remember` (`get` with compute) | `get(key, compute, ttl)` | Covered | as the row above | |
| Stale-while-revalidate | `staleFor` | Covered | as the row above | |
| `pull`, `forget`, `flush` | `delete(key, DVCacheTag or DVCache.all)` | Partial | as the row above | No pull |
| `add` (store if absent), `forever`, extend lifetime | `set` without TTL = forever; no `add` | Partial | as the row above | No add, no touch |
| Increment/decrement | Counting adapter used by rate limits, not on the public view | Partial | `packages/dartvel_core/lib/src/cache/adapters.dart` `DVCountingCacheAdapter` | Not exposed on `DV.Cache` |
| Cache memoization | None | Missing | searched | |
| `cache()` helper | `DV.Cache` | Covered | `packages/dartvel_core/lib/src/dv.dart` | |
| Tags | `DVCacheTag`, `delete(tag)`, `keysForTag` | Covered | `packages/dartvel_core/lib/src/cache/dv_cache.dart` | |
| Atomic locks | `DVCache.lock(key, body, ttl, wait)` | Covered | `packages/dartvel_core/lib/src/cache/dv_cache.dart`; `packages/dartvel_core/test/distributed_cache_test.dart` | Only as atomic as the store |
| Lock across processes, owner token, refresh | Compare-and-set on Redis/Memcached; no owner restore/refresh | Partial | `packages/dartvel_core/lib/src/cache/dv_cache.dart` doc | |
| Concurrency limiting | None | Missing | searched | |
| Cache failover store | None | Missing | searched `failover` | |
| Custom cache drivers | Implement `DVCacheAdapter` | Covered | `packages/dartvel_core/lib/src/cache/adapters.dart` | |
| Cache events | None | Missing | searched | |
| Tenant isolation of keys | Automatic tenant prefix (extra) | Covered | `packages/dartvel_core/lib/src/cache/dv_cache.dart` | Not in Laravel |

### Collections

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `Collection` class, `collect()`, `make`, `times`, `wrap` | None. Dart `List`/`Iterable` | Different by design | no `extension ... on Iterable` in `packages/*/lib` | No fluent class |
| map, filter, reject, reduce, each, every, some/contains, first, last, take, skip, flatten/flatMap, reverse, concat/merge, count, sum, min/max, avg, isEmpty | Dart `Iterable` core methods | Different by design | Dart core library | Names differ; `avg`/`median`/`mode` not in core |
| `pluck`, `keyBy`, `groupBy`, `chunk`, `partition`, `zip`, `unique`, `duplicates`, `pad`, `sliding`, `countBy` | Not provided by Dartvel. Some exist in `package:collection` | Missing | `package:collection` not imported in `packages/dartvel_core/lib` | Add as a small extension set |
| `sortBy`, `sortKeys`, `where*` family, `only`/`except`, `pull`, `forget` | Partly Dart (`sort`, `where`) | Partial | Dart core | No keyed helpers |
| `when`, `unless`, `pipe`, `tap`, `macro` | None | Missing | searched | Dart extensions can do `macro` |
| `toArray`, `toJson`, `dd`, `dump` | `jsonEncode`, `print` | Different by design | Dart core | |
| Lazy collections | Dart lazy `Iterable`, `Stream` | Different by design | Dart core | |
| Higher-order messages (`->each->save()`) | Not applicable | Not applicable | PHP idiom | |
| `Enumerable` contract, extending collections | Dart extension methods | Not applicable | | |

### Concurrency

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `Concurrency::run([...])` in parallel | `DV.Workers.run(...)` on a bounded pool: isolate, web worker, or inline | Covered | `packages/dartvel_core/lib/src/compute/workers.dart`, `packages/dartvel_core/lib/src/compute/workers_isolate.dart`, `packages/dartvel_core/lib/src/compute/workers_web.dart`; `packages/dartvel_core/test/workers_test.dart`, `packages/dartvel_core/test/worker_arena_test.dart`, `packages/dartvel_core/test/workers_web_node_test.dart` | |
| Named results | `DVWorkerResult` per run | Partial | `packages/dartvel_core/lib/src/compute/workers.dart` | No map-of-tasks form |
| Task timeouts | None seen on workers | Missing | searched `packages/dartvel_core/lib/src/compute/workers.dart` | |
| `Concurrency::defer` (after response) | None | Missing | searched | |
| Pool size by device | `DVWorkerProfile` | Covered | `packages/dartvel_core/lib/src/compute/workers.dart` | |

### Context

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `Context::add`/`get`/`has`/`forget`, stacks, hidden data | None as an API. Zone values carry the authenticated principal, trace, flags overrides | Missing | `packages/dartvel_core/lib/src/auth/session_authentication.dart` (`Zone.current`), `packages/dartvel_core/lib/src/observability/tracing_middleware.dart`, `packages/dartvel_core/lib/src/flags/flags.dart` | Internal zone keys only |
| Context flows into log records | Trace and span id flow into records | Partial | `packages/dartvel_core/lib/src/observability/logging.dart` | No user data |
| Context flows into queued jobs | None | Missing | searched | |
| Scoped context, conditional, events (dehydrating, hydrated) | None | Missing | searched | |

### Contracts

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Interfaces for framework services | Abstract classes for adapters: `DVCacheAdapter`, `DVFileStorageAdapter`, `DVSessionStore`, `DVLogSink`, `DVHttpTransport`, `DVModelSyncTransport` | Covered | files named in other sections | Per-service, no single contracts package |
| Contracts vs facades, type-hint contracts via container | No container found in the slice | Different by design | `packages/dartvel_core/lib/src/dv.dart` (static facade, adapters passed in code) | Not audited beyond slice |

### Events

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Define event classes, dispatch, listeners, discovery | None. No general dispatcher found | Missing | searched `eventBus`, `DVEventBus`, `Listener` in core | Dart `Stream`/signals used inside apps |
| Model events | `DVModelSync.changes<T>()` | Covered | `packages/dartvel_core/lib/src/sync/model_sync.dart`; `packages/dartvel_core/test/model_sync_test.dart` | Observer classes absent |
| Analytics and lifecycle events | `DV.ObservabilityAndLogging.event`, lifecycle signals | Partial | `packages/dartvel_core/lib/src/dv.dart`; `packages/dartvel_core/lib/src/lifecycle/lifecycle.dart` | Not general events |
| Queued listeners (connection, delay, backoff, tries, unique, middleware, failed) | Queue adapters and scheduler exist, not tied to events | Partial | `core/queues/*`; `packages/dartvel_core/test/queue_worker_test.dart` | |
| Closure and wildcard listeners | None | Missing | searched | |
| Subscribers | None | Missing | searched | |
| Dispatch after commit, deferred events | None | Missing | searched | |
| Faking events in tests | None | Missing | searched | |

### File Storage

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Disks: local, S3 (and compatible), memory | `DVLocalFileStorageAdapter`, `S3FileStorageAdapter` (path and virtual style), `DVMemoryFileStorageAdapter` | Covered | `packages/dartvel_core/lib/src/storage/adapters.dart`, `packages/dartvel_core/lib/src/storage/local_io.dart`; `packages/dartvel_core/test/file_storage_test.dart`, `packages/dartvel_core/test/local_file_storage_test.dart` | |
| Other drivers: FTP, SFTP | None (GCS and Azure Blob added) | Missing | `packages/dartvel_core/lib/src/storage/gcs.dart`, `packages/dartvel_core/lib/src/storage/azure_blob.dart` (live tests); searched `ftp` | |
| Scoped, read-only, read-through disks | None | Missing | searched | |
| Obtain disk, on-demand disks | `DV.FileStorage` bound adapter, `DVStorage.bound(adapter)` | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart` (~11343) | One active default, no named disks |
| Retrieve, put, exists, delete, list by prefix | `get`, `put`, `exists`, `delete`, `list(prefix)` | Covered | `packages/dartvel_core/lib/src/storage/adapters.dart` | |
| Download, stream, file URLs, temporary URLs, upload URLs | None | Missing | searched `presign`, `signedUrl` | |
| Metadata (size, mime, last modified) | `DVFile` (size, type); not on adapters | Partial | `packages/dartvel_core/lib/src/storage/file.dart` | |
| Prepend, append, copy, move | None | Missing | `DVFileStorageAdapter` has 5 methods | |
| File uploads, store with name or disk | Multipart is handled in generated backends; no `store()` API | Partial | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | |
| Visibility (public/private) | None | Missing | searched | |
| Directories (list, create, delete) | `list(prefix)` only | Partial | `packages/dartvel_core/lib/src/storage/adapters.dart` | |
| Public disk and symlink | Not applicable | Not applicable | | |
| Testing fakes | `DVMemoryFileStorageAdapter` | Covered | `packages/dartvel_core/test/file_storage_test.dart` | |
| Custom filesystems | Implement `DVFileStorageAdapter` | Covered | `packages/dartvel_core/lib/src/storage/adapters.dart` | |
| Simple key/value device storage (extra) | `Storage`, `SecureStorage` | Covered | `packages/dartvel_core/lib/src/storage/storage.dart` | |

### Helpers

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `Arr::` (get, set, has, only, except, pluck, flatten, dot, wrap ...) | None | Missing | searched `extension ... on Map` in `packages/*/lib` | Dart collection literals only |
| `data_get`, `data_set`, `data_fill`, `data_forget` | None | Missing | searched | |
| `Number::format`, `currency`, `percentage`, locale | `DVI18n.formatNumber`, `formatCurrency`, `formatDate` | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart` (`DVI18n`); `packages/dartvel_flutter/test/i18n_test.dart` | No `fileSize`, `abbreviate`, `forHumans`, `ordinal`, `spell` |
| Path helpers (`app_path`, `storage_path`...) | Not applicable | Not applicable | | |
| URL helpers (`route`, `url`, `asset`, `to_route`) | None found | Missing | searched `routeFor`, `DVLink` | Not audited under Routing slice |
| `abort`, `abort_if`, `abort_unless` | `DVRefusal` | Partial | `packages/dartvel_core/lib/src/http/refusal.dart` | 4xx only |
| `bcrypt`, `encrypt`, `decrypt` | `DVPasswordHasher`, `DVFieldCipher` | Covered | `packages/dartvel_core/lib/src/auth/password.dart`; `packages/dartvel_core/lib/src/crypto/field_cipher.dart`; `packages/dartvel_core/test/field_cipher_test.dart` | |
| `cache()` | `DV.Cache` | Covered | `packages/dartvel_core/lib/src/dv.dart` | |
| `csrf_token`, `csrf_field` | `DVCSRF` | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart` (`DVCSRF`) | |
| `config()`, `env()` | `dartvel:` pubspec block and secrets; no runtime `config()` helper | Partial | `packages/dartvel_core/lib/src/secrets/`; `packages/dartvel_core/lib/src/observability/log_config.dart` | |
| `dd`, `dump` | `print`, DevTools | Not applicable | | |
| `dispatch`, `event`, `broadcast`, `dispatch_sync` | Queues only | Partial | `core/queues/*` | |
| `info`, `logger` | `DV.log` | Covered | `packages/dartvel_core/lib/src/observability/log.dart` | |
| `now`, `today` | `DateTime.now()` | Different by design | Dart core | |
| `old`, `session`, `redirect`, `back`, `response`, `view`, `request`, `auth`, `cookie`, `validator`, `policy`, `fake` | Not provided as helpers (redirects exist as config) | Missing | `packages/dartvel_core/lib/src/web/page_data.dart` (`DVConfiguredRedirect`); `packages/dartvel_core/test/host_redirects_test.dart` | |
| `blank`, `filled`, `optional`, `rescue`, `tap`, `with`, `when`, `value`, `transform`, `throw_if` | Dart language features (null-aware, try/catch) | Different by design | | |
| `report` | `captureError` | Covered | `packages/dartvel_core/lib/src/dv.dart` | |
| `retry` helper | `DVHttpRetryPolicy` for outbound HTTP only | Partial | `packages/dartvel_core/lib/src/http/outbound.dart` | No generic `retry()` |
| `once`, `literal`, `class_basename`, `class_uses_recursive` | Not applicable | Not applicable | | |
| Benchmarking | Dart `Stopwatch`; startup profile | Different by design | `packages/dartvel_core/lib/src/diagnostics/startup_profile.dart` | |
| Dates and time (Carbon) | Dart `DateTime` only | Different by design | | No Carbon-like API |
| Deferred functions (run after response) | None | Missing | searched | |
| Lottery | None | Missing | searched | |
| Pipeline | Request middleware chain exists; no general `Pipeline` | Different by design | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` | |
| Sleep (with fakes) | `DVHttp.sleep` replaceable for HTTP tests only | Partial | `packages/dartvel_core/lib/src/http/outbound.dart` | |
| Timebox | None | Missing | searched | |
| Fluent `Uri` | Dart `Uri` | Different by design | Dart core | |

### HTTP Client

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| GET/POST/PUT/PATCH/DELETE/HEAD requests | `DV.Http` / `DVHttp` | Covered | `packages/dartvel_core/lib/src/http/outbound.dart`; `packages/dartvel_core/test/http_outbound_test.dart` | |
| JSON body, raw body | `json:`, `body:` | Covered | as the row above | |
| Query parameters | Built into URL | Partial | as the row above | No query builder |
| Form URL-encoded, multipart, `attach` | None | Missing | searched `multipart` in `packages/dartvel_core/lib/src/http/outbound.dart` | |
| Headers | `headers:` | Covered | as the row above | |
| Bearer token | `bearerSecret` (a secret name, never a value) | Covered | `packages/dartvel_core/lib/src/http/outbound.dart` `DVHttpHostConfig` | |
| Basic/digest auth | None | Missing | searched | |
| Timeout | per host | Covered | `DVHttpHostConfig.timeout`; `packages/dartvel_core/test/http_host_config_test.dart` | |
| Retries with backoff and jitter | `DVHttpRetryPolicy` | Covered | `packages/dartvel_core/lib/src/http/outbound.dart` | Retry only when method/idempotency key allow |
| Circuit breaker | `DVHttpBreakerPolicy` | Covered | as the row above | |
| Error handling, throw on failure | `DVHttpTimeoutException`, `DVHttpCircuitOpenException`, others | Covered | as the row above | |
| Guzzle middleware, options | Replaceable transport `DVHttpTransport` | Different by design | `packages/dartvel_core/lib/src/http/transport.dart` | |
| Concurrent requests, pool, batch | `maxConcurrent` per host only | Partial | `packages/dartvel_core/lib/src/http/outbound.dart` (`_Pool`) | No `Http::pool()` |
| Macros | None | Missing | searched | |
| Testing: fake, stub per URL, exceptions, sequences | `DVHttpFake`, `DVHttpStub` (response, status, timeout, error, sequence) | Covered | `packages/dartvel_core/lib/src/http/outbound.dart`; `packages/dartvel_core/test/http_outbound_test.dart` | |
| Inspect recorded requests | `DVHttpCall` list | Covered | as the row above | |
| Record and replay responses | `DVHttpFixture` | Covered | as the row above | |
| Prevent stray requests | Undeclared host throws `DV-HTTP-001` | Covered | `packages/dartvel_core/test/http_undeclared_url_test.dart` | |
| Events (request sending/response received) | None | Missing | searched | |
| Host declaration and SSRF guards (extra) | Allow-listed hosts, network-blocked errors | Covered | `packages/dartvel_core/lib/src/http/outbound.dart` | |

### Image Manipulation

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Read images from uploads, storage, other sources | Server decodes files and fetched URLs for the image endpoint only | Partial | `packages/dartvel_shelf/lib/src/image_codec.dart`, `packages/dartvel_shelf/lib/src/image_endpoint.dart` | No programmatic read API |
| Resize (scale, cover, fit) | Resize to a fixed width set via `/_dartvel/image?src=&w=&q=` | Partial | `packages/dartvel_core/lib/src/media/image_variants.dart`; `packages/dartvel_shelf/test/image_endpoint_test.dart`, `packages/dartvel_core/test/image_variants_test.dart` | Width and quality only |
| Other transformations (crop, rotate, blur, ...) | None | Missing | searched | |
| Conditional transformations | None | Missing | | |
| Encode: jpeg, webp, png | jpeg, webp, png | Covered | `packages/dartvel_shelf/lib/src/image_codec.dart` | |
| Store the result | Not exposed | Missing | | |
| Inspect (width, height, format) | Format sniffing | Partial | `packages/dartvel_shelf/lib/src/image_codec.dart` | |
| Drivers (GD, Imagick), custom | `package:image` only | Missing | | |
| Responsive image widget (extra) | `DVImage`, build-time variants | Covered | `packages/dartvel_core/lib/src/media/image.dart`; `packages/dartvel_core/test/image_test.dart` | |

### Localization

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Language files per locale | ARB catalogues `lib/l10n/app_<locale>.arb` | Covered | `packages/dartvel_cli/lib/src/commands/i18n_command.dart`; `packages/dartvel_flutter/test/i18n_catalogue_test.dart` | |
| Set and read current locale | `DVI18n.useLocale` | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` | |
| Locale negotiation from request | `Accept-Language` and route prefix | Covered | `packages/dartvel_core/lib/src/i18n/locale_negotiation.dart`; `packages/dartvel_core/test/locale_negotiation_test.dart` | |
| Translation keys, retrieval, parameter replacement | `DVTranslationKey`, `t()`, `translate()` | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` (`DVI18n`); `packages/dartvel_flutter/test/i18n_test.dart` | |
| Pluralization | CLDR rules, `plural()` | Covered | `packages/dartvel_core/lib/src/i18n/plural_rules.dart`; `packages/dartvel_core/test/plural_rules_test.dart`; `packages/dartvel_flutter/test/plural_forms_test.dart` | Stronger than Laravel (6 forms) |
| Extract and check missing keys | `dartvel i18n extract/check` | Covered | `packages/dartvel_cli/test/i18n_extract_test.dart` | |
| Short-key vs string-as-key choice | Typed keys only | Partial | | |
| Override package language files | None found | Missing | searched | |
| Object replacement formatting | None | Missing | | |
| Number/currency/date formatting | `formatNumber`, `formatCurrency`, `formatDate` | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` | |

### Mail

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Mailer configuration, default mailer | One process-wide provider: `DVNotificationMail().useProvider(...)` | Partial | `packages/dartvel_core/lib/dartvel.dart` `DVNotificationMail` (~l.3522) | No named mailers, no config file, no per-message mailer choice |
| SMTP driver | `SmtpMailProvider` over `DVSmtpClient`: STARTTLS, AUTH PLAIN/LOGIN, dot-stuffing, transient/permanent error split | Covered | `packages/dartvel_core/lib/src/mail/smtp_client.dart`; tests `packages/dartvel_core/test/smtp_test.dart`, `packages/dartvel_core/test/smtp_live_test.dart` | None for plain send |
| Hosted drivers (SES, Mailgun, Postmark, Resend) | `SesMailProvider` (SigV4), `MailgunMailProvider`, `PostmarkMailProvider`, `ResendMailProvider`, plus `SendGridMailProvider`; shared `DVHttpMailProvider` | Covered | `packages/dartvel_core/lib/dartvel.dart` l.3176-3510; `packages/dartvel_core/test/mail_providers_test.dart` | No Cloudflare driver, no sendmail |
| Failover and round-robin mailers | None | Missing | Searched mail code and `packages/dartvel_core/lib/dartvel.dart` for failover, roundRobin | Notifications fall back push to web push only; mail has no multi-provider |
| Generating mailables / mailable class | `DVMailMessage` value object (from, to, subject, text, html, priority, headers) | Partial | `packages/dartvel_core/lib/dartvel.dart` l.3082 | No mailable class, no generator (`dartvel generate` has page, model, backend-function, form only) |
| Configure sender (`from`, global from) | Per-message `from`; `DV.Notifications.useMailSender` is the global sender, used only by the notification email channel and auth mail | Partial | `packages/dartvel_core/lib/dartvel.dart` `DVNotificationsService.useMailSender` | No global default `from` for direct sends |
| Recipients: to | `to` list of `DVMailAddress` (email plus name) | Covered | `packages/dartvel_core/lib/dartvel.dart` l.3075-3100; `packages/dartvel_core/test/mail_providers_test.dart` | None |
| Recipients: cc, bcc, replyTo | None | Missing | `DVMailMessage` has no such fields; SMTP/HTTP providers send only `to` | Real gap for support and transactional mail |
| Views: Blade, view data, `with` | No template layer. `text` and `html` are plain strings | Not applicable | Blade is replaced by Dartvel widgets | There is no widget-to-email-HTML renderer, so HTML is hand-built |
| Plain text emails | `text` is required, `html` optional (multipart/alternative) | Covered | `packages/dartvel_core/test/smtp_test.dart` buildMessage group | None |
| Attachments (disk, raw data, `Attachable`) | None | Missing | No attachment field; SMTP builder writes no multipart/mixed | Large for invoices and receipts |
| Inline attachments (CID) | None | Missing | Same | Same |
| Custom headers | `headers` map; `dvMailWireHeaders` merges priority headers, explicit entries win | Covered | `packages/dartvel_core/lib/dartvel.dart` l.3082-3140; `packages/dartvel_core/test/mail_priority_test.dart` | None |
| Tags and metadata (Mailgun/Postmark tags) | None | Missing | Provider request builders send no tag/metadata fields | Small |
| Customize the Symfony message | No Symfony. `headers` is the escape hatch | Not applicable | PHP-specific | None |
| Markdown mailables, components, CSS themes | None | Missing | Searched for markdown, panel, button in mail code | Medium; pairs with a mail template layer |
| Sending: `Mail::to()->send()`, loops | `DVNotificationMail().send(message)`, one call, many recipients | Covered | `packages/dartvel_core/lib/dartvel.dart` `DVNotificationMail.send` | No fluent builder |
| Send via a specific mailer | None | Missing | Single global provider | Depends on named mailers |
| Queueing mail (queue, later, onQueue, ShouldQueue, afterCommit, failure handling) | None. Send is inline | Missing | No mail job; `DVQueues` is not wired to mail | An app can dispatch its own job that sends, by hand |
| Render or preview a mailable in the browser | None | Missing | Branch previews capture mail (`DVPreviewOutbound.captureMail`) but do not render it | Small |
| Localizing mailables | `DVMailTemplate` (translation keys) plus `DVNotificationMail.sendTemplate(locale:)` | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` l.13489-13560; `packages/dartvel_flutter/test/mail_template_test.dart` | No per-user preferred-locale hook |
| Testing mail content and sending | `DVMemoryMailProvider.sent` list; preview capture | Partial | `packages/dartvel_core/lib/dartvel.dart` l.3513 | No `assertSent`, `assertQueued`, no fake facade |
| Local development (log driver, Mailpit, global `to`) | SMTP to Mailpit works; previews capture instead of send | Partial | `SmtpMailProvider`; `packages/dartvel_core/lib/src/preview/preview_outbound.dart` | No log driver, no global `to` override |
| Mail events (MessageSending, MessageSent) | None | Missing | Searched mail and notifications code | Small |
| Custom transports | Implement `DVMailProvider` or extend `DVHttpMailProvider`; failures are `DVMailProviderException` | Covered | `packages/dartvel_core/lib/dartvel.dart` l.3142-3220 | None |

### Notifications

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Generating a notification class (`toMail`, `toDatabase`, `via`) | One `DVNotificationMessage` (title, body, data, channels) sent to many channels | Different by design | `packages/dartvel_core/lib/dartvel.dart` l.3575-3600 | No per-channel formatting methods, no generator |
| Notifiable trait / send to a user | `DV.Notifications.send(recipientId, message)`; `useRoutes` resolver maps id to email, push tokens, web-push subscriptions, phone | Covered | `packages/dartvel_core/lib/dartvel.dart` `DVNotificationsService`; `packages/dartvel_core/test/notification_channels_test.dart` | No model trait |
| Delivery channels | `inApp`, `email`, `push`, `sms`, `webPush`; each resolves its own provider and address; per-channel outcome returned | Covered | `packages/dartvel_core/lib/dartvel.dart` `DVNotificationChannel`, `DVNotificationDelivery`; `packages/dartvel_core/test/notification_channels_test.dart` | Fixed set |
| Per-recipient channel choice (`via`, `shouldSend`) | `DVNotificationPreferences`: muted channels, unsubscribed, quiet hours in recipient's offset | Covered | `packages/dartvel_core/lib/dartvel.dart` l.4273-4345; `packages/dartvel_core/test/notification_channels_test.dart` quiet-hours tests | Stronger than Laravel here |
| Queueing, delay, queue connection, afterCommit, shouldSend, afterSending | None. `send` delivers inline | Missing | `DVNotificationsService.send` calls providers directly | Medium; needs queued mail and notification jobs |
| On-demand notifications (`Notification::route`) | `send(recipient, message, provider: ..., routes: ...)` with a raw token or number | Covered | `packages/dartvel_core/lib/dartvel.dart` `send`; test "naming a provider bypasses channel routing" | None |
| Mail notifications: MailMessage builder (greeting, lines, action, error) | Email channel sends `title` as subject and `body` as plain text | Missing | `_sendEmail` in `packages/dartvel_core/lib/dartvel.dart` | No builder, no HTML |
| Mail sender, recipient, subject, mailer customization | Sender is global `useMailSender`; recipient from routes; subject is title | Partial | `packages/dartvel_core/lib/dartvel.dart` `_sendEmail` | No per-notification sender, subject, or mailer |
| Mail attachments, tags, metadata, Symfony hook, using Mailables | None | Missing | Same code | Follows mail gaps |
| Previewing mail notifications | None | Missing | Searched | Small |
| Markdown mail notifications | None | Missing | Searched | Follows mail gap |
| Database notifications (store, read/unread, `markAsRead`) | `inApp` channel goes to `DVMemoryNotificationProvider`, an in-process list | Missing | `packages/dartvel_core/lib/dartvel.dart` l.4226; searched inbox, unread, markAsRead across core, flutter, shelf | No table, no read state, no inbox API. Big for a real app |
| Broadcast notifications (realtime) | None as a notification channel | Missing | A websocket package exists (`packages/dartvel_core/lib/src/websocket`) but no notification channel uses it | Medium |
| Push notifications | `FirebasePushProvider` (FCM v1, topics, data-only), APNs, `WebPush` with VAPID, push registration | Covered | `packages/dartvel_core/lib/dartvel.dart` l.3600+; `packages/dartvel_core/lib/src/notifications/*`; tests `packages/dartvel_core/test/push_providers_test.dart`, `packages/dartvel_core/test/web_push_test.dart`, `packages/dartvel_core/test/web_push_vapid_test.dart`, `packages/dartvel_core/test/push_registration_test.dart`, `packages/dartvel_core/test/apns_test.dart` | Beyond Laravel's built-ins |
| SMS notifications | `TwilioSmsProvider` | Covered | `packages/dartvel_core/lib/dartvel.dart` l.4136 | Laravel's first-party driver is Vonage; no Vonage or other SMS provider |
| Slack notifications (Block Kit, interactivity) | None | Missing | Searched slack across core lib | Small to medium |
| Localizing notifications | `DVNotificationTemplate` plus `sendTemplate(locale:)`, strict missing-key error | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` l.13502-13534; `packages/dartvel_flutter/test/notification_template_test.dart` | None |
| Testing (`Notification::fake`, `assertSentTo`) | `DVMemoryNotificationProvider.sent`, preview capture | Partial | `packages/dartvel_core/lib/dartvel.dart` l.4226; `packages/dartvel_core/lib/src/preview/preview_outbound.dart` | No assertion helpers |
| Notification events (Sending, Sent, Failed) | Per-channel results returned; failures counted in a metric | Partial | `_countFailure` in `packages/dartvel_core/lib/dartvel.dart` | No event hooks |
| Custom channels | Implement `DVNotificationProvider` and `register` it | Partial | `packages/dartvel_core/lib/dartvel.dart` `DVNotificationProvider` | `kind` is the fixed enum `DVNotificationProviderKind`, so a new channel type needs framework change |

### Package Development

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Creating a package (skeleton, `laravel package`) | A module is a normal Dart package with a `dartvel: module:` pubspec block; first-party examples in `modules/`; rules in `modules/README.md` | Partial | `modules/dartvel_woocommerce/`, `modules/README.md`, `packages/dartvel_cli/lib/src/modules/first_party.dart` | No scaffold command for a new module |
| Testing a package inside a host app (Testbench) | Module tests run in each module's own `test/` | Missing | Searched CLI commands and docs for a workbench | Small |
| Package discovery and opting out | `dartvel add <name>` writes the dependency and the mount; mount is explicit, checked against `dartvel.module.lock` and a capability grant | Different by design | `packages/dartvel_cli/lib/src/commands/add_command.dart`, `packages/dartvel_cli/lib/src/commands/modules_command.dart`, `module_trust/`; tests `packages/dartvel_cli/test/module_trust_test.dart`, `packages/dartvel_cli/test/module_lock_foreign_source_test.dart` | Not auto-registered on install, by choice |
| Service providers (register, boot, container) | `surface:` class reached as `DV.Modules.<id>` and a `start:` function run in client and server | Different by design | `modules/README.md`; `packages/dartvel_cli/test/module_contributions_test.dart` | No container or provider concept |
| Config publish and merge | Mount-time `config:` compiled into the client, readable at `DV.Modules.<id>.config`; secrets come from the server environment | Different by design | `packages/dartvel_cli/test/module_contributions_test.dart` | No `vendor:publish`, no editable published copy |
| Routes | A module's pages become routes under a mount base; manifest lists them | Covered | `packages/dartvel_core/lib/src/modules/manifest.dart`; `packages/dartvel_cli/lib/src/graph/module_manifest.dart`; tests `packages/dartvel_cli/test/module_router_generation_test.dart`, `packages/dartvel_cli/test/module_mounts_test.dart`, `packages/dartvel_cli/test/module_manifest_generation_test.dart` | None |
| Migrations | A module's models merge into the parent's schema and `dartvel db migrate` creates their tables | Covered | `packages/dartvel_cli/test/module_schema_merge_test.dart`, `packages/dartvel_cli/test/module_server_schema_test.dart`, `packages/dartvel_cli/test/module_model_data_test.dart` | No timestamp-renaming publish step |
| Language files | None found | Missing | Searched module code and tests for i18n, translation | Medium if modules need localized strings |
| Views, overriding and publishing views | Module pages are widgets; no vendor view override | Not applicable | Blade replaced by widgets | App cannot override a module page by file drop |
| View components | Module `exports:` expose widgets | Different by design | `packages/dartvel_cli/test/module_exports_test.dart` | None |
| "About" command hook | `dartvel modules list`, `dartvel inspect`, `dartvel doctor` | Partial | `packages/dartvel_cli/lib/src/commands/modules_command.dart`, `packages/dartvel_cli/lib/src/commands/inspect_command.dart`, `packages/dartvel_cli/test/module_doctor_test.dart` | A module cannot add rows to `doctor` output |
| Registering CLI commands from a package | None found | Missing | Searched `modules/`, manifest and CLI for a command contribution | Small |
| Optimize and reload commands | None | Not applicable | No artisan optimize/reload cycle | None |
| Public assets and publish groups | Manifest `assets` and Flutter assets; no copy-into-app step | Different by design | `DVModuleManifest.assets`; `packages/dartvel_cli/test/module_exports_test.dart` | No tagged publish groups |
| Third-party scripts and CSP from a package | `csp:` origins merged into page policy; `capabilities:` and `operations:` checked by build | Covered | `packages/dartvel_cli/test/module_contributions_test.dart`, `packages/dartvel_cli/test/module_capabilities_test.dart`, `packages/dartvel_cli/test/module_capability_analysis_test.dart` | Beyond Laravel |

### Processes

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `Process::run` and result inspection | `DV.Shell` run returns `DVShellResult` (exitCode, stdoutText, stderrText, succeeded) | Partial | `packages/dartvel_core/lib/src/shell/shell.dart`, `packages/dartvel_core/lib/src/shell/shell_io.dart`; `packages/dartvel_core/test/dartvel_core_test.dart` group `DVShell` | No `command()`, no `seeInOutput`; `dart:io` only, unsupported on web |
| `throw` / `throwIf` | None | Missing | Searched shell | Small |
| Working directory, environment | `DVShellCommand.cwd`, `env`, `envAll`, `arg`, `args`; glob expansion of arguments | Covered | `packages/dartvel_core/lib/src/shell/shell.dart`, `packages/dartvel_core/lib/src/shell/shell_io.dart` | Cannot unset an inherited variable |
| Input (stdin) | None | Missing | `Process.start` stdin never written | Small |
| Timeout, idleTimeout, forever | None | Missing | No timeout in `runShellCommandParts` | Small to medium; a hung child hangs the caller |
| TTY mode | None | Missing | Searched | Small |
| Real-time output callback, `quietly` | None. Output buffered until exit | Missing | `packages/dartvel_core/lib/src/shell/shell_io.dart` | Small |
| Pipelines | None | Missing | Searched | Small |
| Asynchronous processes (`start`, `running`, `wait`, `id`, `signal`, `latestOutput`, `waitUntil`) | None | Missing | Only blocking run exists | Medium |
| Process pools, `concurrently` | None (`Future.wait` over `run` works by hand) | Missing | Searched | Small |
| Faking, sequences, `describe`, assertions, `preventStrayProcesses` | None | Missing | Searched | Medium for testable code |

### Queues

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Connections and queues | One adapter (`DVQueues().useAdapter`) and named queues; optional per-preview namespace | Partial | `packages/dartvel_core/lib/dartvel.dart` `DVQueues` l.2818; `packages/dartvel_core/test/queue_namespace_test.dart` | No multiple named connections |
| Database driver | `DVDatabaseQueueAdapter` (`dartvel_jobs` table, atomic reserve) | Covered | `packages/dartvel_core/lib/dartvel.dart` l.2549; `packages/dartvel_core/test/queue_adapters_test.dart` | None |
| Redis driver | `DVRedisQueueAdapter` | Covered | `packages/dartvel_core/lib/src/queues/redis_queue.dart`; `packages/dartvel_core/test/redis_queue_test.dart` | Retry is immediate (see backoff row) |
| SQS driver | `DVSqsQueueAdapter` | Covered | `packages/dartvel_core/lib/src/queues/sqs_queue.dart`; `packages/dartvel_core/test/sqs_queue_test.dart` | No overflow storage, no FIFO groups |
| Other brokers | AMQP, Kafka, Pub/Sub adapters; in-memory adapter | Covered | `packages/dartvel_core/lib/src/queues/amqp_queue.dart`, `packages/dartvel_core/lib/src/queues/kafka_queue.dart`, `packages/dartvel_core/lib/src/queues/pubsub_queue.dart`; tests `packages/dartvel_core/test/amqp_queue_test.dart`, `packages/dartvel_core/test/kafka_queue_test.dart`, `packages/dartvel_core/test/pubsub_queue_test.dart` | Beyond Laravel; no Beanstalkd, no `failover` or `sync` driver |
| Defining a job (class, `handle`, `Queueable`) | `@DVJob` payload class plus `@DVJob.handler` function; generated `payload.dispatch()` | Different by design | `packages/dartvel_core/lib/src/annotations/annotations.dart` l.1031; `packages/dartvel_cli/lib/src/generators/job_generator.dart`; `packages/dartvel_cli/test/worker_jobs_backend_test.dart` | No generator for new jobs |
| Model serialization in jobs | Payloads encoded by registered `DVJobPayloadCodec`; no model re-fetch | Missing | `DVJobPayloadCodecs` | Small |
| Unique jobs, debounced jobs | None | Missing | Searched unique, debounce, ShouldBeUnique | Medium |
| Encrypted jobs | None. Payload stored as plain text | Missing | `dartvel_jobs.payload TEXT` | Small; field cipher exists to reuse |
| Job middleware (rate limited, overlap, throttle exceptions, release, skip) | None | Missing | Searched | Medium |
| Dispatch (`dispatch`, dispatchIf/Unless) | `DVQueues().dispatch(payload, queue, priority, maxAttempts, backoff)`; tenant captured | Covered | `packages/dartvel_core/lib/dartvel.dart` l.2880; `packages/dartvel_core/test/job_tenant_test.dart` | No dispatchIf/Unless |
| Delayed dispatch | None. `TaskManager.schedule(delay:)` is an in-process timer, not durable | Missing | `packages/dartvel_core/lib/src/tasks/background_tasks.dart`; `dispatch` has no delay | Medium; common first-week need |
| Sync, deferred and background dispatch | None | Missing | Searched | Small |
| Bulk dispatch | None | Missing | Searched | Small |
| Jobs and DB transactions (`afterCommit`) | Transactions expose `afterCommit`, but `dispatch` does not use it | Partial | `packages/dartvel_core/lib/src/transaction/transaction.dart`; `dispatch` | Dispatch inside a transaction can run before commit |
| Job chaining | None | Missing | Searched chain | Medium |
| Job batching (progress, cancel, callbacks, pruning) | None | Missing | Searched batch | Large |
| Queue and connection selection, queue routing | Queue per dispatch or `@DVJob(queue:)`; no connection choice | Partial | `packages/dartvel_core/lib/src/annotations/annotations.dart` | No `Queue::route` |
| Max attempts | `maxAttempts` | Covered | `packages/dartvel_core/test/queue_adapters_test.dart` "requeued until it dead-letters" | None |
| Time-based retries, max exceptions, timeout, failOnTimeout | None | Missing | Worker has no per-job timeout | Medium; a stuck handler blocks the worker |
| Backoff | `backoff` Duration per job, fixed | Partial | `packages/dartvel_core/lib/dartvel.dart` `DVJobEnvelope.backoff` | Stored by DB, memory and Redis adapters but retry is immediate there (fail() requeues at once); applied only by SQS visibility. Not checked for AMQP, Kafka, Pub/Sub. No exponential array |
| Manually release, fail, `FailOnException` | None | Missing | Handler only returns or throws | Small |
| SQS FIFO and fair queues, queue failover | None | Missing | Searched | Small |
| Queueing closures | None | Missing | Handlers are registered typed functions | Small |
| Queue worker (`queue:work`) | `DVQueueWorker` (queues in order, batch of 50 per turn, idle sleep, `maxJobs`) and `dartvel queue work`; `DARTVEL_ROLE=worker` | Partial | `packages/dartvel_core/lib/src/process/queue_worker.dart`; `packages/dartvel_core/test/queue_worker_test.dart`; `packages/dartvel_cli/lib/src/commands/queue_command.dart`; `packages/dartvel_cli/test/process_roles_backend_test.dart` | Queue order is round-robin by batch, not strict priority; no `--timeout`, `--memory`, `--max-time`, `--tries` |
| Priorities | Higher-priority job first within a queue; several queues per worker | Covered | `packages/dartvel_core/test/queue_adapters_test.dart` "reserves higher priority first" | None |
| Restart, pause, continue, signals (`queue:restart`, `Interruptible`) | None | Missing | Searched | Small to medium |
| Supervisor configuration | Process roles `web`, `worker`, `cron` plus `/healthz`; deploy units | Different by design | `packages/dartvel_core/lib/src/process/process_configuration.dart`; `packages/dartvel_core/test/process_health_test.dart` | None |
| Failed jobs: store, list, retry, forget, flush | Dead letters in the adapter; `dartvel queue failed`, `retry`, `flush`; `discard`; `DVQueueAdmin` screen | Covered | `packages/dartvel_cli/lib/src/commands/queue_command.dart`; `packages/dartvel_core/test/queue_adapters_test.dart` retry/discard; `packages/dartvel_flutter/lib/src/admin/queue_admin.dart`, test `packages/dartvel_flutter/test/queue_admin_test.dart` | No retry-all, no prune-by-age |
| Job `failed()` callback | `DVQueues.onJobDeadLettered` global hook, recorded as a server crash | Partial | `packages/dartvel_core/lib/dartvel.dart` `work` | Not per job |
| Ignore missing models, DynamoDB failed store, disable failed storage | None | Missing | Searched | Small |
| Monitoring queues (`queue:monitor`, QueueBusy) | Tracing spans for publish and process | Partial | `DVQueues.dispatch`, `work` spans | No depth threshold alert |
| Testing (`Queue::fake`, `Bus::fake`, assertions) | `DVInMemoryQueueAdapter`, `pending()` | Partial | `packages/dartvel_core/test/queue_adapters_test.dart` | No assertion helpers |
| Job events (before, after, failing, looping, WorkerIdle) | None | Missing | Searched | Small |

### Rate Limiting

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Limiter cache store | `DVMiddlewareRuntime.rateLimitStore` takes any `DVCountingCacheAdapter` (Redis, memory); non-atomic stores refused | Covered | `packages/dartvel_core/lib/src/middleware/middleware.dart` l.112; `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` l.54-66; `packages/dartvel_core/test/rate_limit_shared_test.dart` | None |
| `RateLimiter::attempt(key, max, callback, decay)` | None | Missing | Searched RateLimiter, tooManyAttempts across core, shelf, flutter | Only an HTTP middleware exists |
| `tooManyAttempts`, `remaining`, `availableIn` | None as an API; middleware computes `Retry-After` itself | Missing | `packages/dartvel_core/lib/src/middleware/middleware.dart` | Small; building block `DVCountingCacheAdapter.increment` exists |
| `increment` with amount, atomic | `DVCountingCacheAdapter.increment(key, by, ttl)` | Covered | `packages/dartvel_core/lib/src/cache/adapters.dart` l.53 | Not exposed as a rate-limit facade |
| `clear` | None for HTTP limiter; `DVVelocityLimiter.recordSuccess` clears an account's failures | Partial | `packages/dartvel_core/lib/src/edge/credentials.dart` | No general clear |
| Named limiters (`RateLimiter::for`), per-route limits | Global `rateLimitMaxRequests` and window; `@DVUseMiddleware([DVMiddlewares.rateLimit])` | Partial | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart`; `packages/dartvel_core/test/middleware_test.dart`, `packages/dartvel_core/test/middleware_runtime_test.dart` | One setting for all routes; a route cannot pick its own budget except by building the middleware by hand |
| 429 with `Retry-After` | Yes | Covered | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` l.195, 351 | None |
| Login throttling | `DVVelocityLimiter`: per-account and per-source failure budgets, identical refusal for unknown and known accounts | Covered | `packages/dartvel_core/lib/src/edge/credentials.dart` l.95; `packages/dartvel_core/test/edge_credentials_test.dart`; `packages/dartvel_shelf/test/sign_in_source_limit_test.dart` | None |

### Search

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Full-text indexes on columns (`$table->fullText`) | `DVPostgresSearchProvider` can create a GIN index over `to_tsvector` for a model's searchable fields; SQLite provider does prefix search | Partial | `packages/dartvel_core/lib/src/search/postgres_search.dart` (index creation near l.177-188); `packages/dartvel_core/test/postgres_search_test.dart`, `packages/dartvel_core/test/sqlite_search_test.dart` | Postgres only. No MySQL or MariaDB full-text. No migration-level full-text index, because migrations are declarative (see Database: Migrations). |
| `whereFullText` queries, relevance order | Same provider runs `websearch_to_tsquery` and orders by `ts_rank` | Partial | `packages/dartvel_core/lib/src/search/postgres_search.dart` l.132-161 | Reached only through the generated `Model.search(...)`, not as a clause on a general query. There is no query builder (see Database: Query Builder). |
| Generating embeddings (`toEmbeddings`, `Embeddings::for`) | `DVEmbedder`, `DVAIEmbedder` over `DVAIAdapter.embed`; embedding runs as queue jobs, not inline | Covered | `packages/dartvel_core/lib/src/search/semantic_search.dart`; `packages/dartvel_core/lib/src/ai/ai.dart`; `packages/dartvel_core/test/semantic_search_test.dart`, `packages/dartvel_core/test/latent_semantic_embedder_test.dart` | None found |
| Storing and indexing vectors (`vector` column, HNSW index, `AsVector` cast) | `DVVectorAdapter` interface; embedder-named index generations; chunking | Partial | `packages/dartvel_core/lib/src/search/semantic_search.dart` l.222-356 | The only implementation in the repo is `DVInMemoryVectorAdapter` (grep for other implementers found none). The doc comment names pgvector, but there is no pgvector adapter, so vectors are not persisted by Dartvel itself. |
| Querying by similarity (`whereVectorSimilarTo`, `minSimilarity`) | `DVSemanticIndex` with modes keyword, semantic and hybrid; tenant and policy scope applied inside the query with bounded refill | Partial | `packages/dartvel_core/lib/src/search/semantic_search.dart` (`DVSearchMode`, `DVSemanticIndex`); `packages/dartvel_core/test/semantic_search_test.dart` | Works against the in-memory store. No similarity threshold clause on a model query; no `whereVectorDistanceLessThan`, `selectVectorDistance` or `orderByVectorDistance`. |
| Reranking (`Reranking::of`, collection `rerank`) | Not found | Missing | searched `packages/*/lib` for "rerank": no hits | No reranker API or provider. |
| Combining techniques (full-text then rerank, vector plus filters) | Hybrid mode merges keyword and semantic rankings; scope filters go into the vector query | Partial | `packages/dartvel_core/lib/src/search/semantic_search.dart` (hybrid retrieval, `DVSemanticRetrieval`) | No rerank stage; see rows above. |

### Strings

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `Str::` helpers (camel, snake, kebab, studly, title, slug, plural, singular, limit, mask, after/before, between, contains, replace*, start/finish, wrap, uuid, ulid, random, words, excerpt...) | Dart `String` methods only. Internal private helpers exist (`dvStudioSnakeCase`, `dvHeadingSlug`) | Missing | `packages/dartvel_core/lib/src/admin/studio_model_schema.dart` line 55; `packages/dartvel_core/lib/src/web/find_in_page.dart` line 329; searched `slug`, `kebab`, `studly` | Dartvel exposes no string utility library |
| Fluent `Str::of()` chain | None | Missing | searched | |
| `trans`, `trans_choice`, `__` | `DVI18n.t`, `plural` | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` | |
| Markdown, inline markdown | None in core | Missing | searched | |
| Encrypt/decrypt strings, hash | `DVFieldCipher`, `DVPasswordHasher` | Partial | `packages/dartvel_core/lib/src/crypto/field_cipher.dart` | Field-level, not general |

### Task Scheduling

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Define schedules | `@DVBackendCron('* * * * *')` and `@DVClientCron`; `DVScheduler.register` | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart` l.1005-1028; `packages/dartvel_core/lib/src/scheduling/scheduler.dart`; `packages/dartvel_core/test/scheduler_test.dart` | Handlers only; no closure/invokable objects as such |
| Cron expressions and macros | Five-field cron plus `@hourly`, `@daily`, `@weekly`, `@monthly`, `@yearly`; day OR rule; invalid refused at registration | Covered | `packages/dartvel_core/lib/src/scheduling/cron.dart`; `packages/dartvel_core/test/cron_test.dart` | None |
| Fluent frequency helpers (`everyFiveMinutes`, `dailyAt`, weekdays, between) | None. Cron strings only | Missing | Searched | Small |
| Sub-minute tasks | None | Missing | `nextAfter` has minute resolution | Small |
| Scheduling Artisan commands, jobs, shell | Handler can dispatch a job or run `DV.Shell` by hand | Missing | No `command`, `job`, `exec` entries | Small |
| Timezones | Evaluated in the clock's zone; no per-task zone | Missing | `packages/dartvel_core/lib/src/scheduling/cron.dart` `nextAfter` | Small |
| Preventing overlaps | In-process guard: a running task is skipped (`running`) | Partial | `packages/dartvel_core/lib/src/scheduling/scheduler.dart` `_runIfDue`; test "an overrunning task does not overlap itself" | Not across processes except via the lease |
| Run on one server | `DVScheduleLease`: `DVCacheScheduleLease` and `DVDatabaseScheduleLease`, claimed per occurrence | Covered | `packages/dartvel_core/lib/src/scheduling/scheduler.dart` l.23-130; `packages/dartvel_core/test/schedule_lease_test.dart` | None |
| Catch up missed runs | `catchUp` with `maxCatchUp` bound | Covered | `packages/dartvel_core/test/scheduler_test.dart` | Beyond Laravel |
| Background tasks | Each task runs concurrently via `Future.wait` | Covered | `packages/dartvel_core/lib/src/scheduling/scheduler.dart` `tick` | None |
| Maintenance mode, pause, `evenWhenPaused` | None. `DVMiddlewares.maintenance` covers HTTP only | Missing | Searched | Small |
| Schedule groups | None | Missing | Searched | Small |
| Running the scheduler (cron entry, `schedule:run`, `schedule:work`) | `DARTVEL_ROLE=cron` process ticks on a timer; a plain process also ticks | Different by design | `packages/dartvel_core/lib/src/process/process_configuration.dart`; `packages/dartvel_cli/lib/src/generators/backend_generator.dart` l.3647, 4206; `packages/dartvel_cli/test/process_roles_backend_test.dart` | None |
| `schedule:list` | None found | Missing | Searched inspect and CLI commands; `nextRun` exists in API | Small |
| Task output, hooks (before, after, onSuccess, onFailure, ping URLs) | `onFailure` callback and recorded `DVScheduledFailure`; reported as server crash | Partial | `packages/dartvel_core/lib/src/scheduling/scheduler.dart` l.134-146, 360 | No before, after, success, output, or ping hooks |
| Scheduler events | None | Missing | Searched | Small |
| Preview environments | A preview runs only schedules it declared | Covered | `packages/dartvel_core/lib/src/scheduling/scheduler.dart`; `packages/dartvel_core/lib/src/preview/preview_outbound.dart` | Beyond Laravel |

## Security


### Authentication

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Guards and providers | `AuthProvider` interface plus `DVSessions` store; session or bearer token from the authentication stage | Partial | `packages/dartvel_core/lib/src/auth/auth.dart`, `packages/dartvel_core/lib/src/auth/session_authentication.dart` | One provider, no multi-guard config |
| Starter kits | Prebuilt `DV.Auth` pages (sign in, sign up, second factor, security, sessions, profile, delete, passkey, OAuth consent) and generated `/auth/*` endpoints | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` l.9506-9660; `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` l.73-113; `packages/dartvel_flutter/test/auth_forms_ux_test.dart` | None |
| Users table and provider | `DVDatabaseAuthProvider` (`dv_accounts`, unique lowercased email, PBKDF2); `LocalAuthProvider` (memory); LDAP and SAML providers | Covered | `packages/dartvel_core/lib/src/auth/database_auth_provider.dart`; `packages/dartvel_core/test/database_auth_provider_test.dart`; `packages/dartvel_core/lib/src/auth/ldap.dart`, `packages/dartvel_core/lib/src/auth/saml.dart` | No `remember_token` |
| API tokens (Sanctum) | `DVApiKeys` with scopes | Covered | `packages/dartvel_core/lib/src/auth/api_keys.dart`, `packages/dartvel_core/lib/src/auth/api_scopes.dart`; `packages/dartvel_core/test/api_keys_test.dart` | None |
| OAuth2 server (Passport) | `DVOAuthProvider` plus endpoints and consent page | Covered | `packages/dartvel_core/lib/src/auth/oauth_provider.dart`, `packages/dartvel_core/lib/src/auth/oauth_endpoints.dart`; `packages/dartvel_core/test/oauth_provider_test.dart` | None |
| Social login (Socialite) | OAuth2 client and `SignInWithProviderPage` | Covered | `packages/dartvel_core/lib/src/auth/oauth2.dart`; `packages/dartvel_core/test/oauth2_test.dart` | None |
| Retrieve the authenticated user | `DVSessionPrincipal.current` (server), `DV.Auth` user and `changes` stream (client) | Covered | `packages/dartvel_core/lib/src/auth/session_authentication.dart`; `packages/dartvel_core/test/session_of_request_test.dart`, `packages/dartvel_flutter/test/session_facade_test.dart` | None |
| Protect routes (`auth` middleware) | `DVMiddlewares.auth` on backend functions; `auth` page middleware redirects | Covered | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` l.99, 258; `packages/dartvel_core/lib/src/middleware/page_middleware_keys.dart` | No `guest` middleware |
| Redirect unauthenticated and authenticated users | `configurePageRoutes(signIn, signUp, forgotPassword)` | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart` l.9128; `account_page_routes_test.dart` | No "redirect signed-in users away from login" |
| Specify a guard on a route | None | Missing | Single provider | Follows multi-guard gap |
| Login throttling | `DVVelocityLimiter` through `DVCredentialGuard`, constant-time refusal floor | Covered | `packages/dartvel_core/lib/src/edge/credentials.dart`; `packages/dartvel_core/test/edge_credentials_test.dart` | None |
| `attempt` with session regeneration | Sign-in issues a fresh session token; sessions rotate on privilege change | Covered | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` `signIn`, `_issue`; `packages/dartvel_cli/test/session_sign_in_backend_test.dart` | None |
| Intended redirect | `from:` parameter on sign-in page | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` l.9506 | None |
| Extra credential conditions, `attemptWhen` | None. Provider-level only | Missing | Searched | Small |
| Remember me | Session idle (14 d) and absolute (30 d) timeouts, cookie lifetime set app-wide | Partial | `packages/dartvel_core/lib/src/auth/sessions.dart` l.531-560 | No per-login remember choice, no `viaRemember` |
| `login(user)`, `loginUsingId` | `DVSessions.create(userId)` issues a session for any id | Partial | `packages/dartvel_core/lib/src/auth/sessions.dart` | No one-line facade |
| `once` (stateless single request) | None | Missing | Searched | Small |
| HTTP Basic authentication of users | None for users; only OAuth client Basic | Missing | `packages/dartvel_core/lib/src/auth/oauth_endpoints.dart` l.588 | Small |
| Logout | `/auth/sign-out`, session revoked | Covered | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` | None |
| Log out other devices | `/auth/sessions/revoke-others`, `DVSessions.revokeOthers`, `SessionsPage` | Covered | `packages/dartvel_core/test/auth_sessions_test.dart` l.162; `packages/dartvel_cli/test/session_sign_in_backend_test.dart` | None |
| Password confirmation | Step-up by second factor: `@DVBackendFunction(mfa: DVMfa.recent(...))`, `DVStepUp` client retry | Different by design | `packages/dartvel_core/lib/src/auth/sessions.dart` l.214; `packages/dartvel_core/lib/src/auth/step_up.dart`; `packages/dartvel_core/test/step_up_test.dart` | No password re-confirm route or `password.confirm` middleware |
| Custom guards, `viaRequest` | `DVMiddlewareRuntime.authUserId` closure | Partial | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` l.85 | No guard registry |
| Custom user providers | Implement `AuthProvider`, `DVAccountProvider`, `DVPasswordProvider` | Covered | `packages/dartvel_core/lib/src/auth/auth.dart` l.58-112 | None |
| `Authenticatable` contract | `AuthUser` class (id, email, name, metadata) | Partial | `packages/dartvel_core/lib/src/auth/auth.dart` l.15 | Concrete class, not an interface |
| Automatic password rehashing | `needsRehash` exists but nothing calls it at sign-in | Missing | Only `packages/dartvel_core/test/auth_credentials_test.dart` l.86 uses it | Small |
| Auth events (Login, Failed, Lockout, Registered, Logout ...) | None. Client `changes` stream only | Missing | Searched auth code | Medium; no hook for audit or welcome mail |
| Two-factor (Fortify) | TOTP, recovery codes, passkeys (WebAuthn) | Covered | `packages/dartvel_core/lib/src/auth/second_factor.dart`, `packages/dartvel_core/lib/src/auth/webauthn.dart`; `packages/dartvel_core/test/auth_second_factor_test.dart`, `packages/dartvel_core/test/webauthn_test.dart` | Beyond Laravel core |

### Authorization

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Gates (closure abilities) | `DV.Auth.authorization.registerAction('Studio.access', check)` and `register<TUser,TResource>(action, check)` | Covered | `packages/dartvel_core/lib/dartvel.dart` `DVAuthAuthorization` ~l.4791; `packages/dartvel_core/test/policy_registration_test.dart` | Named `Resource.action` |
| `allows`, `check`, `forUser` | `can(user, action, resource)`, `canAction`; user is explicit | Covered | `packages/dartvel_core/lib/dartvel.dart` | None |
| `denies`, `any`, `none` | None | Missing | Searched | Small |
| `authorize` throwing | `authorize` throws `StateError`; `DVApiScopeRefused` for scope refusals | Partial | `packages/dartvel_core/lib/dartvel.dart` l.4987 | No typed 403 exception |
| Gate responses with messages, `inspect` | Boolean only | Missing | `DVPolicyCheck` returns bool | Small to medium |
| Custom denial status (`denyAsNotFound`) | `DVPolicyDecision`: allowed, unauthenticated (401), forbidden (403) | Partial | `packages/dartvel_core/lib/src/auth/backend_policy.dart` l.22 | No 404 option |
| `before` and `after` hooks | None | Missing | Searched | Small; needed for super-admin pattern |
| Inline `allowIf` and `denyIf` | None | Missing | Searched | Small |
| Policy classes | `@DVPolicy(Resource)` class; conventional methods `viewAny`, `view`, `create`, `update`, `delete`, `restore`, `forceDelete`, `export`, `impersonate` registered at build | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart` l.1109-1132; `packages/dartvel_cli/lib/src/generators/policy_classes.dart`; `packages/dartvel_cli/test/policy_class_generation_test.dart` | No `make:policy` generator |
| Policy registration and discovery | Build scans `@DVPolicy`; app `register` wins over declared; build refuses routes naming an unregistered policy | Covered | `packages/dartvel_core/test/policy_registration_test.dart` | None |
| Policy methods without a model, guest users | Nullable user parameter means guests are asked; non-nullable gets 401 | Covered | `packages/dartvel_core/test/session_policy_decision_test.dart`; `DVAuthAuthorization.requiresCaller` | None |
| Policy `before` filters | None | Missing | Searched | Small |
| `can` / `cannot` on the user model | `DV.Auth.authorization.can` | Different by design | `packages/dartvel_core/lib/dartvel.dart` | None |
| Via middleware (`can:update,post`) | `@DVBackendFunction(policy: 'Order.update')`; `@DVPage(policy: ...)`; scopes narrow policy | Covered | `packages/dartvel_core/lib/src/auth/backend_policy.dart`; `packages/dartvel_flutter/lib/src/routing/page_policy.dart`; `packages/dartvel_flutter/test/page_policy_test.dart` | Policy gets no route-bound model |
| Via templates (`@can`) | None found as a widget | Missing | Searched DVCan, DVAuthorized | Small |
| Extra context arguments | One resource only | Partial | `can<TUser,TResource>` | Small |
| Admin view of policies | `DVPolicyAdmin` | Covered | `packages/dartvel_flutter/lib/src/admin/policy_admin.dart`; `packages/dartvel_flutter/test/outbox_policy_admin_test.dart` | Beyond Laravel |
| Inertia sharing | Not needed | Not applicable | Same codebase for client and server | None |

### Email Verification

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `MustVerifyEmail` and `email_verified_at` | None. `AuthUser` and `dv_accounts` carry no verified flag | Missing | Searched verified across auth code | Large for a Laravel-style app |
| Send verification on registration | None | Missing | Sign-up sends no mail | Same |
| Verification notice and handler (signed link, `EmailVerificationRequest`) | Email-change flow: `POST /auth/account/email` mails a code to the new address; `POST /auth/account/email/verify` applies it and rotates the session | Partial | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` l.945-1100; `packages/dartvel_cli/test/account_management_backend_test.dart` | Code, not link; only for changing address; token store is memory-only |
| Resend | Repeat the change request, velocity-limited | Partial | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` | No dedicated route |
| `verified` middleware | None | Missing | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` keys | Small once the flag exists |
| Customize the verification mail | `DVEmailVerificationMail` builder, `sendEmailVerification` install argument | Covered | `packages/dartvel_core/lib/src/auth/account_mail.dart` | None |
| One-time code and magic-link primitives | `DVAuthTokens.issueOtp/redeemOtp`, `issueMagicLink/redeemMagicLink`; attempts capped, single use | Covered | `packages/dartvel_core/lib/src/auth/tokens.dart`; `packages/dartvel_core/test/auth_tokens_test.dart` | Only `DVMemoryAuthTokenStore` exists |
| Signed URLs (`signed` middleware) | None general. Only a content-preview signed link | Missing | `packages/dartvel_core/lib/src/content/content_workflow.dart` l.729 | Medium |
| Verified event | None | Missing | Searched | Small |

### Encryption

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `Crypt::encryptString` / `decryptString` | Server: `DVFieldCipher` AES-256-GCM, bound to model and field; device: `DVAppKeyCipher.encrypt/decrypt` | Partial | `packages/dartvel_core/lib/src/crypto/field_cipher.dart` l.183; `packages/dartvel_core/lib/src/crypto/app_key.dart` l.104 | No general-purpose facade; server cipher is tied to a model field |
| Authenticated encryption (MAC) | GCM tag; tampered or moved ciphertext raises | Covered | `packages/dartvel_core/test/field_cipher_test.dart` | None |
| `APP_KEY` and `key:generate` | `dartvel key generate/rotate/status` for the device key; server keys are a secret read by `DVFieldKeyring.parse` | Partial | `packages/dartvel_cli/lib/src/commands/key_command.dart`; `packages/dartvel_cli/test/key_command_test.dart` | Two key stores, no single app key |
| Graceful key rotation (`APP_PREVIOUS_KEYS`) | Keyring: newest first writes, every entry decrypts, id stored in the value; takes effect without restart | Covered | `packages/dartvel_core/lib/src/crypto/field_cipher.dart` l.48; `packages/dartvel_core/test/field_cipher_test.dart` | None |
| `DecryptException` | `DVFieldDecryptionFailure`; text carries no key or value | Covered | `packages/dartvel_core/lib/src/crypto/field_cipher.dart` l.129 | None |
| Encrypted model attributes | `@DVModel.sensitiveField(encrypted: true)` | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart` l.466; `packages/dartvel_cli/test/sensitive_field_encryption_test.dart` | None |
| Encrypted cookies and sessions | Opaque `dvs_` session tokens stored hashed | Different by design | `packages/dartvel_core/lib/src/auth/sessions.dart` l.531 | None |

### Hashing

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Bcrypt and Argon2 drivers | `DVPasswordHasher`: PBKDF2-HMAC-SHA256, 120,000 iterations, random salt | Partial | `packages/dartvel_core/lib/src/auth/password.dart` | No bcrypt, no Argon2, no driver choice |
| `Hash::make` with work factor | `hash(password)`; `iterations` constructor argument | Covered | `packages/dartvel_core/lib/src/auth/password.dart`; `packages/dartvel_core/test/auth_credentials_test.dart` | None |
| `Hash::check` | `verify`, constant time; malformed or foreign hash returns false | Covered | `packages/dartvel_core/lib/src/auth/password.dart`; `packages/dartvel_core/test/auth_credentials_test.dart` | None |
| `needsRehash` | `needsRehash` | Covered | `packages/dartvel_core/lib/src/auth/password.dart` l.85; `packages/dartvel_core/test/auth_credentials_test.dart` l.86 | Not used at sign-in (see Authentication) |
| Hash algorithm verification | Self-describing hash string; unknown algorithm fails verification | Different by design | `packages/dartvel_core/lib/src/auth/password.dart` | One algorithm only |
| `HASH_DRIVER` config, `config:publish hashing` | None. Iterations set in code | Missing | Searched | Small |
| Non-password secret hashing | `DVSecretHash` SHA-256 with constant-time compare | Covered | `packages/dartvel_core/lib/src/auth/secret_hash.dart` | Extra |

### Resetting Passwords

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Reset driver config (database or cache, expire, throttle) | None. `DVAuthTokens` has `lifetime`, `maxAttempts`, store interface | Missing | `packages/dartvel_core/lib/src/auth/tokens.dart`; only memory store | No reset config |
| `CanResetPassword`, `Notifiable` on the model | `DVPasswordProvider.changePassword(id, password)` | Partial | `packages/dartvel_core/lib/src/auth/auth.dart` l.109-112 | No broker |
| Trusted hosts | `dartvel.hosts` allowlist (exact and `*.` patterns); other hosts redirected | Partial | `packages/dartvel_core/lib/src/auth/session_scope.dart` l.58; `packages/dartvel_core/lib/src/web/host_routing.dart` | Not tied to reset links |
| Forgot-password request route (`sendResetLink`) | None. Sign-in form can link to the app's own reset page | Missing | Searched forgot, resetPassword across packages; only `dartvel.auth.forgotPassword` link (`packages/dartvel_cli/lib/src/generators/client_generator.dart` l.1926) | Large, expected on day one |
| Reset form and `Password::reset` (token, email, confirmed) | None | Missing | Same | Building blocks exist: `DVAuthTokens`, `DVOneTimeCode`, `DV.Auth.askForCode`, `changePassword` |
| Status translations (`passwords.php`) | None | Missing | Searched | Follows reset flow |
| `auth:clear-resets` | None | Missing | Searched | Follows reset flow |
| Reset link and email customization | Generic `DVEmailVerificationMail` pattern exists for verification only | Missing | `packages/dartvel_core/lib/src/auth/account_mail.dart` | Follows reset flow |
| Authenticated password change | `POST /auth/account/password`, velocity-limited, breach-check hook | Covered | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` l.1228; `packages/dartvel_cli/test/password_change_backend_test.dart` | Needs the current password |
| Breached password check | `DVBreachedPasswords` | Covered | `packages/dartvel_core/lib/src/edge/credentials.dart` l.163 | Beyond Laravel default |

## Database


### Database: Getting Started

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Supported DBs: MySQL, MariaDB, PostgreSQL, SQLite | SQLite, PostgreSQL, MySQL adapters (MariaDB via mysql adapter) | Covered | `packages/dartvel_core/lib/src/database/sqlite_adapter_ffi.dart`, `packages/dartvel_core/lib/src/database/postgres.dart`, `packages/dartvel_core/lib/src/database/mysql.dart`; tests `packages/dartvel_core/test/sqlite_adapter_test.dart`, `packages/dartvel_core/test/postgres_adapter_test.dart`, `packages/dartvel_core/test/mysql_adapter_test.dart` (live MySQL tests are skipped without a server) | MariaDB schema classification returns null (treated as blocking) |
| SQL Server | none | Missing | grep sqlserver/mssql/sqlsrv in core+cli: no hits | No adapter |
| MongoDB | none; `DVRecordAdapter` is designed for a document engine, only `DVMemoryRecordEngine` exists | Missing | `packages/dartvel_core/lib/src/database/records.dart`, `packages/dartvel_core/test/memory_record_engine_test.dart`; grep mongo finds comments only | No driver, no adapter |
| Config file with connections and default | env: `DATABASE_URL` (+ `DARTVEL_DATABASE`), `DV.Database.configure(adapter)` | Different by design | `packages/dartvel_core/lib/src/database/connection.dart`, `packages/dartvel_core/test/database_connection_test.dart` | One configured adapter, not a named-connections file |
| SQLite config, foreign keys on by default, file path | `SqliteDVDatabaseAdapter.file(path, walMode, foreignKeys, busyTimeoutMilliseconds)` | Covered | `packages/dartvel_core/lib/src/database/sqlite_adapter_ffi.dart`; test "enforces foreign keys by default", WAL, busy timeout | None |
| Config using URLs (`DB_URL`) | `DVDatabaseConnection.parse` of `postgres://`, `mysql://`, `mariadb://`, `sqlite://` with `sslmode` | Covered | `packages/dartvel_core/lib/src/database/connection.dart`, `packages/dartvel_core/test/database_connection_test.dart` | None |
| Read and write connections, sticky | none | Missing | grep replica/readOnly/sticky in database/: none | No read replica routing |
| PreventStaleDatabaseReads middleware, usingWritePdo, withoutAffectingStickiness | none | Missing | as the row above | Depends on read/write split |
| Pooled PostgreSQL (PgBouncer) with direct connection | none | Missing | no pooled/direct option in `packages/dartvel_core/lib/src/database/postgres.dart` | Single connection per adapter, no pool |
| Connection pool in general | one connection per adapter instance | Missing | `packages/dartvel_core/lib/src/database/postgres.dart` `_connection`, `packages/dartvel_core/lib/src/database/mysql.dart` | No pool |
| TLS to database | `DVSslMode` (disable/prefer/require/verify-ca/verify-full) | Covered | `packages/dartvel_core/lib/src/database/postgres_tls.dart`, `packages/dartvel_core/lib/src/database/mysql_tls.dart`, `packages/dartvel_core/test/postgres_tls_test.dart`, `packages/dartvel_core/test/mysql_tls_test.dart` | None |
| `DB::select` with bindings | `DV.Database.query(sql, params)` | Covered | `packages/dartvel_core/lib/src/database/adapter.dart` `DVDatabase.query`; adapter tests | Rows are `Map<String,Object?>`, not objects |
| `DB::insert/update/delete/statement` | `DV.Database.execute` (returns affected rows) | Covered | `packages/dartvel_core/lib/src/database/adapter.dart`; sqlite/pg tests | One method for all |
| `DB::scalar` | none | Missing | grep: none | Use `query` and read first cell |
| `selectResultSets` (multi result sets) | none | Missing | none | Stored procedures not supported |
| Named bindings (`:id`) | none, positional `?` only | Missing | adapters bind lists only | |
| `DB::unprepared` | `execute` with no params | Different by design | `execute` is always parameter-capable | No separate unprepared path |
| Multiple connections (`DB::connection('x')`) | one configured adapter; per-tenant adapters via `configureTenantDatabases` | Partial | `packages/dartvel_core/lib/src/database/adapter.dart` `configureTenantDatabases`, `packages/dartvel_core/test/tenant_isolation_test.dart`; `DVDatabaseConnection.open()` lets code make its own adapter | No named connection registry on `DV.Database` |
| `getPdo` raw handle | `DV.Database.adapter` | Covered | `packages/dartvel_core/lib/src/database/adapter.dart` | |
| Vitess `olap` / `isVitess` | none | Missing | none | Niche |
| Query events (`DB::listen`) | OpenTelemetry spans and `db.client.operation.duration` metric per statement (sanitized SQL, no values) | Partial | `packages/dartvel_core/lib/src/observability/database_telemetry.dart`; spans only recorded inside a trace or with semantic metrics on | No in-process `listen(callback)` with bindings and time; no `toRawSql` |
| `whenQueryingForLongerThan` cumulative time monitor | none | Missing | none | |
| `DB::transaction(closure, attempts)` | `DV.transaction` (compensation-based, nested joins, `afterCommit`) | Different by design | `packages/dartvel_core/lib/src/transaction/transaction.dart`, `packages/dartvel_core/test/transaction_test.dart` | Not a SQL transaction: no atomic rollback of writes, no isolation, no deadlock retry `attempts` |
| `beginTransaction/commit/rollBack` | none | Missing | grep BEGIN/COMMIT/SAVEPOINT: none | Biggest data-layer gap |
| `artisan db` CLI shell | none | Missing | `packages/dartvel_cli/lib/src/commands/db_command.dart` has migrate, push, pull, seed only | |
| `db:show`, `db:table`, `Schema::getTables/getColumns/getIndexes/getForeignKeys` | none (SQLite `PRAGMA table_info` used internally) | Missing | `packages/dartvel_core/lib/src/schema/generated_schema.dart` `_sqliteColumns` only | No schema introspection API or command |
| `db:monitor` / DatabaseBusy event | none | Missing | none | |

### Database: Query Builder

Everything below needs hand-written SQL through `DV.Database.query` unless a row says otherwise. `DVRecordAdapter` covers the small subset named in each row.
| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Fluent builder `DB::table()` | `DVRecordAdapter.find/count/update/delete` over a collection name | Partial | `packages/dartvel_core/lib/src/database/records.dart`, `packages/dartvel_core/test/records_test.dart` | Not fluent, no joins, grouping, aggregates other than count |
| Typed model query (`Model::where(...)`) | none | Missing | `docs/proposals/2026-09-model-queries.md` ("not built"); generator emits no where | Whole surface |
| get / first / find / pluck / value | `find(...)` returns maps; model `all()` and `find(key)` | Partial | `packages/dartvel_core/lib/src/database/records.dart`, `packages/dartvel_cli/lib/src/generators/model_generator.dart` | No first, value, pluck, `findOrFail` |
| Chunking (`chunk`, `chunkById`) | none for reads; CSV import has resumable chunks | Missing | `packages/dartvel_core/lib/src/data/import_chunking.dart` is import only | |
| Lazy streaming (`lazy`, `cursor`) | none | Missing | | `all()` loads everything |
| Aggregates (count, max, min, avg, sum) | `count` only | Partial | `DVRecordAdapter.count` | rest via raw SQL |
| exists / doesntExist | none | Missing | | |
| select / distinct / addSelect | `fields:` projection in `find` | Partial | `packages/dartvel_core/lib/src/database/records.dart` | No distinct, aliases |
| Raw expressions (selectRaw, whereRaw...) | any SQL string | Different by design | `DVDatabase.query` | No builder to be raw inside |
| Joins (inner, left, right, cross, subquery, lateral) | none | Missing | `DVMemoryRecordEngine` explicitly rejects joins | Raw SQL only |
| Unions | none | Missing | | |
| Basic where (`=`, `<>`, `<`, `>`, like) | `DVFilter.compare` with six operators | Partial | `packages/dartvel_core/lib/src/database/records.dart` | No `LIKE`, no `in`, no `between`, no `not` (proposal says so) |
| orWhere / logical grouping | `DVFilter.any`/`all` nesting | Covered | `packages/dartvel_core/lib/src/database/records.dart`, `packages/dartvel_core/test/records_test.dart` | |
| whereNot, whereAny/All/None | none | Missing | | |
| whereNull / whereNotNull | `DVFilter.isNull/isNotNull` | Covered | `packages/dartvel_core/lib/src/database/records.dart` | |
| whereIn / whereBetween / whereDate / whereColumn | none | Missing | | |
| JSON where clauses | none | Missing | | Structured fields are stored as JSON text, not queryable |
| whereExists / subquery where | none | Missing | | |
| Full-text where | `Model.search` via search providers (SQLite FTS, Postgres, Meilisearch-style) | Different by design | `search/`, `packages/dartvel_core/test/sqlite_search_test.dart`, `packages/dartvel_core/test/postgres_search_test.dart` | Not a query clause |
| Vector similarity where | `Model.semanticSearch` | Different by design | `packages/dartvel_cli/test/model_semantic_generation_test.dart` | Not a query clause |
| orderBy / latest / oldest | `orderBy: [DVSort]` | Partial | `packages/dartvel_core/lib/src/database/records.dart` | no inRandomOrder, reorder |
| groupBy / having | none | Missing | | |
| limit / offset (take / skip) | `limit`, `offset` in `find` | Covered | `packages/dartvel_core/lib/src/database/records.dart` | |
| Conditional clauses (`when`) | none | Missing | | Dart `if` in builder code would do it once a builder exists |
| Insert, insertOrIgnore, insertGetId | `DVRecordAdapter.insert`; model `save` | Partial | `packages/dartvel_core/lib/src/database/records.dart`, `DVRecordTable.write` | No bulk insert, no auto-increment id |
| Upsert / updateOrInsert | `save` writes at version read, creates when absent | Different by design | `packages/dartvel_core/lib/src/data/record_history.dart` `write`, `packages/dartvel_core/test/record_history_test.dart` | No batch `upsert(values, uniqueBy, update)` |
| update, mass update | `DVRecordAdapter.update(changes, where)` | Covered | `packages/dartvel_core/lib/src/database/records.dart` | |
| Update JSON columns | none | Missing | | |
| increment / decrement | cache counters only (`DV.Cache` `increment`) | Missing | `packages/dartvel_core/lib/src/cache/adapters.dart` | not for table columns |
| delete / truncate | `DVRecordAdapter.delete(where)`; model `destroy` | Partial | `packages/dartvel_core/lib/src/database/records.dart` | no truncate |
| Pessimistic locking (`sharedLock`, `lockForUpdate`) | optimistic versioning on every model write (`_dv_version`, `DVConflictError`) | Different by design | `packages/dartvel_core/lib/src/data/record_history.dart`, `packages/dartvel_cli/test/model_record_versions_test.dart` | No row locks |
| Reusable query components / pipes | none | Missing | | |
| Debugging (`dd`, `toSql`, `dump`) | none | Missing | | |
| Tenant scoping of queries | `DVRecordScope` on tenant-scoped models; raw SQL naming a scoped table without `dv_tenant` is refused | Covered | `packages/dartvel_core/lib/src/database/adapter.dart` `_refuseUnscoped`, `packages/dartvel_core/test/raw_query_scoping_test.dart`, `packages/dartvel_core/test/tenant_isolation_test.dart` | Beyond Laravel core |

### Database: Pagination

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `paginate(n)` on query builder / model | none for database reads | Missing | grep paginate/perPage in `packages/*/lib`: only search results | |
| `simplePaginate` | none | Missing | | |
| `cursorPaginate` | none | Missing | | |
| Paginator classes (`LengthAwarePaginator`, items, total, currentPage, lastPage, hasMorePages, url...) | `DVSearchResultPage` has `items`, `total`, `page`, `perPage` for search only | Partial | `packages/dartvel_core/lib/dartvel.dart` ~605; `packages/dartvel_core/test/dartvel_core_test.dart` "paginates typed models" | No generic paginator, no URLs |
| Page from `?page=` request value | none | Missing | | |
| Multiple paginators per page (`pageName`) | none | Missing | | |
| Manual paginator over an in-memory list | none | Missing | | |
| `withPath`, `appends`, `withQueryString`, `fragment` | none | Missing | | |
| `links()` view, Tailwind/Bootstrap views, `onEachSide` | none; UI is Flutter. No pagination widget | Missing | grep Pagination in `dartvel_flutter/lib`: none | Virtualized lists (`DVLazyListView`, `packages/dartvel_flutter/lib/src/lists/lazy_lists.dart`) are render-time laziness, not data paging |
| Paginator to JSON (`total`, `per_page`, `data`...) | none | Missing | | |
| Paginated GraphQL / API lists | generated GraphQL list resolver returns `Model.all()` unpaged | Missing | `packages/dartvel_cli/lib/src/generators/model_generator.dart` ~2670 | Edge pricing knows page-size args (`packages/dartvel_core/lib/src/graphql/limits.dart`) but models offer none |
| `through` / map items | Dart `items.map` on a list | Not applicable | | |

### Database: Migrations

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Generate migration (`make:migration`) | none; schema is derived from `@DVModel` classes (`dartvel generate model` scaffolds the model) | Different by design | `packages/dartvel_cli/lib/src/commands/generate_command.dart`, `packages/dartvel_cli/lib/src/commands/db_command.dart` `discoverLocalSchema` | No migration files |
| Migration class with `up` / `down` | none | Missing | | Hand-written data migrations not possible except seeds or raw SQL |
| Squash migrations / schema dump | none | Missing | | Not needed in declarative mode |
| Run migrations (`migrate`) | `dartvel db migrate`; web-server binary applies the same schema at start | Covered | `packages/dartvel_core/lib/src/schema/generated_schema.dart` `dvApplyGeneratedSchema`, `packages/dartvel_cli/test/db_migrate_applies_test.dart`, `packages/dartvel_core/test/generated_schema_test.dart` | Declarative only |
| Pretend / dry run (`--pretend`) | `--plan`, `--dry-run`, `--against snapshot` (classifies each change instant/online/blocking) | Covered | `packages/dartvel_cli/lib/src/commands/db_command.dart`, `packages/dartvel_core/lib/src/schema/schema_planner.dart`, `packages/dartvel_cli/test/db_migrate_plan_test.dart` | Beyond Laravel |
| Migration status (`migrate:status`) | none | Missing | | No migrations table |
| Isolated execution (`--isolated`) | none | Missing | | |
| `--force` in production | `--production` gate: a blocking change is refused without `--allow-blocking "reason"` (logged) | Covered | `packages/dartvel_core/lib/src/schema/schema_planner.dart` `DVSchemaDeployGate`, `packages/dartvel_cli/test/db_migrate_plan_test.dart` | Beyond Laravel |
| Rollback / reset / refresh / fresh (`migrate:rollback`...) | none | Missing | | Owner rule: roll forward. Expand/contract phases give a safe-rollback model instead |
| Zero-downtime schema change (not in Laravel) | expand/contract phases, throttled backfill, deploy gate | Covered | `packages/dartvel_core/lib/src/schema/expand_contract.dart`, `backfill.dart`, `packages/dartvel_core/test/schema_expand_contract_test.dart`, `packages/dartvel_core/test/schema_backfill_test.dart` | Beyond Laravel |
| `Schema::create` table | `CREATE TABLE IF NOT EXISTS` generated from model | Different by design | `packages/dartvel_cli/lib/src/generators/model_generator.dart` `createTableSql` | No schema builder DSL |
| `Schema::table` update | add missing columns (SQLite, PostgreSQL; MySQL create-only) | Partial | `packages/dartvel_core/lib/src/schema/generated_schema.dart` doc: MySQL "nothing added" | MySQL never alters existing tables |
| Rename / drop table | none | Missing | | |
| `hasTable` / `hasColumn` | none public (internal PRAGMA) | Missing | | |
| Table options (engine, charset, temporary, comment) | none | Missing | | |
| Column types (string, integer, decimal, json, uuid, timestamp, etc., ~60 types) | every model field is nullable `TEXT`; version column `INTEGER` | Partial | `packages/dartvel_cli/lib/src/generators/record_columns.dart`, `packages/dartvel_cli/lib/src/generators/model_generator.dart` ~2183; read coercion ~1300 | No typed columns: no decimal, no date types, DB cannot sort numbers numerically. `DVRecordTable(types:)` exists but generator does not pass it |
| Auto-increment `id()`, `foreignId`, `uuid`, `ulid` | string key supplied by app | Missing | grep uuid/ulid in generators: none | |
| `timestamps()`, `softDeletes()`, `rememberToken()` | `_dv_deleted_at` for soft delete; no created/updated columns | Partial | `packages/dartvel_cli/lib/src/generators/record_columns.dart` | timestamps absent |
| Column modifiers: nullable, default | nullable from Dart type; `default` from field initializer | Covered | `packages/dartvel_cli/lib/src/generators/model_field_defaults.dart`, `packages/dartvel_cli/test/model_field_defaults_test.dart` | Other modifiers (comment, unsigned, after, generated, invisible) missing |
| Modify column (`change`) | none; planner models `DVChangeColumnType`, `DVAddNotNull` but only to classify, not apply | Partial | `packages/dartvel_core/lib/src/schema/schema_change.dart`; `packages/dartvel_cli/test/db_migrate_plan_test.dart` "a column the model no longer has is not dropped" | Never alters or drops |
| Rename / drop column | classified by planner (`DVRenameColumn`, `DVDropColumn`); applied only via expand/contract | Partial | `packages/dartvel_core/lib/src/schema/schema_change.dart`, `packages/dartvel_core/lib/src/schema/expand_contract.dart` | No simple command |
| Indexes: index, unique, primary, fulltext, spatial | `@DVModel(indexes: [DVIndex(...)])`, `uniqueField()`; `DVRecordShape.indexes` for framework collections | Partial | `packages/dartvel_core/lib/src/annotations/model_access.dart`; `packages/dartvel_core/lib/src/database/records.dart` `ensure`. Generator emits no CREATE INDEX for model tables (searched generator, schema/) | Declared indexes feed Studio and app-level unique check; model migration does not create them |
| Rename / drop index | none | Missing | | |
| Foreign key constraints (`constrained`, onDelete) | none; Studio `relation:` checks the key exists at write time | Missing | grep REFERENCES/FOREIGN KEY: none; `packages/dartvel_core/lib/src/admin/studio_api.dart` `_checkRelation` | Referential integrity not in DB |
| Toggle FK constraints | SQLite `PRAGMA foreign_keys` flag on adapter | Partial | `packages/dartvel_core/lib/src/database/sqlite_adapter_ffi.dart` | |
| Migration events | none | Missing | | |
| Multi-tenant migration (not in Laravel) | `--tenant` / `--orphan-existing-rows` when adding tenant column | Covered | `packages/dartvel_cli/test/db_migrate_applies_test.dart` | Beyond Laravel |

### Database: Seeding

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Seeder classes with `run()` | plain Dart seed files, run with `dart run` | Different by design | `packages/dartvel_cli/lib/src/commands/db_command.dart` `DbSeedSubcommand`, `discoverSeedFiles` (`lib/database/seed.dart`, `seeds.dart`, `lib/seeds/*.dart`, `tool/seed.dart`) | No seeder base class |
| `make:seeder` | none | Missing | | |
| `db:seed` | `dartvel db seed` | Covered | `packages/dartvel_cli/test/db_command_test.dart` "seed reports missing seed files", "seed discovery finds supported locations" | Test checks discovery and the error; no test runs a real seed |
| `--class` to run one seeder | none | Missing | | Runs every discovered file |
| `$this->call([...])` ordering | file order from discovery | Partial | `discoverSeedFiles` | no explicit ordering API |
| Seeding via model factories | `<Model>Factory().create()` builds in-memory models; save separately | Partial | `packages/dartvel_cli/test/model_factory_generation_test.dart` | Factory does not persist; no `count().hasPosts()` |
| `WithoutModelEvents` | none; no model events to mute | Not applicable | | |
| `migrate:fresh --seed` | none | Missing | | |
| `--force` production prompt | none | Missing | | |
| Mass assignment disabled during seeding | n/a, models are constructor-built | Not applicable | | |

### Redis

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Redis client (PhpRedis / Predis) | `DVRedisClient` (RESP2, pure Dart) | Covered | `packages/dartvel_core/lib/src/cache/redis.dart`; `packages/dartvel_core/test/redis_cache_test.dart` | Minimal client, "not a general Redis library" per its doc |
| Redis config in `config/database.php`, URL | `DVRedisCacheAdapter.connect('redis://user:pass@host:port/db')` | Partial | `packages/dartvel_core/lib/src/cache/redis.dart`; `packages/dartvel_core/test/redis_cache_test.dart` "connect(url)" | URL only; no config object |
| Key prefix | `keyPrefix` (default `dartvel:`) | Covered | `packages/dartvel_core/lib/src/cache/redis.dart`; test "remove and clear touch only this application's keys" | |
| TLS (`rediss://`, scheme tls) | refused with an error | Missing | `packages/dartvel_core/lib/src/cache/redis.dart` "has no TLS" | |
| Clusters, client-side sharding | none | Missing | | |
| Retry / backoff, command retries | none | Missing | | |
| Unix socket | none | Missing | `packages/dartvel_core/lib/src/cache/redis_socket_io.dart` host/port only | |
| Serializer / compression options | values are JSON-wrapped | Different by design | `packages/dartvel_core/lib/src/cache/redis.dart` | |
| Run any command (`Redis::get`, `command()`) | `client.command(['GET', key])` | Covered | `packages/dartvel_core/lib/src/cache/redis.dart` `command` (exported via `packages/dartvel_core/lib/dartvel.dart`) | No named methods |
| Multiple connections (`Redis::connection('x')`) | construct several clients | Partial | | no registry |
| Transactions (MULTI/EXEC) | none | Missing | | Only raw `command(['MULTI'])`, untested |
| Lua `eval` | raw `command` only | Partial | | untested |
| Pipelining | none; commands are sent one by one | Missing | | |
| Pub/Sub `publish`, `subscribe`, `psubscribe` | none; `DVModelSyncTransport` is an interface with no Redis implementation | Missing | `packages/dartvel_core/lib/src/sync/model_sync.dart` ("Redis pub/sub" appears only in a comment) | |
| Redis as cache driver | `DVRedisCacheAdapter` with TTL, atomic `writeIfAbsent`, counters | Covered | `packages/dartvel_core/test/redis_cache_test.dart` (11 tests, run against a real Redis on localhost, skipped when none is reachable) | |
| Redis as queue driver | `DVRedisQueueAdapter` | Covered | `packages/dartvel_core/lib/src/queues/redis_queue.dart`, `packages/dartvel_core/test/redis_queue_test.dart` | |
| Redis as session / lock store | scheduler lease on a CAS cache (`DVDatabaseScheduleLease`; Redis-capable by doc) | Partial | `packages/dartvel_core/lib/src/scheduling/scheduler.dart` | |

### MongoDB

Laravel's own page only points to the first-party `mongodb/laravel-mongodb` package; its rows are the features it lists.
| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| MongoDB connection (`dsn`, database) | none | Missing | grep mongo in `packages/*/lib`: comments in `packages/dartvel_core/lib/src/database/records.dart` only | No driver |
| Eloquent models in MongoDB collections | storage-neutral record contract (`DVRecordAdapter`) designed for it | Missing | `packages/dartvel_core/lib/src/database/records.dart`, `packages/dartvel_core/test/memory_record_engine_test.dart` (in-memory stand-in) | Generated models do not go through `DVRecordAdapter` yet (proposal step 3 not done) |
| Embedded relationships | nested `@DVModel` field types stored as JSON text | Partial | `packages/dartvel_cli/test/model_structured_fields_test.dart`, `packages/dartvel_cli/test/model_wire_shapes_test.dart` | works on SQL, not a document store |
| Query builder, raw queries, aggregation pipelines | none | Missing | | |
| Vector search (`vectorSearch`) | `Model.semanticSearch` with pluggable vector store | Different by design | `packages/dartvel_cli/test/model_semantic_generation_test.dart` | Not MongoDB-backed |
| Mongo cache driver / queue driver / GridFS / Scout engine | other drivers exist (DB, Redis, Memcached cache; Redis, SQS, AMQP, Kafka, Pub/Sub queues) | Different by design | `cache/`, `queues/` | None for Mongo |

## Eloquent


### Eloquent: Getting Started

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Model class per table | `@DVModel` annotated Dart class, generator adds persistence | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_cli/lib/src/generators/model_generator.dart`, `packages/dartvel_cli/test/model_compiles_test.dart` | |
| Generate model (`make:model`) | `dartvel generate model` | Covered | `packages/dartvel_cli/lib/src/commands/generate_command.dart` | |
| Table names convention | table name derived from class name; `dvTenantTable`; module prefix | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart` `tableName`; `packages/dartvel_cli/test/model_name_collision_test.dart` | no custom `table` argument found |
| Primary keys | a `String` key field chosen by generator (`id` or first String) | Partial | `packages/dartvel_cli/test/model_key_field_test.dart` | No auto-increment, no composite keys, no custom key name option |
| UUID / ULID keys | none (app supplies string) | Missing | | |
| Timestamps (`created_at`, `updated_at`) | none automatic; `DVHistory` log carries `occurred_at` | Missing | grep: only a label helper | |
| Database connections per model | module-scoped database, tenant database strategies | Partial | `packages/dartvel_cli/lib/src/generators/model_generator.dart` `_dvModule.database`; `packages/dartvel_core/lib/src/tenancy/tenants.dart` | no `connection` option |
| Default attribute values | Dart field initializer becomes column DEFAULT and read fallback | Covered | `packages/dartvel_cli/test/model_field_defaults_test.dart` | |
| Refresh after write | `find` again; save returns the stored model | Different by design | `packages/dartvel_cli/lib/src/generators/model_generator.dart` `save` | |
| Strictness (prevent lazy loading, silently discarding attributes) | Dart types, build-time generator errors | Different by design | | |
| Retrieve all / find | `Model.all()`, `Model.find(key)` | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart` ~1424; `packages/dartvel_cli/test/model_record_versions_test.dart` | |
| Building queries on a model (`where`, `orderBy`...) | none | Missing | see query-builder section | |
| Refresh / fresh a model | none (re-`find`) | Missing | | |
| Chunk, lazy collections, cursors | none | Missing | | |
| Subquery selects / ordering | none | Missing | | |
| firstOrFail / findOrFail / not found exception | `find` returns null | Different by design | | |
| firstOrCreate / updateOrCreate | none | Missing | | |
| Aggregates (count, sum, max) | none on models | Missing | | |
| Insert (`create`, `save`) | `Model.save(model)` / `model.save()` | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart`; `packages/dartvel_cli/test/model_record_versions_test.dart` | |
| Update, dirty / `isDirty` / `wasChanged` | `copyWith(...).save()`; version-checked; history diff of changed fields | Different by design | `packages/dartvel_core/test/record_history_test.dart` | no dirty tracking API |
| Optimistic concurrency (not in Laravel) | conflict detection with `DVConflictError`, `DVConflict` strategies | Covered | `packages/dartvel_core/lib/src/data/record_history.dart`; `packages/dartvel_cli/test/model_record_versions_test.dart` | Beyond Laravel |
| Mass assignment (`fillable`, `guarded`) | n/a, constructor-built immutable models; write fields limited by Studio access spec | Not applicable | | |
| Upserts (`upsert`) | `save` creates or updates by key; no batch upsert | Different by design | | |
| Delete model / by key / by query | `Model.destroy(model)`, `model.destroy()` | Partial | `packages/dartvel_cli/lib/src/generators/model_generator.dart` | no `destroy(id)` or delete by query on models |
| Soft deletes | `@DVModel(softDelete: true)`; queries skip marked rows | Covered | `packages/dartvel_core/lib/src/data/record_history.dart`, `packages/dartvel_core/test/record_history_test.dart`, `packages/dartvel_cli/test/model_record_versions_test.dart` | |
| Restore | `Model.restore(key)`, refused if a unique field now collides | Covered | `packages/dartvel_core/lib/src/data/record_history.dart` ~680 | |
| `withTrashed`; `onlyTrashed`; `forceDelete` | `Model.withDeleted` (all, find); no only-deleted, no permanent delete | Partial | `packages/dartvel_cli/lib/src/generators/model_generator.dart` ~1549 | `onlyTrashed`, `forceDelete` missing |
| Pruning models (`Prunable`, `model:prune`) | `retain: DVRetention.days(n)` + retention sweep (delete or anonymize) | Partial | `packages/dartvel_core/lib/src/privacy/privacy.dart` `DVRetentionSweep`; `packages/dartvel_core/test/privacy_test.dart` | Time-based only, no custom prune query |
| Replicate | `copyWith` | Different by design | | no id reset helper |
| Global scopes | tenant scope and soft-delete filter built in; no user-defined | Partial | `DVRecordScope`; `packages/dartvel_cli/test/tenant_scoped_model_test.dart` | custom global scopes missing |
| Local scopes | none | Missing | | |
| Pending attributes, after-query callbacks | none | Missing | | |
| Compare models (`is`, `isNot`) | Dart `==` on constructor fields not generated; compare keys | Missing | grep operator == in generator: none | |
| Model events (creating, saving, updated...) | `Model.changes` / `watch` post-write stream (created/updated/deleted/restored) | Partial | `packages/dartvel_core/lib/src/sync/model_sync.dart`, `packages/dartvel_core/test/model_sync_test.dart` | No before-save hooks, no cancel |
| Closures as events, `dispatchesEvents` | stream listeners | Different by design | | |
| Observers | none | Missing | | |
| Observers and DB transactions (`afterCommit`) | `DVContext.afterCommit` inside `DV.transaction` | Partial | `packages/dartvel_core/lib/src/transaction/transaction.dart` | not tied to model events |
| Muting events / saveQuietly | none | Missing | | |
| Row-level history and audit (not in Laravel) | `DVHistory`, `history()`, `revert()`, change capture | Covered | `packages/dartvel_core/test/record_history_test.dart`, `packages/dartvel_cli/test/model_capture_generation_test.dart` | Beyond Laravel |

### Eloquent: Relationships

Searched: grep belongsTo|hasMany|hasOne|manyToMany|morph|FOREIGN KEY|REFERENCES across `packages/*/lib`; no relationship API for code models. `docs/spec-gaps.md` row for Documentation Generation also says "model relations are inferred from field types naming another model rather than declared relations".
| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| One to one / has one | none | Missing | | |
| One to many / has many | none | Missing | | |
| Belongs to (inverse), default models | Studio-designed models: a field with `relation: 'User'` is checked to point at a real record on write | Partial | `packages/dartvel_core/lib/src/admin/studio_api.dart` `_checkRelation`; `packages/dartvel_core/test/studio_api_test.dart` ("bad_relation") | Studio data API only; code `@DVModel` has no relation declaration; no accessor, no join |
| Has one of many | none | Missing | | |
| Has one / many through | none | Missing | | |
| Scoped relationships | none | Missing | | |
| Many to many, pivot table, pivot columns | none | Missing | | |
| Custom pivot models | none | Missing | | |
| Polymorphic (one/many/many-to-many) | none | Missing | | |
| Dynamic relationships | none | Missing | | |
| Querying relations (`has`, `whereHas`, `doesntHave`) | none | Missing | | |
| Aggregating related (`withCount`, `withSum`) | none | Missing | | |
| Eager loading (`with`), nested, constrained | none | Missing | | |
| Lazy eager loading (`load`) | none | Missing | | |
| Automatic eager loading, prevent lazy loading | none | Missing | | |
| Save / create related, `associate`, `attach`, `sync`, `toggle` | none | Missing | | |
| Touching parent timestamps | none | Missing | | |
| Embedded nested data models | a field typed as another `@DVModel`, or `List<Model>`, stored as JSON text and rebuilt on read | Different by design | `packages/dartvel_cli/test/model_structured_fields_test.dart`, `packages/dartvel_cli/test/model_wire_shapes_test.dart` ("a list of models leaves as JSON maps") | Embedding, not joining; the nested value cannot be queried or shared |
| Foreign keys in the database | none | Missing | | |

### Eloquent: Collections

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Collection returned for multi-row results with map/filter/reduce | `Future<List<Model>>`; Dart `Iterable` methods | Different by design | `packages/dartvel_cli/lib/src/generators/model_generator.dart` `all()` | No Laravel `Collection` fluent API (groupBy, pluck, sum...) beyond Dart's |
| `contains`, `find`, `findOrFail`, `diff`, `intersect`, `except`, `only`, `unique`, `modelKeys` | Dart `any`, `firstWhere`, `toSet`; no model-aware equality | Different by design | | no key-aware set operations |
| `load`, `loadMissing` | none | Missing | | needs relations |
| `fresh` | none | Missing | | |
| `makeVisible`, `makeHidden`, `mergeVisible/Hidden`, `setVisible/Hidden` | hidden set is static (`@DVModel.sensitiveField`); `toJson` vs `toPublicJson` | Missing | `packages/dartvel_cli/lib/src/generators/model_generator.dart` ~2045 | per-instance visibility changes |
| `append`, `setAppends`, `withoutAppends` | Dart getters; not in JSON | Different by design | | |
| `partition` | Dart `where` twice | Not applicable | | |
| `toQuery` | none | Missing | | |
| Custom collections (`CollectedBy`, `newCollection`) | none | Not applicable | | Dart lists are plain |

### Eloquent: Mutators and Casting

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Accessors | Dart getters on the model class | Different by design | | |
| Mutators (set transforms) | constructor / `copyWith` logic; field `@DVModel.validate(...)` rules checked on save | Partial | `packages/dartvel_cli/lib/src/generators/model_rules.dart`, `packages/dartvel_core/test/model_annotations_test.dart` | no setter hook that transforms on write |
| Accessor caching, value objects from several columns | none | Not applicable | | Dart classes |
| Casts: boolean, integer, float, string | typed Dart fields, coerced on read from TEXT | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart` ~1300; `packages/dartvel_cli/test/model_json_round_trip_test.dart` | |
| `array` / `json` / `object` / `collection` | `List`, `Map`, nested model fields stored as JSON text | Covered | `packages/dartvel_cli/test/model_structured_fields_test.dart`, `packages/dartvel_cli/test/model_wire_shapes_test.dart` | |
| `AsArrayObject` mutable offsets | Dart collections are mutable by default | Not applicable | | |
| Date / datetime casts, format | `DateTime`, ISO string on JSON | Covered | `packages/dartvel_cli/test/model_json_round_trip_test.dart` | no per-field format or immutable variant |
| `timestamp`, `decimal:n` | `double`/`int`; no decimal type | Missing | | no decimal casting or money type in models |
| Enum casting, arrays of enums | Dart enum fields stored by name; list of enums | Covered | `packages/dartvel_cli/test/model_wire_shapes_test.dart` ("an enum field leaves as its name", "a stored list of enums") | |
| Encrypted cast | `@DVModel.sensitiveField(encrypted: true)`, AES-256-GCM, keyring with key ids and rotation | Covered | `packages/dartvel_core/lib/src/crypto/field_cipher.dart`, `packages/dartvel_core/test/field_cipher_test.dart`, `packages/dartvel_cli/test/sensitive_field_encryption_test.dart` | Strings only; cannot index or query |
| Key rotation of encrypted values | `DVFieldKeyring` with retired keys | Covered | `packages/dartvel_core/test/field_cipher_test.dart` ("a retired key names itself") | |
| `hashed` cast | none on models; passwords hashed in auth layer | Missing | grep: no hashed cast | |
| Stringable / Uri / Vector / Binary casts | none | Missing | | |
| Query-time casting (`withCasts`) | none | Missing | | |
| Custom casts (`CastsAttributes`), value objects, inbound, parameters, comparing, Castable | none; custom types limited to the types the generator knows | Missing | | |
| `mergeCasts` runtime casts | none | Not applicable | | |

### Eloquent: API Resources

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `JsonResource` transform layer | `toPublicJson()`, typed generated GraphQL object types, typed backend-function return values | Different by design | `packages/dartvel_cli/lib/src/generators/model_generator.dart`, `packages/dartvel_cli/test/sensitive_model_generation_test.dart`, `packages/dartvel_cli/test/model_wire_shapes_test.dart` | No per-endpoint custom transformer class |
| `make:resource` | none | Missing | | |
| Resource collections, `toResource`, `UseResource` | none | Missing | | |
| Preserve keys, `Collects` | none | Missing | | |
| Data wrapping (`data`), `withoutWrapping` | none | Missing | | |
| Pagination meta/links in response | none (see Pagination) | Missing | | |
| Conditional attributes (`when`, `mergeWhen`, `whenHas`, `whenNotNull`) | sensitive-field exclusion decided by policy (`viewSensitive`) | Partial | `packages/dartvel_cli/test/sensitive_model_generation_test.dart`, `packages/dartvel_core/test/graphql_model_policy_test.dart` | Policy-driven, not arbitrary per-field conditions |
| Conditional relationships / counts / pivot | none | Missing | | needs relations |
| Meta, links, `additional`, `with` | none | Missing | | |
| JSON:API resources (sparse fieldsets, includes) | none | Missing | grep vnd.api / jsonapi: no hits | GraphQL is the field-selection answer |
| Resource responses (`response()`, `withResponse`) | backend functions return typed values / `Response` | Different by design | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | |
| Generated API from models | `/_dartvel/data/<Model>` data API for Studio models; generated GraphQL list/get/save | Covered | `packages/dartvel_core/lib/src/admin/studio_api.dart`, `packages/dartvel_core/test/studio_api_test.dart`, `packages/dartvel_core/test/graphql_model_policy_test.dart` | list is unpaged |

### Eloquent: Serialization

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `toArray` / `toJson` | `model.toJson()` (map); `jsonEncode` | Covered | `packages/dartvel_cli/test/model_json_round_trip_test.dart` | |
| `fromJson` | `Model.fromJson`, `<Model>Parser.fromJson` | Covered | `packages/dartvel_cli/test/model_json_round_trip_test.dart`, `packages/dartvel_cli/test/model_wire_shapes_test.dart` | not a Laravel feature, bonus |
| `attributesToArray` vs relations | no relations | Not applicable | | |
| Hidden attributes | `@DVModel.sensitiveField()` excluded from `toPublicJson`, pages, tables, search, logs, exports | Covered | `packages/dartvel_cli/test/sensitive_model_generation_test.dart` | static per model, plus `viewSensitive` policy |
| Visible allow-list | none (inverse only) | Missing | | |
| `makeVisible`/`makeHidden` at runtime | none | Missing | | |
| Appends (computed attributes in JSON) | none; write a getter and add it by hand | Missing | | |
| Relationship in JSON (snake case) | n/a | Not applicable | | |
| Date serialization format, `serializeDate`, per-attribute | ISO-8601 strings, fixed | Partial | `packages/dartvel_cli/test/model_json_round_trip_test.dart` | no custom format |
| Return model directly from a route | backend function returns typed value, encoded by generated client | Different by design | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` | |
| Wire shapes (enums by name, lists of models) | covered | Covered | `packages/dartvel_cli/test/model_wire_shapes_test.dart` | |

### Eloquent: Factories

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Factory class with `definition()` | generated `<Model>Factory` with typed field defaults | Partial | `packages/dartvel_cli/test/model_factory_generation_test.dart`, `packages/dartvel_cli/lib/src/generators/model_generator.dart` ~2370 | Defaults are generated from types; no Faker-style data |
| `make:factory` | generated automatically per model | Different by design | | |
| `HasFactory`, factory discovery, `UseFactory` | `UserFactory()` by name | Different by design | | |
| `make()` unsaved models | `factory.create()` returns an unsaved model | Covered | `packages/dartvel_cli/test/model_factory_generation_test.dart` ("it exists, with the shape the spec writes", "each created model gets its own identifier") | |
| `count(n)->make()` | `createMany(n)` with unique ids | Covered | as the row above | |
| `create()` persisted | not persisted; call `.save()` yourself | Missing | `packages/dartvel_cli/lib/src/generators/model_generator.dart` factory `create()` | |
| States (`state`, named state methods) | `copyWith(...)`, `admin()` | Partial | as the row above | no composable state callbacks |
| Overriding attributes | constructor args / `copyWith` | Covered | as the row above | |
| Sequences (`Sequence`, `sequence`) | `_sequence` counter varies ids; `resetSequence()` | Partial | as the row above | no user-defined sequence of values |
| `trashed` state | none | Missing | | |
| Callbacks (`afterMaking`, `afterCreating`) | none | Missing | | |
| Relationships: `has`, `for`, `hasAttached`, magic `hasPosts`, `recycle` | nested data-model fields get the nested model's factory (`place: PlaceFactory().create()`) | Partial | `packages/dartvel_cli/test/model_key_field_test.dart` ("the test factory makes a nested data model with that model's own factory") | No relation-aware factories (no relations exist) |
| Faker | none bundled | Missing | grep faker: none | |
| Reproducible test data | `resetSequence()` | Covered | `packages/dartvel_cli/test/model_factory_generation_test.dart` | |

## AI


### AI: Getting Started

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Package map: SDK, Converse, MCP, Boost | `DV.AI`, `DVMcpServer/Client`, `dartvel mcp`, generated agent docs. No chat-platform package. | Partial | core/ai/ai.dart, core/ai/mcp.dart, cli/mcp/framework_mcp_server.dart, cli/agents/agent_docs.dart | No Converse equivalent (see Converse) |
| Add AI to an existing app via the SDK | `DV.AI.chat/embed/structuredOutput/transcribe/runAgent`, tool registry, `@DVAITool` on backend functions | Partial | flutter/dartvel_flutter.dart (class DVAI), core/ai/ai.dart; core/test/ai_providers_test.dart | Surface is much smaller than the SDK (see AI SDK) |
| Expose app to ChatGPT/Claude via MCP | `DVMcpServer` class exists; `@DVAITool` functions register as WebMCP tools in the browser | Partial | core/ai/mcp.dart, flutter/src/ai/web_mcp.dart, core/test/mcp_test.dart | No generated HTTP MCP endpoint, no auth for MCP clients |
| Agents calling external MCP servers | `DVMcpClient` adopts a server's tools | Partial | core/ai/mcp.dart | Tools only; stdio/stream transport only, no HTTP transport |
| Starter kit for a new agent (Agent Kit) | `dartvel create` makes an app; no agent template | Missing | searched cli/templates/project_templates.dart, cli/commands/init_command.dart | No agent starter |
| Coding agents get guidelines and tools (Boost) | Generated AGENTS.md/CLAUDE.md etc and `dartvel mcp` | Partial | cli/agents/agent_docs.dart, cli/commands/mcp_command.dart | See Boost |

### Laravel AI SDK

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Install and `config/ai.php` provider config | `dartvel.ai`-style env keys read by `DV.AI.configure(adapter)`; adapters constructed with key/model | Partial | flutter/dartvel_flutter.dart (DVAI.configure), core/ai/ai.dart | No config file with named connections and a default |
| Providers: OpenAI, Anthropic, Gemini, etc | Anthropic, OpenAI, OpenRouter, Gemini, Ollama adapters; deterministic local adapter | Partial | core/ai/ai.dart (AnthropicDVAIAdapter, OpenAIDVAIAdapter, OpenRouterDVAIAdapter, GeminiDVAIAdapter, OllamaDVAIAdapter, LocalDVAIAdapter); core/test/ai_providers_test.dart | No xAI, Groq, Mistral, Cohere, DeepSeek, Azure, ElevenLabs, Jina, Voyage adapters (OpenAI base URL override may cover some, not tested as a feature) |
| Custom base URLs, OpenAI-compatible provider driver | Adapters take `baseUrl` | Partial | core/ai/ai.dart (DVHttpAIAdapter.baseUrl) | No generic "openai-compatible" driver with header/model maps |
| On-demand providers (`Ai::build`) | Construct an adapter and pass to `configure` | Covered | core/ai/ai.dart | Single global adapter, not per call |
| Per-call provider/model/timeout | `chat(prompt, provider:)` is a hint only; model fixed on adapter | Partial | core/ai/ai.dart (chat doc comment) | No per-call model or timeout |
| Agent classes (`make:agent`) | `DVAIAgentRequest(goal, context, tools)` + `runAgent`; no agent class or generator | Partial | core/ai/ai.dart; cli/commands/generate_command.dart (page, model, backend-function, form only) | No agent class, no `instructions()` pattern, no generator |
| Prompting and raw responses | `chat` returns `String` only | Partial | core/ai/ai.dart | No raw response, steps, usage or token counts |
| Conversation context and remembered conversations | None | Missing | searched core/ai, flutter for conversation/history/messages | No message history, no conversation store, no participants |
| Structured output with schema | `structuredOutput(prompt, schemaJson)` on OpenAI/Anthropic/Gemini | Covered | core/ai/ai.dart; core/test/ai_providers_test.dart | No schema builder (hand-written JSON Schema) |
| Attachments (images, documents) | Gemini adapter sends `inline_data`; no public attachment API | Partial | core/ai/ai.dart (~line 1126) | No Document/Image attachment API on `DV.AI` |
| Streaming responses | `DVResponse.sse(Stream<String>)` exists for HTTP; AI adapters do not stream | Missing | searched core/ai, flutter for Stream<String> AI use | No token streaming from providers |
| Stream protocols (Vercel data protocol), frontend integration | None | Missing | same search | Large frontend helper set absent |
| Broadcasting AI streams | None | Missing | as the row above | Depends on streaming |
| Queueing agent prompts | Generic `DVQueues` jobs; no AI-specific API | Different by design | core/process/queue_worker.dart, flutter/dartvel_flutter.dart (DVQueues) | Write a job that calls `DV.AI` |
| Tools (`make:tool`, schema, handle) | `DVAIToolRegistry.register(name, handler, description, parameters)`; `@DVAITool` on backend functions generates tools | Covered | core/ai/ai.dart; core/annotations/annotations.dart (DVAITool); cli/test/ai_tool_generation_test.dart, cli/test/backend_function_ai_tool_test.dart | Hand-written JSON Schema for manual tools |
| Native tool-calling loop with iteration bound, tool errors fed back | Yes, bounded at 8 turns, handler errors returned to the model | Covered | core/ai/ai.dart (maxAgentIterations, invokeAgentTool) | No tool-failure event |
| Tool argument validation, repair, runtime overrides | Per-request tool allow-list only | Partial | core/ai/ai.dart (agentTools) | No validation helper, no repair |
| Similarity search tool, deferred tool loading (ToolSearch) | Semantic retrieval exists separately | Partial | core/search/semantic_search.dart; core/test/semantic_search_test.dart | Not packaged as an agent tool; no deferred tool loading |
| File storage tools, provider tools (web search, web fetch, file search, code execution) | None | Missing | searched core/ai | Not found |
| MCP tools in agents | `DVMcpClient` tools adopted into `DV.AI` registry | Covered | core/ai/mcp.dart; core/test/mcp_test.dart | Tools only |
| Skills for agents | None | Missing | searched core/ai | Not found |
| Sub-agents, middleware, stop conditions | None | Missing | searched core/ai | Only iteration cap |
| Anonymous agents, attribute config (MaxSteps, Temperature, etc) | Request object only; `maxOutputTokens` on `DVAIFeature` | Partial | core/ai/ai_features.dart | No temperature/topP/timeout config |
| Prompt caching | App-level answer cache keyed by prompt version and model | Different by design | core/ai/ai_features.dart; core/test/ai_features_test.dart | No provider prompt-cache controls |
| Human tool approval | None in AI layer | Missing | searched core/ai | Not found |
| Image generation | None | Missing | searched ai.dart for images/generations | Not found |
| Audio (text to speech) | None | Missing | searched ai.dart for audio/speech | Not found |
| Transcription | `transcribe(bytes, mimeType, language)` on OpenAI (whisper) and local | Partial | core/ai/ai.dart; core/test/ai_providers_test.dart | No diarization, no storage/upload sources; Anthropic/others unsupported |
| Text summarization | `chat` with a prompt | Different by design | core/ai/ai.dart | No helper |
| Embeddings | `embed(text)` on OpenAI, Gemini, Ollama; Anthropic refuses | Covered | core/ai/ai.dart | Single text only, no batch or caching helper |
| Vector similarity queries on models | `DVSemanticRetrieval` with generations per embedder, scoped queries, hybrid mode; Postgres full-text search provider | Partial | core/search/semantic_search.dart, core/search/postgres_search.dart; core/test/semantic_search_test.dart, core/test/latent_semantic_embedder_test.dart | No `whereVectorSimilarTo` on the database layer or pgvector column type found |
| Reranking, classification | None | Missing | searched core/ai, core/search | Not found |
| Files and vector stores (provider APIs) | None | Missing | searched ai.dart for /v1/files, vector_stores | Not found |
| Usage and budgets | Per-feature token budget on a tenant meter, checked before the call | Covered | core/ai/ai_features.dart (DVMeterRef, DVAIFeature.budget); core/test/ai_features_test.dart | Not provider usage reporting |
| Failover | Declared fallback chain (other model or degrade), every step reported | Covered | core/ai/ai_features.dart (DVAIFallback, DVAIFallbackStep) | Failover is per feature, not per provider list |
| Versioned prompts | `DVPrompts`, lock file, stored versions | Covered | core/ai/prompts.dart; core/test/ai_prompts_test.dart | Extra, not a Laravel feature. Laravel has no equivalent |
| Testing fakes (Agent::fake, assertPrompted) | `DV.Test.fakeAI()` installs `LocalDVAIAdapter`; no recorded-call assertions | Partial | flutter/dartvel_flutter.dart (DVFlutterTestHarness.fakeAI) | No prompt/response faking or assertions |
| Evals | Golden transcripts, rubric scoring, gate threshold | Covered | core/ai/ai_eval.dart; core/test/ai_eval_test.dart | Extra, not a Laravel feature. Different shape from Pest evals |
| Events | Run log records prompt version, model, outcome | Partial | core/ai/ai_features.dart (DVAIRunLog) | No event dispatch API |

### Laravel Converse

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Slack, Telegram, GitHub, Teams platforms | None | Missing | searched all packages for slack/telegram/teams bot code (only billing/purchases false hits) | Not found |
| Webhook routing per bot and connection, signature checks | Generic outbound webhooks and standard-webhooks verification, not chat | Different by design | core/webhooks/standard_webhooks.dart | No chat inbound routing |
| `converse:setup`, `converse:chat`, `converse:list` | None | Missing | cli/commands list | Not found |
| Bots and agent bots, handlers (mentions, DMs, commands, actions) | None | Missing | searched | Not found |
| Debounce, middleware, scheduled turns | `DVScheduler` exists for cron jobs; no turns | Different by design | core/scheduling/scheduler.dart | Not chat-specific |
| Threads, cards, buttons, attachments | None | Missing | searched | Not found |
| Account linking | Own account system | Different by design | core/auth/ | Not chat identity |
| Web chat component, streaming/polling | None (no chat widget) | Missing | searched flutter/lib for chat widgets | Not found |
| Rate limits, queues for turns | Generic queues | Different by design | core/process/queue_worker.dart | None |
| Custom drivers, pruning, testing | None | Missing | searched | Not found |

### Laravel MCP

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Web and local server registration | `DVMcpServer(transport)` over a JSON-RPC stream (stdio-style); `dartvel mcp` serves project inspectors | Partial | core/ai/mcp.dart, cli/mcp/framework_mcp_server.dart, cli/commands/mcp_command.dart | No `Mcp::web` HTTP route; server class not mounted by generated backend (no use found outside mcp.dart) |
| Tools: create, name/description, schema | Registry tools served via `tools/list` and `tools/call` | Covered | core/ai/mcp.dart; core/test/mcp_test.dart | Protocol rev 2024-11-05 only |
| Tool output schema, annotations, structured and streaming responses | None | Missing | searched mcp.dart | Not found |
| Conditional registration, dependency injection, validation | Policy of the backend function decides | Different by design | core/annotations/annotations.dart (DVAITool) | None |
| Prompts primitive | None | Missing | mcp.dart handles only initialize, tools/list, tools/call | Not found |
| Resources and resource templates | None | Missing | as the row above | Not found |
| MCP Apps (UI resources) | None | Missing | as the row above | Not found |
| Skills, metadata, icons, client capabilities | None | Missing | as the row above | Not found |
| Searchable tool catalogs | None | Missing | as the row above | Not found |
| OAuth 2.1 / Sanctum auth for MCP | Dartvel has an OAuth provider and API keys, not wired to MCP | Partial | core/auth/oauth_provider.dart, core/auth/api_keys.dart; core/test/oauth_provider_test.dart | No MCP-specific auth wiring |
| Authorization in tools | Backend function policy | Different by design | core/auth/ | Not applied to MCP server class |
| MCP client: connect, named clients, auth | `DVMcpClient.initialize/listTools/callTool` | Partial | core/ai/mcp.dart; core/test/mcp_test.dart | One transport, no named config, no auth, no web client |
| Client prompts and resources | None | Missing | as the row above | Not found |
| Testing servers, inspector | Server class tested through transports | Partial | core/test/mcp_test.dart, cli/test/mcp_server_test.dart | No test API or inspector |
| WebMCP (browser agent tools) | `@DVAITool` functions registered via `document.modelContext` | Covered | flutter/src/ai/web_mcp_web.dart; cli/test/web_mcp_generation_test.dart | Extra, not a Laravel feature. Not in Laravel |

### Laravel Boost

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `boost:install` writes agent guideline files | `dartvel init`/`dartvel dev` write AGENTS.md, CLAUDE.md, GEMINI.md, .cursorrules, Windsurf, Cline, Kiro, Copilot, Aider config from one block | Covered | cli/agents/agent_docs.dart; cli/test/agent_docs_test.dart, init_agent_docs_test.dart, dev_agent_docs_test.dart | None |
| Keep resources updated (`boost:update`) | `dartvel dev` refreshes the managed block | Covered | cli/test/dev_agent_docs_test.dart | None |
| Preserve content outside managed block | Managed block only | Covered | cli/agents/agent_docs.dart | None |
| MCP server for the app | `dartvel mcp`: inspect_graph, routes, models, model, functions, jobs | Partial | cli/mcp/framework_mcp_server.dart; cli/test/mcp_server_test.dart | No database query/schema, logs, last error, URL or docs search tools |
| Auto-register MCP in each editor | None found | Missing | searched agent_docs.dart for mcp | Manual config |
| Docs search API for agents | `dartvel docs`, `dartvel ai context` export | Partial | cli/commands/ai_command.dart, cli/commands/docs_command.dart; cli/test/ai_command_test.dart | Not a hosted semantic search tool |
| Custom guidelines, overrides, package guidelines | None | Missing | searched | Not found |
| Agent Skills (SKILL.md) | None | Missing | searched cli/agents | Not found |
| Project rules / record-rule | None | Missing | searched | Not found |
| Support other agents via contracts | Target list in code | Different by design | cli/agents/agent_docs.dart | Not user-extensible |

### Laravel Agent Kit

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Starter project with SDK, Converse, MCP, Boost | None | Missing | searched cli/templates | Not found |
| Agent class and tool scaffolding | Backend function with `aiTool` | Partial | core/annotations/annotations.dart | No agent scaffold |
| Terminal chat with agent | None | Missing | searched | Not found |
| Evals (`--evals`) | `DVAIEval` goldens and rubric | Partial | core/ai/ai_eval.dart; core/test/ai_eval_test.dart | No CLI flag, no model-graded `toSatisfy` |
| Deploy and connect to Slack | None | Missing | searched | Not found |

## Testing


### Testing: Getting Started

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Test runner command | `dartvel test` (dart or flutter test) | Covered | cli/commands/test_command.dart; cli/test/test_command_test.dart | None |
| Feature vs unit directories, example tests | `dartvel create` generates a widget test | Partial | cli/templates/project_templates.dart (widgetTestTemplate) | No feature/unit split, no HTTP feature template |
| `make:test` generator | None (`generate` has page, model, backend-function, form) | Missing | cli/commands/generate_command.dart | No test generator |
| Testing environment config, `.env.testing` | `DV.Test.withSecrets` scopes secrets for a body | Different by design | core/dartvel.dart (DVTestHarness.withSecrets) | No test env file |
| Parallel tests | CI sharding `--total-shards/--shard-index`, `--isolate` | Partial | cli/commands/test_command.dart | No local multi-process runner or per-process databases |
| Coverage with minimum threshold | None in `dartvel test` flags | Missing | cli/commands/test_command.dart options list | Use `dart test --coverage` by hand |
| Profiling slowest tests | None | Missing | as the row above | Not found |
| Watch mode | `--watch` reruns changed file or suite | Covered | cli/commands/test_command.dart | Extra, not a Laravel feature. Not in Laravel |
| Golden snapshot update | `--update-goldens` | Covered | cli/commands/test_command.dart | Extra, not a Laravel feature. None |
| Configuration caching in tests | N/A | Not applicable | no config cache in Dartvel | None |
| `#[UnitTest]` skip-boot | N/A: tests do not boot an app by default | Not applicable | none | None |
| Parallel testing hooks and token | None | Missing | searched | Not found |

### HTTP Tests

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `get/post/put/patch/delete/json` into the app | No in-process request client. Tests call shelf handlers or generated server pieces directly | Missing | searched core/lib, dartvel_shelf/lib, flutter/lib/testing.dart for a test client; shelf tests build requests by hand (dartvel_shelf/test/router_test.dart) | No `DV.Test.get('/x')` |
| Custom headers, cookies, session, `actingAs` | `DV.Test.asUser(user, body)` for the in-app auth user | Partial | flutter/dartvel_flutter.dart (asUser, fakeAuthUser) | Not applied to HTTP requests |
| Debugging responses (`dump`) | None | Missing | searched | Not found |
| Exception handling toggles | None | Missing | searched | Not found |
| JSON assertions (`assertJson`, structure, paths, counts) | None | Missing | searched all libs for assertJson | Use `package:test` matchers |
| Fluent JSON testing | None | Missing | as the row above | Not found |
| File upload fakes | None | Missing | searched | Not found |
| View testing (`assertViewIs`, `assertSee`) | Widget tests with `find.*`; `find.dvTooltip` | Different by design | flutter/lib/testing.dart; flutter/src/testing/test_helpers.dart | No HTML response assertions |
| Status assertions (assertOk, NotFound, ...) | None as helpers | Missing | searched | Plain `expect(response.statusCode, ...)` |
| Redirect, header, cookie, download, streamed assertions | None | Missing | searched | Not found |
| Session and validation assertions | None | Missing | searched | Not found |
| Auth assertions (assertAuthenticated, guest) | None | Missing | searched | Not found |
| Route caching in tests | N/A | Not applicable | none | None |
| Widget-test route/navigation helpers | `FakeNavigatorObserver`, `FakeHttpClient` | Covered | flutter/src/testing/test_helpers.dart | Extra, not a Laravel feature. Not Laravel features |

### Console Tests

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Define app commands (`Artisan::command`) | `DVEntry.command(name)` entry declaration only | Partial | core/run/entry.dart; core/test/boot_runner_test.dart | No command API with arguments, options, prompts |
| `artisan()` runner with exit code assertions | None | Missing | searched | Not found |
| `expectsQuestion`, output, table, confirmation, search | None | Missing | searched | Not found |
| Console events in tests | N/A | Not applicable | no Artisan | None |

### Laravel Dusk

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Browser tests driving a real browser | `DV.Test.driver`: tree, find, tap, type, scroll, wait, status, logs on the headless test host | Partial | flutter/src/driver/agent_driver.dart; flutter/test/agent_driver_test.dart; docs/spec-gaps.md "Agent Driver" row | Headless test host only; no real Chrome driver for app authors |
| Capture/screenshot in Chrome | `dartvel capture`, page shots, semantics capture | Partial | cli/commands/capture_command.dart, cli/commands/page_shots_capture_command.dart; cli/test/page_shots_test.dart | Framework tooling, not an author-facing test API |
| Selectors (`dusk` attributes) | Semantics refs and labels | Different by design | flutter/src/driver/agent_driver.dart | None |
| Forms: type, select, check, attach, press, click link | `tap`, `type` only | Partial | agent_driver.dart | No select/check/attach helpers |
| Keyboard, mouse, drag and drop | Not in driver; drag-drop doc under docs/testing | Partial | docs/testing/drag-drop.md | Not in driver API |
| Waits | `wait(timeout)` | Partial | agent_driver.dart | No wait for text, selector, route |
| Assertions (title, URL, text, input value, checked) | None in driver | Missing | agent_driver.dart exposes tree only | Not found |
| Pages and components classes | None | Missing | searched | Not found |
| Auth in browser, cookies, JS execution | None | Missing | searched | Not found |
| JS dialogs, iframes | None | Missing | searched | Not found |
| Database reset per browser test | N/A | Not applicable | none | None |
| Console log / page source capture | `logs(since)` on driver | Partial | agent_driver.dart | Logs only |
| CI recipes | GitHub Actions and Codemagic templates | Partial | cli/templates/ci/github_actions.yaml, codemagic.yaml | Not browser-test specific |
| ChromeDriver management | N/A: capture finds Chrome itself | Different by design | cli/test/chrome_executable_test.dart | None |

### Database Testing

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Reset database per test (RefreshDatabase) | `DV.Test.refreshDatabase()` installs a fresh in-memory adapter | Covered | flutter/dartvel_flutter.dart (refreshDatabase, fakeDatabase); flutter/test/dartvel_flutter_test.dart | In-memory adapter, not transaction rollback on a real database |
| DatabaseMigrations / Truncation | `dartvel db migrate` | Partial | cli/commands/db_command.dart; cli/test/db_command_test.dart | No test traits for migrate-fresh or truncate |
| Model factories | None | Missing | searched all libs for factory/DVFactory (only `registerDVModelFactory`, a model constructor registry) | No faker-style factories |
| Seeders | `dartvel db seed` runs seed files | Partial | cli/commands/db_command.dart (DbSeedSubcommand) | No `seed()` call in tests, no seeder classes, no auto-seed attribute |
| assertDatabaseHas/Missing/Count/Empty | None | Missing | searched | Not found |
| assertSoftDeleted, assertModelExists | None | Missing | searched | Not found |
| expectsDatabaseQueryCount | None | Missing | searched; observability has database telemetry only | core/observability/database_telemetry.dart is runtime, not a test assertion |
| Per-test fake adapters for storage, queue, mail, notifications | `fakeStorage`, `fakeQueue`, `fakeMail`, `fakeNotifications` | Covered | core/dartvel.dart (DVTestHarness); flutter/dartvel_flutter.dart | Extra, not a Laravel feature. None |

### Mocking

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Mock objects bound in the container | N/A: Dart has no container binding of this kind; use constructor injection or package mocks | Different by design | no mocktail/mockito in pubspecs | None |
| Facade mocking and spies | Static facades have `fake*` swap helpers instead | Different by design | core/dartvel.dart (DVTestHarness) | No `expects/spy` on facades |
| Fake HTTP | `DV.Test.fakeHttp(stubs)` refuses unstubbed requests; records `calls` | Covered | core/http/outbound.dart (DVHttpFake); core/dartvel.dart | None |
| Fake mail | `fakeMail()` returns provider with `sent` list | Partial | core/dartvel.dart (DVMemoryMailProvider) | No `assertSent` helpers |
| Fake queue / notifications | `fakeQueue()`, `fakeNotifications()` with `sent` | Partial | core/dartvel.dart | No assertion helpers |
| Fake storage | `fakeStorage()` memory adapter | Covered | flutter/dartvel_flutter.dart | None |
| Fake events, bus, cache, schedule | Not found (no event fake) | Missing | searched DV.Events; none | Outside this slice for events |
| Time travel and freezing | None global; `DVScheduler` and Stripe provider take an injected clock | Missing | core/scheduling/scheduler.dart (clock param), core/billing/stripe.dart | No `travel`, `freezeTime` |
| Fake secrets scope | `DV.Test.withSecrets` | Covered | core/dartvel.dart | Extra, not a Laravel feature. None |
| Fake 3D, native binding, windowing | Present | Covered | core/dartvel.dart (fake3D), flutter (fakeNativeBinding, fakeWindowing) | Extra, not a Laravel feature. Not Laravel |

## First-party packages


### Laravel Cashier (Stripe)

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Installation, `Billable` model, API keys | `dartvel.billing` config block, secrets, `DVBilling.configure`; customer is any object or `DVBillingCustomer` | Covered | core/billing/dv_billing.dart, core/billing/config.dart; core/test/billing_config_test.dart, billing_customer_key_test.dart | No customer table/trait |
| Currency, tax configuration | `DVMoney`; `DVTaxProvider` and table; Stripe automatic tax not wired | Partial | core/billing/money.dart, core/commerce/tax.dart; core/test/commerce_tax_test.dart | No Stripe Tax pass-through on checkout |
| Custom models | N/A | Not applicable | no Eloquent models | None |
| Subscription checkout (Stripe Checkout) | `DVStripeBillingProvider.checkout` with price check against declared plan | Covered | core/billing/stripe.dart; core/test/stripe_billing_test.dart, billing_declared_price_test.dart | Subscriptions mode only |
| One-off product checkout | `checkoutOrder` for Flutterwave/Paystack/Bachs, not Stripe | Partial | core/billing/one_time.dart; core/test/billing_one_time_test.dart | Stripe has no one-time path |
| Retrieve/create/update customers, balances, tax IDs | None | Missing | searched stripe.dart for customers, balance, tax_id | Not found |
| Billing portal | `customerPortalUrl` | Covered | core/billing/stripe.dart (billing_portal/sessions); core/test/billing_subscription_lifecycle_test.dart | None |
| Payment methods (store, list, default, delete) | None (handled inside Checkout/Portal) | Missing | searched | Not found |
| Create subscriptions with quantity, trial, coupon, anchor | Trial days on the plan; no quantity, coupon, anchor | Partial | core/billing/stripe.dart; core/test/billing_trial_test.dart | No coupon/promotion code or quantity on Stripe |
| Check status: subscribed, trial, grace, canceled, ended | `subscriptionStatus` (status, cancelAtPeriodEnd, periodEnd); `hasEntitlement` | Partial | core/billing/subscription_lifecycle.dart; core/billing/stripe.dart | No onTrial/onGracePeriod helpers |
| Swap prices, prorate | `changeSubscriptionPlan(prorate)` | Covered | core/billing/stripe.dart | `swapAndInvoice`, `noProrate` variants absent |
| Subscription quantity | None | Missing | searched | Not found |
| Multiple products / multiple subscriptions per customer | One entitlement set per customer; no multi-price items | Missing | stripe.dart uses first item only | Not found |
| Usage based billing (meters) | `recordUsage` with required idempotency key and timestamp | Covered | core/billing/stripe.dart; core/test/billing_usage_test.dart | No meter summaries read |
| Subscription taxes | None | Missing | searched | Not found |
| Cancel at period end / now, resume | `cancelSubscription(atPeriodEnd)`, `resumeSubscription` | Covered | core/billing/stripe.dart | `cancelAt(date)` absent |
| Pause | `pauseSubscription` (Stripe pause_collection) | Covered | core/billing/stripe.dart | Extra, not a Laravel feature. Not in Cashier Stripe |
| Trials, extend trial | Plan `trialDays` at checkout | Partial | core/billing/stripe.dart | No extend/end trial |
| Webhook handling and signature verification | Constant-time signature + timestamp tolerance; out-of-order protection; handles subscription created/updated/deleted | Partial | core/billing/stripe.dart (verifyEvent, handleWebhook); core/test/billing_webhook_order_test.dart, billing_webhook_receiver_test.dart | No auto-mounted route (app calls `DVBilling.handleWebhook`); no `cashier:webhook`; only subscription events handled; no WebhookReceived/Handled events |
| Single charges, payment intents | None for Stripe | Missing | searched stripe.dart | Not found |
| Refunds | `DVBillingRefunds` on Flutterwave and Paystack only | Partial | core/billing/one_time.dart; core/test/billing_refunds_shared_merchant_test.dart | Not Stripe |
| Invoices list | `invoices(customer)` filtered to the customer | Covered | core/billing/stripe.dart, core/billing/invoice.dart; core/test/billing_invoices_test.dart | PDF only as provider URL |
| Upcoming invoice, preview, generate PDF | None | Missing | searched | Not found |
| Failed payments, SCA confirmation pages | None | Missing | searched stripe.dart for payment_intent | Not found |
| Guest checkout | Checkout takes a customer key; no guest flag | Partial | core/billing/stripe.dart | Not explicit |
| Testing (Stripe test mode) | `DVLocalBillingProvider` with grant/revoke | Covered | core/dartvel.dart (DVLocalBillingProvider); core/test/billing_grants_test.dart | None |
| Other providers (extra) | Paddle, Paystack, Flutterwave, Bachs; entitlements; disputes, payouts, promotions | Covered | core/billing/*.dart, core/commerce/*.dart | Extra, not a Laravel feature. Not Cashier Stripe |

### Laravel Cashier (Paddle)

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Installation, config, sandbox | Paddle provider; sandbox chosen from key prefix | Covered | core/billing/paddle.dart; core/test/paddle_billing_test.dart | None |
| Billable model, customers | Customer key (ctm_ ids attached) | Partial | core/billing/paddle.dart | No customer retrieve/create API |
| Checkout sessions (overlay, inline, guest) | Creates a transaction and returns Paddle's checkout URL | Partial | core/billing/paddle.dart (checkout) | No Paddle.js overlay/inline components |
| Price previews, discounts | None | Missing | searched | Not found |
| Subscriptions: create | Via checkout transaction | Covered | core/billing/paddle.dart | None |
| Status checks, scopes | `subscriptionStatus`, `hasEntitlement` | Partial | core/billing/paddle.dart | No scopes/queries |
| Change plan, prorations | `changeSubscriptionPlan(prorate)` | Covered | core/billing/paddle.dart | None |
| Quantity, multiple products, multiple subscriptions | None | Missing | searched | Not found |
| Pause, resume, cancel | Yes | Covered | core/billing/paddle.dart | None |
| Trials | Checked against price trial config | Partial | core/billing/paddle.dart; core/test/billing_trial_test.dart | No extend/activate |
| Update payment info | `customerPortalUrl` | Covered | core/billing/paddle.dart | None |
| Webhooks and signature verification | `ts=;h1=` HMAC verification; subscription events | Partial | core/billing/paddle.dart (handleWebhook) | No route, no events, subscription events only |
| Single charges, refunds, credits | None | Missing | searched | Not found |
| Transactions list (past/upcoming payments) | `invoices()` maps transactions | Partial | core/billing/paddle.dart | No upcoming payments |
| Testing | Local provider | Covered | core/dartvel.dart | None |

### Laravel Envoy

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Task file with remote shell tasks | `dartvel infra plan/provision` converges hosts declared in `dartvel.infra.<env>` over ssh | Different by design | cli/commands/infra_command.dart, cli/infra/ssh_host.dart; cli/test/infra_command_test.dart, infra_ssh_host_test.dart | Declarative, not ad-hoc scripts |
| Named servers, multiple, parallel | Hosts per environment | Partial | core/infra/infra_manifest.dart | No parallel flag |
| Local tasks, imports, setup PHP blocks | None | Missing | searched | Not found |
| Variables passed on CLI | `--environment` etc | Partial | cli/commands/deploy_command.dart | No arbitrary variables |
| Stories (task groups) | None | Missing | searched | Not found |
| Hooks: before/after/error/success/finished | Release gates and rollout hooks | Different by design | core/release/release_gates.dart, core/release/rollout.dart | Not task hooks |
| Confirm before run | `--confirm-destructive` on provision | Covered | cli/commands/infra_command.dart | None |
| Deploy command | `dartvel deploy` with targets, providers, preview deployments | Covered | cli/commands/deploy_command.dart; cli/test/deploy_command_test.dart | Extra, not a Laravel feature. Not Envoy-style |
| Notifications Slack/Discord/Telegram/Teams | None (notification channels: in-app, email, push, sms, web push) | Missing | core/dartvel.dart (DVNotificationChannel) | Not found |
| Host key pinning, secrets over stdin | Present | Covered | cli/infra/ssh_host.dart | Extra, not a Laravel feature. None |

### Laravel Fortify

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Headless auth backend routes | Generated endpoints: /auth/sign-up, sign-in, second-factor, sign-out, session, sessions | Covered | core/auth/auth_endpoints.dart; core/test/auth_credentials_test.dart | None |
| Login, remember-me, session cookies | HttpOnly `__Host-`/`__Secure-` cookie, native token delivery | Covered | core/auth/auth_endpoints.dart, core/auth/sessions.dart; core/test/auth_sessions_test.dart, session_cookie_local_http_test.dart | No "remember" toggle seen |
| Login throttling | Velocity limits per account and source, uniform failure timing | Covered | core/auth/auth_endpoints.dart (DVCredentialGuard); core/test/auth_credentials_test.dart | None |
| Custom authenticate-using / pipeline | Pluggable `DVAuthProvider`, `DatabaseAuthProvider` | Different by design | core/auth/database_auth_provider.dart; core/test/database_auth_provider_test.dart | No pipeline of invokables |
| Registration | `/auth/sign-up` with breach check | Covered | core/auth/auth_endpoints.dart | None |
| Password reset (link by email, reset form) | None; page route hook for "forgot password" only | Missing | searched core and flutter for reset/forgot; only `_forgotPasswordTarget` in flutter/dartvel_flutter.dart | No reset token flow |
| Email verification (verify route, resend, `verified` middleware) | Code to verify a changed email; no sign-up gating middleware | Partial | core/auth/auth_endpoints.dart (emailVerifyPath); core/auth/account_mail.dart | No `verified` guard, no resend endpoint found |
| Password confirmation | Step-up: recent second factor required for a call/page | Different by design | core/auth/step_up.dart, core/auth/auth_endpoints.dart (DVMfa.recent); core/test/step_up_test.dart | No password-based confirm |
| Two-factor: enable, QR, confirm, recovery codes, challenge, disable | TOTP with replay protection, recovery codes, otpauth URI, endpoints | Covered | core/auth/second_factor.dart; core/test/auth_second_factor_test.dart | Encrypted secret handling per code comments |
| Passkeys: register, login, confirm, delete | Server-side assertion verifier only; client `signInWithPasskey` defaults to unsupported | Partial | core/auth/webauthn.dart; core/test/webauthn_test.dart; flutter/dartvel_flutter.dart (DVAuth provider) | No registration, endpoints or JS client |
| Account management: change email/password, delete, sessions list/revoke | Endpoints for all | Covered | core/auth/auth_endpoints.dart; core/auth/account_deletions.dart | Extra, not a Laravel feature. Beyond Fortify |
| Disable views / custom views | Auth pages are Dartvel pages with route targets | Different by design | flutter/dartvel_flutter.dart (configurePageRoutes) | None |
| Custom redirects after login/logout | `from` return path, safe return | Covered | flutter/dartvel_flutter.dart (DVPageMfa.safeReturn) | None |
| Feature flags in config (`Features::...`) | Config in `dartvel.auth` | Different by design | core/auth/backend_policy.dart | None |

### Laravel Folio

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Page-per-file routing | `lib/pages/**` files become routes | Covered | cli/generators/route_utils.dart (RouteUtils.routeFor); cli/test/page_group_index_route_test.dart | None |
| Page paths and URIs (multiple dirs, base URI) | Single pages dir; route groups `(name)/` add nothing to the path | Partial | route_utils.dart | No multiple mounts with base URI (modules mount separately: cli/graph/module_mounts.dart) |
| Subdomain routing | `dartvel.hosts` declares hosts and shared session scope; not page-dir per host | Partial | core/auth/session_scope.dart, cli/generators/http_hosts_generator.dart | No domain-to-pages-directory mapping |
| Nested routes, index routes | `foo/index` becomes `/foo`, root `index` becomes `/` | Covered | route_utils.dart; cli/test/page_group_index_route_test.dart | None |
| Route params `[id]` | `:id` | Covered | route_utils.dart; cli/test/route_target_names_test.dart (`shift_log/[id].dart`) | None |
| Multi-segment `[...ids]` | `*ids` catch-all | Covered | route_utils.dart | No test found that exercises `[...x]` pages |
| Route model binding `[User]`, custom key, soft deletes | Model pages per record at `/<plural>/:key` generated from `@DVModel` | Partial | core/annotations/annotations.dart (generatePages); cli/test/model_pages_generation_test.dart | No binding of an arbitrary page param to a model, no `withTrashed` |
| Render hooks | `initServerState` on `@DVPage`, page data pipeline | Different by design | core/annotations/annotations.dart; cli/test/route_page_data_generation_test.dart | None |
| Named routes | Typed `DVRoutes.<name>` targets | Covered | cli/test/route_target_names_test.dart | None |
| Middleware per page and per path pattern | `@DVPage(middleware:)`, `_guard.dart` per directory, `policy:` | Covered | cli/generators/client_generator.dart (discoverGuards), cli/generators/page_policy.dart; cli/test/page_middleware_generation_test.dart, page_policy_guard_test.dart | None |
| Route listing (`folio:list`) | `dartvel routes`, `dartvel inspect` | Covered | cli/commands/routes_command.dart, cli/commands/inspect_command.dart | None |
| Route caching | Static route manifest, per-route cache flag, prefetch | Different by design | cli/test/route_cache_config_test.dart, route_prefetch_test.dart | None |
| Page generator (`folio:page`) | `dartvel generate page` | Covered | cli/commands/generate_command.dart | None |

### Laravel Head

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Title and description (defaults, route, runtime layers) | Project `dartvel.seo` defaults, `@DVPage(title, description)`, runtime `SeoProps` | Covered | core/annotations/annotations.dart (DVPage), flutter/dartvel_flutter.dart (SeoProps/DVSeo), core/web/seo_head.dart; cli/test/route_seo_title_test.dart, route_seo_description_test.dart, seo_defaults_from_project_test.dart | Title suffix rules not found |
| Resolution precedence | Page value over app value over default | Covered | DVPage doc comments, cli/test/seo_defaults_from_project_test.dart | Fewer layers than Laravel |
| Canonical URL | Emitted per page | Covered | core/web/seo_head.dart, core/web/page_data.dart (dvCanonicalUrl); cli/test/seo_head_test.dart | None |
| Robots directives | `robots` param on head builder | Partial | core/web/seo_head.dart | Not exposed as a per-page annotation field found |
| Open Graph (type, image, site name) | Yes, with generated link-preview card images | Covered | core/web/seo_head.dart, core/web/seo_card.dart; core/test/seo_card_test.dart, cli/test/seo_cards_test.dart | No video/audio OG |
| Twitter cards | Yes | Covered | core/web/seo_head.dart; cli/test/seo_head_test.dart | None |
| Theme colors, application metadata, icons | `theme-color`, apple-touch-icon, manifest from `dartvel.pwa` and branding | Partial | cli/build/web_branding.dart, cli/build/pwa_manifest.dart; cli/test/pwa_manifest_test.dart | No media-specific theme colors, no per-page values |
| PWA | Manifest, service worker, icons | Covered | cli/build/pwa_manifest.dart, cli/build/pwa_service_worker.dart; cli/test/pwa_service_worker_test.dart | None |
| Preload, prefetch, preconnect | Build-generated hints and route prefetch | Partial | cli/build/renderer_hints.dart, cli/build/route_prefetch.dart | No author API; no dns-prefetch found |
| hreflang alternates | Yes | Covered | core/web/seo_head.dart; cli/test/seo_alternates_test.dart, seo_locales_wiring_test.dart | None |
| Pagination links, feed discovery | None | Missing | searched for rel=next/prev, rss, atom in web libs | Not found |
| Custom meta/link tags | `SeoProps.extraMeta` | Partial | flutter/dartvel_flutter.dart | Meta only, no link |
| JSON-LD schemas | WebSite, WebPage (model-derived type), BreadcrumbList; explicit `structuredData` map | Partial | core/web/structured_data.dart | No Product/Article/Offer/FAQ builders (FAQPage not found) |
| Sitemap | Per-page priority/frequency, sitemap.xml | Covered | core/annotations/annotations.dart (DVPageSitemap); cli/test/sitemap_route_generation_test.dart | Extra, not a Laravel feature. Not in Head |
| Error page metadata | Error pages generated | Partial | cli/test/error_pages_test.dart | No per-status head metadata API |
| Rendering in layout (`@head`) | Same head built at build time and per request on web-server | Covered | core/web/seo_head.dart | One render path |
| Server-rendered for crawlers without JS | Yes | Covered | cli/test/static_seo_test.dart, web_server_site_seo_test.dart | None |

### Laravel Homestead

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Vagrant VM with PHP, Nginx, MySQL | N/A: Dartvel is a compiled app; `dartvel dev` runs locally | Not applicable | cli/commands/dev_command.dart | Legacy, unmaintained upstream |
| Site mapping, shared folders, hostnames | `dartvel dev --host/--port`, preview server | Different by design | cli/commands/dev_command.dart | None |
| Services toggle, optional software | Zero-config SQLite and in-memory adapters | Different by design | core/database/adapters.dart | None |
| Cron schedule in VM | `DVScheduler` | Different by design | core/scheduling/scheduler.dart | None |
| Mailpit / mail capture | Preview mode captures outbound mail | Covered | core/preview/preview_outbound.dart | None |
| Minio / S3 locally | Memory file storage adapter | Different by design | flutter/dartvel_flutter.dart (fakeStorage) | None |
| Share environment (ngrok) | Branch preview deployments via `dartvel deploy --preview` | Different by design | cli/commands/deploy_command.dart | Not a tunnel |
| Xdebug, Blackfire | Dart DevTools, observability | Different by design | devtools_options.yaml, core/observability/ | None |
| Dusk webdriver | N/A | Not applicable | none | None |

### Laravel Horizon

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Queue dashboard | Studio queues screen/API: pending, dead letters, per-job state, attempts | Partial | core/admin/studio_api.dart (_queuesAt); core/test/studio_api_test.dart | No throughput, runtime, wait-time or failure-rate graphs |
| Config-driven workers per environment | `DARTVEL_ROLE=worker` process with named queues; no supervisor config | Partial | core/process/queue_worker.dart; core/test/queue_worker_test.dart | No environments/supervisors file |
| Supervisors and balancing (auto, simple, none) | Round robin with per-queue batch cap | Partial | core/process/queue_worker.dart | No auto-scaling by queue load, no min/max processes |
| Max attempts, backoff | `@DVJob(maxAttempts, backoffSeconds)` | Covered | core/annotations/annotations.dart (DVJob); core/dartvel.dart (DVJobEnvelope) | Fixed backoff, no exponential array |
| Job timeout, memory limit, max jobs, max time, sleep | Worker idle wait; no limits | Partial | queue_worker.dart | No timeout, memory, maxJobs, maxTime |
| Priorities | Numeric `priority` per job | Covered | core/dartvel.dart (enqueue priority) | None |
| Failed jobs: list, retry, discard, flush | `dartvel queue failed/retry/flush`; Studio retry/discard | Covered | cli/commands/queue_command.dart; cli/test/queue_command_test.dart | None |
| Clear queue | `dartvel queue flush` | Covered | cli/commands/queue_command.dart | None |
| Pause/continue/terminate/status | Worker stops on signal, finishing the job in hand | Partial | core/process/queue_worker.dart | No pause or status commands |
| Tags on jobs | `tenant` on envelope only | Missing | searched DVJobEnvelope | No tags |
| Silenced jobs | None | Missing | searched | Not found |
| Long-wait notifications | Alert rules and service levels exist in general | Partial | core/alerting/alert_rules.dart; core/test/alerting_rules_test.dart | Not tied to queue wait time |
| Metrics snapshots | None queue-specific | Missing | searched | Not found |
| Dashboard authorization | Studio access control | Covered | core/admin/studio_access.dart | None |
| Redis requirement | Redis, SQS, AMQP, Kafka, Pub/Sub, database adapters | Covered | core/queues/*.dart; core/test/queue_adapters_test.dart | Extra, not a Laravel feature. None |
| Supervisor/process monitor deployment | systemd via `dartvel infra` | Different by design | cli/infra/ssh_host.dart | None |

---

### Laravel Mix

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| webpack build steps via fluent API (`mix.js`, `postCss`) | `dartvel build web` (Flutter web build, wasm, deferred loading, hashed assets), no JS/CSS pipeline to configure | Different by design | `packages/dartvel_cli/lib/src/commands/build_command.dart`; tests `packages/dartvel_cli/test/wasm_deferred_test.dart`, `packages/dartvel_cli/test/assets_generation_test.dart` | Apps are Dart; no user-facing asset pipeline config |
| Minify CSS/JS | Whitespace-and-comment minifier for every rendered page, service worker and stylesheet; same on static build and web-server | Covered | `packages/dartvel_core/lib/src/web/minify.dart`; `packages/dartvel_cli/test/minify_test.dart`, `packages/dartvel_core/test/minify_css_scaling_test.dart` | Minifier does not rename or tree-shake (stated in file) |
| Mix is legacy; Vite replaces it, migration guide | Page is a deprecation notice | Not applicable | n/a | none |

### Laravel Octane

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Boot app once, keep in memory, serve requests fast | Web-server is a compiled long-running binary; no per-request bootstrap exists to remove | Different by design | `packages/dartvel_shelf/lib/src/server.dart`; `packages/dartvel_shelf/test/compiled_executable_test.dart`, `packages/dartvel_shelf/test/concurrent_serve_test.dart` | none, there is no "boot per request" cost |
| Choice of app server (FrankenPHP, RoadRunner, Swoole) | One server: `dartvel_shelf` with a Rust-driven native request loop | Different by design | `packages/dartvel_shelf/lib/src/request_queue.dart`, `packages/dartvel_shelf/lib/src/server.dart`; `packages/dartvel_shelf/test/driven_runtime_test.dart` | Single implementation, no pluggable server |
| `octane:install`, composer, PECL extension setup | None needed | Not applicable | n/a | none |
| Start the server (`octane:start`, default port) | `serve(...)` in dartvel_shelf; `dartvel dev`; deployed binary | Covered | `packages/dartvel_shelf/lib/src/server.dart`; `packages/dartvel_shelf/test/server_bind_test.dart` | none |
| Serve over HTTPS / HTTP2 / HTTP3 | `TlsConfig` enables HTTPS with ALPN HTTP/2 | Partial | `packages/dartvel_shelf/lib/src/server.dart:273,324` | No HTTP/3; no test for TLS found; owner's prod terminates TLS in nginx |
| Serve behind Nginx (static files, TLS termination, proxy headers) | Peer address / client address handling for proxies, security headers | Covered | `packages/dartvel_core/lib/src/http/client_address.dart`, `packages/dartvel_core/lib/src/http/peer_address.dart`; tests `packages/dartvel_shelf/test/peer_address_test.dart`, `packages/dartvel_shelf/test/security_headers_serve_test.dart` | No nginx config generator; docs only |
| Watch for file changes and restart (`--watch`) | `dartvel dev` with hot reload and file watcher | Covered | `packages/dartvel_cli/lib/src/commands/dev_command.dart` (uses `package:watcher`); `packages/dartvel_cli/test/dev_preview_test.dart` | none |
| Worker count (`--workers`) | `serve(shared: true)` across N isolates share one port | Partial | `packages/dartvel_shelf/test/shared_serve_test.dart` | No `--workers` flag or config key found; caller starts the isolates |
| Max requests per worker (recycle) | Nothing found | Missing | searched `maxRequests`, recycle in `dartvel_shelf/lib` | Only API-key rate plans use the name; no worker recycling |
| Max execution time per request | `requestTimeout`, default 60 s, must be positive | Covered | `packages/dartvel_shelf/lib/src/server.dart:77,345`; related test `packages/dartvel_shelf/test/request_failure_answered_test.dart` | No test dedicated to the timeout value found |
| Reload workers gracefully (`octane:reload`) | Nothing in the server library (no SIGTERM/drain handling found); deploys swap a release and restart the unit | Missing | grep `ProcessSignal`, `gracefulShutdown` in `packages/dartvel_shelf/lib`; deploy is `tool/deploy_site_server.sh` | No in-process graceful reload command |
| Stop / status commands (`octane:stop`, `octane:status`) | OS process manager (systemd) | Different by design | `packages/dartvel_core/lib/src/infra/infra_manifest.dart` writes systemd timers | No Dartvel-level status command for a running web-server |
| Supervisor to keep it running | systemd units from the infra manifest; `dartvel infra provision` | Covered | `packages/dartvel_core/lib/src/infra/*.dart`; `packages/dartvel_cli/test/infra_command_test.dart`, `packages/dartvel_core/test/infra_plan_test.dart` | none |
| Container / request / config injection caveats (stale singletons) | Request state is zone-scoped (tenant, principal), not held in singletons | Different by design | `packages/dartvel_core/lib/src/tenancy/tenants.dart`; `DVApiPrincipal.actingAs` in `packages/dartvel_core/lib/src/auth/api_scopes.dart` | Static globals (e.g. `DVFlags`, registries) can still leak across requests by hand |
| Managing memory leaks (static arrays, monitor memory) | General Dart guidance | Not applicable | n/a | no framework tooling; per-process memory alarms live only on the server host |
| Concurrent tasks (`Octane::concurrently`) | `DV.Workers` bounded pool on isolate / web worker | Covered | `packages/dartvel_core/lib/src/compute/workers.dart`; `packages/dartvel_core/test/workers_test.dart` | none |
| Ticks and intervals (`Octane::tick`) | `DVScheduler.tick` for cron, with leases so one instance runs a job | Partial | `packages/dartvel_core/lib/src/scheduling/scheduler.dart`; `packages/dartvel_core/test/scheduler_test.dart`, `packages/dartvel_core/test/schedule_lease_test.dart`, `packages/dartvel_core/test/cron_test.dart` | Cron is minute-grained; sub-minute ticks are plain `Timer`, no framework API |
| Octane cache (fast in-memory cache shared by all workers) | `DVMemoryCacheAdapter` per isolate; Redis, memcached, database adapters | Partial | `packages/dartvel_core/lib/src/cache/adapters.dart`; `packages/dartvel_core/test/cache_adapters_test.dart`, `packages/dartvel_core/test/redis_cache_test.dart` | Memory adapter is not shared across isolates |
| Cache intervals (self-refreshing keys) | Nothing found | Missing | searched `interval` in `cache/` | Build with scheduler + cache by hand |
| Swoole tables (shared-memory tables across workers) | Nothing found | Missing | searched `Table`, `SharedMemory` in `dartvel_core/lib/src/memory`, `dartvel_shelf` (that folder is about device memory budgets) | No cross-isolate shared table |
| Custom Caddyfile, Docker / Sail variants of Octane | Not a concept here | Not applicable | n/a | none |

### Laravel Passport

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| OAuth2 server for the app (what it is, Passport vs Sanctum) | `DVOAuthProvider`: the app as an OAuth 2.1 provider | Covered | `packages/dartvel_core/lib/src/auth/oauth_provider.dart`; `packages/dartvel_core/test/oauth_provider_test.dart` (38 tests) | none |
| Install, keys, deploy keys, upgrade | Opaque tokens stored as SHA-256; no signing keys to deploy | Different by design | `packages/dartvel_core/lib/src/auth/oauth_provider.dart` header comment | No JWT access tokens |
| Token lifetimes | `codeLifetime` 1 min, `accessTokenLifetime` 1 h, `refreshTokenLifetime` 30 d, configurable | Covered | `packages/dartvel_core/lib/src/auth/oauth_provider.dart` | none |
| Override default models / routes | Endpoints are one class, registered when `dartvel.platformApi.oauth` is on | Partial | `packages/dartvel_core/lib/src/auth/oauth_endpoints.dart`; `packages/dartvel_core/lib/src/auth/platform_api_config.dart` | Fixed route paths; storage tables not swappable |
| Authorization code grant | Implemented with consent screen record | Covered | `packages/dartvel_core/lib/src/auth/oauth_provider.dart`, `packages/dartvel_core/lib/src/auth/oauth_endpoints.dart` (`/oauth/authorize`, `/oauth/token`); `packages/dartvel_core/test/oauth_provider_test.dart` | Consent UI is the app's to build |
| Managing clients (create / list / revoke) | `DV.Auth.oauthClients` management, policy-checked | Covered | `packages/dartvel_core/lib/src/auth/platform_api_management.dart`; `packages/dartvel_core/test/platform_api_management_test.dart` | none |
| Requesting / refreshing tokens | Refresh token rotated on use; reuse revokes the whole grant | Covered | `packages/dartvel_core/lib/src/auth/oauth_provider.dart`; `packages/dartvel_core/test/oauth_provider_test.dart` | none |
| Revoking tokens | RFC 7009 revocation endpoint; revoked client/consent/key stops tokens | Covered | `packages/dartvel_core/lib/src/auth/oauth_endpoints.dart` | none |
| Managing tokens (list a user's tokens) | Consent per client per tenant (`DVOAuthConsent`) | Partial | `packages/dartvel_core/lib/src/auth/oauth_provider.dart` | No per-user token listing API found |
| Purging tokens (`passport:purge`) | Nothing found | Missing | searched `purge`, `prune` in `auth/` | Expired rows stay |
| Authorization code grant with PKCE | PKCE S256 required for every client; `plain` refused | Covered | `packages/dartvel_core/lib/src/auth/oauth_provider.dart` header; `packages/dartvel_core/test/oauth_provider_test.dart` | none |
| Device authorization grant | Nothing found | Missing | searched `device_code` in `packages/*/lib` | Needed for TV/CLI clients |
| Password grant | Not offered (`unsupported_grant_type`) | Different by design | `packages/dartvel_core/lib/src/auth/oauth_endpoints.dart` | OAuth 2.1 drops it |
| Implicit grant | Not offered | Different by design | as the row above | OAuth 2.1 drops it |
| Client credentials grant | An API key's id and secret as a grant | Covered | `packages/dartvel_core/lib/src/auth/oauth_provider.dart`; `packages/dartvel_core/lib/src/auth/api_keys.dart`; `packages/dartvel_core/test/api_keys_test.dart` | none |
| Personal access tokens | `DVApiKeys` (shown once, hashed, expiry, rotate, revoke, audit, rate plans) | Covered | `packages/dartvel_core/lib/src/auth/api_keys.dart`; `packages/dartvel_core/test/api_keys_test.dart` (33 tests) | none |
| Protecting routes via middleware, passing the bearer token | `DVPlatformApi.authenticateRequest` on every generated route; `DVApiKeys.authentication` middleware | Covered | `packages/dartvel_core/lib/src/auth/platform_api.dart`, `packages/dartvel_core/lib/src/auth/api_keys.dart`; `packages/dartvel_core/test/platform_api_management_test.dart` | none |
| Token scopes: define, assign, check | `DVApiScopes` map scopes to policy actions; `DVApiPrincipal.permits`; refusal exception | Covered | `packages/dartvel_core/lib/src/auth/api_scopes.dart` | none |
| Default scope | Nothing found | Missing | searched `defaultScope` in `auth/` | Client must request scopes |
| SPA authentication | Session cookie principal for the app's own UI | Different by design | `packages/dartvel_core/lib/src/auth/session_authentication.dart`; `packages/dartvel_core/test/session_authentication_test.dart` | none |
| Events | Nothing found for token issued/revoked events | Missing | searched `auth/` for event hooks | Audit exists on API keys only (`DVApiKeys.audit`) |
| Testing helpers (`Passport::actingAs`) | `DVApiPrincipal.actingAs` zone helper | Covered | `packages/dartvel_core/lib/src/auth/api_scopes.dart` | none |

### Laravel Pennant

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Install, config, storage drivers (array, database) | Rule set in memory via `DVFlags.setRules`; compiled defaults | Partial | `packages/dartvel_core/lib/src/flags/flags.dart` | Nothing stores or publishes rule sets; Studio itself says "no rule publisher yet", an edit lives in one process (`packages/dartvel_flutter/lib/src/studio/studio_flags.dart`) |
| Define features | `@DVFlags()` class generates typed `Flags.<name>`; owner, expiry, default required | Covered | `packages/dartvel_core/lib/src/flags/flags.dart` (`DVFeatureFlag`); `packages/dartvel_cli/lib/src/generators/flag_generator.dart`; `packages/dartvel_cli/test/flag_generation_test.dart` | Expiry is mandatory, which is stricter than Laravel |
| Class-based features | The `@DVFlags` class is the declaration | Covered | `packages/dartvel_cli/lib/src/generators/flag_generator.dart` | none |
| Check a feature (`active`, `inactive`, `allAreActive`, `someAreActive` ...) | `flag.value` / generated accessor returns the typed value | Partial | `packages/dartvel_core/lib/src/flags/flags.dart` `T get value`; `packages/dartvel_core/test/flags_test.dart` | No multi-flag all/some helpers |
| Conditional execution (`when`, `unless`) | Plain `if` on a typed value | Different by design | n/a | none |
| `HasFeatures` trait on models | Subject is user, tenant or device from `DVFlagContext` | Covered | `packages/dartvel_core/lib/src/flags/flags.dart` `DVFlagSubject`, `DVFlagContext` | none |
| Blade `@feature` directive | Flags are read as a signal in widgets | Covered | `packages/dartvel_flutter/lib/src/flags/flag_signal.dart`; `packages/dartvel_flutter/test/flag_signal_test.dart` | none |
| Route middleware requiring features | Nothing found | Missing | searched `flags` in `middleware/`, `routing/` | Guard routes by hand |
| Intercepting checks (`before`) | Overrides first (debug builds only), then rules, then default | Different by design | `packages/dartvel_core/test/flags_test.dart` "resolution order", "a release build has no code path that reads an override" | Laravel `before` kill-switch is done by editing rules |
| In-memory cache within a request, `flushCache` | Settle mode: `immediately` or `onNextLaunch` pins first answer | Covered | `packages/dartvel_core/lib/src/flags/flags.dart` `DVFlagSettle`; `packages/dartvel_core/test/flags_test.dart` group "settle" | none |
| Scope: for, global, default scope, nullable scope | `DVFlagContext` + `DVFlags.context`; null subject holds the default and does not roll | Covered | `packages/dartvel_core/test/flags_test.dart` "a rollout with no subject holds the default" | none |
| Serializing / identifying scope | Not needed; bucket is SHA-256 of `key:subject` | Different by design | `packages/dartvel_core/test/flags_test.dart` group "the bucket" | none |
| Rich values (string, int, double, enum) | Typed flags | Covered | `packages/dartvel_core/test/flags_test.dart` "int, double, String and enum flags" | Wrong-typed rule holds the default |
| Percentage rollouts (Lottery) | Deterministic 10,000-bucket rollout; raising never drops anyone | Covered | `packages/dartvel_core/test/flags_test.dart` "raising a percentage never drops anyone" | Different from Pennant: not random-then-stored |
| Targeting rules (user, team attributes) | Targets by platform, tenant, role, locale, app version, attribute | Covered | `packages/dartvel_core/lib/src/flags/flags.dart` `DVFlagTarget`; `packages/dartvel_core/test/flags_test.dart` group "targeting" | none |
| Retrieve multiple / all features | `DVFlags.declared`, Studio Flags screen, `dartvel flags list` | Covered | `packages/dartvel_cli/test/flags_command_test.dart` | none |
| Eager loading values | Rules are local, nothing to load | Different by design | n/a | none |
| Updating values: activate, deactivate, forget, for everyone | Edit the rule set | Partial | `packages/dartvel_flutter/lib/src/studio/studio_flag_rules.dart`, `packages/dartvel_flutter/lib/src/studio/studio_flags.dart` | No per-scope stored activation; edits not persisted or published (above) |
| Purging features (`pennant:purge`) | `dartvel flags prune` lists expired flags and code still reading them | Partial | `packages/dartvel_cli/test/flags_command_test.dart` "prune lists the flags past expiry" | Reports only, nothing stored to purge |
| Testing: redefine a feature | `DVFlags.withOverrides` zone-scoped, not leaking between tests | Covered | `packages/dartvel_core/test/flags_test.dart` "overrides are scoped to the callback" | none |
| Custom drivers (Redis, external flag service) | Rule set is plain JSON (`DVFlagRules.fromJson`) | Partial | `packages/dartvel_core/test/flags_test.dart` "round-trips through JSON" | No driver interface and no sync source shipped |
| Events (retrieved, resolved, unknown feature, updated) | `onExposure`, `onDiagnostic`, expiry reporting, consent gating | Covered | `packages/dartvel_core/test/flags_test.dart` group "expiry and exposure"; `packages/dartvel_core/test/product_analytics_test.dart` | none |

### Laravel Pint

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Opinionated style fixer, zero config | `dart format` (SDK) plus `analysis_options.yaml` lints | Different by design | `analysis_options.yaml` | No Dartvel-branded formatter command |
| Run on files / dirs, `--test`, `--dirty`, `--diff`, `--repair`, `--parallel` | `dart format` flags; no `dartvel format` | Different by design | none in `packages/dartvel_cli/lib/src/commands/` | Git-aware modes are not provided |
| Presets and rules in `pint.json` | `analysis_options.yaml` rules | Different by design | `analysis_options.yaml` | none |
| Exclude files/folders | `analyzer.exclude` | Different by design | `analysis_options.yaml` | none |
| Framework-specific rules (Blade formatting etc.) | `dvFindConventionIssues` checks DV-CONV rules; `dartvel build --strict` turns them into errors; `dartvel migrate-code` rewrites old code | Partial | `packages/dartvel_cli/lib/src/analysis/conventions_check.dart`; `packages/dartvel_cli/test/conventions_check_test.dart`; `packages/dartvel_cli/lib/src/commands/build_command.dart` | Checks report; no auto-fix for convention findings |
| CI step to lint and commit fixes | Left to CI config; repo CI scripts in `tool/ci/` | Different by design | `tool/ci/` | none |

### Laravel Precognition

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Precognitive request: run middleware and validation, skip the controller | Nothing found | Missing | searched `precognit`, `Precognition` across `packages/` | No dry-run request mode |
| Live validation without duplicating rules (Vue / React / Alpine helpers) | Client and server share the same Dart code, so rules need no duplication; `@DVModel.validate` (min, max, minLength, maxLength, pattern) | Different by design | `packages/dartvel_core/lib/src/annotations/annotations.dart`; `packages/dartvel_flutter/lib/dartvel_flutter.dart` `DVForm` | Model rules only checked by Studio and the data API (`packages/dartvel_core/lib/src/admin/model_data_api.dart`), not by generated backend functions per the annotation comment |
| Form object: `validate(field)`, `errors`, `valid/invalid`, `processing`, debounce | `DVForm<T>` shows the field a refused submit named | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart`; `packages/dartvel_flutter/test/form_edit_test.dart`, `packages/dartvel_flutter/test/form_accessibility_test.dart` | No per-field debounced validate-as-you-type against the server |
| Validate wizard steps (`only`) | Nothing found | Missing | searched `DVForm` | Needs per-field server validation first |
| Array wildcard validation | Nothing found | Missing | n/a | none |
| Customise rules for precognitive vs final (`isPrecognitive`) | Nothing found | Missing | n/a | none |
| File uploads skipped during validation | Nothing found | Missing | n/a | none |
| Skip side-effects in middleware for precognitive requests | Nothing found | Missing | n/a | none |
| Configure Axios | Not applicable, no Axios | Not applicable | n/a | none |
| Testing (`withPrecognition`, `assertSuccessfulPrecognition`) | Nothing found | Missing | n/a | none |

### Laravel Prompts

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Text, textarea, number, password prompts with placeholder, default, hint, required, validate | Plain `stdin.readLineSync` in three commands | Missing | `packages/dartvel_cli/lib/src/commands/privacy_command.dart`, `packages/dartvel_cli/lib/src/commands/init_command.dart`, `packages/dartvel_cli/lib/src/commands/dev_command.dart`; no prompt library in `packages/dartvel_cli/pubspec.yaml` | No reusable prompt API for a Dartvel CLI app |
| Confirm, select, multiselect, suggest, search, multisearch, autocomplete, pause | Nothing found | Missing | as the row above | none |
| Transform input before validation, forms with back navigation | Nothing found | Missing | as the row above | none |
| Notes, info, warning, error, alert, callouts, tables | `Logger.log` / `Logger.error` prefix lines | Missing | `packages/dartvel_cli/lib/src/utils/logger.dart` | none |
| Spinner, progress bar, task with streaming log, stream, terminal title, clear | Nothing found | Missing | searched `spinner`, `progress` in `dartvel_cli/lib` (only web splash progress) | none |
| Fallbacks for unsupported terminals | Launch negotiation offers terminal when no display exists | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart` `dvTerminalFallbackPrompt`; `packages/dartvel_flutter/test/launch_negotiation_test.dart` | Decides where to start; draws no terminal widgets I could find |
| Testing prompts (`expectsPrompts*`) | Nothing found | Missing | n/a | none |

### Laravel Pulse

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Install, dashboard at `/pulse`, authorization gate | Studio Operations section behind Studio access | Partial | `packages/dartvel_flutter/lib/src/studio/studio_operations.dart`; `packages/dartvel_core/lib/src/admin/studio_access.dart` | Studio screen shows SLOs, alerts, incidents, status page only |
| Servers card (CPU, memory, disk via `pulse:check`) | Process health and Prometheus metrics endpoint | Partial | `packages/dartvel_core/lib/src/observability/metrics.dart`, `packages/dartvel_core/lib/src/observability/health.dart`; tests `packages/dartvel_core/test/process_health_test.dart`, `packages/dartvel_core/test/health_endpoint_test.dart`, `packages/dartvel_core/test/metrics_access_test.dart` | No built-in server-resource dashboard; scrape with Prometheus |
| Application usage (top users by requests, jobs, slow requests) | Usage meters per tenant | Partial | `packages/dartvel_core/lib/src/metering/meters.dart`; `packages/dartvel_core/test/usage_meters_test.dart` | Not per-user top lists; no card |
| Exceptions card (grouped, frequency) | Crash reporting with grouping and symbolication | Covered | `packages/dartvel_core/lib/src/crashes/`; `packages/dartvel_core/test/crash_ingest_test.dart`, `packages/dartvel_core/test/crash_server_test.dart` | Covers crashes incl. clients |
| Queues card (queued, processing, failed throughput) | `dartvel queue failed/retry/flush` commands | Partial | `packages/dartvel_cli/lib/src/commands/queue_command.dart` | No throughput stats or dashboard |
| Slow requests / slow jobs / slow queries / slow outgoing requests cards with thresholds | HTTP duration histograms; DB calls as OTel spans with `db.client.operation.duration` | Partial | `packages/dartvel_core/test/router_metrics_series_test.dart`, `packages/dartvel_core/lib/src/observability/database_telemetry.dart`, `packages/dartvel_core/test/otel_instrumentation_test.dart` | Data is emitted; no threshold list or per-route card in the product |
| Cache hits / misses card | Nothing found | Missing | searched `cache/` for hit counters | none |
| Recorders: sampling, ignore patterns, grouping regex, per-path thresholds | Log sampling and caps exist; no recorder concept | Partial | `packages/dartvel_core/lib/src/observability/log_config.dart`, `packages/dartvel_core/lib/src/observability/tracing.dart`; `packages/dartvel_core/test/dv_log_shipping_test.dart` | Per-pattern thresholds and grouping not found |
| Filtering entries | Nothing found | Missing | n/a | none |
| Custom cards and `Pulse::record` aggregates | `DV.Meters` for usage; custom Studio screens are source changes | Partial | `packages/dartvel_core/lib/src/metering/meters.dart` | No pre-aggregated bucket store |
| Performance: separate DB, Redis ingest, trimming | Telemetry ships over OTLP to a collector | Different by design | `packages/dartvel_core/lib/src/observability/otlp.dart`, `packages/dartvel_core/lib/src/observability/open_telemetry.dart`; `packages/dartvel_core/test/open_telemetry_config_test.dart` | Needs an external backend |
| Alerting and SLOs (beyond Pulse) | Service levels, error budgets, alert rules, incidents, public status page | Covered | `packages/dartvel_core/lib/src/alerting/`; `packages/dartvel_flutter/test/studio_operations_test.dart` | Exceeds Pulse |

### Laravel Reverb

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| First-party WebSocket server | WebSocket upgrade handler in dartvel_shelf; `WsManager` and rooms in core | Partial | `packages/dartvel_shelf/lib/src/web_socket.dart`; `packages/dartvel_core/lib/src/websocket/ws.dart` | `WsManager` not referenced by any test; generated backend says "The server has no WebSocket" (`packages/dartvel_cli/lib/src/generators/backend_generator.dart`) |
| Broadcasting events and channels (public, private, presence) | `DVModelSync` (`Model.watch`), `DVPresence` with heartbeats and expiry | Partial | `packages/dartvel_core/lib/src/sync/model_sync.dart`, `packages/dartvel_core/lib/src/sync/presence.dart`; `packages/dartvel_core/test/model_sync_test.dart`, `packages/dartvel_core/test/presence_test.dart` | Tests use a loopback transport; no shipped network transport found |
| Pusher-protocol compatibility / Echo | Nothing found | Missing | searched `pusher` in `packages/` | none |
| Realtime for the web client over HTTP | GraphQL subscriptions over Server-Sent Events | Covered | `packages/dartvel_cli/lib/src/generators/backend_generator.dart`; `packages/dartvel_core/test/graphql_subscriptions_test.dart` | SSE, one-way |
| Installation / `reverb:install` / `install:broadcasting` | Nothing found | Missing | n/a | none |
| Application credentials, multiple apps | Nothing found | Missing | n/a | none |
| Allowed origins | `allowedOrigins` check on WebSocket upgrade | Covered | `web_socket.dart:43-53`; `packages/dartvel_shelf/test/websocket_test.dart` (11 tests) | none |
| SSL for WebSocket | Server `TlsConfig` | Partial | `packages/dartvel_shelf/lib/src/server.dart` | none beyond HTTPS |
| `reverb:start` host/port, debug, restart | Part of the app binary; no separate command | Different by design | n/a | none |
| Monitoring (connections, messages in Pulse) | Nothing found | Missing | n/a | none |
| Production tuning: open files, event loop, ports, nginx proxy | Not documented in code | Missing | n/a | none |
| Horizontal scaling (Redis pub/sub between servers) | `DVModelSyncTransport` interface says "WebSocket fanout, Redis pub/sub" | Missing | `packages/dartvel_core/lib/src/sync/model_sync.dart`; no Redis pub/sub client found (`'SUBSCRIBE'`, `'PUBLISH'` absent) | Interface only |
| Events (channel created/removed, message sent/received) | Heartbeat ping handling only | Missing | `web_socket.dart:181` | none |

### Laravel Sail

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Docker dev environment (`sail install`, `up`, `stop`) | `dartvel dev` runs the app and a dev server directly on the host | Different by design | `packages/dartvel_cli/lib/src/commands/dev_command.dart` | No containerised dev stack |
| Run php/composer/artisan/node inside container | Not needed | Not applicable | n/a | none |
| Bundled services (MySQL, Redis, Meilisearch, Mailpit, S3-compatible store, Selenium) | None bundled; adapters exist for Redis, memcached, Meilisearch, Postgres, SQLite | Missing | adapters under `packages/dartvel_core/lib/src/cache/`, `search/`, `database/` | You start your own services |
| `sail test`, Dusk | `dartvel test`, `dart test`, browser tests in `packages/dartvel_cli/test/*_browser_test.dart` | Covered | `packages/dartvel_cli/lib/src/commands/test_command.dart`; `packages/dartvel_cli/test/test_command_test.dart` | none |
| Mail preview (Mailpit) | `DVMemoryMailProvider` records mail | Partial | `packages/dartvel_core/lib/dartvel.dart` | No web inbox UI |
| Shell, tinker | `dartvel sh` runs a cross-platform command; `dartvel task` runs pubspec tasks; no REPL | Missing | `packages/dartvel_cli/lib/src/commands/shell_command.dart` (`ShCommand`, `TaskCommand`) | No tinker-style REPL with the app loaded |
| PHP / Node version switching | Toolchain detection, `dartvel doctor` | Partial | `packages/dartvel_cli/lib/src/utils/toolchain.dart`, `packages/dartvel_cli/lib/src/commands/doctor_command.dart` | none |
| Share site publicly (`sail share`) | Preview app link and QR pairing for devices on the LAN | Partial | `packages/dartvel_core/lib/src/devclient/preview_app_link.dart`; `packages/dartvel_cli/test/dev_preview_link_test.dart` | LAN pairing, no public tunnel |
| Xdebug | Dart DevTools via Flutter | Not applicable | n/a | none |
| Customization (publish Dockerfiles) | Not applicable | Not applicable | n/a | none |

### Laravel Sanctum

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Install (`install:api`) | `dartvel.platformApi` block in pubspec | Covered | `packages/dartvel_core/lib/src/auth/platform_api_config.dart` | none |
| Issue API tokens (`createToken`, shown once, hashed) | `DVApiKeys.issue`: SHA-256 stored, secret shown once | Covered | `packages/dartvel_core/lib/src/auth/api_keys.dart`; `packages/dartvel_core/test/api_keys_test.dart` | none |
| Token abilities (`tokenCan`, `abilities` middleware) | Scopes mapped to policy actions; `permits(action)` | Covered | `packages/dartvel_core/lib/src/auth/api_scopes.dart`; `packages/dartvel_core/test/platform_api_management_test.dart` | none |
| Protect routes with the guard | Authentication stage on every generated route | Covered | `packages/dartvel_core/lib/src/auth/platform_api.dart`, `packages/dartvel_core/lib/src/auth/session_authentication.dart`; `packages/dartvel_core/test/session_authentication_test.dart` | none |
| Revoke tokens | `revoke(id)`, audited | Covered | `packages/dartvel_core/lib/src/auth/api_keys.dart` | none |
| Token expiration and pruning (`sanctum:prune-expired`) | `expiresAt` per key; `rotate` | Partial | `api_keys.dart:43,351` | No prune command |
| SPA cookie authentication, CSRF, CORS credentials | Cookie sessions, CSRF on every mutating method, credentialed origin list | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart` (`DVSessionCookie`), `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart`, `packages/dartvel_core/lib/src/http/credentialed_origins.dart`; `packages/dartvel_core/test/session_cookie_local_http_test.dart`, `packages/dartvel_core/test/auth_sessions_test.dart` | none |
| Stateful domains config | Session-scope host declaration | Covered | `packages/dartvel_core/lib/src/auth/session_scope.dart`; `packages/dartvel_core/test/session_scope_test.dart` | none |
| Private broadcast channel auth for SPAs | Nothing found | Missing | n/a | Depends on the Reverb row |
| Mobile app token login | Session issue plus API key; native clients use session tokens | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart` (`DVIssuedSession`) | none |
| Per-token rate limits | `DVApiRatePlan` and `rateLimit` middleware | Covered | `api_keys.dart:147,472`; `packages/dartvel_core/test/api_keys_test.dart` | Beyond Sanctum |
| Testing (`Sanctum::actingAs`) | `DVApiPrincipal.actingAs` | Covered | `packages/dartvel_core/lib/src/auth/api_scopes.dart` | none |
| Overriding the token model | Nothing found | Missing | n/a | none |

### Laravel Scout

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Install, queueing index updates, unique jobs | Not found | Missing | searched `Searchable` observers in generators | No model observer keeps a hosted index synced |
| Configuring searchable data (`toSearchableArray`) | `@DVModel.searchableField()` marks fields | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`; `packages/dartvel_cli/lib/src/generators/model_generator.dart`; `packages/dartvel_cli/test/search_model_generation_test.dart` | Bare `@DVSearchable` is deprecated |
| Database engine (SQL search, PostgreSQL full-text) | SQLite and Postgres providers | Covered | `packages/dartvel_core/lib/dartvel.dart` `DVSqliteSearchProvider`; `packages/dartvel_core/lib/src/search/postgres_search.dart`; `packages/dartvel_core/test/sqlite_search_test.dart`, `packages/dartvel_core/test/postgres_search_test.dart` | none |
| Collection engine | `DVInMemorySearchProvider` | Covered | `packages/dartvel_core/lib/dartvel.dart` | none |
| Algolia, Meilisearch (and OpenSearch) | Query-side providers | Partial | `packages/dartvel_core/lib/dartvel.dart:1167,1265,1356`; `packages/dartvel_core/test/hosted_search_test.dart`, `packages/dartvel_core/test/meilisearch_request_test.dart`, `packages/dartvel_core/test/meilisearch_live_test.dart`, `packages/dartvel_core/test/opensearch_live_test.dart` | Provider interface has only `query`; no indexing/import calls |
| Typesense, Turbopuffer | Nothing found | Missing | searched `typesense`, `turbopuffer` | none |
| Batch import, add, update, remove records, pause indexing, conditional searchability | Nothing found for hosted engines | Missing | `DVSearchProvider` has only `query` (`packages/dartvel_core/lib/dartvel.dart`) | SQL providers search live tables so need none |
| Searching: where clauses, pagination | Typed facets, pages, highlights, facet counts | Covered | `DVSearchResultPage` (`packages/dartvel_core/lib/dartvel.dart`); `packages/dartvel_core/test/search_provider_tuning_test.dart` | none |
| Semantic and hybrid search, embeddings | Vector index, chunking, embedder interface, budgets, backfill, hybrid mode | Covered | `packages/dartvel_core/lib/src/search/semantic_search.dart`; `packages/dartvel_core/test/semantic_search_test.dart`, `packages/dartvel_core/test/latent_semantic_embedder_test.dart` | Beyond Scout |
| Typo tolerance, synonyms, highlights config | `DVSearchTuning` | Covered | `packages/dartvel_core/lib/src/search/search_tuning.dart`; `packages/dartvel_core/test/search_tuning_test.dart` | none |
| Tenant scoping of search | Scope goes into the query | Covered | `packages/dartvel_core/test/search_tenant_scope_test.dart` | none |
| Soft deletes, customising engine queries | Nothing found | Missing | n/a | none |
| Custom engines | Implement `DVSearchProvider` | Covered | `packages/dartvel_core/lib/dartvel.dart` | none |

### Laravel Socialite

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Providers: Facebook, X, LinkedIn, Google, GitHub, GitLab, Bitbucket, Slack | Presets: Google, GitHub, GitLab (self-host), Bitbucket, Microsoft; generic config for others | Partial | `packages/dartvel_core/lib/src/auth/oauth2.dart`; `packages/dartvel_core/test/oauth2_test.dart` "provider presets" | No Facebook, X, LinkedIn, Slack, Apple presets |
| Redirect and callback flow (authorization code with PKCE and state) | `DVOAuth2Client.createAuthorization`, `exchangeCode` | Covered | `packages/dartvel_core/lib/src/auth/oauth2.dart`; `packages/dartvel_core/test/oauth2_test.dart` (state mismatch refused before request) | none |
| Retrieve user details (`user`, `userFromToken`) | `fetchUserInfo` | Covered | `packages/dartvel_core/lib/src/auth/oauth2.dart`; `packages/dartvel_core/test/oauth2_test.dart` group "fetchUserInfo" | Raw profile map |
| Access scopes, optional parameters | Per-call scope override; extra params | Covered | `packages/dartvel_core/test/oauth2_test.dart` "honours a per-call scope override" | none |
| Stateless auth | Verifier and state supplied by caller | Partial | `packages/dartvel_core/lib/src/auth/oauth2.dart` | No explicit stateless mode found |
| Slack bot tokens | Nothing found | Missing | n/a | none |
| Community driver ecosystem | Generic `DVOAuth2Config` | Partial | `packages/dartvel_core/lib/src/auth/oauth2.dart` | none |
| Testing (`Socialite::fake`) | Client takes an injectable HTTP layer | Partial | `packages/dartvel_core/test/oauth2_test.dart` | No `fake()` helper |
| Beyond Socialite | SAML, LDAP, WebAuthn, Web3 sign-in | Covered | `packages/dartvel_core/lib/src/auth/saml.dart`, `packages/dartvel_core/lib/src/auth/ldap.dart`, `packages/dartvel_core/lib/src/auth/webauthn.dart`, `packages/dartvel_core/lib/src/auth/web3.dart`; matching tests | none |

### Laravel Telescope

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Debug dashboard at `/telescope` with entry browser | Nothing like a per-request entry browser | Missing | searched Studio dir for logs/traces screens | Studio has no logs or traces viewer |
| Dashboard authorization gate | Studio access check | Covered | `packages/dartvel_core/lib/src/admin/studio_access.dart`; `packages/dartvel_core/test/admin_server_test.dart` | For Studio, not a debug tool |
| Local-only install | `/_dartvel/logs` and `/_dartvel/traces` off unless the process opts in | Covered | `packages/dartvel_core/lib/src/observability/observability.dart`; `packages/dartvel_core/test/diagnostics_endpoints_test.dart` ("is not there unless the process opted in") | none |
| Data pruning | Bounded recent buffers | Covered | `observability.dart:54,213` | none |
| Filtering entries and batches | Log level and sampling config | Partial | `packages/dartvel_core/lib/src/observability/log_config.dart`; `packages/dartvel_core/test/dv_log_test.dart` | No entry filter closure |
| Tagging entries | Span attributes | Partial | `packages/dartvel_core/lib/src/observability/tracing.dart`; `packages/dartvel_core/test/tracing_test.dart` | none |
| Request watcher | HTTP server spans and metrics | Partial | `packages/dartvel_core/lib/src/observability/tracing_middleware.dart`; `packages/dartvel_core/test/tracing_middleware_test.dart`, `packages/dartvel_core/test/request_telemetry_test.dart` | No request/response body capture |
| Query watcher (SQL, time, slow tag) | DB spans with statement and literals removed | Partial | `packages/dartvel_core/lib/src/observability/database_telemetry.dart` | Bindings deliberately not recorded; no slow tag |
| Exception watcher | Crash capture | Covered | `crashes/`; `packages/dartvel_core/test/crash_reporting_test.dart` | none |
| Log watcher | Log buffer, file, shipping | Covered | `packages/dartvel_core/lib/src/observability/logging.dart`, `packages/dartvel_core/lib/src/observability/log_file.dart`, `packages/dartvel_core/lib/src/observability/log_shipping.dart`; `packages/dartvel_core/test/dv_log_test.dart`, `packages/dartvel_core/test/dv_log_file_test.dart`, `packages/dartvel_core/test/dv_log_shipping_test.dart` | none |
| Job, batch, schedule, command watchers | `dartvel queue failed`; scheduler failures (`DVScheduledFailure`) | Partial | `packages/dartvel_cli/lib/src/commands/queue_command.dart`; `packages/dartvel_core/lib/src/scheduling/scheduler.dart` | No recorded history browser |
| Mail, notification watchers | In-memory providers record sends | Partial | `DVMemoryMailProvider`, `DVMemoryNotificationProvider` in `packages/dartvel_core/lib/dartvel.dart` | Test aid, not a browsable log |
| Cache, Redis, event, gate, model, view, HTTP client, dump watchers | Nothing found | Missing | n/a | none |
| CLI access to telemetry | `dartvel logs`, `dartvel traces`, `dartvel metrics` | Covered | `packages/dartvel_cli/lib/src/commands/observability_commands.dart` | none |
| User avatars, CSP nonce | Not applicable | Not applicable | n/a | none |

### Laravel Valet

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| macOS minimal local server with Nginx and DnsMasq, `*.test` domains | `dartvel dev` serves one app on localhost | Different by design | `packages/dartvel_cli/lib/src/commands/dev_command.dart` | No domain-based multi-app host; Valet is macOS-only |
| `park`, `link`, `unlink`, `links`, `forget`, `paths` | Nothing found | Missing | n/a | none |
| Secure sites with TLS (`secure`) | Dev client certificate pinned to the pairing key | Partial | `packages/dartvel_core/lib/src/devclient/dev_client_certificate.dart`, `packages/dartvel_core/lib/src/devclient/dev_client_tls.dart` | For device pairing, not browser trust |
| Per-site PHP versions, `isolate` | Not applicable | Not applicable | n/a | none |
| Share sites (ngrok, Expose, cloudflared) | Preview app link on LAN | Partial | `packages/dartvel_core/lib/src/devclient/preview_app_link.dart` | No public tunnel |
| Site environment variables (`.valet-env.php`) | Declared secrets resolved per environment | Covered | `packages/dartvel_core/lib/src/secrets/`; `packages/dartvel_cli/lib/src/commands/deploy_command.dart` `--environment` | none |
| Proxy services (`proxy`) | Host routing in the adoption helper | Partial | `packages/dartvel_cli/lib/src/adoption/host_router.dart` | Different purpose |
| Custom drivers for other frameworks / CMSs | Not a concept; `dartvel init` in an existing project and `dartvel import` (OpenAPI/Postman to Dartvel source) are the nearest | Different by design | `packages/dartvel_cli/lib/src/commands/adopt_command.dart`, `packages/dartvel_cli/lib/src/commands/import_command.dart` | none |
| Other commands (`start`, `stop`, `restart`, `log`, `diagnose`, `trust`) | `dartvel doctor` | Partial | `packages/dartvel_cli/lib/src/commands/doctor_command.dart` | none |

## Laravel products (not framework features)


### Products

| Product | What it is | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|---|
| Laravel Cloud | Fully managed platform: compute, DBs, caches, queues, previews, scale to zero, edge (cloud.laravel.com/docs) | Dartvel Cloud client/protocol (`build --cloud`, `deploy --store --cloud`, `key cloud`); branch previews (`dartvel deploy --preview`); deploy to Firebase, Vercel, Netlify, Cloudflare | Different by design | `packages/dartvel_core/lib/src/cloud/cloud_protocol.dart`; `packages/dartvel_cli/lib/src/cloud/`; tests `packages/dartvel_cli/test/cloud_build_test.dart`, `packages/dartvel_cli/test/key_cloud_test.dart`, `packages/dartvel_cli/test/preview_lifecycle_command_test.dart`, `packages/dartvel_core/test/cloud_protocol_test.dart` | Only the client and protocol live in this repo; the Cloud service and dartvel.dev hosting run elsewhere (private `dartvel_enterprise`, not read). Dartvel Cloud is a build and store-deploy service, not a general host with databases and autoscaling. |
| Forge | Server management: provision VPS, install Nginx/PHP/DB, zero-downtime deploys, SSL, queues, cron (laravel.com/forge) | `dartvel infra plan`, `provision`, `check` over SSH from a manifest; `tool/deploy_site_server.sh` for the site | Different by design | `packages/dartvel_core/lib/src/infra/`; `packages/dartvel_cli/test/infra_command_test.dart`, `packages/dartvel_cli/test/infra_ssh_host_test.dart`; `packages/dartvel_core/test/infra_plan_test.dart` | No hosted dashboard or cloud-provider account link; SSL/Nginx scope not verified here |
| Vapor | Serverless Laravel on AWS (queues, assets, DNS, rollbacks); closed to new sign-ups per its site | `dartvel deploy --functions` builds per-function artifacts for Lambda, Cloud Run, containers, edge | Different by design | `packages/dartvel_cli/lib/src/deploy/function_deploy.dart`; `packages/dartvel_cli/test/function_deploy_test.dart` | Produces artifacts; calling a cloud needs credentials (stated in file); no managed AWS stack |
| Nova | Admin panel for Eloquent models: CRUD resources, actions, filters, lenses, metrics, custom tools | Studio: model designer, record editing, page builder, generated data API `/_dartvel/data/<Model>`, grants | Different by design | `packages/dartvel_core/lib/src/admin/` (`packages/dartvel_core/lib/src/admin/model_data_api.dart`, `packages/dartvel_core/lib/src/admin/studio_api.dart`); `packages/dartvel_core/test/admin_server_test.dart`, `packages/dartvel_core/test/studio_model_design_test.dart`; `packages/dartvel_flutter/lib/src/studio/` | Studio records and rules exist; Nova-style actions, filters, lenses, metric cards and custom tools were not found. Studio is also a design tool, which Nova is not. |
| Herd | Native macOS/Windows local PHP dev app with Nginx, DNS, one-click databases | `dartvel doctor` and `dartvel dev` | Not applicable | `packages/dartvel_cli/lib/src/commands/doctor_command.dart` | Dartvel does not manage local runtimes or databases |
| Nightwatch | Hosted monitoring for Laravel: exceptions, requests, queries, jobs, logs, alerts | OTLP export, Prometheus metrics, crash reporting, alert rules, SLOs, incidents, status page; `dartvel logs/traces/metrics` | Different by design | `packages/dartvel_core/lib/src/observability/`, `alerting/`, `crashes/`; `packages/dartvel_flutter/test/studio_operations_test.dart`, `packages/dartvel_core/test/open_telemetry_config_test.dart` | No hosted event store or timeline UI; ships telemetry to your own backend |
| Inertia | Glue to build SPAs on a server router without an API (pages, props, forms, SSR) | One Dartvel codebase: generated typed client, server-rendered first frame, Flutter takes over | Different by design | `packages/dartvel_core/lib/src/web/ssr_first.dart`, `packages/dartvel_core/lib/src/web/page_data.dart`; `packages/dartvel_shelf/test/render_parity_test.dart`, `packages/dartvel_shelf/test/ssr_document_cache_test.dart` | No JS frontend/backend bridge needed or offered |
| Spark | Recurring billing for SaaS: plans, billing portal, PDF invoices, Stripe or Paddle | `DV.Billing`: Stripe, Paddle, Paystack, Flutterwave, subscription lifecycle, trials, usage billing, invoices | Different by design | `packages/dartvel_core/lib/src/billing/`; `packages/dartvel_core/test/stripe_billing_test.dart`, `packages/dartvel_core/test/paddle_billing_test.dart`, `packages/dartvel_core/test/billing_trial_test.dart`, `packages/dartvel_core/test/billing_invoices_test.dart`, `packages/dartvel_core/test/billing_usage_test.dart` | No prebuilt billing portal UI or PDF invoice found |
