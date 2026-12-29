# Laravel parity audit

The short version, one row per feature people reach for, is [`docs/compare/laravel.md`](compare/laravel.md).

Audited against **Laravel 13.x** (laravel.com/php/docs, the current stable line; docs read on 10 Dec 2026). First pass: Dartvel at `main` commit `7aaf35cfe` (release 3.50.4). Refreshed on 15 Dec 2026 against `main` commit `7c1a5f691` (release 3.50.6 plus what is listed as Unreleased in `CHANGELOG.md`); 222 commits landed in between. laravel.com now also lists Laravel Rust and Laravel Go (both 0.x); they are not audited here.

## Summary

**Question: have we covered every single Laravel feature? No.**

1465 Laravel features were checked, one table row each, against the code and tests in this repo (not the README):

| Status | Rows | Share | First pass |
|---|---|---|---|
| Covered (shipped, evidence in code) | 501 | 34% | 432 |
| Partial (some of it exists) | 327 | 22% | 320 |
| Different by design (Dartvel's own equivalent) | 187 | 13% | 185 |
| Missing | 388 | 26% | 465 |
| Not applicable (for example Blade, PHP tooling) | 62 | 4% | 62 |

Covered plus Different by design is about 47% of rows (it was 42%). A little over a quarter is Missing (it was a third). The first pass reported 1464 rows; a recount of the file finds 1465, one extra Missing row under First-party packages, so the first-pass Missing figure of 465 was one low.

A row is one Laravel feature, so rows are not equal in weight: a missing model query API counted as one row but blocked most real apps. That is the biggest change since the first pass. Ten items the first pass called the biggest gaps have been built, each with tests in the repo:

- Model query API (`Order.where(...)`, `orderBy`, `first`, `count`, `exists`, `sum`, `avg`, `min`, `max`), relation paths in queries, and relationships (belongs-to, has-many, `include`, foreign keys).
- Request validation: `DVRule`, one error bag, a typed 422, rules on model fields and on backend-function parameters.
- Password reset by an e-mailed link, e-mail verification at sign-up, signed links.
- Real SQL transactions with savepoints and deadlock retry (SQLite, PostgreSQL, MySQL).
- Pagination of database reads (`paginate`, `simplePaginate`, `cursorPaginate`) and paged GraphQL lists.
- Key/value session, flash data and old input (`DV.Session`), and a Redis session store.
- Application middleware with arguments, a response stage, groups, a global list and exclusions.
- An application event dispatcher (`DV.Events`, queued and after-commit listeners) and model observers.
- Queue scheduling: delayed jobs, backoff, retry deadline, unique jobs, pause and resume (memory and database queues).
- Typed columns, created indexes and foreign keys in the generated schema; hosted search indexing from model saves; model sync and presence across servers over Redis.

The strong areas are the ones a Flutter-first framework would build for itself: auth (sessions, MFA, OAuth, passkeys verifier, SAML, API keys, password reset, verification), cache, file storage, localization, scheduling, queues with several brokers, HTTP client, AI adapters, search providers, billing providers, observability, build and deploy.

What is still missing is narrower. The things a Laravel developer reaches for that Dartvel still lacks:

1. Migrations as files: no `up`/`down`, no status, no rollback. Schema is declarative only.
2. The rest of the query and relationship surface: joins, `groupBy`, `chunk`/`lazy`, `pluck`, `select`/`distinct`, update and delete by query, `firstOrCreate`, scopes, one-to-one, many-to-many, polymorphic and through relations, `withCount`, relationship writes (`attach`, `sync`).
3. Middleware that runs after the response is sent (terminable), `signed` and `verified` as middleware keys, and a per-route rate-limit budget.
4. Mail and notifications: queued mail, a mailable or Markdown layer, a database notification inbox. (Attachments, cc, bcc and reply-to were built on 24 December.)
5. Test tooling: an in-process HTTP test client, database assertions, factories that persist.
6. A service container beyond `DV.global`: factory, scoped, contextual and tagged bindings.
7. Job chains and batches, job middleware, per-job timeout, encrypted jobs, and delayed or unique jobs on the Redis, SQS, AMQP, Kafka and Pub/Sub adapters.
8. Broadcasting arbitrary events, per-channel authorisation, and Echo or Pusher compatibility.
9. Exception report and render hooks, per-status error pages.
10. App-defined CLI commands, more `make:*` generators, a REPL.

Dartvel also has features Laravel does not (offline-first models, sync, native and embedded targets, Studio). This document counts Laravel's side only.

### Rows per area

| Area | Covered | Partial | Different by design | Missing | Not applicable | Rows |
|---|---|---|---|---|---|---|
| Getting started and architecture | 52 | 40 | 31 | 30 | 5 | 158 |
| The basics | 88 | 42 | 35 | 37 | 15 | 217 |
| Digging deeper | 103 | 68 | 23 | 93 | 11 | 298 |
| Security | 41 | 17 | 5 | 14 | 1 | 78 |
| Database | 38 | 26 | 13 | 53 | 3 | 133 |
| Eloquent | 34 | 15 | 18 | 45 | 8 | 120 |
| AI | 15 | 27 | 10 | 33 | 0 | 85 |
| Testing | 10 | 16 | 6 | 25 | 5 | 62 |
| First-party packages | 120 | 76 | 39 | 58 | 13 | 306 |
| Laravel products (not framework features) | 0 | 0 | 7 | 0 | 1 | 8 |
| **All** | 501 | 327 | 187 | 388 | 62 | 1465 |

### What matters most: ranked gaps for building real apps

Ordered by what a Laravel developer reaches for in week one, among what is still missing or partial. Size: small = days, medium = 1 to 3 weeks, large = a month or more.

| # | Gap | Status | Size | Why it matters |
|---|---|---|---|---|
| 1 | Migrations as files with `up`/`down`, status and rollback | Missing | medium to large | `dartvel db migrate` applies the schema the models describe and reports a plan; a data migration, a rename or a backfill that is not expand/contract has nowhere to live except a seed or raw SQL. |
| 2 | Query builder breadth: joins, `groupBy`/`having`, `chunk`, `lazy`, `pluck`, `select`/`distinct`, `increment`, update and delete by query, `firstOrCreate`, user-defined scopes | Missing | medium | Typed queries cover `where`, `orderBy`, paging and aggregates; reports and bulk updates still fall back to raw SQL. |
| 3 | Relationships beyond belongs-to and has-many: one-to-one, many-to-many with pivot, polymorphic, through, `withCount`, nested eager loading, `attach`/`sync` | Missing | large | A tags, roles or likes feature has no model-level answer. |
| 4 | Queued mail, a mailable or Markdown layer; database notification inbox | Partial | medium | Attachments, cc, bcc and reply-to exist since 24 December; the in-app notification channel is an in-memory list. |
| 5 | HTTP test client and database test tooling (factories that persist, `assertDatabaseHas`, rollback refresh) | Missing | medium | Every Laravel feature test starts here. |
| 6 | Middleware: work after the response (terminable), `signed` and `verified` as keys, a per-route rate-limit budget | Partial | small to medium | Application middleware, arguments, groups and a response stage exist; these three do not. |
| 7 | Queue breadth: chains, batches, job middleware, per-job timeout, and scheduling on adapters other than memory and database | Partial | medium to large | Backoff, delay and unique keys work on two adapters; the rest refuse them. |
| 8 | Service container: factory, scoped, contextual and tagged bindings, autowiring | Missing | large | `DV.global` is an instance registry only. |
| 9 | Broadcasting arbitrary events with per-channel authorisation; a general channel client | Partial | large | Model sync and presence now cross servers over Redis; app-defined events and rooms do not. |
| 10 | Exception report and render hooks, per-status error pages | Missing | small to medium | One global error path. |
| 11 | App-defined CLI commands with arguments, more `make:*` generators, a REPL | Missing | medium | `dartvel generate` has four kinds. |
| 12 | Cookie helper and uploaded-file object; upload validation rules (`file`, `image`, `mimes`, `dimensions`) | Missing | small to medium | Only the session cookie and a raw multipart parse exist. |

Smaller gaps worth a day or two each: `ulid`, `mac_address`, `hex_color`, `timezone`, `decimal` and `date_format` rules, `current_password`, named error bags, logout and other auth events, string, array and collection helpers, feature-flag rule publishing, CLI prompt toolkit, `dartvel format`, Redis TLS and pipelining, a public named Redis `publish`/`subscribe`.

### Things found while auditing

These were found by reading code, not by running it. They are not parity gaps, but the owner should know. All four from the first pass still hold at the refresh commit.

- `Router` (`packages/dartvel_core/lib/src/http/router.dart`) has `get`, `post`, `put`, `delete`, `head`, `any`, but no `patch` or `options`. The backend generator (`packages/dartvel_cli/lib/src/generators/backend_generator.dart`, `methodSet` near l.827) accepts `.patch.dart` and `.options.dart` files and emits `router.$method(...)` (near l.2252). A generated `router.patch(...)` would not compile. Not run; verify first.
- `MiddlewareManager` (`packages/dartvel_core/lib/src/middleware/middleware.dart` l.616) has no caller anywhere in `packages` or `apps`. Application middleware is the separate `@DVMiddleware.define` path in `packages/dartvel_core/lib/src/middleware/app_middleware.dart`.
- `DVCSRF.validate` (`packages/dartvel_core/lib/src/annotations/annotations.dart` l.1394) checks that the token is 32 or more characters of `[A-Za-z0-9_-]` and, if a body token is given, that it equals the header token. It does not compare against a server-side or session value. Protection comes from the required custom header.
- The doc comment of `DVVectorAdapter` (`packages/dartvel_core/lib/src/search/semantic_search.dart` l.221) says vectors live in pgvector. The only implementation in the repo is `DVInMemoryVectorAdapter`.

## How this was done, and its limits

- Laravel side: every page of the 13.x table of contents was fetched from `https://laravel.com/php/docs/13.x/<page>.md` and broken into its sections. Six long pages (AI SDK, Converse, MCP, Cashier Stripe, HTTP Tests, Dusk) were read in part, with later sections taken from the page's table of contents; Passport and Scout were read by heading list. The product pages (Cloud, Forge, Vapor, Nova, Herd, Nightwatch, Inertia, Spark) are one row each from their official sites.
- Dartvel side: code and tests under `packages/`, `modules/`, `tool/`, `docs/` at the commit above. README, NEW_SPEC and docs were used only as pointers to look for code. A row is Covered only if the implementing code was read; the evidence column names the file and, where one exists, the test.
- Refresh, 15 Dec 2026: the Missing and Partial rows of Getting started, The basics, Digging deeper, Security, Database, Eloquent, Testing and the first-party packages that the new code could touch (Fortify, Reverb, Scout, Horizon, Pennant, Precognition, Sanctum, Sail) were read again against the code. The AI rows and the rest of the first-party packages (Cashier, Passport, Octane, Telescope, Pulse and similar) were not read one by one; no commit in between touched AI code. A row changed only where the implementing file and a test that names the behaviour could be named, and the test names quoted in the evidence were checked to occur in the cited test file. As a second pass, every Missing or Partial row whose evidence cites a file that changed between `7aaf35cfe` and `7c1a5f691` was read again, and rows whose cited files did not change were left as they were. The changelog was used to find what to look at, not as evidence.
- Nothing was built and no test was run in this refresh. "Covered" means the code exists and, where a test file is named, that a test exists. It does not mean the test passes today. Several test groups only run with something extra: the PostgreSQL and MySQL query, relation, transaction and schema groups need `DARTVEL_TEST_POSTGRES_PORT` and `DARTVEL_TEST_MYSQL_PORT` (SQLite and the in-memory engine run without them), the Redis session and model-sync groups need a `redis-server` on the machine, and the hosted search engine tests need a running engine.
- All 567 distinct repo paths named anywhere in this document (under `packages/`, `modules/`, `tool/`, `docs/`, `sites/`, `npm/`) were checked by a script to exist at the refresh commit, with two exceptions that are not files of this repo: `docs/13.x` inside a laravel.com address, and `tool/seed.dart`, a place `dartvel db seed` looks for a seed file. Re-checked by hand at the refresh: no `hasOne`, `manyToMany`, `belongsToMany`, `morph` or `pivot` in `packages/*/lib`; `dartvel db` still has only `migrate`, `push`, `pull` and `seed`; the `Router` verbs; the `MiddlewareManager` callers; the CSRF check; the single vector adapter.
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
| Job attributes (Tries, Backoff, Timeout, FailOnTimeout) | `@DVJob(maxAttempts, backoffSeconds)`; backoff doubles per failure on the in-memory and database queues; `dispatch(retryUntil:)`; background backend functions take `retries:`, `backoff:` and `timeout:` | Partial | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_core/test/queue_scheduling_test.dart`, `packages/dartvel_core/test/background_function_test.dart` | No per-job timeout or fail-on-timeout on a plain `@DVJob` |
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
| `database/` (migrations, factories, seeds) | `dartvel db migrate/seed`; model schema generated from `@DVModel`; a generated `<Model>Factory` per model | Partial | `packages/dartvel_cli/lib/src/commands/db_command.dart`, `packages/dartvel_cli/test/model_factory_generation_test.dart` | No migration files |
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
| `Events/` and `Listeners/` | `DV.Events` listeners and event classes; model observers | Covered | `packages/dartvel_core/lib/src/events/events.dart`, `packages/dartvel_core/test/events_test.dart` | No directory convention or generator |
| `Exceptions/` | `DVRefusal`, error pages (`DVNotFoundPage`) | Covered | `packages/dartvel_core/lib/src/http/refusal.dart`, `packages/dartvel_flutter/lib/src/routing/page_errors.dart` | none |
| `Http/` controllers, middleware, requests | `lib/backend/functions`, middleware keys, typed params | Different by design | `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` | none |
| `Jobs/` | `@DVJob` classes and `@DVJob.handler()` | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_cli/lib/src/generators/job_generator.dart` | none |
| `Mail/` | `DV.Notifications` mail provider, SMTP | Covered | `packages/dartvel_core/lib/src/mail/smtp.dart`, `packages/dartvel_core/test/smtp_test.dart` | No mailable class convention |
| `Models/` | `lib/models` with `@DVModel` | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart` | none |
| `Notifications/` | Push, web push, mail channels | Partial | `packages/dartvel_core/lib/src/notifications/push_notifications.dart` | No database / Slack / SMS channels found |
| `Policies/` | `@DVPolicy`, `DVBackendPolicy`, generated policy classes | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_cli/lib/src/generators/policy_classes.dart` | none |
| `Providers/` | Modules and `@DVBoot` steps | Different by design | `packages/dartvel_core/lib/src/modules/modules.dart`, `packages/dartvel_core/lib/src/run/boot.dart` | none |
| `Rules/` | `DVRule` subclasses, `DVRule.custom` closures and `DV.Validation.extend` names | Covered | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (tests "a custom rule class can be async", "a registered rule is reached by name from an annotation") | No `rules/` directory convention or generator |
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
| Forgot / reset password flow | `dartvel.auth.passwordReset`: forgot and reset endpoints, mailed signed link, generated pages and routes | Covered | `packages/dartvel_core/test/password_reset_endpoints_test.dart`, `packages/dartvel_cli/test/password_reset_generation_test.dart`, `packages/dartvel_flutter/test/password_reset_pages_test.dart` | none |
| Email verification on registration (`MustVerifyEmail`, `verified` middleware) | Signed-link verification at sign-up (`optional` or `required`); `DV.Auth.requireVerifiedEmail()` guard | Partial | `packages/dartvel_core/test/email_verification_endpoints_test.dart` | No `verified` route middleware key |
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
| Response travels back through middleware | `call.afterResponse` hooks of application middleware can modify status and body | Partial | `packages/dartvel_core/test/app_middleware_test.dart` (group "the response stage") | Built-in middleware only wraps for tracing |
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
| Facade swapping for tests (`shouldReceive`, `fake`) | `DV.Test.fakeHttp`, `fakeQueue`, `fakeMail`, `fakeNotifications`, `fakeEvents` (with `assertDispatched`), `withSecrets`, `fake3D` | Partial | `packages/dartvel_core/lib/dartvel.dart`, `packages/dartvel_core/test/events_test.dart` (group "testing") | Per-service fakes; no generic mock or spy; assertions only on events |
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
| Before / after middleware | `@DVMiddleware.define` functions may register a response hook with `call.afterResponse`; hooks run after the function, last registered first, and can change status and body | Covered | `packages/dartvel_core/lib/src/middleware/app_middleware.dart`, `packages/dartvel_core/test/app_middleware_test.dart` (group "the response stage"), `packages/dartvel_cli/test/app_middleware_generation_test.dart` (test "the generated guard runs the response stage") | Built-in keys have no response stage |
| Global middleware | The `dartvel.middleware.global` list in `pubspec.yaml` leads every backend function; a function that declares nothing still gets it | Covered | `packages/dartvel_cli/lib/src/generators/middleware_config.dart`, `packages/dartvel_cli/test/app_middleware_generation_test.dart` (tests "global middleware leads every route, groups expand in place and nested, duplicates collapse", "a route declaring nothing still gets the global list") | Global list applies to backend functions only; `MiddlewareManager` in `middleware.dart` is still called by nothing else |
| Route middleware | `middleware:` on `@DVPage` and `@DVBackendFunction` | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_core/test/middleware_runtime_test.dart` | none |
| Exclude middleware | `DVMiddlewares.without(key)` removes a global key, a group member or an application middleware whatever its arguments | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`, `packages/dartvel_cli/test/app_middleware_generation_test.dart` (tests "without() removes a global key, a group member and a custom middleware whatever its arguments", "without() of a group removes every member") | none |
| Groups, aliases | Groups declared under `dartvel.middleware.groups` in `pubspec.yaml` and named with `DVMiddlewares.group(name)` expand in place, nested and de-duplicated; a group nobody declared or one that contains itself refuses the build | Covered | `packages/dartvel_cli/lib/src/generators/middleware_config.dart`, `packages/dartvel_cli/test/app_middleware_generation_test.dart` (group "the build refuses what it cannot run") | The built-in key set is still closed (19 keys, 10 built) |
| Custom middleware in app code | `@DVMiddleware.define('role')` on a private function under `lib/backend/middleware/`; the server refuses to start when a route names a middleware nobody defined | Covered | `packages/dartvel_core/lib/src/middleware/app_middleware.dart`, `packages/dartvel_core/test/app_middleware_test.dart` (group "the registry"), `packages/dartvel_cli/test/app_middleware_generation_test.dart` (test "definitions are lowered, registered once, and verified before serving") | Application middleware runs on backend functions and on pages where the key can run there; not on raw routes |
| Sorting / priority | Declared order | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart` | none |
| Parameters (`role:admin`) | `DVMiddlewares.use('role', args: ['admin'])`; the middleware reads `call.argument(0)` | Covered | `packages/dartvel_core/test/app_middleware_test.dart` (group "tokens", test "a middleware receives its arguments and the request"), `packages/dartvel_cli/test/app_middleware_generation_test.dart` (test "use() carries the name and its arguments into the route") | Arguments are string literals only; `rateLimit` is still one static setting |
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
| Form request injection | A typed backend function carries `DVRule` annotations on its parameters and is checked before it runs; model rules are checked on `save()` | Different by design | `packages/dartvel_cli/lib/src/generators/backend_generator.dart`, `packages/dartvel_cli/test/backend_validation_generation_test.dart` | No `FormRequest` class |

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
| Old input / flash | `DV.Session.old(field)`, `DV.Session.errors()`; a refused form post flashes its input (minus secrets) and its error bag for the page it goes back to | Covered | `packages/dartvel_core/lib/src/session/session_data.dart`, `packages/dartvel_core/test/session_data_test.dart` (group "old input and errors") | No automatic repopulation of Flutter inputs from `old` |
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
| Redirect with flashed data / input | A refused form post flashes its input and errors; `DV.Session.flash` before a redirect | Partial | `packages/dartvel_core/test/session_data_test.dart` (test "a refused form post flashes its input and its error bag for the page it goes back to") | No `redirect()->with(...)` response helper |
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
| Signed URLs, temporary signed URLs, validation | `DV.FileStorage.signedRoute(route, expires:, once:)` signs a path of the app with HMAC-SHA-256 over method, path and query; `verifySignedRoute` checks it; single-use links are spent in a store | Covered | `packages/dartvel_core/lib/src/auth/signed_routes.dart`, `packages/dartvel_core/test/signed_routes_test.dart`, `packages/dartvel_core/test/signed_routes_server_dv_test.dart` | No `signed` route middleware key; a handler calls `verifySignedRoute` itself. No route-name based URL generation |
| Controller action URLs | Generated client functions | Different by design | | |
| Fluent URI objects | Dart `Uri` | Different by design | | |
| Default values (`URL::defaults`) | Not found | Missing | | |
| Other-host URL generation | `dvHostedPath`, `dartvel.hosts` siteUrl | Covered | `packages/dartvel_core/lib/src/web/host_routing.dart`, `packages/dartvel_core/test/host_routing_test.dart` | none |

### HTTP Session

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Session drivers (file, cookie, database, redis, memcached, dynamodb, array) | `DVSessionStore` with memory, database and Redis (or Valkey) stores, picked by `dartvel.sessions.driver`; the key/value data of `DV.Session` lives in `DV.Cache`, so `dartvel.cache` picks its store | Partial | `packages/dartvel_core/lib/src/auth/sessions.dart` (`DVMemorySessionStore`, `DVDatabaseSessionStore`, `DVRedisSessionStore`), `packages/dartvel_core/lib/src/auth/sessions_config.dart`, `packages/dartvel_core/test/auth_sessions_test.dart`, `packages/dartvel_core/test/auth_sessions_config_test.dart`, `packages/dartvel_core/test/auth_sessions_redis_test.dart`, `packages/dartvel_cli/test/sessions_redis_backend_test.dart` | No Memcached, cookie, file or DynamoDB session store. The Redis tests skip when no `redis-server` is installed |
| Session config file (lifetime, cookie options) | `DVSessions(idleTimeout, absoluteTimeout)`, `DVSessionCookie` (name, SameSite, `__Host-` prefix) | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart`; `packages/dartvel_core/test/session_cookie_local_http_test.dart`, `packages/dartvel_core/test/session_policy_test.dart` | None for auth sessions |
| Sessions table migration (`make:session-table`) | Table created on demand | Different by design | `packages/dartvel_core/lib/src/auth/sessions.dart` (`dvEnsureFrameworkTable`) | None |
| Retrieve data: get with default, all, only, except, has, exists, missing | `DV.Session.get(key, fallback)`, `has`, `all`, `pull`; one session per visitor through an HttpOnly cookie, also for anonymous visitors | Partial | `packages/dartvel_core/lib/src/session/session_data.dart`, `packages/dartvel_core/test/session_data_test.dart` (group "key and value"), `packages/dartvel_cli/test/backend_session_generation_test.dart` | No `only`, `except`, `exists` or `missing` calls |
| Store data: put, push, pull, increment, decrement | `DV.Session.put`, `pull` | Partial | `packages/dartvel_core/lib/src/session/session_data.dart`, `packages/dartvel_core/test/session_data_test.dart` (test "get takes a fallback, pull reads and removes, forget removes, flush empties") | No `push`, `increment` or `decrement` |
| Global `session()` helper | `DV.Session` is the request's session; outside a request it is a StateError that says so | Covered | `packages/dartvel_core/lib/src/dv.dart`, `packages/dartvel_core/test/session_data_test.dart` (test "outside a request it is a StateError that says so, not a silent no-op") | none |
| Flash data (flash, reflash, keep, now) | `DV.Session.flash`, `flashNow`, `reflash`, `keep`: flash lives for the next request and is gone after it | Covered | `packages/dartvel_core/lib/src/session/session_data.dart`, `packages/dartvel_core/test/session_data_test.dart` (group "flash data") | none |
| Delete data (forget, flush) | `DV.Session.forget(key)`, `flush()`; whole auth sessions are revoked with `DVSessions.revoke` | Covered | `packages/dartvel_core/lib/src/session/session_data.dart`, `packages/dartvel_core/test/session_data_test.dart` (test "get takes a fallback, pull reads and removes, forget removes, flush empties") | none |
| Regenerate session ID (`regenerate`) | `DV.Session.regenerate()` keeps the data under a new id; `DVSessions.rotate`, `elevate`, `completeMfa` reissue the auth token and keep sign-in time | Covered | `packages/dartvel_core/lib/src/session/session_data.dart`, `packages/dartvel_core/lib/src/auth/sessions.dart`, `packages/dartvel_core/test/session_data_test.dart` (test "regenerate keeps the data under a new id"), `packages/dartvel_core/test/auth_sessions_test.dart` | none |
| Invalidate (`invalidate`, regenerate and clear) | `DVSessions.revoke(id)`, `revokeOthers(token)` | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart` | None |
| Session cache (cache scoped to session) | None. `DV.Cache` is tenant scoped, not session scoped | Missing | `packages/dartvel_core/lib/src/cache/dv_cache.dart` `_scoped` uses tenant only | No session-scoped cache |
| Session blocking (`->block()`) | None. `DVCache.lock` exists but is not tied to sessions | Missing | `packages/dartvel_core/lib/src/cache/dv_cache.dart` `lock`; no route-level hook found | Concurrent writes to one session not serialized |
| Custom session drivers | Implement `DVSessionStore`, pass to `DVSessions(store:)` | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart` lines 282-300, 548 | No named driver registry, passed in code |

### Validation

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `$request->validate()` / `Validator::make` for arbitrary input | `DV.Validation.validate/check(values, rules)` over a map; typed backend-function parameters are checked before the function runs; model writes are checked against the model's rules | Covered | `packages/dartvel_core/lib/src/validation/validator.dart`, `packages/dartvel_core/test/validation_test.dart` (groups "the failure on the wire", "a request"), `packages/dartvel_cli/test/backend_validation_generation_test.dart` | none |
| Rules on model fields: min, max, size, string length, regex | `@DVModel.validate(rules: [...])` with `DVRule.min/max/size/between/regex`; the older min/max/length/pattern attributes lower to the same rule set; checked in generated `save()`, Studio and the data API | Covered | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/lib/src/annotations/annotations.dart` (`DVModel.validate`), `packages/dartvel_cli/test/model_validation_generation_test.dart`, `packages/dartvel_core/test/validation_test.dart` (groups "size", "text"), `packages/dartvel_core/test/studio_model_design_test.dart` | Model fields and backend-function parameters only |
| `unique` rule | `DVRule.unique(Model)` and `@DVModel.uniqueField()`; the rule asks the model for the value and ignores the record being edited | Covered | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (group "the database rules"), `packages/dartvel_core/test/studio_model_design_test.dart` | No `where` variant. `unique` needs a model probe registered by the generated model |
| `required`, `nullable`, `string`, `integer`, `numeric`, `boolean`, `array` | `DVRule.required/nullable/string/integer/numeric/boolean/list`, and Dart static types: a typed parameter that is missing or of the wrong type is a 422 before its own rules | Covered | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (groups "presence", "types"), `packages/dartvel_core/test/parameter_type_validation_test.dart` | none |
| `email`, `url`, `uuid`, `ulid`, `ip`, `mac_address`, `json`, `hex_color`, `timezone`, `active_url` | `DVRule.email`, `url`, `uuid`, `ip`, `ipv4`, `ipv6`, `json` | Partial | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (test "email, url, uuid, ip, json") | No `ulid`, `mac_address`, `hex_color`, `timezone` or `active_url` rule; use `DVRule.regex` |
| `alpha`, `alpha_num`, `alpha_dash`, `ascii`, `lowercase`, `uppercase`, `starts_with`, `ends_with` | `DVRule.alpha`, `alphaNum`, `alphaDash`, `lowercase`, `uppercase`, `startsWith`, `endsWith` | Partial | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (test "alpha, alphaNum, alphaDash, lowercase, uppercase, startsWith, endsWith") | No `ascii` rule |
| `in`, `not_in`, `enum`, `between`, `gt`, `lt`, `multiple_of`, `digits`, `decimal` | `DVRule.oneOf`, `noneOf`, `between`, `size`, `digits`, `digitsBetween`, `multipleOf`; enum typed fields | Partial | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (tests "oneOf, noneOf, distinct", "between, size, digits, multipleOf") | No `decimal` rule, no `gt`/`lt` against another field |
| `confirmed`, `same`, `different`, `current_password` | `DVRule.confirmed` (reads `field_confirmation` and `fieldConfirmation`), `same`, `different` | Partial | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (tests "confirmed reads field_confirmation and fieldConfirmation", "same and different compare to another field") | No `current_password` rule |
| Date rules (`date`, `after`, `before`, `date_format`) | `DVRule.date`, `before`, `beforeOrEqual`, `after`, `afterOrEqual`, against a literal or another field | Partial | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (test "dates parse, and compare to a literal or another field") | No `date_format`, no `timezone` |
| File rules (`file`, `image`, `mimes`, `mimetypes`, `dimensions`, `max` size) | None as rules. Image endpoint decodes images and refuses unknown formats | Missing | `packages/dartvel_shelf/lib/src/image_codec.dart` (format sniffing only) | No upload validation rule set |
| `exists` (database rule) | `DVRule.exists(Model, column)` asks the model's probe | Covered | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (tests "exists is the reverse, on a named column", "a model with no probe is a StateError naming it") | Same probe requirement as `unique` |
| Conditional rules (`required_if`, `required_with`, `prohibited`, `exclude_if`, `sometimes`, `bail`, `Rule::when`) | `DVRule.requiredIf/requiredUnless/requiredWith/requiredWithAll/requiredWithout`, `prohibited`, `prohibitedIf`, `sometimes`, `bail`, `DVRule.when/unless` | Partial | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (tests "requiredIf, requiredUnless, requiredWith, requiredWithout", "sometimes skips every rule...", "bail stops a field at its first failure", "when and unless add rules by a condition") | No `exclude_if` |
| Array validation (`users.*.email`, `Rule::forEach`, `array:keys`) | Wildcard paths (`users.*.email`), dotted paths into maps, `DVRule.each`, `distinct`; the failure names the element that failed | Covered | `packages/dartvel_core/lib/src/validation/validator.dart`, `packages/dartvel_core/test/validation_test.dart` (group "nested and array") | No `array:keys` allow-list |
| Rule builders (`Rule::unique()->ignore()`, `Rule::dimensions()`) | `DVRule.unique(Model, field:, ignoreField:)` and `DVRule.exists(Model, field:)` take named arguments | Partial | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/test/validation_test.dart` (test "unique asks the model for the value and ignores the record being edited") | No fluent builders, no `dimensions` |
| Custom rule objects, closures, implicit rules | A class extending `DVRule` and overriding `check` (may be async), `DVRule.custom(closure)`, or a name registered with `DV.Validation.extend` and used as `DVRule.named('x')` | Covered | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/lib/src/validation/validator.dart`, `packages/dartvel_core/test/validation_test.dart` (tests "a custom closure rule names its own message", "a custom rule class can be async", "a registered rule is reached by name from an annotation") | Implicit rules are the fixed presence set |
| Form request classes | A typed backend function with `DVRule` annotations on its parameters is the request class | Different by design | `packages/dartvel_cli/test/backend_validation_generation_test.dart` (test "a function with rules checks them before it runs, and answers 422 with the bag") | No `FormRequest` base class |
| `authorize()` on requests | Policies on backend functions and pages | Different by design | `packages/dartvel_core/lib/src/auth/backend_policy.dart`; `packages/dartvel_cli/test/backend_policy_test.dart` (read header, not full tests) | Policy is per function, not per request class |
| `prepareForValidation`, `passedValidation`, `validated()`, `safe()` | `DV.Validation.check` returns only the validated data; typed parameters are the validated shape | Partial | `packages/dartvel_core/test/validation_test.dart` (test "check returns only the validated data when it passes") | No hook to normalise input before the rules run |
| Error messages and MessageBag (first, get, all, has, wildcard) | `DVErrorBag`: `first`, `get`, `all`, `has`, `hasUnder(path)`, `fields`, `count`, `toJson`; every rule that fails adds its message | Covered | `packages/dartvel_core/lib/src/validation/error_bag.dart`, `packages/dartvel_core/test/validation_test.dart` (test "every rule runs and a field collects every message", "the bag round-trips through JSON") | none |
| Custom messages, attribute names, language-file messages | Messages by `field.rule` or `rule`, attribute names, and locale catalogues with fallback (`fr-CA` to `fr` to English), negotiated from Accept-Language | Covered | `packages/dartvel_core/lib/src/validation/messages.dart`, `packages/dartvel_core/test/validation_test.dart` (group "messages") | Catalogues are supplied by the app through `DV.Validation.addMessages`; none are shipped besides English |
| Validation error response (422 + JSON errors keyed by field) | `DVValidationFailed` is a `DVRefusal`: status 422, body `{"error": ..., "errors": {field: [messages]}}`; the generated client reads it as a typed exception | Covered | `packages/dartvel_core/lib/src/validation/validator.dart`, `packages/dartvel_core/test/validation_test.dart` (group "the failure on the wire"), `packages/dartvel_cli/test/backend_validation_generation_test.dart` (test "the generated client hears a 422 as a typed validation error") | none |
| Displaying errors (`@error`), old input, repopulating forms | `DVForm` shows each message under its own input, focuses the first refused one, and clears them on a good save; a refused form post flashes its input and error bag for the next request | Covered | `packages/dartvel_flutter/lib/dartvel_flutter.dart` (`DVForm`), `packages/dartvel_flutter/test/form_validation_errors_test.dart`, `packages/dartvel_core/test/session_data_test.dart` (group "old input and errors") | No `old()` helper in Flutter widgets; the flashed input is read through `DV.Session.old` |
| Named error bags | None | Missing | `packages/dartvel_core/lib/src/validation/error_bag.dart` (one bag per check) | No named bags |
| Manual validators: `after()`, stop on first failure, fail on unknown fields | `bail` stops one field; `validated` returns only what had a rule | Partial | `packages/dartvel_core/lib/src/validation/validator.dart`, `packages/dartvel_core/test/validation_test.dart` (tests "bail stops a field at its first failure", "validated holds only what had a rule, in the shape it came in") | No `after()` hook, no stop-on-first-failure across fields, no fail-on-unknown-fields |
| Password rule (`Password::min()->mixedCase()->uncompromised()`) | Breached-password check by k-anonymity range query; hashing | Partial | `packages/dartvel_core/lib/src/edge/credentials.dart` (`DVBreachedPasswordRefusal`), `packages/dartvel_core/lib/src/auth/password.dart`, `packages/dartvel_core/test/edge_credentials_test.dart` | No complexity rule builder (length, case, symbols) in `DVRule` |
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
| Register commands (`withCommands`) | modules (`dartvel add`; `dartvel plugin` is deprecated) | Partial | `packages/dartvel_cli/lib/src/commands/plugin_command.dart` | Not checked in depth |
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
| Cross-process fanout | `DVModelSyncTransport` and `DVPresenceTransport`; `DVRedisFanout` carries model changes and presence between server instances over Redis pub/sub (`dartvel.sync.driver: redis`); an instance does not hear itself | Covered | `packages/dartvel_core/lib/src/sync/redis_fanout.dart`, `packages/dartvel_core/lib/src/sync/sync_config.dart`, `packages/dartvel_core/test/model_sync_redis_test.dart`, `packages/dartvel_core/test/model_sync_config_test.dart`, `packages/dartvel_cli/test/model_sync_redis_backend_test.dart` | No per-room authorisation; Redis tests skip when no `redis-server` is installed |
| Client library (Echo): listen, leave, connection status | Model `watch`/`changes<T>()` streams generated | Partial | `packages/dartvel_core/lib/src/sync/model_sync.dart`; `packages/dartvel_cli/lib/src/generators/model_generator.dart` | No general channel client |
| Client events (whisper) | None | Missing | searched | |
| Model broadcasting (conventions, listen for model events) | `DVModelChange` created/updated/deleted/restored/synced | Covered | `packages/dartvel_core/lib/src/sync/model_sync.dart`; `packages/dartvel_core/test/model_sync_test.dart` | |
| Notifications broadcast channel | Push and notifications modules, not via WebSocket | Different by design | `core/notifications/` | |
| Broadcast after DB commit, rescue failures | A `DVModelSync` publish inside `DV.transaction` waits for the commit and is dropped on rollback; the Redis fanout survives a carrier outage after the row is written | Covered | `packages/dartvel_core/lib/src/sync/model_sync.dart`, `packages/dartvel_core/test/transaction_model_sync_test.dart`, `packages/dartvel_core/test/model_sync_redis_test.dart` (test "a dropped connection is reconnected, and changes arrive again") | Applies to model changes and presence, not to arbitrary broadcast events |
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
| Define event classes, dispatch, listeners, discovery | `DV.Events.listen<OrderPlaced>(fn)` and `await DV.Events.dispatch(OrderPlaced(...))`: an event is a plain Dart class, a listener a typed function; listeners run by priority then registration order, a listener can stop propagation | Covered | `packages/dartvel_core/lib/src/events/events.dart`, `packages/dartvel_core/test/events_test.dart` (group "listening") | No discovery by scanning a directory; listeners are registered in code |
| Model events | `Model.observe(...)` with saving, creating, updating, deleting, restoring, saved, created, updated, deleted, restored hooks; a before hook can replace the model or veto by throwing; `DVModelSync.changes<T>()` keeps the post-write stream | Covered | `packages/dartvel_core/lib/src/events/model_observers.dart`, `packages/dartvel_core/test/model_observers_test.dart`, `packages/dartvel_cli/test/model_observers_generation_test.dart`, `packages/dartvel_core/test/model_sync_test.dart` | none |
| Analytics and lifecycle events | `DV.ObservabilityAndLogging.event`, lifecycle signals; application events are `DV.Events` | Partial | `packages/dartvel_core/lib/src/dv.dart`, `packages/dartvel_core/lib/src/lifecycle/lifecycle.dart` | Analytics events are not routed through `DV.Events` |
| Queued listeners (connection, delay, backoff, tries, unique, middleware, failed) | `DV.Events.listen(fn, queue: 'mail', name: 'order-receipt', maxAttempts: 3)`: dispatch enqueues a job per listener and a worker runs it; a queued listener needs a stable name and an event registered as a job payload for a durable queue | Partial | `packages/dartvel_core/lib/src/events/events.dart`, `packages/dartvel_core/test/events_test.dart` (group "queued listeners") | Queue and tries only: no per-listener delay, backoff, unique key, middleware or failed callback |
| Closure and wildcard listeners | A listener is any Dart function, so closures work; a listener for a base type hears its subtypes and one for `Object` hears everything | Different by design | `packages/dartvel_core/lib/src/events/events.dart`, `packages/dartvel_core/test/events_test.dart` (tests "a listener for a base type hears its subtypes; Object hears all", "a subscription can be cancelled") | No string wildcard patterns |
| Subscribers | `DVEventSubscriber.subscribe(events)` registers a group of listeners; `DV.Events.subscribe(subscriber)` | Covered | `packages/dartvel_core/lib/src/events/events.dart`, `packages/dartvel_core/test/events_test.dart` (test "a subscriber registers a group of listeners") | none |
| Dispatch after commit, deferred events | An event implementing `DVAfterCommitEvent`, or one dispatched with `afterCommit: true`, is held until `DV.transaction` commits and dropped on rollback; nested transactions defer to the outermost commit | Covered | `packages/dartvel_core/lib/src/events/events.dart`, `packages/dartvel_core/test/events_test.dart` (group "after commit") | No deferred-until-after-response dispatch |
| Faking events in tests | `DV.Test.fakeEvents(callListeners:)` records dispatched events; `assertDispatched<E>(where:, times:)`, `dispatchedOf<E>()`; `resetEvents` restores delivery | Covered | `packages/dartvel_core/lib/dartvel.dart` (`fakeEvents`), `packages/dartvel_core/lib/src/events/events.dart` (`DVEventFake`), `packages/dartvel_core/test/events_test.dart` (group "testing") | none |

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
| Recipients: cc, bcc, replyTo | `DVMailMessage(cc:, bcc:, replyTo:)` on every provider; a blind copy is an SMTP envelope recipient only | Covered | `packages/dartvel_core/lib/dartvel.dart`; `packages/dartvel_core/test/mail_cc_bcc_attachments_test.dart` | None |
| Views: Blade, view data, `with` | No template layer. `text` and `html` are plain strings | Not applicable | Blade is replaced by Dartvel widgets | There is no widget-to-email-HTML renderer, so HTML is hand-built |
| Plain text emails | `text` is required, `html` optional (multipart/alternative) | Covered | `packages/dartvel_core/test/smtp_test.dart` buildMessage group | None |
| Attachments (disk, raw data, `Attachable`) | `DVMailAttachment(name, bytes, contentType:)` on every provider; SMTP writes `multipart/mixed` | Covered | `packages/dartvel_core/lib/src/mail/mail_attachment.dart`; `packages/dartvel_core/test/mail_cc_bcc_attachments_test.dart` | No `Attachable` from a stored file in one call |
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
| Unique jobs, debounced jobs | `dispatch(job, uniqueKey: ...)`: a second dispatch with the same key is the same job while the first is waiting, running or waiting to retry; the key is free again once the job completed or dead-lettered | Partial | `packages/dartvel_core/lib/dartvel.dart` (`DVScheduledQueueAdapter`), `packages/dartvel_core/test/queue_scheduling_test.dart` (group "a unique key") | In-memory and database queues only; no debounce, no unique lock for the duration of a run |
| Encrypted jobs | None. Payload stored as plain text | Missing | `dartvel_jobs.payload TEXT` | Small; field cipher exists to reuse |
| Job middleware (rate limited, overlap, throttle exceptions, release, skip) | None | Missing | Searched | Medium |
| Dispatch (`dispatch`, dispatchIf/Unless) | `DVQueues().dispatch(payload, queue, priority, maxAttempts, backoff)`; tenant captured | Covered | `packages/dartvel_core/lib/dartvel.dart` l.2880; `packages/dartvel_core/test/job_tenant_test.dart` | No dispatchIf/Unless |
| Delayed dispatch | `dispatch(job, delay: ..., runAt: ...)` holds a job back until its time; a delayed job waits in `pending` with its due time | Partial | `packages/dartvel_core/lib/dartvel.dart` (`dvResolveAvailableAt`, `DVScheduledQueueAdapter`), `packages/dartvel_core/test/queue_scheduling_test.dart` (group "delayed jobs", group "DVQueues") | In-memory and database queues only; the Redis, SQS, AMQP, Kafka and Pub/Sub adapters refuse a delayed dispatch instead of dropping the delay |
| Sync, deferred and background dispatch | None | Missing | Searched | Small |
| Bulk dispatch | None | Missing | Searched | Small |
| Jobs and DB transactions (`afterCommit`) | An event listener can be queued after commit; `DV.transaction` exposes `afterCommit`; `dispatch` itself does not wait for the commit | Partial | `packages/dartvel_core/lib/src/transaction/transaction.dart`, `packages/dartvel_core/test/events_test.dart` (group "after commit") | A job dispatched inside a transaction can run before commit unless the call is wrapped in `context.afterCommit` |
| Job chaining | None | Missing | Searched chain | Medium |
| Job batching (progress, cancel, callbacks, pruning) | None | Missing | Searched batch | Large |
| Queue and connection selection, queue routing | Queue per dispatch or `@DVJob(queue:)`; no connection choice | Partial | `packages/dartvel_core/lib/src/annotations/annotations.dart` | No `Queue::route` |
| Max attempts | `maxAttempts` | Covered | `packages/dartvel_core/test/queue_adapters_test.dart` "requeued until it dead-letters" | None |
| Time-based retries, max exceptions, timeout, failOnTimeout | `retryUntil` ends the retrying: a failure after the deadline is dead-lettered with attempts to spare; a background backend function takes `timeout:` | Partial | `packages/dartvel_core/lib/dartvel.dart`, `packages/dartvel_core/test/queue_scheduling_test.dart` (group "retry until"), `packages/dartvel_core/lib/src/queues/background_function.dart`, `packages/dartvel_core/test/background_function_test.dart` | No per-job timeout on a plain `@DVJob`, no max-exceptions, no `failOnTimeout` |
| Backoff | `backoff` Duration per job, doubling with each failure and capped at an hour on the in-memory and database queues; a zero backoff retries at once; the last attempt is dead-lettered | Partial | `packages/dartvel_core/lib/dartvel.dart` (`dvBackoffDelay`), `packages/dartvel_core/test/queue_scheduling_test.dart` (group "the backoff between attempts") | Doubling only, no per-attempt schedule array. Other adapters store the backoff but retry at once, except SQS visibility (not checked for AMQP, Kafka, Pub/Sub) |
| Manually release, fail, `FailOnException` | None | Missing | Handler only returns or throws | Small |
| SQS FIFO and fair queues, queue failover | None | Missing | Searched | Small |
| Queueing closures | None | Missing | Handlers are registered typed functions | Small |
| Queue worker (`queue:work`) | `DVQueueWorker` (queues in order, batch of 50 per turn, idle sleep, `maxJobs`) and `dartvel queue work`; `DARTVEL_ROLE=worker` | Partial | `packages/dartvel_core/lib/src/process/queue_worker.dart`; `packages/dartvel_core/test/queue_worker_test.dart`; `packages/dartvel_cli/lib/src/commands/queue_command.dart`; `packages/dartvel_cli/test/process_roles_backend_test.dart` | Queue order is round-robin by batch, not strict priority; no `--timeout`, `--memory`, `--max-time`, `--tries` |
| Priorities | Higher-priority job first within a queue; several queues per worker | Covered | `packages/dartvel_core/test/queue_adapters_test.dart` "reserves higher priority first" | None |
| Restart, pause, continue, signals (`queue:restart`, `Interruptible`) | `DVQueues` pause and resume of a named queue, kept in the database across processes; the worker stops on a signal after the job in hand | Partial | `packages/dartvel_core/lib/dartvel.dart`, `packages/dartvel_core/test/queue_scheduling_test.dart` (group "pausing a queue", test "a paused queue stays paused ... for another adapter on the same database") | No `queue:restart` broadcast, no CLI pause command, adapters other than memory and database refuse |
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
| `RateLimiter::attempt(key, max, callback, decay)` | `DV.RateLimiter.attempt(key, DVRateLimit.perHour(10), callback)` returns a `DVRateAttempt` with `allowed` and `retryAfter`; the callback is not run when refused | Covered | `packages/dartvel_core/lib/src/edge/rate_limiter.dart`, `packages/dartvel_core/test/rate_limiter_test.dart` (group "attempt") | none |
| `tooManyAttempts`, `remaining`, `availableIn` | `DV.RateLimiter.tooManyAttempts`, `hit`, `remaining` and `availableIn` over a sliding window of hit times | Covered | `packages/dartvel_core/lib/src/edge/rate_limiter.dart`, `packages/dartvel_core/test/rate_limiter_test.dart` (group "the window") | none |
| `increment` with amount, atomic | `DVCountingCacheAdapter.increment(key, by, ttl)` | Covered | `packages/dartvel_core/lib/src/cache/adapters.dart` l.53 | Not exposed as a rate-limit facade |
| `clear` | `DV.RateLimiter.clear(key)` forgets one key and no other; `DVVelocityLimiter.recordSuccess` clears an account's failures | Covered | `packages/dartvel_core/lib/src/edge/rate_limiter.dart`, `packages/dartvel_core/test/rate_limiter_test.dart` (test "clear forgets a key and only that key") | none |
| Named limiters (`RateLimiter::for`), per-route limits | Named limits are defined once and used from a route, a job or a form; the count is shared by every process when a database is configured. The HTTP `rateLimit` middleware still has one global budget | Partial | `packages/dartvel_core/lib/src/edge/rate_limiter.dart`, `packages/dartvel_core/test/rate_limiter_test.dart` (group "keys and limits", group "over a database, shared by processes"), `packages/dartvel_core/lib/src/middleware/middleware_runtime.dart` | No `rateLimit:` argument on `@DVBackendFunction`; a route cannot pick its own budget except by calling `DV.RateLimiter.attempt` in the function |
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
| `schedule:list` | `dartvel inspect schedules` (`--json`): name, expression, server or app, catch-up, file, next run | Covered | `packages/dartvel_cli/lib/src/commands/inspect_command.dart`; `packages/dartvel_cli/test/inspect_schedules_test.dart` | None |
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
| Auth events (Login, Failed, Lockout, Registered, Logout ...) | `DVRegistered`, `DVLoggedIn`, `DVLoginFailed`, `DVLockedOut`, `DVPasswordWasReset`, `DVEmailVerified` through `DV.Events`; a listener that throws does not take sign-in down | Partial | `packages/dartvel_core/lib/src/auth/auth_events.dart`, `packages/dartvel_core/test/auth_events_test.dart` | No Logout, Attempting, Authenticated, CurrentDeviceLogout, OtherDeviceLogout or Verified-request events |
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
| `MustVerifyEmail` and `email_verified_at` | `AuthUser` and the accounts table carry an email-verified state (null when a provider does not track it); a new address is unverified until proved, even when the old one was | Covered | `packages/dartvel_core/lib/src/auth/auth.dart` (`DVEmailVerificationProvider`), `packages/dartvel_core/test/email_verification_provider_test.dart` | none |
| Send verification on registration | `dartvel.auth.emailVerification` set to off, optional or required (default optional): sign-up mails a signed, single-use link valid 24 hours; in `required` mode sign-up signs nobody in until the address is confirmed | Covered | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart`, `packages/dartvel_core/test/email_verification_endpoints_test.dart` (groups "sign-up", "required"), `packages/dartvel_cli/test/email_verification_generation_test.dart`, `packages/dartvel_cli/test/email_verification_backend_test.dart` | none |
| Verification notice and handler (signed link, `EmailVerificationRequest`) | Signed link to the app's `/verify-email` page; the link verifies the account once, expires, carries no address, and is refused the same way for every failure. The email-change flow still mails a code | Covered | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart`, `packages/dartvel_core/test/email_verification_endpoints_test.dart` (group "the link"), `packages/dartvel_flutter/test/email_verification_pages_test.dart` | none |
| Resend | `POST` resend answers the same for an address with no account, does not mail a verified account again, and is rate limited per address; the old link still works beside the new one | Covered | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart`, `packages/dartvel_core/test/email_verification_endpoints_test.dart` (group "resend") | none |
| `verified` middleware | `await DV.Auth.requireVerifiedEmail()` inside a function refuses an unverified account; in `required` mode an unconfirmed account cannot sign in | Partial | `packages/dartvel_core/lib/src/dv.dart`, `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` (`requireVerifiedEmail`), `packages/dartvel_core/test/email_verification_endpoints_test.dart` | A guard call in the function, not a `DVMiddlewares` key |
| Customize the verification mail | `DVEmailVerificationMail` builder, `sendEmailVerification` install argument | Covered | `packages/dartvel_core/lib/src/auth/account_mail.dart` | None |
| One-time code and magic-link primitives | `DVAuthTokens.issueOtp/redeemOtp`, `issueMagicLink/redeemMagicLink`; attempts capped, single use | Covered | `packages/dartvel_core/lib/src/auth/tokens.dart`; `packages/dartvel_core/test/auth_tokens_test.dart` | Only `DVMemoryAuthTokenStore` exists |
| Signed URLs (`signed` middleware) | `DV.FileStorage.signedRoute` and `verifySignedRoute`: HMAC-SHA-256 over method, path and query, expiring, optionally single-use | Partial | `packages/dartvel_core/lib/src/auth/signed_routes.dart`, `packages/dartvel_core/test/signed_routes_test.dart`, `packages/dartvel_core/test/signed_routes_server_dv_test.dart` | No `signed` middleware key; a handler calls `verifySignedRoute` |
| Verified event | `DVEmailVerified` through `DV.Events`, once; a spent link announces nothing the second time | Covered | `packages/dartvel_core/lib/src/auth/auth_events.dart`, `packages/dartvel_core/test/auth_events_test.dart` (test "a confirmed address is announced once, and a spent link announces nothing the second time") | none |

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
| Reset driver config (database or cache, expire, throttle) | `dartvel.auth.passwordReset` (on by default); link lifetime fixed at 1 hour, single use, requests limited per address and per source | Partial | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` (`passwordResetLinkLifetime`), `packages/dartvel_core/test/password_reset_endpoints_test.dart` | Lifetime and throttle are not configurable |
| `CanResetPassword`, `Notifiable` on the model | `DVPasswordProvider.changePassword(id, password)` plus the reset endpoints; no model trait | Different by design | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart`, `packages/dartvel_core/test/password_reset_endpoints_test.dart` | none |
| Trusted hosts | `dartvel.hosts` allowlist (exact and `*.` patterns); other hosts redirected | Partial | `packages/dartvel_core/lib/src/auth/session_scope.dart` l.58; `packages/dartvel_core/lib/src/web/host_routing.dart` | Not tied to reset links |
| Forgot-password request route (`sendResetLink`) | `POST <api>/auth/password/forgot` answers 202 for every address; one mail with a signed link, rate limited per address; generated `ForgotPasswordPage` | Covered | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart`, `packages/dartvel_core/test/password_reset_endpoints_test.dart` (group "asking for a link"), `packages/dartvel_cli/test/password_reset_backend_test.dart`, `packages/dartvel_flutter/test/password_reset_pages_test.dart` | none |
| Reset form and `Password::reset` (token, email, confirmed) | `POST <api>/auth/password/reset` sets the password once, signs nobody in, ends every session of the person, and does not spend the link when the password is refused; generated reset page | Covered | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart`, `packages/dartvel_core/test/password_reset_endpoints_test.dart` (group "setting the new password"), `packages/dartvel_flutter/test/password_reset_pages_test.dart` | none |
| Status translations (`passwords.php`) | Reset answers are one fixed 202 and one fixed refusal for every case, by design; no status keys | Missing | `packages/dartvel_core/test/password_reset_endpoints_test.dart` (test "every way of being refused gives the same answer") | No language file of status keys |
| `auth:clear-resets` | None | Missing | Searched | Follows reset flow |
| Reset link and email customization | `DVPasswordReset` mail builder in `account_mail.dart`, like `DVEmailVerification` | Covered | `packages/dartvel_core/lib/src/auth/account_mail.dart`, `packages/dartvel_cli/test/password_reset_generation_test.dart` | Plain mail; no template layer |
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
| `DB::transaction(closure, attempts)` | `DV.transaction(body, attempts: n)` runs the body between BEGIN and COMMIT on SQLite, PostgreSQL and MySQL; a throw rolls back every write; a nested transaction is a savepoint; a deadlock or serialization failure reruns the body; `afterCommit` and compensations still apply; on a server it is `DV.transaction` too | Covered | `packages/dartvel_core/lib/src/database/transactions.dart`, `packages/dartvel_core/test/sql_transactions_test.dart`, `packages/dartvel_core/test/server_dv_transaction_test.dart`, `packages/dartvel_core/test/transaction_test.dart` | No isolation-level argument |
| `beginTransaction/commit/rollBack` | Closure form only: the body is the transaction; there is no public begin, commit or rollback call | Partial | `packages/dartvel_core/lib/src/database/transactions.dart` | No manual begin/commit/rollBack pair |
| `artisan db` CLI shell | none | Missing | `packages/dartvel_cli/lib/src/commands/db_command.dart` has migrate, push, pull, seed only | |
| `db:show`, `db:table`, `Schema::getTables/getColumns/getIndexes/getForeignKeys` | none (SQLite `PRAGMA table_info` used internally) | Missing | `packages/dartvel_core/lib/src/schema/generated_schema.dart` `_sqliteColumns` only | No schema introspection API or command |
| `db:monitor` / DatabaseBusy event | none | Missing | none | |

### Database: Query Builder

Typed model queries (`Model.where`, `orderBy`, `limit`, `paginate`, aggregates) are the application-facing builder. Anything beyond them is raw SQL through `DV.Database.query`. `DVRecordAdapter` and `DVRecordTable` are the framework's own layer, not an application surface.
| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Fluent builder `DB::table()` | Model queries (`Order.where(...)`) are the application-facing builder; `DVRecordTable` is the framework's own layer | Partial | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` | No table-name builder over unmodelled tables; raw SQL through `DV.Database.query` |
| Typed model query (`Model::where(...)`) | `Order.where((o) => o.total > 150)`, `Model.orderBy`, `Model.query`, `limit`, `offset`; typed fields per column (text, number, date, bool, enum and their nullable forms); the query is immutable and lazy; values are parameters, never SQL | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/lib/src/database/sql_compiler.dart`, `packages/dartvel_core/test/model_query_test.dart`, `packages/dartvel_cli/test/model_query_generation_test.dart` | Runs on the in-memory engine too, without SQL. SQLite always; PostgreSQL and MariaDB groups run only when the `DARTVEL_TEST_*` ports are set |
| get / first / find / pluck / value | `all()`, `first()`, `firstOrNull()`, `find(key)`; `find` and `first` return models; `first` throws `DVNotFoundError` | Partial | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (test "first, firstOrNull, find, count and exists") | No `pluck` or `value` |
| Chunking (`chunk`, `chunkById`) | none for reads; CSV import has resumable chunks | Missing | `packages/dartvel_core/lib/src/data/import_chunking.dart` is import only | |
| Lazy streaming (`lazy`, `cursor`) | none | Missing | | `all()` loads everything |
| Aggregates (count, max, min, avg, sum) | `count()`, `sum`, `avg`, `min`, `max` run in the database | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (tests "count, exists and first are not load-all-and-filter", "sum, avg, min and max are aggregates in the database") | No `groupBy`, so no grouped aggregates |
| exists / doesntExist | `exists()` reads one row | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (test "first, firstOrNull, find, count and exists") | No `doesntExist`; negate `exists()` |
| select / distinct / addSelect | `fields:` projection in the record layer; model queries load whole models | Partial | `packages/dartvel_core/lib/src/data/model_query.dart` | No `select` or `distinct` on a model query |
| Raw expressions (selectRaw, whereRaw...) | any SQL string | Different by design | `DVDatabase.query` | No builder to be raw inside |
| Joins (inner, left, right, cross, subquery, lateral) | none | Missing | `DVMemoryRecordEngine` explicitly rejects joins | Raw SQL only |
| Unions | none | Missing | | |
| Basic where (`=`, `<>`, `<`, `>`, like) | `equals`, `notEquals`, `>`, `>=`, `<`, `<=` on number and date fields, `contains`, `startsWith`, `endsWith` on text with LIKE wildcards escaped; numbers compare as numbers | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (tests "where compares numbers as numbers, not as text", "text predicates escape LIKE wildcards and honour case") | none |
| orWhere / logical grouping | `DVFilter.any`/`all` nesting | Covered | `packages/dartvel_core/lib/src/database/records.dart`, `packages/dartvel_core/test/records_test.dart` | |
| whereNot, whereAny/All/None | `~` negates a condition, and `&` and the pipe operator combine conditions; a `not` over a null comparison does not match the null rows | Partial | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (tests that predicates combine and that a not over a null comparison does not match the null rows) | No `whereAny`, `whereAll`, `whereNone` helpers |
| whereNull / whereNotNull | `DVFilter.isNull/isNotNull` | Covered | `packages/dartvel_core/lib/src/database/records.dart` | |
| whereIn / whereBetween / whereDate / whereColumn | `oneOf`, `noneOf`, `between`, and column-to-column comparisons (`gtField`, `ltField`, `equalsField`) | Partial | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (test "equals, notEquals, oneOf and noneOf, on text and on an enum") | No `whereDate`; `between` is a pair of comparisons |
| JSON where clauses | none | Missing | | Structured fields are stored as JSON text, not queryable |
| whereExists / subquery where | A condition on a related model (`has`, `any`, `none`) compiles to a subquery in one statement | Partial | `packages/dartvel_core/lib/src/data/model_relations.dart`, `packages/dartvel_core/test/model_relations_test.dart` (test "a condition on the related model is one statement: has, any and none") | No free-form subquery or `whereExists` over an unrelated table |
| Full-text where | `Model.search` via search providers (SQLite FTS, Postgres, Meilisearch-style) | Different by design | `search/`, `packages/dartvel_core/test/sqlite_search_test.dart`, `packages/dartvel_core/test/postgres_search_test.dart` | Not a query clause |
| Vector similarity where | `Model.semanticSearch` | Different by design | `packages/dartvel_cli/test/model_semantic_generation_test.dart` | Not a query clause |
| orderBy / latest / oldest | `orderBy((row) => [row.total.asc, row.name.desc])`, `nullsFirst`/`nullsLast`; ties break on the key; numbers sort numerically | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (tests "orderBy sorts numbers numerically, ties by the next key", "nulls sort first ascending, and nullsLast moves them") | No `latest()` or `oldest()` shorthand; ordering by a field across a relation is refused |
| groupBy / having | none | Missing | | |
| limit / offset (take / skip) | `limit`, `offset` in `find` | Covered | `packages/dartvel_core/lib/src/database/records.dart` | |
| Conditional clauses (`when`) | none | Missing | | Dart `if` in builder code would do it once a builder exists |
| Insert, insertOrIgnore, insertGetId | Model `save`; the record layer has `insert` | Partial | `packages/dartvel_cli/lib/src/generators/model_generator.dart` | No `insertOrIgnore` or insert-and-get-id; keys are supplied by the app |
| Upsert / updateOrInsert | `save` writes at version read, creates when absent | Different by design | `packages/dartvel_core/lib/src/data/record_history.dart` `write`, `packages/dartvel_core/test/record_history_test.dart` | No batch `upsert(values, uniqueBy, update)` |
| update, mass update | `DVRecordAdapter.update(changes, where)` | Covered | `packages/dartvel_core/lib/src/database/records.dart` | |
| Update JSON columns | none | Missing | | |
| increment / decrement | `DV.Cache` counters only | Missing | `packages/dartvel_core/lib/src/cache/dv_cache.dart` | No column `increment` or `decrement` on a model query |
| delete / truncate | Model `destroy`; soft delete with `withDeleted`; the record layer has `delete(where)` | Partial | `packages/dartvel_cli/lib/src/generators/model_generator.dart`, `packages/dartvel_core/test/model_query_test.dart` (test "soft-deleted rows are left out unless withDeleted") | No delete or update by query on a model, no `truncate` |
| Pessimistic locking (`sharedLock`, `lockForUpdate`) | optimistic versioning on every model write (`_dv_version`, `DVConflictError`) | Different by design | `packages/dartvel_core/lib/src/data/record_history.dart`, `packages/dartvel_cli/test/model_record_versions_test.dart` | No row locks |
| Reusable query components / pipes | none | Missing | | |
| Debugging (`dd`, `toSql`, `dump`) | none | Missing | | |
| Tenant scoping of queries | `DVRecordScope` on tenant-scoped models; raw SQL naming a scoped table without `dv_tenant` is refused | Covered | `packages/dartvel_core/lib/src/database/adapter.dart` `_refuseUnscoped`, `packages/dartvel_core/test/raw_query_scoping_test.dart`, `packages/dartvel_core/test/tenant_isolation_test.dart` | Beyond Laravel core |

### Database: Pagination

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| `paginate(n)` on query builder / model | `Order.where(...).paginate(page:, perPage:)` returns a `DVPaginator` with `items`, `total`, `currentPage`, `lastPage`, `hasMorePages`, `from`, `to`; counts, pages by number, stable across ties | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (tests "paginate counts, pages by number and says where it is", "pages are stable across ties: the key is the last sort key") | none |
| `simplePaginate` | `simplePaginate(page:, perPage:)` skips the count and learns whether more exist by reading one extra row | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (test "simplePaginate skips the count and learns whether there is more") | none |
| `cursorPaginate` | `cursorPaginate(perPage:, after:)` is a keyset filter, no offset; the cursor is opaque and carries a digest of the query, so one from another query is refused | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (tests "cursorPaginate walks every row once, whatever the order", "a cursor from another query is refused, not followed", "cursorPaginate pages in the database: no offset, a keyset filter") | none |
| Paginator classes (`LengthAwarePaginator`, items, total, currentPage, lastPage, hasMorePages, url...) | `DVPaginator`, `DVSimplePage`, `DVCursorPage` with items, totals, positions and `hasMorePages`; `DVSearchResultPage` stays for search | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` | No `url()` or `nextPageUrl()` on the paginator |
| Page from `?page=` request value | none | Missing | | |
| Multiple paginators per page (`pageName`) | none | Missing | | |
| Manual paginator over an in-memory list | none | Missing | | |
| `withPath`, `appends`, `withQueryString`, `fragment` | none | Missing | | |
| `links()` view, Tailwind/Bootstrap views, `onEachSide` | `DVPagedModels` (Previous/Next, "Page n of m") and the generated `Model.List()`, `Model.Table()` and `Model.Admin()` read a page at a time | Partial | `packages/dartvel_flutter/lib/src/admin/paged_models.dart`, `packages/dartvel_flutter/test/model_admin_test.dart` (test "a paged admin reads one page at a time and moves between pages"), `packages/dartvel_cli/test/model_query_generation_test.dart` (test "List and Table read a query a page at a time, and the admin pages") | No numbered page links or `onEachSide` |
| Paginator to JSON (`total`, `per_page`, `data`...) | none | Missing | | |
| Paginated GraphQL / API lists | The generated GraphQL list takes `perPage`, `page` and `after`, and answers a `<Model>Page` with `hasMorePages`; with no page size it returns the whole list as before | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart`, `packages/dartvel_cli/test/model_query_generation_test.dart` (test "the GraphQL list pages in the database when told how big a page is") | The unpaged default is still the whole list |
| `through` / map items | Dart `items.map` on a list | Not applicable | | |

### Database: Migrations

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Generate migration (`make:migration`) | Schema is derived from `@DVModel` classes (`dartvel generate model` scaffolds the model); no migration files are written | Different by design | `packages/dartvel_cli/lib/src/commands/generate_command.dart`, `packages/dartvel_cli/lib/src/commands/db_command.dart` | No migration files |
| Migration class with `up` / `down` | None | Missing | `packages/dartvel_cli/lib/src/commands/db_command.dart` (`migrate`, `push`, `pull`, `seed` only) | Hand-written data migrations are not possible except as seeds or raw SQL |
| Squash migrations / schema dump | none | Missing | | Not needed in declarative mode |
| Run migrations (`migrate`) | `dartvel db migrate`; web-server binary applies the same schema at start | Covered | `packages/dartvel_core/lib/src/schema/generated_schema.dart` `dvApplyGeneratedSchema`, `packages/dartvel_cli/test/db_migrate_applies_test.dart`, `packages/dartvel_core/test/generated_schema_test.dart` | Declarative only |
| Pretend / dry run (`--pretend`) | `--plan`, `--dry-run`, `--against snapshot` (classifies each change instant/online/blocking) | Covered | `packages/dartvel_cli/lib/src/commands/db_command.dart`, `packages/dartvel_core/lib/src/schema/schema_planner.dart`, `packages/dartvel_cli/test/db_migrate_plan_test.dart` | Beyond Laravel |
| Migration status (`migrate:status`) | none | Missing | | No migrations table |
| Isolated execution (`--isolated`) | none | Missing | | |
| `--force` in production | `--production` gate: a blocking change is refused without `--allow-blocking "reason"` (logged) | Covered | `packages/dartvel_core/lib/src/schema/schema_planner.dart` `DVSchemaDeployGate`, `packages/dartvel_cli/test/db_migrate_plan_test.dart` | Beyond Laravel |
| Rollback / reset / refresh / fresh (`migrate:rollback`...) | none | Missing | | Owner rule: roll forward. Expand/contract phases give a safe-rollback model instead |
| Zero-downtime schema change (not in Laravel) | expand/contract phases, throttled backfill, deploy gate | Covered | `packages/dartvel_core/lib/src/schema/expand_contract.dart`, `backfill.dart`, `packages/dartvel_core/test/schema_expand_contract_test.dart`, `packages/dartvel_core/test/schema_backfill_test.dart` | Beyond Laravel |
| `Schema::create` table | `CREATE TABLE IF NOT EXISTS` generated from model | Different by design | `packages/dartvel_cli/lib/src/generators/model_generator.dart` `createTableSql` | No schema builder DSL |
| `Schema::table` update | `dvApplyGeneratedSchema` creates tables and adds the columns a model gained, on SQLite, PostgreSQL and MySQL; a legacy TEXT column is reported and converted only when asked | Covered | `packages/dartvel_core/lib/src/schema/generated_schema.dart`, `packages/dartvel_core/test/generated_schema_typed_test.dart` (tests "a column the model gained is added to an existing table, on every engine", "a legacy TEXT column is reported, and upgraded only when asked") | Never drops or renames a column outside expand/contract |
| Rename / drop table | none | Missing | | |
| `hasTable` / `hasColumn` | none public (internal PRAGMA) | Missing | | |
| Table options (engine, charset, temporary, comment) | none | Missing | | |
| Column types (string, integer, decimal, json, uuid, timestamp, etc., ~60 types) | Typed columns: `BIGINT` for `int` and `bool`, `DOUBLE PRECISION` for `double`, text and date types, so ordering and comparison are numeric | Partial | `packages/dartvel_core/lib/src/schema/generated_schema.dart`, `packages/dartvel_cli/lib/src/generators/record_columns.dart`, `packages/dartvel_core/test/generated_schema_typed_test.dart` (test "numbers are stored as numbers: ordering and comparison are numeric") | A fixed set of column types; no decimal, no per-field type choice |
| Auto-increment `id()`, `foreignId`, `uuid`, `ulid` | Primary key on the model's key field; a parent without one is given a unique key so a foreign key can point at it; the app supplies the key | Partial | `packages/dartvel_core/lib/src/schema/generated_schema.dart`, `packages/dartvel_core/test/generated_schema_typed_test.dart` (test "a parent made without a primary key is given a unique key so the foreign key can be enforced") | No auto-increment, no generated uuid or ulid key |
| `timestamps()`, `softDeletes()`, `rememberToken()` | `_dv_deleted_at` for soft delete; no created/updated columns | Partial | `packages/dartvel_cli/lib/src/generators/record_columns.dart` | timestamps absent |
| Column modifiers: nullable, default | nullable from Dart type; `default` from field initializer | Covered | `packages/dartvel_cli/lib/src/generators/model_field_defaults.dart`, `packages/dartvel_cli/test/model_field_defaults_test.dart` | Other modifiers (comment, unsigned, after, generated, invisible) missing |
| Modify column (`change`) | none; planner models `DVChangeColumnType`, `DVAddNotNull` but only to classify, not apply | Partial | `packages/dartvel_core/lib/src/schema/schema_change.dart`; `packages/dartvel_cli/test/db_migrate_plan_test.dart` "a column the model no longer has is not dropped" | Never alters or drops |
| Rename / drop column | classified by planner (`DVRenameColumn`, `DVDropColumn`); applied only via expand/contract | Partial | `packages/dartvel_core/lib/src/schema/schema_change.dart`, `packages/dartvel_core/lib/src/schema/expand_contract.dart` | No simple command |
| Indexes: index, unique, primary, fulltext, spatial | `@DVModel(indexes: [DVIndex(...)])` and `uniqueField()` create the index once, and a unique index over rows that already repeat is reported, not thrown | Partial | `packages/dartvel_core/lib/src/schema/generated_schema.dart`, `packages/dartvel_core/test/generated_schema_typed_test.dart` (tests "a declared index is created, once, and a unique one refuses a repeat", "a unique index over rows that already repeat is reported, not thrown") | No fulltext or spatial index in the schema (full-text lives in the search provider) |
| Rename / drop index | none | Missing | | |
| Foreign key constraints (`constrained`, onDelete) | A model-typed field or a `<model>Id` field gets a foreign key, with an ON DELETE rule; added to an existing table where the engine can | Covered | `packages/dartvel_core/lib/src/schema/generated_schema.dart`, `packages/dartvel_core/test/generated_schema_typed_test.dart` (tests "a foreign key is enforced", "a foreign key added to a table that already exists, where the engine can"), `packages/dartvel_core/test/model_relations_test.dart` (test "the foreign key refuses an order for a customer that does not exist") | A parent whose key repeats cannot be pointed at: it is reported and the table still works |
| Toggle FK constraints | SQLite `PRAGMA foreign_keys` flag on the adapter (on by default); PostgreSQL and MySQL enforce constraints | Partial | `packages/dartvel_core/lib/src/database/sqlite_adapter_ffi.dart` | No per-run toggle for PostgreSQL or MySQL |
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
| Lua `eval` | `client.command(['EVAL', ...])`; the Redis session store runs its multi-key changes as Lua scripts | Partial | `packages/dartvel_core/lib/src/auth/sessions.dart` (`DVRedisSessionStore`), `packages/dartvel_core/test/auth_sessions_redis_test.dart` | No named `eval` method; the test skips when no `redis-server` is installed |
| Pipelining | none; commands are sent one by one | Missing | | |
| Pub/Sub `publish`, `subscribe`, `psubscribe` | `DVRedisClient` can subscribe on a connection of its own and `command` sends `PUBLISH`; the model-sync fanout uses both | Partial | `packages/dartvel_core/lib/src/cache/redis.dart` (`listenForPushes`), `packages/dartvel_core/lib/src/sync/redis_fanout.dart`, `packages/dartvel_core/test/model_sync_redis_test.dart` (group "the fanout between two instances") | No public named `publish`/`subscribe`/`psubscribe` methods; skipped when no `redis-server` is installed |
| Redis as cache driver | `DVRedisCacheAdapter` with TTL, atomic `writeIfAbsent`, counters | Covered | `packages/dartvel_core/test/redis_cache_test.dart` (11 tests, run against a real Redis on localhost, skipped when none is reachable) | |
| Redis as queue driver | `DVRedisQueueAdapter` | Covered | `packages/dartvel_core/lib/src/queues/redis_queue.dart`, `packages/dartvel_core/test/redis_queue_test.dart` | |
| Redis as session / lock store | `DVRedisSessionStore` (a hash per session, Lua for changes that span keys, expiry on every key) and the scheduler lease on a CAS cache | Covered | `packages/dartvel_core/lib/src/auth/sessions.dart`, `packages/dartvel_core/test/auth_sessions_redis_test.dart`, `packages/dartvel_cli/test/sessions_redis_backend_test.dart`, `packages/dartvel_core/lib/src/scheduling/scheduler.dart` | No Redis lock facade; the Redis tests skip when no `redis-server` is installed |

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
| Primary keys | A `String` key field chosen by the generator, made the primary key | Partial | `packages/dartvel_core/lib/src/schema/generated_schema.dart` | No auto-increment, no composite keys, no custom key name option |
| UUID / ULID keys | none (app supplies string) | Missing | | |
| Timestamps (`created_at`, `updated_at`) | none automatic; `DVHistory` log carries `occurred_at` | Missing | grep: only a label helper | |
| Database connections per model | module-scoped database, tenant database strategies | Partial | `packages/dartvel_cli/lib/src/generators/model_generator.dart` `_dvModule.database`; `packages/dartvel_core/lib/src/tenancy/tenants.dart` | no `connection` option |
| Default attribute values | Dart field initializer becomes column DEFAULT and read fallback | Covered | `packages/dartvel_cli/test/model_field_defaults_test.dart` | |
| Refresh after write | `find` again; save returns the stored model | Different by design | `packages/dartvel_cli/lib/src/generators/model_generator.dart` `save` | |
| Strictness (prevent lazy loading, silently discarding attributes) | Dart types, build-time generator errors | Different by design | | |
| Retrieve all / find | `Model.all()`, `Model.find(key)`, and the query form `Model.query.find(key)` | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart`, `packages/dartvel_cli/test/model_record_versions_test.dart`, `packages/dartvel_core/test/model_query_test.dart` | none |
| Building queries on a model (`where`, `orderBy`...) | `Model.where`, `Model.orderBy`, `Model.query`, `Model.withDeleted` (soft-delete models) | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_cli/test/model_query_generation_test.dart` | See Database: Query Builder for what is not there |
| Refresh / fresh a model | none (re-`find`) | Missing | | |
| Chunk, lazy collections, cursors | none | Missing | | |
| Subquery selects / ordering | none | Missing | | |
| firstOrFail / findOrFail / not found exception | `find` returns null | Different by design | | |
| firstOrCreate / updateOrCreate | none | Missing | | |
| Aggregates (count, sum, max) | `Model.query.count()`, `sum`, `avg`, `min`, `max` | Covered | `packages/dartvel_core/lib/src/data/model_query.dart`, `packages/dartvel_core/test/model_query_test.dart` (test "sum, avg, min and max are aggregates in the database") | none |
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
| Model events (creating, saving, updated...) | `Model.observe(saving:, created:, ...)` hooks that run before and after a write; `Model.changes` and `watch` stay as the post-write stream | Covered | `packages/dartvel_core/lib/src/events/model_observers.dart`, `packages/dartvel_core/test/model_observers_test.dart` | none |
| Closures as events, `dispatchesEvents` | stream listeners | Different by design | | |
| Observers | `Model.observe(...)`; cancel the subscription to remove its hooks | Covered | `packages/dartvel_core/lib/src/events/model_observers.dart`, `packages/dartvel_core/test/model_observers_test.dart`, `packages/dartvel_cli/test/model_observers_generation_test.dart` | Registered by a call, not by an observer class |
| Observers and DB transactions (`afterCommit`) | `afterCommit: true` on the observation | Covered | `packages/dartvel_core/lib/src/events/model_observers.dart`, `packages/dartvel_core/test/model_observers_test.dart` (test "afterCommit: after hooks wait for the transaction and drop on rollback") | none |
| Muting events / saveQuietly | none | Missing | | |
| Row-level history and audit (not in Laravel) | `DVHistory`, `history()`, `revert()`, change capture | Covered | `packages/dartvel_core/test/record_history_test.dart`, `packages/dartvel_cli/test/model_capture_generation_test.dart` | Beyond Laravel |

### Eloquent: Relationships

A relation is declared by a model-typed field, or by a String `<model>Id`, `<model>Key` or `<model>Slug` field that names another model (`packages/dartvel_core/lib/src/data/model_relations.dart`). Belongs-to, has-many, `include` and foreign keys exist. A grep of `packages/*/lib` for `hasOne`, `manyToMany`, `belongsToMany`, `morph` and `pivot` finds nothing, so one-to-one, many-to-many, polymorphic and through relations do not.
| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| One to one / has one | none | Missing | | |
| One to many / has many | `customer.orders`: the inverse is a query scoped to the owner, and `include` loads every owner's children in one statement | Covered | `packages/dartvel_core/lib/src/data/model_relations.dart`, `packages/dartvel_core/test/model_relations_test.dart` (tests "has-many: the inverse is a query scoped to the owner", "include on has-many loads every owner children in one statement") | Declared by a model-typed field, or by a String `<model>Id`, `<model>Key` or `<model>Slug` field naming a model with a String key; no one-to-one, many-to-many or polymorphic relation |
| Belongs to (inverse), default models | Model-typed field or `<model>Id` field: `order.customer.equals(ada)`, a lazy accessor `order.customer` that says it was not loaded instead of answering null, a foreign key, and `include`; the Studio `relation:` check remains | Covered | `packages/dartvel_core/lib/src/data/model_relations.dart`, `packages/dartvel_core/test/model_relations_test.dart` (tests "belongs-to: the owner is filtered by the related model, or by its absence", "an unloaded relation says so rather than answering null") | No `withDefault` model |
| Has one of many | none | Missing | | |
| Has one / many through | none | Missing | | |
| Scoped relationships | none | Missing | | |
| Many to many, pivot table, pivot columns | none | Missing | | |
| Custom pivot models | none | Missing | | |
| Polymorphic (one/many/many-to-many) | none | Missing | | |
| Dynamic relationships | none | Missing | | |
| Querying relations (`has`, `whereHas`, `doesntHave`) | `Order.where((o) => o.customer.region.equals('EU'))` reaches a field of the related model (relation path); `has`, `any`, `none` on a relation; one statement | Covered | `packages/dartvel_core/lib/src/data/model_relations.dart`, `packages/dartvel_core/test/model_relation_paths_test.dart`, `packages/dartvel_core/test/model_relations_test.dart` (test "a condition on the related model is one statement: has, any and none") | Ordering by a related field is refused, saying why |
| Aggregating related (`withCount`, `withSum`) | none | Missing | | |
| Eager loading (`with`), nested, constrained | `query.include((row) => [row.customer])` loads related rows in one extra statement per relation however many rows there are; works on `first`, `find` and pages | Partial | `packages/dartvel_core/lib/src/data/model_relations.dart`, `packages/dartvel_core/test/model_relations_test.dart` (tests "include loads the related rows in one more statement, not one per row", "include works on first, find and pages too") | No nested or constrained eager loading |
| Lazy eager loading (`load`) | `relation.load()` on one model loads its relation on demand | Partial | `packages/dartvel_core/lib/src/data/model_relations.dart`, `packages/dartvel_core/test/model_relations_test.dart` | No `load` over a collection, no `loadMissing` |
| Automatic eager loading, prevent lazy loading | An unloaded relation throws `DVRelationNotLoadedError` instead of querying; there is no hidden lazy query | Different by design | `packages/dartvel_core/lib/src/data/model_relations.dart`, `packages/dartvel_core/test/model_relations_test.dart` (test "an unloaded relation says so rather than answering null") | No configurable automatic eager loading |
| Save / create related, `associate`, `attach`, `sync`, `toggle` | none | Missing | | |
| Touching parent timestamps | none | Missing | | |
| Embedded nested data models | A field typed as another `@DVModel` is a relationship (the stored key, with a foreign key) unless it is marked `@DVModel.embedded()`; an embedded model, or a `List` or `Map` of models, is stored as JSON text and rebuilt on read | Different by design | `packages/dartvel_cli/test/model_wire_shapes_test.dart`, `packages/dartvel_cli/test/model_references_generation_test.dart` | An embedded value cannot be queried or shared |
| Foreign keys in the database | Foreign keys from model-typed fields and `<model>Id` fields | Covered | `packages/dartvel_core/lib/src/schema/generated_schema.dart`, `packages/dartvel_core/test/generated_schema_typed_test.dart` (test "a foreign key is enforced") | Same engine caveats as the migrations row |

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
| Casts: boolean, integer, float, string | Typed Dart fields stored in typed columns (`BIGINT`, `DOUBLE PRECISION`, text, dates) and coerced on read | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart`, `packages/dartvel_core/test/generated_schema_typed_test.dart`, `packages/dartvel_cli/test/model_json_round_trip_test.dart` | none |
| `array` / `json` / `object` / `collection` | `List`, `Map` and embedded model fields stored as JSON text | Covered | `packages/dartvel_cli/test/model_structured_fields_test.dart`, `packages/dartvel_cli/test/model_wire_shapes_test.dart` | none |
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
| Fake events, bus, cache, schedule | `DV.Test.fakeEvents()` and `fakeQueue()` | Partial | `packages/dartvel_core/lib/dartvel.dart`, `packages/dartvel_core/test/events_test.dart` (group "testing") | No bus, cache or schedule fake |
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
| Password reset (link by email, reset form) | `dartvel.auth.passwordReset`, on by default | Covered | `packages/dartvel_core/test/password_reset_endpoints_test.dart`, `packages/dartvel_flutter/test/password_reset_pages_test.dart` | none |
| Email verification (verify route, resend, `verified` middleware) | Verify route and page, resend endpoint, `requireVerifiedEmail()` guard | Partial | `packages/dartvel_core/test/email_verification_endpoints_test.dart`, `packages/dartvel_flutter/test/email_verification_pages_test.dart` | No `verified` middleware key |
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
| Form object: `validate(field)`, `errors`, `valid/invalid`, `processing`, debounce | `DVForm<T>` shows every message of a refused submit under its own input, focuses the first refused one and clears them on a good save | Partial | `packages/dartvel_flutter/lib/dartvel_flutter.dart`; `packages/dartvel_flutter/test/form_validation_errors_test.dart`, `packages/dartvel_flutter/test/form_edit_test.dart`, `packages/dartvel_flutter/test/form_accessibility_test.dart` | No per-field debounced validate-as-you-type against the server |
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
| Broadcasting events and channels (public, private, presence) | `DVModelSync` (`Model.watch`), `DVPresence` with heartbeats and expiry, both across instances through the Redis fanout | Partial | `packages/dartvel_core/lib/src/sync/model_sync.dart`, `packages/dartvel_core/lib/src/sync/presence.dart`, `packages/dartvel_core/test/model_sync_test.dart`, `packages/dartvel_core/test/presence_test.dart`, `packages/dartvel_core/test/model_sync_redis_test.dart` | Model changes and presence only; no arbitrary broadcast events or per-channel authorisation |
| Pusher-protocol compatibility / Echo | Nothing found | Missing | searched `pusher` in `packages/` | none |
| Realtime for the web client over HTTP | GraphQL subscriptions over Server-Sent Events | Covered | `packages/dartvel_cli/lib/src/generators/backend_generator.dart`; `packages/dartvel_core/test/graphql_subscriptions_test.dart` | SSE, one-way |
| Installation / `reverb:install` / `install:broadcasting` | Nothing found | Missing | n/a | none |
| Application credentials, multiple apps | Nothing found | Missing | n/a | none |
| Allowed origins | `allowedOrigins` check on WebSocket upgrade | Covered | `web_socket.dart:43-53`; `packages/dartvel_shelf/test/websocket_test.dart` (11 tests) | none |
| SSL for WebSocket | Server `TlsConfig` | Partial | `packages/dartvel_shelf/lib/src/server.dart` | none beyond HTTPS |
| `reverb:start` host/port, debug, restart | Part of the app binary; no separate command | Different by design | n/a | none |
| Monitoring (connections, messages in Pulse) | Nothing found | Missing | n/a | none |
| Production tuning: open files, event loop, ports, nginx proxy | Not documented in code | Missing | n/a | none |
| Horizontal scaling (Redis pub/sub between servers) | `dartvel.sync.driver: redis` makes every instance publish its model changes and presence to a channel and subscribe to the others; reconnects with backoff | Covered | `packages/dartvel_core/lib/src/sync/redis_fanout.dart`, `packages/dartvel_core/test/model_sync_redis_test.dart` (group "the fanout between two instances"), `packages/dartvel_cli/test/model_sync_redis_backend_test.dart` | Applies to model sync and presence. Needs a Redis; no TLS (`rediss://` is refused) |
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
| Install, queueing index updates, unique jobs | Saving a searchable record queues a job that writes its public document; destroying one queues its removal; a job for a record that is gone removes the document; a refused write fails the job so it is retried | Partial | `packages/dartvel_core/lib/src/search/search_index.dart`, `packages/dartvel_core/test/search_index_test.dart` (group "DVSearchIndex"), `packages/dartvel_cli/test/model_search_index_generation_test.dart` | No unique-job collapsing of repeated saves |
| Configuring searchable data (`toSearchableArray`) | `@DVModel.searchableField()` marks fields | Covered | `packages/dartvel_core/lib/src/annotations/annotations.dart`; `packages/dartvel_cli/lib/src/generators/model_generator.dart`; `packages/dartvel_cli/test/search_model_generation_test.dart` | Bare `@DVSearchable` is deprecated |
| Database engine (SQL search, PostgreSQL full-text) | SQLite and Postgres providers | Covered | `packages/dartvel_core/lib/dartvel.dart` `DVSqliteSearchProvider`; `packages/dartvel_core/lib/src/search/postgres_search.dart`; `packages/dartvel_core/test/sqlite_search_test.dart`, `packages/dartvel_core/test/postgres_search_test.dart` | none |
| Collection engine | `DVInMemorySearchProvider` | Covered | `packages/dartvel_core/lib/dartvel.dart` | none |
| Algolia, Meilisearch (and OpenSearch) | Query providers, and write providers: a document goes to the index, a delete names the document, a rejected write is an exception | Covered | `packages/dartvel_core/lib/dartvel.dart`, `packages/dartvel_core/lib/src/search/search_index.dart`, `packages/dartvel_core/test/search_index_test.dart` (groups "MeilisearchProvider writes", "AlgoliaSearchProvider writes", "OpenSearchProvider writes"), `packages/dartvel_core/test/hosted_search_test.dart`, `packages/dartvel_core/test/search_index_live_test.dart` | The live tests need a running engine and are not part of an ordinary run |
| Typesense, Turbopuffer | Nothing found | Missing | searched `typesense`, `turbopuffer` | none |
| Batch import, add, update, remove records, pause indexing, conditional searchability | Generated models index on save and remove on destroy; `Model.reindexSearch()` queues every record for a first fill; an engine with no tenant field refuses a tenant-scoped model | Partial | `packages/dartvel_core/lib/src/search/search_index.dart`, `packages/dartvel_core/test/search_index_test.dart` (test "reindex queues every record it is given, for a first fill or after ..."), `packages/dartvel_cli/test/model_search_index_generation_test.dart` | No pause of indexing and no per-record searchability condition |
| Searching: where clauses, pagination | Typed facets, pages, highlights, facet counts | Covered | `DVSearchResultPage` (`packages/dartvel_core/lib/dartvel.dart`); `packages/dartvel_core/test/search_provider_tuning_test.dart` | none |
| Semantic and hybrid search, embeddings | Vector index, chunking, embedder interface, budgets, backfill, hybrid mode | Covered | `packages/dartvel_core/lib/src/search/semantic_search.dart`; `packages/dartvel_core/test/semantic_search_test.dart`, `packages/dartvel_core/test/latent_semantic_embedder_test.dart` | Beyond Scout |
| Typo tolerance, synonyms, highlights config | `DVSearchTuning` | Covered | `packages/dartvel_core/lib/src/search/search_tuning.dart`; `packages/dartvel_core/test/search_tuning_test.dart` | none |
| Tenant scoping of search | Scope goes into the query | Covered | `packages/dartvel_core/test/search_tenant_scope_test.dart` | none |
| Soft deletes, customising engine queries | Nothing found | Missing | n/a | none |
| Custom engines | Implement `DVSearchProvider` | Covered | `packages/dartvel_core/lib/dartvel.dart` | none |

### Laravel Socialite

| Laravel feature | Dartvel equivalent | Status | Evidence | Gap |
|---|---|---|---|---|
| Providers: Facebook, X, LinkedIn, Google, GitHub, GitLab, Bitbucket, Slack | `DVExternalProvider.google/github/gitlab/bitbucket/microsoft/linkedin/slack/x(site:)`, keys from `DVSecrets`; generic `DVOAuth2Config` for others | Covered | `packages/dartvel_core/lib/src/auth/external_sign_in.dart`; `packages/dartvel_core/test/external_provider_presets_test.dart` | No Facebook preset (its token exchange is documented as GET) |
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
