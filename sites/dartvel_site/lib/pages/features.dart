import 'package:material_ui/material_ui.dart';

import '../components/record.dart';
import '../components/site.dart';
import '../dartvel_client/dartvel_client.dart';

/// Every section the repository records as Shipped, and nothing else.
///
/// The list follows docs/spec-status.json, and tool/site_features_check.dart
/// fails CI when the two disagree. Each body is a summary of that record in
/// a sentence or two; a section that names something missing says so after
/// "Absent:", and the card shows it.
///
/// Public because the page body is lowered into the generated router,
/// which reaches a page's public symbols through its import and cannot see
/// a private one at all.
const List<(String, String, String)> shipped = <(String, String, String)>[
  (
    'APIs',
    '`dartvel import openapi`',
    'Import an OpenAPI spec or a Postman collection as models and typed '
        'functions.',
  ),
  (
    'SEO',
    'Head tags, social cards, sitemap',
    '`dartvel build web` writes head tags and a 1200 by 630 social card for '
        'each public route. Every link shows a preview card, and the sitemap '
        'leaves out guarded routes.',
  ),
  (
    'PWA',
    'Installable and offline',
    '`dartvel build web` writes the manifest, icons and service worker. A write '
        'made offline replays in order, tested in Chrome on every push.',
  ),
  (
    'Accessibility',
    'Audited at build time',
    '`dartvel build web` fails on a control with no name, an empty heading or a '
        'skipped heading level.',
  ),
  (
    'Static Web Generation',
    '`dartvel build web`',
    'One HTML page per route, with head tags, structured data and text a '
        'crawler can read.',
  ),
];

/// Partly built: what works, then what is missing after "Absent:". The
/// checker holds this list to the index's Partial sections exactly.
const List<(String, String, String)> partial = <(String, String, String)>[
  (
    'Module Sources',
    '`dartvel add`',
    'Present: `dartvel add` mounts a Dartvel project or wraps a Dart package '
        'from pub, git or a path. It also generates one from an OpenAPI '
        'document or a GraphQL schema, and carries npm, C, Rust, WebAssembly, '
        'JVM and Swift sources to the targets each can reach. Absent: a .proto source, Node '
        'on phones, and the JVM anywhere but Android.',
  ),
  (
    'Native Binding Graph',
    'Five binding kinds',
    'Present: the set is closed and checked. Absent: the five kinds '
        'themselves.',
  ),
  (
    'Styling',
    'Fluent modifiers',
    'Present: padding, corners, colour, type, shadows, blur and rotation on '
        'one DVModifier chain. Absent: hover, pressed, dark and breakpoint '
        'variants, and scale-valued padding and colour.',
  ),
  (
    'Cache',
    'DV.Cache',
    'Present: get, set, has and delete with read-through, tags and stale '
        'reads, on memory, a database, Redis or Memcached. Keys spread across '
        'servers by rendezvous hashing. Absent: a cache shared between '
        'a device and the server, and invalidation generated from model writes.',
  ),
  (
    'AI',
    'DV.AI',
    'Present: a local adapter, structured outputs, embeddings and provider '
        'extension points. Absent: tool approvals, searchable MCP tool '
        'catalogs and per-step agent middleware.',
  ),
  (
    'Testing',
    '`dartvel test`',
    'Present: fakes for auth, queues, mail, storage and AI, plus generated '
        'model factories. Absent: running only the tests a diff can reach, '
        'and scored AI evals.',
  ),
  (
    'Project Structure',
    '`dartvel:` in pubspec.yaml',
    'Present: default paths, per-key overrides and a Dart config file. '
        'Absent: glob patterns, so pages cannot live in two directories.',
  ),
  (
    'Record History and Optimistic Concurrency',
    'Versioned writes',
    'Present: a model saves at the version it read. A hand-built model cannot '
        'overwrite a stored row, and soft delete, restore and revert are '
        'generated. Absent: form reload-and-merge and the Studio history view.',
  ),
  (
    'Outbound HTTP',
    'DV.Http',
    'Present: declared hosts with timeouts, retries, a circuit breaker and a '
        'test fake, and an undeclared URL is refused. Absent: provider adapters '
        'built on it.',
  ),
  (
    'Scheduling',
    'Cron on client and server',
    'Present: declared schedules are registered and tick in a served backend '
        'and in the app. Absent: a per-target report of how often each can run.',
  ),
  (
    'Middleware',
    'middleware: [...]',
    'Present: ten built-in middlewares run in the order you declare. Absent: '
        'page middleware that preloads data or sets SEO context.',
  ),
  (
    'Edge Security',
    'GraphQL limits and WAF rules',
    'Present: GraphQL depth and cost budgets on by default, and persisted '
        'queries. Absent: generated clients that send query hashes.',
  ),
  (
    'Sessions and Account Management',
    'Sessions, MFA, recovery codes',
    'Present: hashed session tokens, TOTP second factors and sign-in endpoints. '
        'Absent: passkeys as a second factor.',
  ),
  (
    'Theme',
    'DV.Theme.mode',
    'Present: light, dark and system switching. Absent: design tokens, fonts '
        'from config and Figma variable import.',
  ),
  (
    'Platform',
    'DV.Platform',
    'Present: native bindings through FFI and jnigen, 69 on Linux and 63 on '
        'Android, of 122 names. Absent: the iOS Swift shim has not been '
        'compiled or run, and 20 of the 41 iOS bindings need it.',
  ),
  (
    'Storage-Neutral Records',
    'One data layer, any engine',
    'Present: records, filters and versioned writes that compile to SQL, with '
        'Studio and its stores already on them. Absent: models and the other '
        'framework stores, and the MongoDB engine itself.',
  ),
  (
    'Schema Evolution',
    'Online migrations',
    'Present: a planner that classifies blocking changes per database version '
        'and runs resumable backfills. Absent: MongoDB, which is planned as the '
        'first document database.',
  ),
  (
    'Platform API: Keys, Scopes and OAuth Provider',
    'API keys and OAuth',
    'Present: scoped API keys and an OAuth provider with PKCE. Absent: a '
        'generated ApiKey model.',
  ),
  (
    'Outbound Webhooks',
    'DVWebhooks',
    'Present: signed deliveries that survive a restart and refuse private '
        'addresses. Absent: generated subscriptions and model events.',
  ),
  (
    'Model Sync and Presence',
    'Built on models and signals',
    'Present: generated change streams, watch and presence inside one '
        'process. Absent: a transport that carries changes between servers '
        'and devices.',
  ),
  (
    'Offline-First Models',
    '@DVModel(offline:)',
    'Present: save, delete and reads work offline, and the queue syncs '
        'itself on reconnect, on the web too. Absent: encrypt: true.',
  ),
  (
    'Mail and Notifications',
    'DV.Notifications.mail',
    'Present: email, in-app, push and web push. SMTP is tested against a real '
        'server. Absent: a test against a real APNS or push service.',
  ),
  (
    'Media Pipeline',
    'Image variants',
    'Present: resized image variants for web builds. Absent: uploads, AVIF and '
        'video.',
  ),
  (
    'Media Playback and Capture',
    'DVBox.video',
    'Present: player and capture state as signals, with Linux audio. Absent: '
        'playback backends for Android, iOS, macOS, Windows and web.',
  ),
  (
    'Multi-tenancy',
    'tenantScoped: true',
    'Present: tenant resolution, filtered reads and writes on generated '
        'models, and jobs that run as their tenant. Absent: '
        'creating the per-tenant schemas and databases.',
  ),
  (
    'Feature Flags and Staged Rollout',
    'DVFlags',
    'Present: typed flags with percentage rollout and targeting. Absent: '
        'publishing flag rules per environment.',
  ),
  (
    'OTA Updates',
    'DV.Updates',
    'Present: DV.Updates.check, apply and rollback run on the Shorebird '
        'updater. Patches publish into your own web-server binary with '
        '`dartvel updates patch --patch-source`, and CI patches an Android release that '
        'way with no Shorebird account. Absent: iOS.',
  ),
  (
    'Protocol Versioning and Client Compatibility',
    'dartvel.protocol.lock',
    'Present: a protocol lockfile and a handshake that refuses clients outside '
        'the window. Absent: generated clients that send the protocol header.',
  ),
  (
    'AI Operations',
    'Versioned prompts',
    'Present: fingerprinted prompts, a prompt lockfile, budgets and evals. '
        'Absent: a generator for @DVPrompt, so prompts are registered by hand.',
  ),
  (
    'Monitoring and Observability',
    'GET /metrics, GET /health',
    'Present: Prometheus metrics and health checks on every server. Absent: '
        'a log sink, so nothing an app logs goes anywhere.',
  ),
  (
    'Distributed Tracing',
    'OpenTelemetry, W3C Trace Context',
    'Present: traces, metrics and logs to any OTLP collector, set in the '
        'pubspec or by OTEL_EXPORTER_OTLP_ENDPOINT. It records request, '
        'database, outbound, job and render spans. Absent: gRPC export and '
        'job-to-request trace links.',

  ),
  (
    'Crash Reporting and Release Health',
    'DV.Crashes',
    'Present: Dart and web errors recorded and sent on the next launch. '
        'Absent: native crash handlers on JVM, iOS and Windows.',
  ),
  (
    'Alerting, SLOs and Status Pages',
    'DVServiceLevel, DVAlerting',
    'Present: error budgets, burn-rate alerts and PagerDuty delivery. Absent: '
        'incidents as a generated model.',
  ),
  (
    'Product Analytics and Consent',
    'DVAnalytics, DVConsent',
    'Present: typed events that drop what consent denies, and visits and '
        'clicks counted on your own server. Absent: generated typed events for '
        'page views and model actions.',
  ),
  (
    'Semantic Search and Embeddings',
    'Model.semanticSearch',
    'Present: keyword, semantic and hybrid search with tenant filtering, on '
        'the data model. Absent: a pgvector or hosted vector adapter.',
  ),
  (
    'Billing',
    'Stripe and Paddle',
    'Present: checkout and signed webhooks for Stripe and Paddle. Absent: a '
        'test against either live service.',
  ),
  (
    'Purchases and Entitlements',
    'DVPurchases',
    'Present: server-side receipt checks and a grants ledger. Absent: real App '
        'Store and Play adapters.',
  ),
  (
    'Usage Metering and Quotas',
    'DVMeters',
    'Present: per-tenant counters, limits and billing reports. Absent: the '
        '@DVMeter annotation and generated accessors.',
  ),
  (
    'Commerce: Tax, Promotions, Disputes and Payouts',
    'DVTax, promotions',
    'Present: tax, promotion, dispute and payout rules, tested against fakes. '
        'Absent: a test against a live provider.',
  ),
  (
    'Desktop, Embedded, and Qt-Critical Capabilities',
    'Tray, menus, drag and drop',
    'Present: tray, menus, shortcuts and drag and drop on Linux, Windows and '
        'macOS. Absent: images and HTML on the clipboard.',
  ),
  (
    'Platform Memory',
    'DV.Memory',
    'Present: preallocated memory arenas shared across isolates. Absent: a test in a '
        'real browser.',
  ),
  (
    'Compute: Workers and Native Offload',
    'DV.Workers',
    'Present: a bounded isolate pool on native and web workers on web. '
        'Absent: a build-time check for captures a worker cannot send.',
  ),
  (
    'Kiosk Mode',
    'DVKiosk',
    'Present: kiosk policy and native enforcement on Android, Linux, Windows, '
        'macOS and web. Absent: enforcement on iPadOS, Tizen and webOS.',
  ),
  (
    'Terminal Rendering',
    '`dartvel.terminal: true`',
    'Present: terminal size as a signal and launch negotiation. The '
        'terminal-only builds come with a Dartvel Cloud plan.',
  ),
  (
    '3D Scenes',
    'DVBox.scene',
    'Present: a scene document, scene graph and ray picking. Absent: a GPU '
        'renderer, so every target shows the poster.',
  ),
  (
    'XR: Spatial Presentation',
    'Volumes and immersive spaces',
    'Present: spatial window kinds, anchors and a session driven by the '
        'device. Absent: a WebGL2 renderer.',
  ),
  (
    'Multi-Window',
    'DVWindows',
    'Present: display lists on all three desktops, single-instance launch and '
        'workspace restore. Absent: tear-out.',
  ),
  (
    'Tab Workspaces',
    'DVTab',
    'Present: tab strips with reorder, persistence and a TV switcher. Absent: '
        'dragging a tab between real OS windows.',
  ),
  (
    'Content Workflow',
    'DVContentWorkflow',
    'Present: draft, review, approve and publish with an audit trail. Absent: '
        'theme and translation content in the workflow.',
  ),
  (
    'Data Import, Export, and Reporting',
    'Order.importCsv',
    'Present: CSV, NDJSON and tab-separated import, CSV, JSON, NDJSON and '
        'Excel export, and monthly reports, per model. Absent: PDF export.',
  ),
  (
    'Change Data Capture and Warehouse Sync',
    '@DVModel(capture: true)',
    'Present: captured data models delivered in order, with backfill. '
        'Absent: ClickHouse, BigQuery, Snowflake and Parquet destinations.',
  ),
  (
    'Secrets and Environments',
    '`dartvel key`',
    'Present: the app key in the Keychain, DPAPI, Secret Service and WebCrypto. '
        'Absent: Vault and KMS adapters.',
  ),
  (
    'Server Provisioning',
    '`dartvel infra`',
    'Present: a server rendered from pubspec.yaml into systemd units, Caddy '
        'and a firewall. Absent: fixing package drift, which it only reports.',
  ),
  (
    'Backend Release Management',
    'Canary and blue-green',
    'Present: release gates that roll back on a regression. Absent: '
        '`dartvel ci init`.',
  ),
  (
    'Branch deployments',
    '`dartvel deploy --preview`',
    'Present: per-branch identities and secret checks. Absent: an '
        'adapter that hosts a branch deployment.',
  ),
  (
    'Dev Client',
    '`dartvel dev`',
    'Present: Android, iOS, macOS, Linux and Windows development builds pair '
        'over TLS and hot reload on every save. Dartvel Preview runs a project on Android and desktops without building it first: its release build interprets the pages, and its development build runs everything. Absent: connecting to a preview '
        'environment, and embedded and TV development builds.',
  ),
  (
    'CLI',
    'One tool',
    'Present: create, dev, build, deploy, updates, admin, key and '
        'more, with generation inside dev and build. Absent: the crashes and '
        'meters commands, deploy --plan and deploy rollback.',
  ),
  (
    'Package Structure',
    'dartvel_dev',
    'Present: the barrels under dartvel_dev. Absent: the Rust bindings '
        'beyond one integer type. DVRust and DVRustInt are types you '
        'construct; DV has no Rust member.',
  ),
  (
    'Home Widgets',
    '@DVHomeWidget',
    'Present: generated widget pages packaged for Android and WidgetKit. '
        'Absent: a check that the Swift compiles in Xcode.',
  ),
  (
    'Application Entry',
    'DV.run()',
    'Present: DV.run() is the whole of main.dart, and @DVBoot hooks run '
        'in the app and on the server. Absent: the other headless entries, a '
        'native single-instance check, boot budgets and '
        '`dartvel migrate-code`.',
  ),
  (
    'The Golden Path',
    'create to deploy',
    'Present: create, dev, generate, db migrate, test, build, deploy, and '
        'upgrade with --plan and --project. Absent: '
        'applying the rest of an upgrade, so you make the other changes the '
        'plan lists.',
  ),
  (
    'Adoption',
    '`dartvel init`',
    'Present: `dartvel init` adds Dartvel to an existing Flutter project and '
        'changes nothing else. Absent: Riverpod and stream bridges, and Firebase '
        'or Supabase auth adapters.',
  ),
  (
    'Lifecycle Signals',
    'DV.lifecycle',
    'Present: app, build, page, request, transaction and kiosk signals. '
        'Absent: loading and route-transition states.',
  ),
  (
    'Backend Function Request Lifecycle',
    'context.lifecycle.request',
    'Present: DVContext injected first, and the stage as a read-only signal. '
        'Absent: most stages between received and response, and the '
        'transaction, authentication, rateLimit and rawPath options.',
  ),
  (
    'Modules',
    'DV.Modules',
    'Present: a module is a whole Dartvel app mounted under a path. Absent: '
        'an exports block that limits which models a parent may use.',
  ),
  (
    'Module Distribution and Trust',
    'dartvel.module.lock',
    'Present: signed module packages pinned by digest and key. Absent: '
        'checking a module\'s network and secret access while it runs.',
  ),
  (
    'Queues, Jobs, and Signals',
    'DV.Jobs and DV.Queues',
    'Present: seven queue adapters, from in-memory to Kafka, tested against '
        'real brokers in CI. Absent: delayed jobs, a backoff schedule and '
        'uniqueness keys.',
  ),
  (
    'File Storage',
    'Local disk, S3, Azure Blob, GCS',
    'Present: one storage API over the local disk, S3, Azure Blob and GCS. '
        'Azure and GCS run against Azurite and fake-gcs-server in CI. '
        'Absent: putStream and getStream.',
  ),
  (
    'Generated Model Pages',
    'Model.Page(...)',
    'Present: public pages per model with .async, .signal and .fromId. '
        'Absent: resized favicons on server-rendered pages.',
  ),
  (
    'Error, Empty, and Loading States',
    'page.loading.dart',
    'Present: loading and error companions for each page. Absent: '
        'page-level error boundaries and generated status pages.',
  ),
  (
    'Sensitive Model Fields',
    '@DVModel.sensitiveField()',
    'Present: kept out of logs, search and the admin, and encrypted: true '
        'seals the field. Absent: re-encrypting rows when a key rotates.',
  ),
  (
    'Data Compliance and Lifecycle',
    'DVPrivacy',
    'Present: erasure, export and retention sweeps with signed receipts. '
        'Absent: retention schedules set per deployment.',
  ),
  (
    'Web Server Rendering',
    '`dartvel build web-server`',
    'Present: SSR-first documents in the app\'s own theme, and pages rendered '
        'on request from model data. Absent: a request-time widget renderer; a '
        'static route uses the layout captured at build time.',
  ),
  (
    'Embedded, Television, and Extension Build Targets',
    'Tizen, webOS, eLinux',
    'Present: Tizen and Sony eLinux release builds. Absent: '
        '`dartvel build webos`, whose embedder ships Dart 3.10.9. Extensions '
        'and Fuchsia come with a Dartvel Cloud plan.',
  ),
  (
    'Unified Development, Transparency, and Contracts',
    '`dartvel inspect`, `dartvel explain`',
    'Present: inspectors for routes, models, functions and jobs. Absent: '
        'module, transaction and schema inspectors.',
  ),
  (
    'Generated Code Determinism',
    '`dartvel generate --check`',
    'Present: identical inputs give byte-identical output. Absent: `dart format` '
        'on generated files.',
  ),
  (
    'Documentation Generation',
    '`dartvel docs`',
    'Present: a docs site drawn by Flutter from your project graph, carried by a '
        'build when dartvel.docs turns it on. Absent: running it as part of dev.',
  ),
  (
    'App Store Deployment and Privacy Manifests',
    '`dartvel deploy --store`',
    'Present: `dartvel deploy --store` publishes an App Bundle to Play through '
        'its API, with store text and release notes from store/, and uploads an '
        'IPA to App Store Connect with Xcode. Absent: generated privacy '
        'manifests, App Store text, and an upload made from CI to a real store '
        'account.',
  ),
  (
    'Dartvel Cloud',
    '`dartvel build ios --cloud`',
    'Present: the --cloud options on build, deploy and key, with hosting and '
        'hosted builds at cloud.dartvel.dev. Absent: store upload from Cloud, '
        'managed iOS signing, and builds for Tizen, eLinux and extensions.',
  ),
  (
    'Coding Agent Documentation',
    'AGENTS.md and the rest',
    'Present: create and init write one rules block into every agent\'s file; '
        'dev keeps it matched to your version. Absent: '
        'architecture documents, per-module SKILL.md, the `dartvel agent` '
        'commands, and `llms.txt`.',
  ),
  (
    'Server State (`initServerState`)',
    'initServerState',
    'Present: a page loads its state from a backend function and refreshes '
        'it in place. Absent: the state in the first server-rendered HTML.',
  ),
  (
    'Agent Driver',
    'DV.Test.driver',
    'Present: DV.Test.driver reads, taps, types, scrolls and waits through '
        'the semantics tree in tests. Absent: the driver in development '
        'builds, and the `dartvel agent` commands.',
  ),
  (
    'Side Effort: The Dart and Flutter Stack in Rust',
    'The Rust port',
    'Present: Rust ports of the Dart parser, parts of the analyzer and '
        'kernel, and parts of the engine. They live in experiments/. Only '
        'the parser behind the CLI\'s syntax check ships. Absent: the VM, '
        'the compilers and the rest of the engine.',
  ),
  (
    'UI',
    'DVBox and DVText',
    'Present: one layout primitive with a modifier chain. DVBox.list, '
        '.row, .grid and .wrapLine take collections, and DVBox(child) takes '
        'one child. Absent: `User.Grid()` and `User.Masonry()`, and table '
        'filtering, pagination, column resizing and virtualization.',
  ),
  (
    'Pages',
    '@DVPage',
    'Present: a private annotated function becomes a page. It can have '
        'a block body or an expression body. Absent: app bar actions, a '
        'leading widget and the other Material and Cupertino scaffold '
        'options on @DVPage.',
  ),
  (
    'Routing',
    'Files, lib/routes.dart, GoRouter',
    'Present: file pages and lib/routes.dart share one typed router, '
        'with a stack per tab. Moving a page breaks the build at every link '
        'to it, and dartvelRoutes(at:) mounts the lot into your own '
        'GoRouter. Absent: typed targets for routes inside DVGoRoutes, and '
        'a mount for routers other than go_router and auto_route.',
  ),
  (
    'State',
    'Signals',
    'Present: signals from context.signal, reactive models and '
        'DV.global. The result of price * quantity is a signal that tracks '
        'both. Absent: signals outside Flutter (DV.signal and '
        'DVContext.builder).',
  ),
  (
    'Models',
    '@DVModel',
    'Present: one annotated class gives you the typed client, form, '
        'table and admin, regenerated by `dartvel dev` on save. '
        'Serialization, queries and lifecycle observers come with it. '
        'Absent: generated ==, hashCode and merge.',
  ),
  (
    'Forms',
    'Model.Form()',
    'Present: Article.Form() creates a record and article.Form() edits '
        'one, with an input per field. Saving checks the rules each field '
        'declares. DVForm.builder lays it out with a typed getter per '
        'field. Rejected saves announce the error and focus the field. '
        'Absent: draft recovery with DVForm(autosave: true), and a message '
        'under each input in a DVForm.builder form.',
  ),
  (
    'Backend',
    '@DVBackendFunction',
    'Present: a Dart function becomes an HTTP endpoint with a generated '
        'typed client. Absent: a Stream<DVExportResult> as a download. The '
        'flat-buffer body is decoded by the server and never sent by the '
        'generated client.',
  ),
  (
    'Streaming Functions',
    'Server-sent events',
    'Present: return a Stream and the function is served as SSE, with a '
        'typed client that reads it. Absent: the WebSocket transport and '
        'the polling fallback.',
  ),
  (
    'Authorization',
    'DV.Auth.authorization',
    'Present: typed policies over models, functions and pages. A policy '
        'nobody registered answers no. Absent: policies on storage objects '
        'and on model sync channels. Those are registered by hand, and '
        'export, forceDelete and impersonate have no enforcement point.',
  ),
  (
    'Authentication',
    'Passkeys, SAML, LDAP, Web3',
    'Present: passwords, OAuth with PKCE, magic links, one-time codes, '
        'passkeys, SAML 2.0, LDAP and Sign-In with Ethereum. LDAP runs '
        'against a real server in CI. Absent: password reset by emailed '
        'link, email verification at sign-up and biometric sign-in.',
  ),
  (
    'Database',
    'SQLite by default',
    'Present: zero-config SQLite locally, plus Postgres and MySQL with '
        'TLS. Migrations run on SQLite with `dartvel db migrate`, which '
        'writes the SQL for the others. Absent: the MongoDB adapter, read '
        'replicas and connection pool settings.',
  ),
  (
    'Search',
    'Meilisearch, OpenSearch, Algolia',
    'Present: queries with highlights and facet counts. Meilisearch and '
        'OpenSearch run live in CI. Absent: a live Algolia test, since it '
        'has no local server. A model change does not update the index yet: '
        'only semantic search enqueues jobs.',
  ),
  (
    'Internationalization and Localization',
    'Typed keys, CLDR plurals',
    'Present: translation keys are typed and extracted to ARB. Plurals '
        'follow CLDR rules for each language. Absent: relative-time '
        'formatting (DV.I18n formats numbers, currency and dates).',
  ),
  (
    'Dartvel Studio',
    'Visual page builder',
    'Present: a visual page builder with an inspector, undo and export '
        'to an ordinary @DVPage. Frontend and backend functions are built '
        'from steps, and data models are designed in the browser. Figma '
        'import, page history and multi-user editing are Studio Pro. Studio '
        'Pro is built and comes with Dartvel Cloud plans, but Cloud does not offer it yet. Absent: parity with Figma, Webflow, Bubble and '
        'Power Apps, which PARITY.md counts row by row.',
  ),
  (
    'Admin, Devtools, and Scaffolding',
    '`dartvel inspect`, `dartvel mcp`',
    'Present: one graph of your routes, models, functions and jobs. A '
        'coding agent reads it through `dartvel mcp`. Absent: search index '
        'status, logs, metrics and trace views, and the local request '
        'recorder.',
  ),
  (
    'Deployment',
    '`dartvel build web-server`',
    '`dartvel build web-server` makes one file that runs your backend and web '
        'app on Linux, macOS or Windows. It creates its SQLite database '
        'on the first run, and `dartvel deploy --functions` writes an artifact per '
        'function. Absent: building for another OS, and deploying to a cloud '
        'with your credentials.',
  ),
  (
    'CSRF Protection',
    'On by default',
    'Present: every state-changing call to a generated function needs a '
        'CSRF token, and the generated client sends it. Absent: the check '
        'for model queries and model sync events, which have no transport '
        'to carry it.',
  ),
  (
    'Reversible Transactions',
    'DV.transaction',
    'Present: DV.transaction runs between BEGIN and COMMIT on SQLite, '
        'PostgreSQL and MySQL. Savepoints and retries come with it, and '
        'context.afterCommit and context.compensate undo what ran when a '
        'later step fails. Absent: automatic inverses for file writes and '
        'cache changes, an isolation level, and a connection pool.',
  ),
  (
    'Background and Durable Work',
    '@DVJob',
    'Present: a backend function dispatches a generated job and answers '
        'at once. A worker runs it from your database, Redis, SQS, '
        'RabbitMQ, Pub/Sub or Kafka. Absent: the background, durable and '
        'retries arguments on @DVBackendFunction.',
  ),
  (
    'Validation',
    '@DVModel.validate(rules:)',
    'Present: rules on model fields and backend function inputs, one '
        'error bag, and a 422 naming every refused field. DVForm shows each '
        'message under its input. Absent: the same rules on Studio and data '
        'API writes. Checking while a person types and the form post that '
        'works without a script are not built.',
  ),
];

@DVPage(
  title: 'Dartvel features: what ships and what is partial',
  description:
      'What ships in Dartvel today and what is partial, section by '
      'section, with the evidence behind each status.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.8,
    changeFrequency: DVSitemapChangeFrequency.weekly,
  ),
)
@pragma('vm:entry-point')
Widget _featuresPage(BuildContext context) => const SiteScroll(<Widget>[
    Section(
      children: <Widget>[
        Eyebrow('WHAT WORKS TODAY'),
        Heading('$kSpecShipped shipped sections.', level: 1),
        Bullets(<String>[
          '$kSpecPartial more are partial, and each card says what is missing.',
          '$kSpecDesigned more are designed and not built, so they have no '
              'card.',
          'Every card summarises an entry in docs/spec-status.json, and CI '
              'fails when they disagree.',
        ]),
        ExternalLink('Read spec-status.json', kSpecStatusUrl),
      ],
    ),
    Section(
      tint: true,
      children: <Widget>[
        Eyebrow('SHIPPED'),
        Heading('Shipped, each backed by tests in the repo.', level: 2),
        FeatureGrid(items: shipped),
      ],
    ),
    Section(
      children: <Widget>[
        Eyebrow('PARTIAL'),
        Heading('Partly built, with the gap named.', level: 2),
        FeatureGrid(items: partial),
      ],
    ),
    Section(
      tint: true,
      children: <Widget>[
        Eyebrow('BUILT ON'),
        Heading('The projects under the build targets and updates.', level: 2),
        Body(
          'The TV and embedded targets run on '
          'embedders other people wrote. Dartvel keeps a pinned fork of '
          'each, and the building docs list what every fork changes.',
        ),
        UpstreamCredits(
          ids: <String>[
            'tizen',
            'elinux',
            'webos',
            'tvos',
          ],
        ),
        UpstreamCredit('shorebird', lead: 'DV.Updates runs on the'),
        UpstreamCredit('flutter', lead: 'Every target is built on'),
      ],
    ),
    Section(
      children: <Widget>[
        Eyebrow('START'),
        Heading('Try the shipped parts in a new app.'),
        Objection(
          'Can I rely on a partial section?',
          'Only on the part its card lists as working. Read its entry in '
              'spec-status.json first.',
        ),
        DVBox.wrapLine(<Widget>[PrimaryLink('Create your first app', '/docs')]),
      ],
    ),
  ], spacing: 0);

/// A grid where there is room, one column where there is not.
@DVFunctionalWidget()
Widget _featureGrid(
  BuildContext context, {
  required List<(String, String, String)> items,
}) => LayoutBuilder(
  builder: (BuildContext context, BoxConstraints constraints) {
    final int columns = constraints.maxWidth >= 900 ? 2 : 1;
    if (columns == 1) {
      return DVBox.list(<Widget>[
        for (final (String area, String surface, String body) f in items)
          FeatureRow(area: f.$1, surface: f.$2, body: f.$3),
      ], spacing: 14);
    }
    const double gap = 18;
    final double width = (constraints.maxWidth - gap * (columns - 1)) / columns;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: <Widget>[
        for (final (String area, String surface, String body) f in items)
          SizedBox(
            width: width,
            child: FeatureRow(area: f.$1, surface: f.$2, body: f.$3),
          ),
      ],
    );
  },
);

/// One capability: the area, the surface you actually type, what works and,
/// when the record names one, what is missing.
@DVFunctionalWidget()
Widget _featureRow(
  BuildContext context, {
  required String area,
  required String surface,
  required String body,
}) {
  final Palette palette = Palette.of(context);
  final String gap = siteGap(body);
  return DVBox(
    DVBox.list(<Widget>[
      // A wrapping line: the chip carries an API name and some are long.
      DVBox.wrapLine(<Widget>[
        Prose(
          area,
          const DVModifier()
              .fontSize(17)
              .fontWeight(.w700)
              .color(palette.ink)
              .semanticHeading(3),
        ),
        SiteChip(surface),
      ], spacing: 10),
      // One sentence. Three lines at most, so one long opening cannot make
      // its card taller than the row it sits in.
      Prose(
        siteLead(body),
        const DVModifier()
            .fontSize(15)
            .color(palette.muted)
            .lineHeight(1.6)
            .maxLines(3)
            .overflow(.ellipsis),
      ),
      if (gap.isNotEmpty)
        DVBox.list(
          <Widget>[
            const DVText('Missing').modifier(
              const DVModifier()
                  .fontSize(12)
                  .fontWeight(.w700)
                  .letterSpacing(0.8)
                  .color(palette.faint),
            ),
            Prose(
              gap,
              const DVModifier()
                  .fontSize(15)
                  .color(palette.muted)
                  .lineHeight(1.6)
                  .maxLines(3)
                  .overflow(.ellipsis),
            ),
          ],
          spacing: 4,
          crossAlign: .start,
        ),
    ], spacing: 10),
    const DVModifier()
        // No height: a wrap gives its children unbounded height.
        .paddingOnly(left: 20, top: 18, right: 20, bottom: 20)
        .backgroundColor(palette.page)
        .rounded(12)
        .border(Border.all(color: palette.rule)),
  );
}
