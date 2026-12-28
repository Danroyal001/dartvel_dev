# Dartvel and Laravel, feature by feature

Dartvel calls itself Flutter's Laravel. This page checks that against the
Laravel features people actually reach for, one row each, with the Dartvel
code that answers it. It is the short version: the full audit, 1,465 rows
with file and test evidence for each, is [`docs/laravel-parity.md`](../laravel-parity.md).

- Laravel side: the Laravel 13.x documentation (https://laravel.com/docs/13.x),
  read for the parity audit on 10 and 15 December 2026, and the package pages
  linked from it (Cashier, Horizon, Pennant, Pulse, Reverb, Sanctum, Scout,
  Socialite, Telescope).
- Dartvel side: `main` on 24 December 2026 (after release 3.50.11), plus the
  three pull requests of 24 December listed under "Built on 24 December". A
  row is **Covered** only where the code exists with a test; **Partial** says
  what is missing; **Missing** means nothing in the code does it;
  **Different** means Dartvel meets the same need another way, and says how.
- Not compared: Blade, Livewire, Vite and other PHP or browser tooling with no
  Flutter counterpart, and the hosted products (Forge, Vapor, Cloud, Nova,
  Nightwatch), which are services rather than framework features.

## The table

| Laravel | Dartvel | Status | Evidence | What is missing |
|---|---|---|---|---|
| Routing (routes file, parameters, named routes) | File-based pages (`lib/pages/invoices/[id].dart` is `/invoices/:id`) with generated typed `DVRoutes`; backend functions get their own routes | Different | `packages/dartvel_cli/lib/src/generators/routes_generator.dart` | Route model binding by key exists for data model pages only |
| Middleware (global, groups, parameters, terminable) | `@DVMiddleware.define`, arguments, groups, a global list, exclusions, a response stage | Partial | `packages/dartvel_core/lib/src/middleware/app_middleware.dart`, `packages/dartvel_core/test/middleware_runtime_test.dart` | Terminable (after the response) middleware; `signed` and `verified` as middleware keys; per-route rate-limit budget |
| Validation (rules, form requests, error bag, 422) | `DVRule`, one error bag, a typed 422, rules on data model fields and backend-function parameters | Covered | `packages/dartvel_core/lib/src/validation/rule.dart`, `packages/dartvel_core/lib/src/validation/validator.dart` | Upload rules (`file`, `image`, `mimes`, `dimensions`); a few string rules (`ulid`, `timezone`, `date_format`) |
| Eloquent models | `@DVModel` data models: `Order(...).save()`, `find`, `where`, `orderBy`, `count`, `sum`, paging | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart` | Joins, `groupBy`, `chunk`, `pluck`, update and delete by query, `firstOrCreate` |
| Relationships | belongs-to and has-many with `include` and foreign keys | Partial | `packages/dartvel_cli/lib/src/generators/model_generator.dart` | One-to-one, many-to-many with a pivot, polymorphic, has-many-through, `withCount`, `attach`/`sync` |
| Query scopes | Tenant scope and the soft-delete filter are built in | Partial | `packages/dartvel_core/lib/src/tenancy/` | Scopes an application defines (local or global) |
| Soft deletes | `@DVModel(softDelete: true)`; reads skip removed rows; `restore` | Covered | `packages/dartvel_cli/lib/src/generators/model_generator.dart` | none |
| Casts | Typed Dart fields stored in typed columns and converted on read | Different | `packages/dartvel_core/lib/src/schema/generated_schema.dart` | Encrypted casts are `@DVModel.sensitiveField()` instead; no custom cast classes |
| Observers and model events | `Order.observe(saving:, created:, ...)`, veto, after-commit | Covered | `packages/dartvel_core/lib/src/events/model_observers.dart` | Writes by `importCsv`, history revert and Studio run no observer |
| Factories | A generated test factory per data model with typed defaults, a sequence and `createMany` | Partial | `packages/dartvel_cli/test/model_factory_generation_test.dart` | The factory does not save; no fake data; it is a companion class, which the API shape rules otherwise forbid (decision pending) |
| Seeders | `dartvel db seed` runs seed files | Partial | `packages/dartvel_cli/lib/src/commands/db_command.dart` | Run one seeder (`--class`), `migrate:fresh --seed` |
| Migrations | The schema follows the data models: `dartvel db migrate` plans and applies it, expand/contract and backfills for zero-downtime changes | Different | `packages/dartvel_core/lib/src/schema/schema_planner.dart`, `packages/dartvel_core/lib/src/schema/expand_contract.dart` | Migration files with `up`/`down`, status, rollback; a data migration has nowhere to live except a seed |
| Queues and jobs | `@DVJob`, `DV.Jobs`, `DVQueues`: priorities, retries, growing backoff, delay, unique jobs, dead letters, pause; seven brokers | Partial | `packages/dartvel_core/lib/src/queues/`, `packages/dartvel_core/test/queue_scheduling_test.dart` | Chains, batches, job middleware, per-job timeout; delay and unique keys only on the memory and database queues |
| Task scheduling | `@DVBackendCron`, `@DVClientCron`, one runner across servers by lease, catch-up; **`dartvel inspect schedules` since 24 December** | Covered | `packages/dartvel_core/lib/src/scheduling/scheduler.dart`, `packages/dartvel_core/test/schedule_lease_test.dart`, `packages/dartvel_cli/test/inspect_schedules_test.dart` | Per-task time zone (designed in the spec, not built), before/after/success hooks |
| Events | `DV.Events` with queued and after-commit listeners | Covered | `packages/dartvel_core/lib/src/events/events.dart`, `packages/dartvel_core/test/events_test.dart` | none |
| Broadcasting (Reverb) | Data model sync and presence across servers over Redis; a WebSocket server in the web-server binary | Partial | `packages/dartvel_core/lib/src/websocket/ws.dart` | Arbitrary application events with per-channel authorisation; Pusher protocol (Echo) |
| Notifications | `DV.Notifications`: email, in-app, push, web push, SMS channels | Partial | `packages/dartvel_core/lib/dartvel.dart` (`DVNotifications`) | A stored in-app inbox (read and unread); the in-app channel is in memory |
| Mail | `DV.Notifications.mail` on SMTP, Resend, SendGrid, Postmark, SES, Mailgun; priority, headers; **cc, bcc, reply-to and attachments since 24 December** | Partial | `packages/dartvel_core/lib/dartvel.dart`, `packages/dartvel_core/test/mail_cc_bcc_attachments_test.dart` | Mailable classes, Markdown mail, queued mail by default, inline images (localized templates exist: `DVMailTemplate`) |
| File storage | `DV.FileStorage`: local, S3, GCS, Azure, one surface; signed links | Covered | `packages/dartvel_core/lib/src/storage/storage.dart` | none for the common case |
| Cache | `DV.Cache` (`get`, `set`, `has`, `delete`) on memory, Redis, Memcached, database; tags, locks, read-through, stale-while-revalidate | Covered | `packages/dartvel_core/lib/src/cache/dv_cache.dart` | `touch` (extend a TTL) |
| Authentication, password reset, verification | Sessions, sign-up verification, reset by e-mailed link, second factors, passkeys, SAML, LDAP | Covered | `packages/dartvel_core/lib/src/auth/auth_endpoints.dart` | none for the common case |
| Gates and policies | `DV.Auth.authorization.register(...)` per data model and action, enforced on the server and on pages | Covered | `packages/dartvel_core/lib/dartvel.dart` (`registerAction`), `packages/dartvel_flutter/test/page_policy_test.dart` | none |
| Sanctum (API tokens, SPA cookies) | API keys with scopes, shown once and hashed; session cookies for the app | Covered | `packages/dartvel_core/lib/src/auth/api_keys.dart`, `packages/dartvel_core/lib/src/auth/api_scopes.dart` | Expired-token pruning command |
| Socialite (social sign-in) | `DVExternalSignIn`; **one-line presets since 24 December**: `DVExternalProvider.google/github/gitlab/bitbucket/microsoft/linkedin/slack/x(site: ...)` | Covered | `packages/dartvel_core/lib/src/auth/external_sign_in.dart`, `packages/dartvel_core/test/external_provider_presets_test.dart` | Facebook (its token exchange is documented as GET); Slack bot tokens |
| Rate limiting | Limiter with attempts, remaining, retry-after, sign-in throttling | Covered | `packages/dartvel_core/lib/src/edge/rate_limiter.dart` | Named per-route limiters |
| Localization | Translation keys, CLDR plurals, locale negotiation, `dartvel i18n` | Covered | `packages/dartvel_core/lib/src/i18n/plural_rules.dart`, `packages/dartvel_cli/lib/src/commands/i18n_command.dart` | none |
| Testing helpers | `DV.Test.fakeEvents()`, `fakeQueue()`, memory mail and notification providers, flag overrides | Partial | `packages/dartvel_core/test/events_test.dart` | An in-process HTTP test client, database assertions (`assertDatabaseHas`), time travel |
| Artisan | `dartvel` CLI: build, dev, db, queue, flags, inspect, logs, traces, deploy and more | Partial | `packages/dartvel_cli/lib/src/commands/` | Commands an application defines (draft in PR #481); more `make:*` generators; a REPL |
| Scout (search) | `Article.search(...)` on SQL full text, Postgres, hosted engines; semantic search | Covered | `packages/dartvel_core/lib/src/search/search_index.dart` | none for the common case |
| Cashier (billing) | `DV.Billing`: Stripe, Paddle, Paystack, Flutterwave, Bachs; checkout, portal, webhooks, refunds (Paystack, Flutterwave) | Partial | `packages/dartvel_core/lib/src/billing/` | Stripe payment methods, single charges, invoice PDFs, quantities |
| Horizon (queue dashboard) | Studio queue screens and `dartvel queue` (failed, retry, discard, flush, pause) | Partial | `packages/dartvel_cli/lib/src/commands/queue_command.dart` | Job tags, metrics snapshots |
| Telescope (request inspector) | `dartvel logs`, `traces`, `metrics`; `/_dartvel/logs` and `/_dartvel/traces` for a process that opts in | Missing | `packages/dartvel_core/lib/src/observability/observability.dart` | The local request recorder the spec designs (Admin, Devtools, and Scaffolding): each request with its queries, jobs, mail and cache keys, in Studio |
| Pulse (production dashboard) | Studio Operations (SLOs, alerts, incidents, status page), Prometheus metrics, health | Partial | `packages/dartvel_core/lib/src/observability/metrics.dart` | Cache hit and slow-query cards; per-user usage |
| Pennant (feature flags) | `@DVFlags` typed flags, percentage rollout, targeting, `context.flag(...)`, Studio flags screen, `dartvel flags` | Partial | `packages/dartvel_core/lib/src/flags/flags.dart`, `packages/dartvel_core/test/flags_test.dart` | Rules are not stored or published (a Studio edit lives in one process); no route guard by flag |
| Service container | `DV.global<T>(...)` instance registry | Different | `packages/dartvel_flutter/lib/dartvel_flutter.dart` | Factory and scoped bindings, by design (the API shape rules refuse a container) |

## What the audit missed: unbuilt promises in the spec

`docs/spec-status.json` marks almost every section Partial. These are the
unbuilt pieces in its `absent` notes that a Laravel developer would look for,
beyond the rows above:

- **The local request recorder** (Admin, Devtools, and Scaffolding; status
  Designed): Telescope's job, specified and not started.
- **Feature flag rules published per environment and kept in the local
  store** (Feature Flags and Staged Rollout): `DVFlags.setRules` is a seam
  nothing feeds.
- **Markdown mail templates and queued sending by default** (Mail and Notifications).
- **`dartvel test --impacted`** and generated tests for modules (Testing).
- **Glob patterns for project paths** (Project Structure).

## Built on 24 December

- Social sign-in presets: `DVExternalProvider.google(site: ...)` and seven
  more, keys read from `DVSecrets`, and Basic client authentication for X.
  Two old presets (Bitbucket, GitHub without a display name) could not sign
  anybody in through `DVExternalSignIn`; they can now.
- Mail copies, blind copies, a reply-to address and attachments on all six
  providers. This was a spec promise (Mail and Notifications) that the code
  did not keep.
- `dartvel inspect schedules`, Laravel's `schedule:list`: every cron
  schedule, where it runs and when it runs next.

## Ranked: what to build next

1. Migration files with `up`/`down`, status and rollback (medium to large).
2. Many-to-many and the other relationships, and query breadth (large).
3. The local request recorder in Studio (medium; needs a Studio screen
   checked in a browser on a web-server build).
4. An in-process HTTP test client and factories that save (medium; the
   factory's companion-class shape needs a decision first).
5. Stored and published feature flag rules (medium).
6. A stored notification inbox, Markdown mail and queued mail (medium).
