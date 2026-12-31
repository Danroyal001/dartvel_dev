// Where each built part of Dartvel is written up on the site.
//
// docs/spec-status.json records every section of NEW_SPEC.md as Shipped,
// Partial or Designed. Each Shipped or Partial section is either mapped here
// to the page and heading that covers it, or listed in kSpecKnownGaps.
// test/spec_coverage_test.dart holds both to the site and to the index, and
// the docs index page lists them all from these two lists.
import '../dartvel_client/dartvel_client.dart';

/// One built spec section and the place on the site that covers it.
class const SpecCoverage(
  /// The section title exactly as docs/spec-status.json has it.
  final String section,

  /// The docs group it is listed under, one of kDocsGroupOrder.
  final String group,

  /// The page that covers it.
  final DVRouteTarget target,

  /// A heading written in that page's source: a DocsSection title, a
  /// Heading or a card title.
  final String heading, {

  /// The DocsSection id of [heading], so a link can land on it.
  final String? anchor,
}) {
  /// Where a link to this section goes.
  String get href => anchor == null ? target.path : '${target.path}#$anchor';
}

/// Built sections and where each is covered. A section is named as
/// docs/spec-status.json names it, with a colon in place of an em dash, which
/// site copy does not use.
const List<SpecCoverage> kSpecCoverage = <SpecCoverage>[
  // Getting started
  SpecCoverage('Project Structure', 'Getting started', DVRoutes.docs,
      'Project structure', anchor: 'structure'),
  SpecCoverage('Adoption', 'Getting started', DVRoutes.docsadopting,
      'Run `dartvel init`', anchor: 'init'),
  SpecCoverage('Package Structure', 'Getting started', DVRoutes.docs,
      'One package with every import'),
  SpecCoverage('Dev Client', 'Getting started', DVRoutes.docsdevclient,
      'Pair it with `dartvel dev`', anchor: 'pair'),
  SpecCoverage('Application Entry', 'Getting started', DVRoutes.docs,
      'Choose your services at startup', anchor: 'services'),

  SpecCoverage('The Golden Path', 'Getting started', DVRoutes.docs,
      'Go from idea to production with one CLI', anchor: 'golden-path'),

  SpecCoverage('Unified Development, Transparency, and Contracts', 'Getting started', DVRoutes.docs,
      'Ask the CLI what your project contains', anchor: 'inspect'),

  SpecCoverage('Generated Code Determinism', 'Getting started', DVRoutes.docs,
      'Generated code is the same on every machine', anchor: 'determinism'),

  // App
  SpecCoverage('UI', 'App', DVRoutes.docsui, 'Wrap one child with DVBox',
      anchor: 'box'),
  SpecCoverage('Styling', 'App', DVRoutes.docsui,
      'Style anything with a chain of modifiers', anchor: 'modifiers'),
  SpecCoverage('Theme', 'App', DVRoutes.docsui, 'Theme: your colours, light and dark',
      anchor: 'theme'),
  SpecCoverage('Pages', 'App', DVRoutes.docsrouting, 'Add a page with a file',
      anchor: 'file-pages'),
  SpecCoverage('Routing', 'App', DVRoutes.docsrouting,
      'Navigate with typed DVRoutes targets', anchor: 'typed-navigation'),
  SpecCoverage('Error, Empty, and Loading States', 'App', DVRoutes.docsrouting,
      'Show loading and error states', anchor: 'loading-error'),
  SpecCoverage('SEO', 'App', DVRoutes.docsrouting,
      'Set the title and sitemap entry', anchor: 'seo'),
  SpecCoverage('State', 'App', DVRoutes.docsstate,
      'Create a signal with context.signal', anchor: 'signals'),
  SpecCoverage('Lifecycle Signals', 'App', DVRoutes.docsstate,
      'Observe the app lifecycle', anchor: 'lifecycle'),
  SpecCoverage('Platform Memory', 'App', DVRoutes.docsworkers,
      'Reserve memory up front', anchor: 'arena'),
  SpecCoverage('Accessibility', 'App', DVRoutes.docsaccessibility,
      'Fail the build on an accessibility regression', anchor: 'audit'),
  SpecCoverage('Internationalization and Localization', 'App',
      DVRoutes.docslocalization, 'Declare keys and load catalogues',
      anchor: 'keys'),

  // Data
  SpecCoverage('Models', 'Data', DVRoutes.docsmodels, 'Declare a data model',
      anchor: 'declare'),
  SpecCoverage('Validation', 'Data', DVRoutes.docsmodels,
      'Check input with validation rules', anchor: 'validation'),
  SpecCoverage('Forms', 'Data', DVRoutes.docsforms,
      'Generate a form from a model', anchor: 'automatic'),
  SpecCoverage('Generated Model Pages', 'Data', DVRoutes.docsmodels,
      'Serve a public page per record', anchor: 'model-pages'),
  SpecCoverage('Record History and Optimistic Concurrency', 'Data',
      DVRoutes.docsmodels, 'Keep and revert record history',
      anchor: 'history'),
  SpecCoverage('Search', 'Data', DVRoutes.docssearch,
      'Choose a search provider', anchor: 'providers'),
  SpecCoverage('Semantic Search and Embeddings', 'Data', DVRoutes.docssearch,
      'Search by meaning with embeddings', anchor: 'semantic'),
  SpecCoverage('Model Sync and Presence', 'Data', DVRoutes.docssync,
      'Watch model changes', anchor: 'changes'),
  SpecCoverage('Offline-First Models', 'Data', DVRoutes.docssync,
      'Keep writing while offline', anchor: 'offline'),
  SpecCoverage('Data Import, Export, and Reporting', 'Data',
      DVRoutes.docsimportexport, 'Import a CSV file', anchor: 'import'),
  SpecCoverage('Change Data Capture and Warehouse Sync', 'Data',
      DVRoutes.docschangecapture, 'Mark a data model as captured',
      anchor: 'model'),
  SpecCoverage('Media Pipeline', 'Data', DVRoutes.docsmedia,
      'Serve each image at the width it needs', anchor: 'variants'),
  SpecCoverage('Sensitive Model Fields', 'Data', DVRoutes.docsmodels,
      'Protect sensitive fields', anchor: 'sensitive'),
  SpecCoverage('Database', 'Data', DVRoutes.docsdatabase, 'Use SQLite locally',
      anchor: 'sqlite'),
  SpecCoverage('Storage-Neutral Records', 'Data', DVRoutes.docsdatabase,
      'Storage engine reference', anchor: 'records'),
  SpecCoverage('Schema Evolution', 'Data', DVRoutes.docsdatabase,
      'Migrate production safely', anchor: 'production'),
  SpecCoverage('Cache', 'Data', DVRoutes.docscache,
      'Compute a value on a miss', anchor: 'compute'),
  SpecCoverage('File Storage', 'Data', DVRoutes.docsstorage,
      'Configure a storage adapter', anchor: 'configure'),
  SpecCoverage('Data Compliance and Lifecycle', 'Data', DVRoutes.docsprivacy,
      'Export and erase a person\'s data', anchor: 'erase'),

  SpecCoverage('Platform', 'App', DVRoutes.docsdevices,
      'Call native features through DV.Platform', anchor: 'platform'),

  SpecCoverage('Home Widgets', 'App', DVRoutes.docsdevices,
      'Put a widget on the home screen', anchor: 'home-widgets'),

  SpecCoverage('Kiosk Mode', 'App', DVRoutes.docsdevices,
      'Lock a screen to your app', anchor: 'kiosk'),

  SpecCoverage('Multi-Window', 'App', DVRoutes.docsdevices,
      'Open more windows and tabs', anchor: 'windows'),

  SpecCoverage('Tab Workspaces', 'App', DVRoutes.docsdevices,
      'Open more windows and tabs', anchor: 'windows'),

  SpecCoverage('Desktop, Embedded, and Qt-Critical Capabilities', 'App', DVRoutes.docsdevices,
      'Trays, menus, shortcuts and drag and drop', anchor: 'desktop'),

  SpecCoverage('PWA', 'App', DVRoutes.docswebhosting,
      'Install it as an app, and use it offline', anchor: 'pwa'),

  SpecCoverage('Media Playback and Capture', 'App', DVRoutes.docsmedia3d,
      'Play audio and video, and record', anchor: 'media'),

  SpecCoverage('3D Scenes', 'App', DVRoutes.docsmedia3d,
      'Describe a 3D scene', anchor: 'scenes'),

  SpecCoverage('XR: Spatial Presentation', 'App', DVRoutes.docsmedia3d,
      'Open a window in space', anchor: 'xr'),

  // Backend
  SpecCoverage('Backend', 'Backend', DVRoutes.docsbackendfunctions,
      'Write a backend function', anchor: 'write'),
  SpecCoverage('Streaming Functions', 'Backend', DVRoutes.docsbackendfunctions,
      'Stream results with server-sent events', anchor: 'streams'),
  SpecCoverage('Reversible Transactions', 'Backend',
      DVRoutes.docsbackendfunctions, 'Undo partial work with a transaction',
      anchor: 'transactions'),
  SpecCoverage('Background and Durable Work', 'Backend',
      DVRoutes.docsbackendfunctions, 'Move slow work to a job',
      anchor: 'background'),
  SpecCoverage('Middleware', 'Backend', DVRoutes.docsbackendfunctions,
      'Add middleware', anchor: 'middleware'),
  SpecCoverage('Authentication', 'Backend', DVRoutes.docsauth,
      'Sign in with email and password', anchor: 'sign-in'),
  SpecCoverage('Sessions and Account Management', 'Backend', DVRoutes.docsauth,
      'List and revoke sessions', anchor: 'sessions'),
  SpecCoverage('Authorization', 'Backend', DVRoutes.docsauthorization,
      'Write a policy class', anchor: 'policy'),
  SpecCoverage('Queues, Jobs, and Signals', 'Backend', DVRoutes.docsqueues,
      'Declare a job and its handler', anchor: 'declare'),
  SpecCoverage('Scheduling', 'Backend', DVRoutes.docsqueues,
      'Schedule work with cron', anchor: 'schedules'),
  SpecCoverage('Mail and Notifications', 'Backend', DVRoutes.docsnotifications,
      'Send an email', anchor: 'mail-send'),
  SpecCoverage('Outbound HTTP', 'Backend', DVRoutes.docshttp, 'Declare a host',
      anchor: 'declare'),
  SpecCoverage('Outbound Webhooks', 'Backend', DVRoutes.docswebhooks,
      'Declare, subscribe and emit', anchor: 'emit'),
  SpecCoverage('APIs', 'Backend', DVRoutes.docsgraphql, 'The endpoints',
      anchor: 'endpoints'),
  SpecCoverage('Platform API: Keys, Scopes and OAuth Provider', 'Backend',
      DVRoutes.docsplatformapi, 'Issue an API key', anchor: 'keys'),
  SpecCoverage('Multi-tenancy', 'Backend', DVRoutes.docstenancy,
      'Resolve the tenant from the request', anchor: 'resolve'),
  SpecCoverage('AI', 'Backend', DVRoutes.docsai, 'Pick a provider',
      anchor: 'configure'),
  SpecCoverage('AI Operations', 'Backend', DVRoutes.docsai,
      'Run a prompt with a budget and a fallback', anchor: 'operations'),
  SpecCoverage('Backend Function Request Lifecycle', 'Backend',
      DVRoutes.docsbackendfunctions, 'Watch a request move through its stages',
      anchor: 'lifecycle'),
  SpecCoverage('CSRF Protection', 'Backend', DVRoutes.docsbackendfunctions,
      'CSRF protection is on for every function', anchor: 'csrf'),
  SpecCoverage('Compute: Workers and Native Offload', 'Backend',
      DVRoutes.docsworkers, 'Run a task on a worker', anchor: 'run'),

  SpecCoverage('Billing', 'Backend', DVRoutes.docsbilling,
      'Sell a plan through Stripe, Paddle or Bachs', anchor: 'subscriptions'),

  SpecCoverage('Purchases and Entitlements', 'Backend', DVRoutes.docsbilling,
      'Sell in-app purchases, checked on your server', anchor: 'purchases'),

  SpecCoverage('Commerce: Tax, Promotions, Disputes and Payouts', 'Backend', DVRoutes.docsbilling,
      'Charge with tax and promotions, and refund cleanly', anchor: 'commerce'),

  SpecCoverage('Usage Metering and Quotas', 'Backend', DVRoutes.docsbilling,
      'Meter usage and cap it per tenant', anchor: 'usage'),

  SpecCoverage('Modules', 'Backend', DVRoutes.docsmodules,
      'Add a module in one command', anchor: 'add'),

  SpecCoverage('Module Distribution and Trust', 'Backend', DVRoutes.docsmodules,
      'Publish a signed module, and pin what you mount', anchor: 'trust'),

  SpecCoverage('Module Sources', 'Backend', DVRoutes.docsmodules,
      'Where a module can come from', anchor: 'sources'),

  SpecCoverage('Native Binding Graph', 'Backend', DVRoutes.docsmodules,
      'Under the hood: native bindings and capabilities',
      anchor: 'native'),

  SpecCoverage('Web Server Rendering', 'Backend', DVRoutes.docsdeploying,
      'Serve each page with its data and head tags', anchor: 'rendering'),

  // Operations
  SpecCoverage('Server State (`initServerState`)', 'Backend',
      DVRoutes.docsbackendfunctions, 'Give a page its data with initServerState',
      anchor: 'server-state'),
  SpecCoverage('Server Provisioning', 'Operations', DVRoutes.docsdeploying,
      'Provision servers with `dartvel infra`', anchor: 'infra'),
  SpecCoverage('Backups and Restore', 'Operations', DVRoutes.docsdeploying,
      'Back up and restore with `dartvel backup` and Studio',
      anchor: 'backups'),
  SpecCoverage('Edge Security', 'Operations', DVRoutes.docsedgesecurity,
      'Sign-in is rate limited by default', anchor: 'sign-in'),
  SpecCoverage('Secrets and Environments', 'Operations', DVRoutes.docssecrets,
      'Declare your secrets', anchor: 'declare'),

  SpecCoverage('Monitoring and Observability', 'Operations', DVRoutes.docsmonitoring,
      'Read metrics and health from any backend', anchor: 'metrics'),

  SpecCoverage('Distributed Tracing', 'Operations', DVRoutes.docsopentelemetry,
      'Turn it on', anchor: 'turn-on'),


  SpecCoverage('Crash Reporting and Release Health', 'Operations', DVRoutes.docsmonitoring,
      'Crash reports are on from the first build', anchor: 'crashes'),

  SpecCoverage('Alerting, SLOs and Status Pages', 'Operations', DVRoutes.docsmonitoring,
      'Alert on error budgets and open incidents', anchor: 'alerts'),

  SpecCoverage('Product Analytics and Consent', 'Operations', DVRoutes.docsanalytics,
      'Declare consent before counting anything', anchor: 'consent'),

  SpecCoverage('Feature Flags and Staged Rollout', 'Operations', DVRoutes.docsreleases,
      'Roll a feature out with typed flags', anchor: 'flags'),

  SpecCoverage('Branch deployments', 'Operations', DVRoutes.docsreleases,
      'Give every branch its own deployment', anchor: 'previews'),

  SpecCoverage('Backend Release Management', 'Operations', DVRoutes.docsreleases,
      'Release a backend behind health gates', anchor: 'backend-releases'),

  SpecCoverage('Protocol Versioning and Client Compatibility', 'Operations', DVRoutes.docsreleases,
      'Keep old app versions working', anchor: 'old-clients'),

  // Shipping
  SpecCoverage('Deployment', 'Shipping', DVRoutes.docsdeploying,
      'Deploy with `dartvel deploy`', anchor: 'deploy'),
  SpecCoverage('Static Web Generation', 'Shipping', DVRoutes.docswebhosting,
      'What the build writes', anchor: 'output'),
  SpecCoverage('Embedded, Television, and Extension Build Targets', 'Shipping',
      DVRoutes.docsbuilding, 'TVs and embedded devices use vendor embedders',
      anchor: 'embedded'),
  SpecCoverage('Terminal Rendering', 'Shipping', DVRoutes.docsbuilding,
      'Paid targets', anchor: 'paid'),
  SpecCoverage('App Store Deployment and Privacy Manifests', 'Shipping',
      DVRoutes.docsdeploying,
      'Publish to the app stores with `dartvel deploy --store`',
      anchor: 'stores'),
  SpecCoverage('OTA Updates', 'Shipping', DVRoutes.docsupdates,
      'Release, patch and roll back', anchor: 'commands'),
  SpecCoverage('Dartvel Cloud', 'Shipping', DVRoutes.cloud,
      'Host your Dartvel web app, and build Android, Linux, macOS and web apps without setting up the toolchain.'),

  // Studio
  SpecCoverage('Admin, Devtools, and Scaffolding', 'Studio',
      DVRoutes.docsmodels, 'Add an admin screen', anchor: 'admin'),
  SpecCoverage('Dartvel Studio', 'Studio', DVRoutes.docsstudio,
      'What Studio is', anchor: 'what'),
  SpecCoverage('Content Workflow', 'Data', DVRoutes.studio, 'Content review'),
  SpecCoverage('Documentation Generation', 'Reference', DVRoutes.studio,
      'Project docs'),

  // Reference
  SpecCoverage('CLI', 'Reference', DVRoutes.docscli, 'Status',
      anchor: 'status'),
  SpecCoverage('The `.dv` Language', 'Reference', DVRoutes.docsdvlanguage,
      'Union types', anchor: 'union-types'),
  SpecCoverage('Testing', 'Reference', DVRoutes.docstesting,
      'A test with fakes', anchor: 'example'),
  SpecCoverage('Coding Agent Documentation', 'Reference', DVRoutes.docsagents,
      'What gets written', anchor: 'setup'),
  SpecCoverage('Agent Driver', 'Reference', DVRoutes.docsagents,
      'Let an agent use the page', anchor: 'driver'),
];

/// Built sections the site does not cover yet, with the group each belongs
/// in. This list only shrinks: when a page covers one, move it to
/// kSpecCoverage.
const Map<String, String> kSpecKnownGaps = <String, String>{
  // Getting started

  // App

  // Backend

  // Reference
  'Side Effort: The Dart and Flutter Stack in Rust': 'Reference',

  // Operations
};
