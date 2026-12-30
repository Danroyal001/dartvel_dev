import 'dart:math' as math;

import '../analytics/interactions.dart' show DVPageAnalytics;
import '../auth/sessions.dart' show DVMfa;
import '../data/record_history.dart' show DVConflict, DVHistory;
import '../middleware/app_middleware.dart' show DVMiddlewareToken;
import '../privacy/privacy.dart' show DVRetention;
import '../validation/rule.dart' show DVRule;
import '../web/seo_card.dart' show DVSeoCard;
import 'model_access.dart' show DVIndex, DVModelAccess;

/// Annotation for a route
class Route {
  final String path;
  final String? name;

  const Route(this.path, {this.name});
}

/// Annotation for a GET handler
class Get {
  final String path;
  const Get([this.path = '/']);
}

/// Annotation for a POST handler
class Post {
  final String path;
  const Post([this.path = '/']);
}

/// Annotation for a PUT handler
class Put {
  final String path;
  const Put([this.path = '/']);
}

/// Annotation for a DELETE handler
class Delete {
  final String path;
  const Delete([this.path = '/']);
}

/// Annotation for a PATCH handler
class Patch {
  final String path;
  const Patch([this.path = '/']);
}

/// Platform shell used by [DVPage].
enum DVPageShellMode { adaptive, material, cupertino, none }

/// Annotation for a Dartvel Page.
class DVPage {
  /// Ordered middleware executed before this declaration.
  final List<DVMiddlewareKey> middleware;
  final String? path;
  final String? title;

  /// What this page is about, in a sentence: its meta description, its
  /// og:description and the description in its structured data.
  ///
  /// A page could say what it was called and not what it was about, so
  /// every page on a site shipped the project-wide description -- fifty pages
  /// competing for one snippet, which is fifty pages a search engine has no
  /// reason to tell apart. Null keeps the project's own, which is the right
  /// answer for a page nobody has written a sentence for yet.
  final String? description;

  /// The picture a link to this page unfurls as (og:image, twitter:image), a
  /// path under the web root or an absolute URL. It wins over the card the
  /// build draws and over `dartvel.seo.image`. Null keeps the card.
  final String? image;

  /// This page's link-preview card, field by field over `dartvel.seo.card`:
  /// what it sets wins, what it leaves unset is the app's, then the
  /// default. `DVSeoCard(enabled: false)` draws none for this page.
  final DVSeoCard? card;
  final String? policy;
  final DVPageShellMode shell;
  final bool scaffold;
  final bool showAppBar;

  /// Whether the page's text can be selected. True by default -- a page whose
  /// text cannot be copied is a defect rather than a style.
  final bool selectable;

  /// Whether the browser's own find (Ctrl+F, "Find in page") reaches this
  /// page on the web. True by default: the shell keeps a findable copy of
  /// the page's rendered text in the document and scrolls to what the
  /// browser matched, with nothing for the page to add.
  ///
  /// False keeps that copy out of the document at runtime, for a page whose
  /// text should never be anywhere but its canvas. What the build wrote for
  /// crawlers and printers is left, and not searched.
  final bool findable;

  /// Whether the page scrolls when it is taller than the screen. True by
  /// default, with nothing for the page to add: the shell is the page's
  /// scroll view, and steps aside by itself for a page that brings its own
  /// (a ListView, a scrollable DVBox list, a CustomScrollView) or fills the
  /// screen (an Expanded in a column, a Scaffold, a map). False for a page
  /// that must never scroll.
  final bool scroll;
  final bool safeArea;
  final bool centerTitle;
  final bool extendBody;
  final bool resizeToAvoidBottomInset;
  final int? backgroundColor;
  final int? appBarBackgroundColor;

  /// How this page appears in `sitemap.xml`, or null for the defaults.
  ///
  /// The specification shows this argument and no Dart file had it, so a
  /// page could not say it changes daily or matters more than its
  /// neighbours -- every route was emitted with a URL and nothing else.
  final DVPageSitemap? sitemap;

  /// The second factor this device's session must have presented before the
  /// page opens, or null for none. An unsatisfied page redirects to the
  /// second-factor challenge and comes back once it is presented. The page is
  /// the interface; the backend functions it calls enforce their own `mfa`.
  final DVMfa? mfa;

  /// This page's own interaction analytics, over
  /// `dartvel.analytics.interactions`: the page wins. `DVPageAnalytics.off`
  /// counts nothing on it; `DVPageAnalytics(clicks: false)` counts the view
  /// and none of its clicks. Null follows the application.
  final DVPageAnalytics? analytics;

  /// The data model whose records this page shows, one per address:
  /// `@DVPage(record: BlogPost)` on `posts/[slug].page.dart`. Each parameter of
  /// the page's route is one of the model's fields. For a
  /// `@DVModel(workflow: true)` model this is where Studio previews a draft;
  /// the route is the page file's own, so nothing repeats it. A model with
  /// generated record pages needs none.
  final Type? record;

  const DVPage({
    this.middleware = const <DVMiddlewareKey>[],
    this.path,
    this.title,
    this.description,
    this.image,
    this.card,
    this.policy,
    this.mfa,
    this.shell = DVPageShellMode.adaptive,
    this.scaffold = true,
    this.showAppBar = false,
    this.selectable = true,
    this.findable = true,
    this.scroll = true,
    this.safeArea = true,
    this.centerTitle = false,
    this.extendBody = false,
    this.resizeToAvoidBottomInset = true,
    this.backgroundColor,
    this.appBarBackgroundColor,
    this.sitemap,
    this.analytics,
    this.record,
  });
}

/// How often a page changes, in the words sitemaps.org defines.
///
/// A crawler treats these as a hint rather than a promise, which is the
/// reason to be honest with them: a site that says hourly everywhere is
/// telling a crawler nothing, and one that says it about a page that changes
/// yearly spends somebody else's crawl budget.
enum DVSitemapChangeFrequency {
  always,
  hourly,
  daily,
  weekly,
  monthly,
  yearly,
  never;

  /// The token sitemaps.org expects, which is the enum's own name.
  String get token => name;
}

/// A page's entry in `sitemap.xml`.
///
/// [priority] is relative to the rest of this site and nothing else. It does
/// not raise a page in anybody's results; it says which of your own pages to
/// crawl first when a crawler cannot take them all.
class DVPageSitemap {
  const DVPageSitemap({this.priority, this.changeFrequency});

  /// Between 0 and 1. Out of range is refused where it is read rather than
  /// clamped, because a 5 that silently became a 1 reads as working.
  final double? priority;

  final DVSitemapChangeFrequency? changeFrequency;
}

/// Annotation for a functional widget Page
class DVFunctionalWidget {
  const DVFunctionalWidget({this.pageScrollToTop = false, this.initServerState});

  /// On a page: the generated client function of the `@DVBackendFunction`
  /// that produces its data (`getDashboard`, not `_getDashboard`). The route
  /// runs it before the page is shown and the page reads the result as
  /// `context.serverState`. See NEW_SPEC "Server State".
  final Function? initServerState;

  /// A round "To the bottom / Back to top" button at the bottom right of a
  /// long page, for the scroll view this widget builds (its layout, usually).
  /// The same as `pageScrollToTop` on a DVClassWidget or DartvelLayout.
  final bool pageScrollToTop;
}

/// How a generated `Model.Page(...)` resolves the data it renders.
/// Where a `@DVModel` is kept.
enum DVModelStorage {
  /// The application's database: a table, pages, admin, sync. The default.
  database,

  /// The visitor's own device, through `DVPreferenceStore`: a settings
  /// object read before the first frame. No table, page, admin or sync.
  device,
}

enum DVModelPageDataMode {
  /// Picks the mode from the input: an existing model renders synchronously,
  /// an id or route parameter triggers an async query, a signal renders
  /// reactively, and a cached record renders immediately then refreshes.
  auto,

  /// Renders an already-loaded model with no fetch.
  sync,

  /// Awaits a future before rendering.
  async,

  /// Rebuilds from a signal as it changes.
  reactive,

  /// Serves the cached record; does not refresh on its own.
  cached,

  /// Serves the cached record immediately, then refreshes in the background.
  staleWhileRevalidate,
}

/// Supplies the concrete parameter values a parameterized route needs during
/// static generation.
///
/// Static routes are always generated. A parameterized route cannot be unless
/// something enumerates the values to generate for it:
///
/// ```dart
/// @DVModel(publicPathsResolver: productPaths)
/// class _Product { ... }
///
/// Future<List<String>> productPaths() async =>
///     Product.public().select((product) => product.slug);
/// ```
///
/// A model generates public pages by default, and they supply these
/// automatically from its published records, which covers the common case
/// without a resolver at all. See [DVModel.publicPathsResolver].
typedef DVPublicPathsResolver = Future<List<String>> Function();

/// The part a field plays in a generated model page, set by the field-scoped
/// `@DVModel.featuredImage()`, `.pageTitle()`, `.mainContent()` and
/// `.hideFromPage()` constructors.
enum DVModelPageRole {
  /// The page's featured image.
  featuredImage,

  /// The page's title.
  pageTitle,

  /// The page's main text content.
  mainContent,

  /// Excluded from the page.
  hidden,
}

/// What an erasure does to a sensitive field:
/// `@DVModel.sensitiveField(onErase: DVErase.anonymize)`.
enum DVErase {
  /// The row goes with the erasure. The default.
  delete,

  /// The field is replaced with a tombstone and the row stays.
  anonymize,
}

/// Annotation metadata for a Dartvel data model.
///
/// The generator adds serialization and model behavior to the annotated class;
/// this annotation intentionally does not provide a fake runtime model.
class DVModel {
  final bool searchable;
  final bool billable;
  final int? nativePrice;

  /// How generated `Model.Page(...)` resolves its data by default.
  final DVModelPageDataMode pageDataMode;

  /// Whether the generator emits a page per record, and static paths for
  /// them during static generation, from this model's published records.
  ///
  /// A generated page is not necessarily public. Who may open it is the
  /// model's `view` policy, exactly as for any other read: a model whose
  /// policy admits only signed-in readers, an owner or a role has private,
  /// auth-guarded pages, and a refused reader gets 404.
  ///
  /// On by default: every model gets a page per record at
  /// `/<plural-kebab-model>/:<key>` unless it says `generatePages:
  /// false`. What a page shows is decided by the model's other
  /// declarations, not by this flag. A `@DVModel.sensitiveField()`, and the
  /// fields that identify a model's privacy `subject:`, are never on a page,
  /// in its head or structured data, in static output or in the sitemap,
  /// except for a viewer the model's `viewSensitive` policy admits. A record
  /// the model's `view` policy refuses has no page: it answers 404, exactly
  /// as a record that does not exist.
  ///
  /// Models that stand for accounts and credentials -- a `User`, a
  /// `Session`, an `ApiToken`, an `AuditLog`, a row that is its own privacy
  /// subject -- and tenant-scoped models get no page unless they ask for one
  /// with `generatePages: true`.
  ///
  /// The field-scoped constructors carry the same default so no annotation
  /// states a second one; a field's value is never read.
  final bool generatePages;

  /// Supplies the path values static generation should render for this
  /// model's parameterized route, when the default enumeration is not what is
  /// wanted.
  ///
  /// Static generation can enumerate `/about` on its own but not
  /// `/products/:slug`: nothing tells it which slugs exist. With
  /// [generatePages] the values come from the model's published
  /// records; this replaces that with an explicit resolver — a subset, an
  /// ordering, or paths drawn from somewhere the model does not know about.
  ///
  /// The route is the model's own, so it is never written out as a string.
  /// A route repeated in an annotation drifts silently the moment the page
  /// file moves, which is the failure file-based routing exists to prevent.
  final DVPublicPathsResolver? publicPathsResolver;

  /// Field-scoped metadata, set only by the named field constructors below.
  final bool encrypted;
  final bool showInForms;
  final bool showInAdmin;

  /// The part this field plays in a generated model page, when one of the
  /// page-composition field constructors set it.
  final DVModelPageRole? pageRole;

  /// Where this field sits among a generated page's remaining fields, set by
  /// `@DVModel.pageOrder(n)`. Lower comes first.
  final int? pageOrderIndex;

  /// The schema.org type this model's public page is, such as `Product`,
  /// `Article` or `Person`.
  ///
  /// Null means `Thing`, which says a page is about something and nothing
  /// more. It is declared rather than guessed from the model's name: a
  /// `Person` labelled a `Product` because it is called `Customer` is worse
  /// than the honest general type, and search engines act on the label.
  final String? schemaType;

  /// The favicon this model's generated pages wear, or null for the
  /// application's.
  ///
  /// A path the application serves. `dartvel build web` treats it as a
  /// source rather than as the file to link: it resizes and re-encodes the
  /// image and names the result after a hash of its bytes, so a page does not
  /// download a press shot to fill a 32-pixel square and the icon can be
  /// cached forever. A value naming something the build cannot read -- a CDN
  /// URL, an SVG -- is used exactly as written.
  ///
  /// Still not a derivative of the featured image, which the specification
  /// also asks for. That image is a URL a row supplied, so deriving from it
  /// means fetching an arbitrary host mid-build or mid-request; both cost
  /// more than the icon is worth.
  final String? favicon;

  /// Whether this model's rows belong to a tenant.
  ///
  /// On the shared-database strategy -- one database, one schema, rows
  /// scoped by a tenant column -- a query with no tenant predicate returns
  /// every tenant's rows. Nothing in the generated model had one, so the
  /// isolation the strategy is named for did not exist.
  ///
  /// Opt in per model rather than on for everything: a single-tenant
  /// application should not carry a column it never reads, and a model that
  /// is deliberately shared across tenants -- a currency table, a country
  /// list -- would be broken by a predicate it never asked for.
  final bool tenantScoped;

  /// Whether this field holds a 3D asset, set by `@DVModel.model3dField()`.
  final bool isModel3dField;

  /// Whether a 3D field asks for a still of its model, for where 3D cannot
  /// render.
  final bool model3dPoster;

  /// A 3D field's upload ceiling, in mebibytes.
  final int? model3dMaxSizeMb;

  /// A 3D field's triangle budget.
  final int? model3dMaxTriangles;

  /// On a `@DVModel.statusField(...)`: the value a record holds while it
  /// waits for someone, or null.
  final String? statusWaiting;

  /// On a `@DVModel.statusField(...)`: each one-click action's label and the
  /// value it sets.
  final Map<String, String> statusActions;

  /// How this model's rows reach the person they belong to, for erasure and
  /// export: `DVSubject.self` when a row is the person, `#field` for the
  /// field holding the person's id, or `DVSubject.through('column', parent:
  /// 'Model')` for a row that belongs to them through another model's row.
  ///
  /// Null for a model holding nobody's data. A model with a sensitive field
  /// and no subject path fails the build (`DV-PRIVACY-001`): an erasure could
  /// not reach it, and would report success anyway.
  final Object? subject;

  /// How long this model's rows are kept: `DVRetention.days(90)`, then
  /// deleted or anonymized, or `DVRetention.indefinite`, deliberately.
  ///
  /// A model with personal data and no retention is kept indefinitely by
  /// nobody's decision, which the build warns about (`DV-PRIVACY-002`).
  final DVRetention? retain;

  /// Set by `@DVModel.retain(years:, because:)` on a field a law requires to
  /// be kept: an erasure keeps the row, anonymizes its personal fields, and
  /// names [retainBecause] as the reason.
  final int? retainYears;
  final String? retainBecause;

  /// What an erasure does to a sensitive field, set by
  /// `@DVModel.sensitiveField(onErase: ...)`.
  final DVErase onErase;

  /// The model's change log: `DVHistory(keep: Duration(days: 365))`, or null
  /// for none.
  ///
  /// Every generated model already writes at the version it read; this adds
  /// the log of who changed what, written with each change and read back
  /// with `model.history()`. Sensitive fields are recorded as changed and
  /// never as values, and an erasure removes the log with the row.
  final DVHistory? history;

  /// Whether every write to this model is recorded as a change.
  ///
  /// On, each insert, update, delete, soft delete and restore lands in the
  /// process's configured [DVCapture] log with the record's version, the
  /// tenant and the transaction it committed in, and a consumer copies them
  /// onward in order. Sensitive fields are named in the change and never
  /// carried in it. Off, nothing is recorded.
  ///
  /// Nothing else changes: a captured model is read and written like any
  /// other, and saving a record is what records the change. A process that
  /// has configured no log writes normally and captures nothing.
  final bool capture;

  /// Whether this model's records are drafted, reviewed, scheduled and
  /// published through the content workflow, the one pages, scenes and
  /// interface text go through.
  ///
  /// On, Studio's record editor shows each record's state, the actions the
  /// workflow allows (save draft, submit for review, approve, schedule,
  /// publish, withdraw) and its version history. The model's table holds what
  /// was published and nothing else: a publish writes the record there, a
  /// withdrawal deletes it (marks it deleted where the model deletes softly).
  /// A create, change or delete that skips the workflow -- Studio's plain
  /// save, the model data API -- is refused. Who may edit, review, schedule
  /// and publish is a policy for `<Model>.edit`, `.review`, `.schedule`,
  /// `.publish` where the application registers one, and the Studio team
  /// otherwise; nobody approves a version they edited unless a policy grants
  /// `<Model>.reviewOwn`. A `local: true` model cannot have it.
  final bool workflow;

  /// Whether this model has a semantic index. On, its searchable fields are
  /// embedded when a record is saved and [semanticSearch] answers from the
  /// vectors; the embedder and the vector store are configured once with
  /// the model's own `useSemanticSearch`. Off, nothing is embedded.
  ///
  /// The id, the fields, the loader, the sensitive set and the JSON come
  /// from the model, because an index that restates them drifts from it.
  final bool semantic;

  /// How a write made on a device that could not reach the server is
  /// resolved when it is replayed. Set, the model gets a local store and a
  /// server side built from the table, key and columns it already declares,
  /// so neither is written out a second time.
  ///
  /// `DVConflict.ask` cannot work offline -- there is nobody to ask -- and
  /// stops the build rather than failing on a device.
  final DVConflict? offline;

  /// Whether this model lives on the device and nowhere else. Set, its
  /// records are kept in the device's own database -- a SQLite file in the
  /// application's data directory, IndexedDB in a browser -- and `save()`
  /// returns once the record is stored there. Nothing is queued for a
  /// server, so the log [offline] keeps and its bounds (`DV-OFFLINE-002`)
  /// do not exist: the model holds as many records as the disk does, for as
  /// long as the application is installed.
  ///
  /// It is a data model like any other. `all`, `find`, `where`, `orderBy`,
  /// `query` (with `count`, `first`, `paginate`...), `save` and `destroy`
  /// are the same calls, and `watch` hears the same changes. What it does
  /// not have is a server: no table in the generated backend, no migration,
  /// no API, GraphQL or admin route, no replay route and no public pages,
  /// so a server build neither exposes nor reads it. Signing out leaves it
  /// alone, because it is the only copy and an offline cache is not.
  ///
  /// For what an application with no backend keeps -- a song library, a
  /// recording log, an imported Bible. `local` and [offline] together stop
  /// the build, as does `tenantScoped`: a tenant is a server's idea, and a
  /// device has one owner.
  final bool local;

  /// Whether every write is checked against the version it read: on by
  /// default, because a lost update is silent. `version: false` is for
  /// append-only data whose writes never contend, and says so here.
  final bool version;

  /// Whether deleting marks the row rather than removing it. Queries skip a
  /// marked row, `Model.withDeleted` reads it, and `Model.restore(id)` brings
  /// it back.
  final bool softDelete;

  /// Who may read, create, change and delete records through the model's
  /// data API, for a model that says so here rather than in a `@DVPolicy`
  /// class. Studio stores the same rules for a model designed there.
  final DVModelAccess? access;

  /// The indexes the model asks its database for, beyond its key.
  final List<DVIndex> indexes;

  /// Where the model is kept: the database (the default), or the visitor's
  /// own device for a settings object such as a text size or a voice
  /// language. A device model is declared outside `lib/models/`, is read
  /// before the first frame with `Model.kept` and written with
  /// `model.keep()`, and has no table, page, admin or sync.
  final DVModelStorage storage;

  /// For a device model, the key it is kept under (`localStorage` in a
  /// browser, a small file on a device). Defaults to `<package>.<Model>`.
  final String? storageKey;

  /// `@DVModel.uniqueField()`: no two records hold the same value here.
  final bool unique;

  /// `@DVModel.validate(...)`: the smallest and largest number, the
  /// shortest and longest text, and a pattern the whole text matches.
  final num? min;
  final num? max;
  final int? minLength;
  final int? maxLength;
  final String? pattern;

  /// `@DVModel.validate(rules: [...])`: the rules beyond the five above, from
  /// the [DVRule] vocabulary (`DVRule.required`, `DVRule.email`,
  /// `DVRule.between(1, 5)`, `DVRule.unique(User)`...). The same rules run when
  /// the model is saved, when a backend function takes the model as a
  /// parameter, and on the client in a form.
  final List<DVRule> rules;

  /// `@DVModel.validate(label: ...)`: what a message calls the field instead
  /// of its name: `date of birth is required.`
  final String? label;

  /// `@DVModel.validate(messages: {...})`: the field's own wording by rule
  /// (`'required': 'We need your email.'`, `'min.string': ...`).
  final Map<String, String> messages;

  const DVModel({
    this.searchable = false,
    this.billable = false,
    this.nativePrice,
    this.pageDataMode = DVModelPageDataMode.auto,
    this.generatePages = true,
    this.publicPathsResolver,
    this.schemaType,
    this.favicon,
    this.tenantScoped = false,
    this.subject,
    this.retain,
    this.history,
    this.capture = false,
    this.workflow = false,
    this.semantic = false,
    this.offline,
    this.local = false,
    this.version = true,
    this.softDelete = false,
    this.access,
    this.indexes = const <DVIndex>[],
    this.storage = DVModelStorage.database,
    this.storageKey,
  }) : encrypted = false,
       unique = false,
       min = null,
       max = null,
       minLength = null,
       maxLength = null,
       pattern = null,
       rules = const <DVRule>[],
       label = null,
       messages = const <String, String>{},
       retainYears = null,
       retainBecause = null,
       onErase = DVErase.delete,
       showInForms = false,
       showInAdmin = false,
       pageRole = null,
       pageOrderIndex = null,
       isModel3dField = false,
       model3dPoster = false,
       model3dMaxSizeMb = null,
       model3dMaxTriangles = null,
      statusWaiting = null,
      statusActions = const <String, String>{};

  /// Marks a model field as sensitive: `@DVModel.sensitiveField()`.
  ///
  /// By default a sensitive field is excluded from public serialization
  /// (`toPublicJson`), generated model pages/tables/cards, search indexing,
  /// analytics, traces, and logs, and requires explicit policy authorization
  /// before it can be sent to clients. Use [showInForms]/[showInAdmin] to opt
  /// specific generated UI surfaces back in.
  ///
  /// In forms it is write-only, like a password field: `Model.Form()` and the
  /// Studio record form show an obscured input that always starts empty. A
  /// value typed there is saved, and an empty one keeps the stored value.
  /// [showInForms] makes it an ordinary, readable form field instead.
  ///
  /// [encrypted] seals the value with AES-256-GCM before it reaches the
  /// database and opens it on the way back, under the keyring in
  /// `DARTVEL_FIELD_KEYS` — a server-process environment variable, because
  /// generated model code compiles into the application bundle too and a key
  /// held anywhere the generator writes would ship to every visitor. Only
  /// `String` and `String?` can carry it, it cannot go on the field
  /// generated lookups use, and with no keyring configured the field raises
  /// rather than falling back to plaintext — so a model carrying one is
  /// persisted by the server, and saving or reading it against a device's own
  /// database gets that refusal. See [DVFieldCipher].
  const DVModel.sensitiveField({
    this.encrypted = false,
    this.showInForms = false,
    this.showInAdmin = false,
    this.onErase = DVErase.delete,
  }) : access = null,
       indexes = const <DVIndex>[],
       storage = DVModelStorage.database,
       storageKey = null,
       unique = false,
       min = null,
       max = null,
       minLength = null,
       maxLength = null,
       pattern = null,
       rules = const <DVRule>[],
       label = null,
       messages = const <String, String>{},
       searchable = false,
       subject = null,
       history = null,
       capture = false,
       workflow = false,
       semantic = false,
       offline = null,
       local = false,
       version = true,
       softDelete = false,
       retain = null,
       retainYears = null,
       retainBecause = null,
       billable = false,
       nativePrice = null,
       pageDataMode = DVModelPageDataMode.auto,
       generatePages = true,
       publicPathsResolver = null,
       pageRole = null,
       pageOrderIndex = null,
       schemaType = null,
       favicon = null,
       tenantScoped = false,
       isModel3dField = false,
       model3dPoster = false,
       model3dMaxSizeMb = null,
       model3dMaxTriangles = null,
      statusWaiting = null,
      statusActions = const <String, String>{};

  /// The rules a field's value has to meet before it is stored:
  /// `@DVModel.validate(minLength: 3, maxLength: 120)`.
  ///
  /// [min] and [max] bound a number, [minLength] and [maxLength] a text's
  /// length, and [pattern] is a regular expression the whole text matches.
  /// Checked wherever the record is written through Studio or the data API,
  /// so neither stores what the other would refuse.
  const DVModel.validate({
    this.min,
    this.max,
    this.minLength,
    this.maxLength,
    this.pattern,
    this.rules = const <DVRule>[],
    this.label,
    this.messages = const <String, String>{},
  }) : access = null,
       indexes = const <DVIndex>[],
       storage = DVModelStorage.database,
       storageKey = null,
       unique = false,
       searchable = false,
       subject = null,
       history = null,
       capture = false,
       workflow = false,
       semantic = false,
       offline = null,
       local = false,
       version = true,
       softDelete = false,
       retain = null,
       retainYears = null,
       retainBecause = null,
       onErase = DVErase.delete,
       billable = false,
       nativePrice = null,
       pageDataMode = DVModelPageDataMode.auto,
       generatePages = true,
       publicPathsResolver = null,
       encrypted = false,
       showInForms = false,
       showInAdmin = false,
       pageRole = null,
       pageOrderIndex = null,
       schemaType = null,
       favicon = null,
       tenantScoped = false,
       isModel3dField = false,
       model3dPoster = false,
       model3dMaxSizeMb = null,
       model3dMaxTriangles = null,
      statusWaiting = null,
      statusActions = const <String, String>{};

  /// Marks a field no two records may share: `@DVModel.uniqueField()`.
  ///
  /// The database is asked for a unique index on it, and a write that would
  /// repeat a value is refused before it reaches the database.
  const DVModel.uniqueField()
    : unique = true,
      access = null,
      indexes = const <DVIndex>[],
      storage = DVModelStorage.database,
      storageKey = null,
      min = null,
      max = null,
      minLength = null,
      maxLength = null,
      pattern = null,
      rules = const <DVRule>[],
      label = null,
      messages = const <String, String>{},
      searchable = false,
      subject = null,
      history = null,
      capture = false,
      workflow = false,
      semantic = false,
      offline = null,
      local = false,
      version = true,
      softDelete = false,
      retain = null,
      retainYears = null,
      retainBecause = null,
      onErase = DVErase.delete,
      billable = false,
      nativePrice = null,
      pageDataMode = DVModelPageDataMode.auto,
      generatePages = true,
      publicPathsResolver = null,
      encrypted = false,
      showInForms = false,
      showInAdmin = false,
      pageRole = null,
      pageOrderIndex = null,
      schemaType = null,
      favicon = null,
      tenantScoped = false,
      isModel3dField = false,
      model3dPoster = false,
      model3dMaxSizeMb = null,
      model3dMaxTriangles = null,
      statusWaiting = null,
      statusActions = const <String, String>{};

  /// Marks a model field for generated search indexing:
  /// `@DVModel.searchableField()`.
  const DVModel.searchableField()
    : access = null,
      indexes = const <DVIndex>[],
      storage = DVModelStorage.database,
      storageKey = null,
      unique = false,
      min = null,
      max = null,
      minLength = null,
      maxLength = null,
      pattern = null,
      rules = const <DVRule>[],
      label = null,
      messages = const <String, String>{},
      searchable = true,
      subject = null,
      history = null,
      capture = false,
      workflow = false,
      semantic = false,
      offline = null,
      local = false,
      version = true,
      softDelete = false,
      retain = null,
      retainYears = null,
      retainBecause = null,
      onErase = DVErase.delete,
      billable = false,
      nativePrice = null,
      pageDataMode = DVModelPageDataMode.auto,
      generatePages = true,
      publicPathsResolver = null,
      encrypted = false,
      showInForms = false,
      showInAdmin = false,
      pageRole = null,
      pageOrderIndex = null,
      schemaType = null,
      favicon = null,
      tenantScoped = false,
      isModel3dField = false,
      model3dPoster = false,
      model3dMaxSizeMb = null,
      model3dMaxTriangles = null,
      statusWaiting = null,
      statusActions = const <String, String>{};

  /// Marks the field a generated model page uses as its featured image:
  /// `@DVModel.featuredImage()`.
  ///
  /// Without it the page takes the first public image/media field. Only one
  /// field per model may carry it.
  const DVModel.featuredImage() : this._page(DVModelPageRole.featuredImage);

  /// Marks the field a generated model page uses as its title:
  /// `@DVModel.pageTitle()`.
  ///
  /// Without it the page takes the first public `String` field named `title`
  /// or `name`, else the first public `String` field.
  const DVModel.pageTitle() : this._page(DVModelPageRole.pageTitle);

  /// Marks the field that says where a record is in a review -- a comment
  /// held for a moderator, an order to confirm, a listing to check:
  /// `@DVModel.statusField(waiting: 'pending', actions: {'Approve':
  /// 'approved', 'Reject': 'rejected'})`.
  ///
  /// Studio's Data screen then counts the records whose field holds
  /// [waiting] beside the model, offers a filter to them, and puts each of
  /// [actions] on every record as one click that sets the field to its
  /// value (the label is what the button says). Written as literals, which
  /// the generator reads. The field stays an ordinary field everywhere else.
  const DVModel.statusField({
    required String waiting,
    Map<String, String> actions = const <String, String>{},
  }) : this._page(null, null, waiting, actions);

  /// Marks the field a generated model page renders as its main text content:
  /// `@DVModel.mainContent()`.
  ///
  /// Without it the page picks the longest non-empty text field at render
  /// time, ignoring the title and any hidden or sensitive field.
  const DVModel.mainContent() : this._page(DVModelPageRole.mainContent);

  /// Excludes the field from generated model pages:
  /// `@DVModel.hideFromPage()`.
  ///
  /// The field stays part of the model, its serialization, and its forms —
  /// this only removes it from the generated page. Use
  /// `@DVModel.sensitiveField()` for data that must not reach clients at all.
  const DVModel.hideFromPage() : this._page(DVModelPageRole.hidden);

  /// Keeps a model-typed field stored inside the record, as JSON text, the
  /// way every nested model was before relationships: `@DVModel.embedded()
  /// final Address address`.
  ///
  /// Without it a field whose type is another data model is a relationship:
  /// the column holds the related model's key, the database has a foreign key
  /// on it, and reading the record loads the related model. Embed a value
  /// that has no life of its own (a postal address, a line of an invoice), or
  /// one that must stay as it was when it was written. `dartvel migrate-code`
  /// writes this on every existing nested field, so upgrading changes nothing.
  const DVModel.embedded() : this._page(null);

  /// Sets where the field appears among a generated page's remaining fields:
  /// `@DVModel.pageOrder(3)`.
  ///
  /// Lower values come first; unannotated fields keep declaration order after
  /// every ordered one.
  const DVModel.pageOrder(int order) : this._page(null, order);

  /// Marks the number a model's records are ordered by, lowest first:
  /// `@DVModel.sortOrder() final int position = 0`.
  ///
  /// Studio's Data table then lets a person drag the rows into order, or move
  /// one up or down with the keyboard, and writes the numbers. One field per
  /// model; an `int`.
  const DVModel.sortOrder() : this._page(null);

  /// Marks a field as a 3D asset: `@DVModel.model3dField()`.
  ///
  /// The field holds a `DVSceneAsset`, the verified reference
  /// `DVModel3DFieldPolicy.accept` makes from an upload. The generated model
  /// carries the limits as `Model.model3dFields`, `model.viewer3D()` renders
  /// the field in an orbit viewer, and the generated page renders that
  /// viewer where the field appears. [maxSizeMb] and [maxTriangles] bound an
  /// upload; [poster] asks for a still of the model for where 3D cannot
  /// render.
  const DVModel.model3dField({
    bool poster = true,
    int? maxSizeMb,
    int? maxTriangles,
  }) : access = null,
       indexes = const <DVIndex>[],
       storage = DVModelStorage.database,
       storageKey = null,
       unique = false,
       min = null,
       max = null,
       minLength = null,
       maxLength = null,
       pattern = null,
       rules = const <DVRule>[],
       label = null,
       messages = const <String, String>{},
       isModel3dField = true,
       subject = null,
       history = null,
       capture = false,
       workflow = false,
       semantic = false,
       offline = null,
       local = false,
       version = true,
       softDelete = false,
       retain = null,
       retainYears = null,
       retainBecause = null,
       onErase = DVErase.delete,
       model3dPoster = poster,
       model3dMaxSizeMb = maxSizeMb,
       model3dMaxTriangles = maxTriangles,
       statusWaiting = null,
       statusActions = const <String, String>{},
       searchable = false,
       billable = false,
       nativePrice = null,
       pageDataMode = DVModelPageDataMode.auto,
       generatePages = true,
       publicPathsResolver = null,
       encrypted = false,
       showInForms = false,
       showInAdmin = false,
       pageRole = null,
       pageOrderIndex = null,
       schemaType = null,
       favicon = null,
       tenantScoped = false;

  /// Marks the field whose row a law requires to be kept:
  /// `@DVModel.retain(years: 7, because: 'tax law')`.
  ///
  /// An erasure that reaches the row keeps it for [years], replaces its
  /// personal fields, and reports the row with [because] -- which exists so
  /// the answer to "why do you still have my invoice" is in the codebase
  /// rather than in somebody's memory.
  const DVModel.retain({required int years, required String because})
    : access = null,
      indexes = const <DVIndex>[],
      storage = DVModelStorage.database,
      storageKey = null,
      unique = false,
      min = null,
      max = null,
      minLength = null,
      maxLength = null,
      pattern = null,
      rules = const <DVRule>[],
      label = null,
      messages = const <String, String>{},
      retainYears = years,
      retainBecause = because,
      subject = null,
      history = null,
      capture = false,
      workflow = false,
      semantic = false,
      offline = null,
      local = false,
      version = true,
      softDelete = false,
      retain = null,
      onErase = DVErase.delete,
      searchable = false,
      billable = false,
      nativePrice = null,
      pageDataMode = DVModelPageDataMode.auto,
      generatePages = true,
      publicPathsResolver = null,
      encrypted = false,
      showInForms = false,
      showInAdmin = false,
      pageRole = null,
      pageOrderIndex = null,
      schemaType = null,
      favicon = null,
      tenantScoped = false,
      isModel3dField = false,
      model3dPoster = false,
      model3dMaxSizeMb = null,
      model3dMaxTriangles = null,
      statusWaiting = null,
      statusActions = const <String, String>{};

  const DVModel._page(
    this.pageRole, [
    this.pageOrderIndex,
    this.statusWaiting,
    this.statusActions = const <String, String>{},
  ])
    : access = null,
      indexes = const <DVIndex>[],
      storage = DVModelStorage.database,
      storageKey = null,
      unique = false,
      min = null,
      max = null,
      minLength = null,
      maxLength = null,
      pattern = null,
      rules = const <DVRule>[],
      label = null,
      messages = const <String, String>{},
      searchable = false,
      subject = null,
      history = null,
      capture = false,
      workflow = false,
      semantic = false,
      offline = null,
      local = false,
      version = true,
      softDelete = false,
      retain = null,
      retainYears = null,
      retainBecause = null,
      onErase = DVErase.delete,
      billable = false,
      nativePrice = null,
      pageDataMode = DVModelPageDataMode.auto,
      generatePages = true,
      publicPathsResolver = null,
      encrypted = false,
      showInForms = false,
      showInAdmin = false,
      schemaType = null,
      favicon = null,
      tenantScoped = false,
      isModel3dField = false,
      model3dPoster = false,
      model3dMaxSizeMb = null,
      model3dMaxTriangles = null;
}

/// Marks a model property for generated search indexing.
@Deprecated(
  'Use @DVModel.searchableField() instead. '
  'Model-scoped annotations live under the DVModel parent.',
)
class DVSearchable {
  const DVSearchable();
}

/// Marks a model field as sensitive.
///
/// See [DVModel.sensitiveField] for the canonical form and full behaviour.
@Deprecated(
  'Use @DVModel.sensitiveField() instead. '
  'Model-scoped annotations live under the DVModel parent.',
)
class DVSensitiveModelField {
  final bool encrypted;
  final bool showInForms;
  final bool showInAdmin;

  const DVSensitiveModelField({
    this.encrypted = false,
    this.showInForms = false,
    this.showInAdmin = false,
  });
}

/// How a backend function treats the signed proof a Dartvel form sends with
/// its submission: when it was drawn, its hidden field, the captcha token.
enum DVFormCheck {
  /// Every call must carry valid, unused proof, from a browser or not.
  required,

  /// Proof that is present is checked; a call without any is let through.
  optional,

  /// Not checked.
  off,
}

/// Annotation for a Dartvel Backend Function
class DVBackendFunction {
  /// Ordered middleware executed before this declaration.
  final List<DVMiddlewareKey> middleware;
  final String? policy;

  /// The second factor the caller's session must have presented, or null for
  /// none: `DVMfa.required` for one at some point in the session,
  /// `DVMfa.recent(Duration(minutes: 15))` for one within the window.
  ///
  /// Refused with 401 and RFC 9470's `insufficient_user_authentication`, so
  /// the client asks for a code and retries rather than signing out.
  final DVMfa? mfa;

  /// The exact path the function is served at, outside the API base path,
  /// such as `'/payments/webhook'`. Mutually exclusive with [rawPathSuffix].
  ///
  /// A string literal of plain segments: the build reads it from source and
  /// refuses anything else, path parameters included.
  final String? rawPath;

  /// Appended to the generated path: `'/public'` on
  /// `functions/catalog.get.dart` serves `<apiBasePath>/catalog/public`.
  /// Mutually exclusive with [rawPath].
  final String? rawPathSuffix;

  /// Declares this backend function an AI tool, the same as `@DVAITool` on any
  /// other function: it is added to the generated AI tool registry
  /// (`ai_tools.g.dart`) with this description, even when the project does not
  /// expose every backend function as a tool. MCP, WebMCP, App Intents and App
  /// Functions are planned to read this one registry; none exists yet.
  final DVAITool? aiTool;

  /// The rules the function's inputs have to meet, by parameter name, checked
  /// on the server on every call before the function runs, whatever the client
  /// checked. A refusal answers 422 with every refused field:
  /// `{"error": "...", "errors": {"email": ["email is required."]}}`.
  ///
  /// ```dart
  /// @DVBackendFunction(rules: {
  ///   'email': [DVRule.required, DVRule.email],
  ///   'items.*.qty': [DVRule.min(1)],
  /// })
  /// Future<Order> _createOrder(String email, List<Line> items) async => ...
  /// ```
  ///
  /// A key is a parameter name, or a path into one (`address.zip`,
  /// `items.*.sku`). A parameter that is a data model is also held to that
  /// model's own `@DVModel.validate` rules without writing them again. A key
  /// naming no parameter fails `dartvel build`.
  final Map<String, List<DVRule>> rules;

  /// Wording for this function's refusals, most specific first:
  /// `'email.required'`, `'min.string'`, `'required'`. See [DVValidationMessages].
  final Map<String, String> messages;

  /// What a message calls an input instead of its name: `{'dob': 'date of birth'}`.
  final Map<String, String> attributes;

  /// Runs the function on a worker instead of in the request: the route
  /// answers 202 with `{"jobId", "queue"}` once the call is on the queue, and
  /// the function runs from there, retried by [retries] and dead-lettered when
  /// they run out. It compiles onto `DVQueues`; it is not a second mechanism.
  ///
  /// The function returns `Future<void>` (nothing is left to answer with), and
  /// its arguments have to be JSON, so a file upload cannot be one. A
  /// `DARTVEL_ROLE=worker` process, or a server given no role, runs the calls.
  final bool background;

  /// The call survives a restart: it is refused with a 503, and not queued,
  /// while the queue lives only in the process. Needs [background]. Without
  /// it, a durable function that returns its result to the caller is a workflow
  /// engine, and that is not built.
  final bool durable;

  /// How many more attempts follow a failed one. Only with [background].
  final int retries;

  /// The queue the call goes on; `default` when null. Only with [background].
  final String? queue;

  /// The delay the queue records between attempts. Only with [background].
  final Duration backoff;

  /// A run that takes longer is a failed attempt. Only with [background].
  final Duration? timeout;

  /// The call keeps working with no network. When the server cannot be
  /// reached, the generated client keeps the call on the device and throws
  /// `DVCallQueued`; the device sends it, oldest first, with an idempotency
  /// key once the server can be reached, and the route answers a key it has
  /// answered with the first answer, so a resend never runs it twice. A call
  /// the server refuses is listed in `DV.Platform.network.queue.refused`.
  /// Not on a GET, and not with a file or stream parameter: a call is kept
  /// as JSON.
  final bool offline;

  /// Whether a call must carry the signed proof a Dartvel form sends
  /// (`dartvel.forms`): [DVFormCheck.required] for a function a public form
  /// submits to (a contact form, a comment), so a script that posts
  /// straight to it is refused; [DVFormCheck.off] for an API call that
  /// is no form. The default, [DVFormCheck.optional], checks proof that is
  /// present. A refusal is `422 form_refused`, "That did not go through.
  /// Wait a moment, then try again."
  final DVFormCheck formProof;

  const DVBackendFunction({
    this.middleware = const <DVMiddlewareKey>[],
    this.policy,
    this.mfa,
    this.rawPath,
    this.rawPathSuffix,
    this.aiTool,
    this.rules = const <String, List<DVRule>>{},
    this.messages = const <String, String>{},
    this.attributes = const <String, String>{},
    this.background = false,
    this.durable = false,
    this.retries = 2,
    this.queue,
    this.backoff = const Duration(seconds: 30),
    this.timeout,
    this.offline = false,
    this.formProof = DVFormCheck.optional,
  }) : assert(
         rawPath == null || rawPathSuffix == null,
         'rawPath and rawPathSuffix are mutually exclusive',
       ),
       assert(retries >= 0, 'retries cannot be negative'),
       assert(!durable || background, 'durable needs background: true');
}

/// A command-line command, from a private function.
///
/// ```dart
/// @DVCommand(description: 'Backfill search vectors for one tenant')
/// Future<void> _reindex(String tenant, {bool dryRun = false}) async { ... }
/// ```
///
/// `dartvel routes` generates `reindex <tenant> [--[no-]dry-run]`, with
/// parsing, `--help` and argument types read from the signature: positional
/// parameters are arguments, named ones options, a `bool` a flag, a
/// `List<String>` an option given any number of times, and an omitted option
/// takes the default the signature declares. The command is named after the
/// function in kebab-case unless [name] says otherwise. An `int` return is
/// the exit status.
///
/// A named parameter says more about itself with [DVCommand.option]:
///
/// ```dart
/// @DVCommand(description: 'Check the toolchain')
/// void _doctor({
///   @DVCommand.option(help: 'Targets to check.', allowed: <String>['android', 'ios'])
///   List<String> target = const <String>[],
/// }) { ... }
/// ```
class DVCommand {
  /// [aliases] are other names the command answers to (`dartvel run` for
  /// `dartvel dev`); a [hidden] command runs but is not listed.
  const DVCommand({
    required this.description,
    this.name,
    this.invocation,
    this.aliases = const <String>[],
    this.hidden = false,
  })  : help = null,
        allowed = null,
        allowedFrom = null,
        allowedHelp = null,
        negatable = true,
        fromHost = false,
        abbr = null,
        valueHelp = null,
        splitCommas = true;

  /// On a named parameter of a `@DVCommand` function: its help line, the
  /// values it accepts ([allowed], or [allowedFrom] when they are known only
  /// at run time, such as targets a package registers), whether a flag has a
  /// `--no-` form, and whether the option is left out of `--help`.
  ///
  /// [fromHost] marks a value the program hosting the command supplies (a
  /// test's process runner or project directory) rather than the command
  /// line: it is not an option at all, may have any type, and takes its
  /// default when the host gives nothing.
  ///
  /// [abbr] is a one-letter form (`-p 8080`), [aliases] other long names
  /// (`--expect-color` for `--expect-colour`), [valueHelp] the placeholder
  /// help shows for the value (`--port=<port>`), [allowedHelp] a line for each
  /// allowed value, and `splitCommas: false` keeps a list option's value with
  /// commas in it whole.
  const DVCommand.option({
    this.name,
    this.help,
    this.allowed,
    this.allowedFrom,
    this.allowedHelp,
    this.negatable = true,
    this.hidden = false,
    this.fromHost = false,
    this.abbr,
    this.aliases = const <String>[],
    this.valueHelp,
    this.splitCommas = true,
  })  : description = '',
        invocation = null;

  /// On a library: the group its subcommands belong to, and the line the
  /// command list shows for it.
  ///
  /// ```dart
  /// @DVCommand.group(name: 'flags', description: 'Manage feature flags.')
  /// library;
  ///
  /// @DVCommand(name: 'flags list', description: 'List the declared flags.')
  /// void _flagsList() { ... }
  /// ```
  const DVCommand.group({required String this.name, required this.description})
      : invocation = null,
        help = null,
        allowed = null,
        allowedFrom = null,
        allowedHelp = null,
        negatable = true,
        hidden = false,
        fromHost = false,
        abbr = null,
        aliases = const <String>[],
        valueHelp = null,
        splitCommas = true;

  /// What the command does, the line `--help` and the command list show.
  final String description;

  /// The command's name, when not the function's in kebab-case. A name with
  /// spaces is a subcommand: `flags list` is `list` under `flags`. On
  /// `@DVCommand.option`, the option's name when not the parameter's in
  /// kebab-case (`--class`, which no Dart parameter can be called).
  final String? name;

  /// The usage line `--help` shows, when the one derived from the signature
  /// says less (`dartvel explain [DV-WINDOW-004 | DV-WINDOW]`).
  final String? invocation;

  /// An option's help line.
  final String? help;

  /// The only values an option accepts.
  final List<String>? allowed;

  /// The values an option accepts, computed when the command line is read.
  final List<String> Function()? allowedFrom;

  /// Whether a flag can be turned off with `--no-<name>`.
  final bool negatable;

  /// Whether the option, or the command, is accepted but not listed.
  final bool hidden;

  /// Other names: of the command on `@DVCommand`, of the option on
  /// `@DVCommand.option`.
  final List<String> aliases;

  /// An option's one-letter form.
  final String? abbr;

  /// The placeholder help shows for an option's value.
  final String? valueHelp;

  /// A help line for each allowed value.
  final Map<String, String>? allowedHelp;

  /// Whether a list option splits a value at commas.
  final bool splitCommas;

  /// Whether the parameter is supplied by the host rather than the command
  /// line.
  final bool fromHost;
}

/// Annotation for a Backend Cron Job
class DVBackendCron {
  final String cron;

  /// Whether the occurrences missed while the process was down are run when
  /// it comes back.
  ///
  /// Null is not false: it is this schedule saying nothing, which lets the
  /// application's own blanket setting decide. A schedule that writes false
  /// has decided for itself and wins over that -- a nightly digest sent four
  /// times the morning a server comes back is worse than one digest missed.
  /// True is right for work that writes a row per period, where a missing
  /// period is a hole in the data.
  final bool? catchUp;

  const DVBackendCron(this.cron, {this.catchUp});
}

/// Annotation for a Client Cron Job
class DVClientCron {
  final String cron;

  /// See [DVBackendCron.catchUp]. A phone is closed far more often than a
  /// server is down, so the blanket default matters more here.
  final bool? catchUp;

  const DVClientCron(this.cron, {this.catchUp});
}

/// Annotation for a durable background job.
class DVJob {
  final String? queue;
  final int priority;
  final int maxAttempts;
  final int backoffSeconds;

  /// Whether this annotation marks a handler function rather than a payload
  /// class. Set only by [DVJob.handler].
  final bool isHandler;

  const DVJob({
    this.queue,
    this.priority = 0,
    this.maxAttempts = 3,
    this.backoffSeconds = 30,
  }) : isHandler = false;

  /// Marks the function that runs a job: `@DVJob.handler()`.
  ///
  /// The function takes the generated payload type as its only parameter. Job
  /// metadata is grouped under the job annotation rather than a standalone
  /// name, which also leaves the [DVJobHandler] typedef — the runtime handler
  /// function type — free to keep meaning what it means.
  const DVJob.handler()
    : queue = null,
      priority = 0,
      maxAttempts = 3,
      backoffSeconds = 30,
      isHandler = true;
}

/// Annotation for backend function/page middleware.
///
/// `@DVMiddleware.define('role')` on a private function in
/// `lib/backend/middleware/` defines a middleware an application writes
/// itself; see `DVMiddlewareCall`. The function takes one `DVMiddlewareCall`
/// and is named on a route with `DVMiddlewares.use('role', args: [...])`.
class DVMiddleware {
  final List<String> names;

  /// The name an application-defined middleware is declared under, or null
  /// on the plain list form.
  final String? name;

  const DVMiddleware(this.names) : name = null;

  /// Defines the application middleware [name] (lower camel case, and not one
  /// of the built-in keys), on a private function taking a `DVMiddlewareCall`.
  const DVMiddleware.define(String this.name) : names = const <String>[];
}

class DVMiddlewareKey {
  final String name;

  const DVMiddlewareKey(this.name);

  @override
  String toString() => name;
}

/// Typed annotation for page, layout, model, storage, and backend middleware.
@Deprecated('Use middleware: on @DVPage or @DVBackendFunction instead.')
class DVUseMiddleware {
  final List<DVMiddlewareKey> middleware;

  const DVUseMiddleware(this.middleware);
}

class DVMiddlewares {
  static const auth = DVMiddlewareKey('auth');
  static const policy = DVMiddlewareKey('policy');
  static const tenant = DVMiddlewareKey('tenant');
  static const cors = DVMiddlewareKey('cors');
  static const csrf = DVMiddlewareKey('csrf');
  static const rateLimit = DVMiddlewareKey('rateLimit');
  static const rateLimitCheckout = DVMiddlewareKey('rateLimitCheckout');
  static const requestLogging = DVMiddlewareKey('requestLogging');
  static const tracing = DVMiddlewareKey('tracing');
  static const securityHeaders = DVMiddlewareKey('securityHeaders');
  static const csp = DVMiddlewareKey('csp');
  static const bodyLimit = DVMiddlewareKey('bodyLimit');
  static const uploadLimit = DVMiddlewareKey('uploadLimit');
  static const compression = DVMiddlewareKey('compression');
  static const locale = DVMiddlewareKey('locale');
  static const idempotency = DVMiddlewareKey('idempotency');
  static const cacheTags = DVMiddlewareKey('cacheTags');
  static const featureFlags = DVMiddlewareKey('featureFlags');
  static const maintenance = DVMiddlewareKey('maintenance');

  /// An application-defined middleware, with arguments:
  /// `DVMiddlewares.use('role', args: ['admin'])` runs the middleware defined
  /// with `@DVMiddleware.define('role')` and hands it `['admin']`.
  ///
  /// Written inside the annotation, not kept in a constant: the generator
  /// reads the literal at build time, so the order and the arguments of every
  /// route are fixed before anything runs. Arguments are string literals.
  static DVMiddlewareKey use(String name, {List<String> args = const <String>[]}) =>
      DVMiddlewareKey(DVMiddlewareToken(name, args).encoded);

  /// A named list of middleware, declared once under `dartvel.middleware.groups`
  /// in `pubspec.yaml` and expanded where it is named, in its own order.
  /// A group with one entry is an alias.
  static DVMiddlewareKey group(String name) => DVMiddlewareKey('@$name');

  /// Takes [key] off this route although a group or the global list adds it.
  /// Excluding a group removes every middleware in it; excluding
  /// `DVMiddlewares.use('role')` without arguments removes `role` whatever
  /// arguments it was given.
  static DVMiddlewareKey without(DVMiddlewareKey key) =>
      DVMiddlewareKey('!${key.name}');
}

/// Annotation for model/resource authorization policies.
class DVPolicy {
  final Type resource;

  const DVPolicy(this.resource);
}

class DVPolicyAction {
  static const viewAny = 'viewAny';
  static const view = 'view';

  /// Whether the caller may see a record's `@DVModel.sensitiveField()`s, and
  /// the fields naming its privacy subject, where they would otherwise be
  /// left out -- on the record's generated page. Separate from [view]
  /// because a policy that lets anybody read an article must not, by that
  /// alone, let anybody read its editor's notes. Nothing registered refuses.
  static const viewSensitive = 'viewSensitive';
  static const create = 'create';
  static const update = 'update';
  static const delete = 'delete';
  static const restore = 'restore';
  static const forceDelete = 'forceDelete';
  static const export = 'export';
  static const impersonate = 'impersonate';
}

class DVPolicies {
  static const viewAdmin = 'viewAdmin';
  static const refund = 'refund';
  static const manageBilling = 'manageBilling';
  static const exportData = 'exportData';
  static const impersonate = 'impersonate';
}

/// Annotation for supported home-screen and lock-screen widgets.
///
/// "Home widgets act like `DVPage` and support the same shell properties," so
/// these are [DVPage]'s, with the same names and the same defaults: the page
/// Dartvel generates at `/widgets/<id>` is a page, and a property that means
/// one thing on a page and another here would be worse than not having it.
///
/// [title] is the one that also leaves the application. A launcher's widget
/// picker and WidgetKit's gallery both ask for a name, and without a title
/// they are given the identifier -- `step-counter`, a route segment, sitting
/// among the names of somebody's applications.
class DVHomeWidget {
  final String? title;
  final DVPageShellMode shell;
  final bool scaffold;
  final bool showAppBar;
  final bool selectable;
  final bool safeArea;
  final bool centerTitle;
  final bool extendBody;
  final bool resizeToAvoidBottomInset;
  final int? backgroundColor;
  final int? appBarBackgroundColor;

  const DVHomeWidget({
    this.title,
    this.shell = DVPageShellMode.adaptive,
    this.scaffold = true,
    this.showAppBar = false,
    this.selectable = true,
    this.safeArea = true,
    this.centerTitle = false,
    this.extendBody = false,
    this.resizeToAvoidBottomInset = true,
    this.backgroundColor,
    this.appBarBackgroundColor,
  });
}

/// Annotation for exposing a function as an AI-callable tool.
class DVAITool {
  final String? description;
  const DVAITool({this.description});
}

/// Annotation for excluding a backend function from AI tool auto-exposure.
class DVAIHidden {
  const DVAIHidden();
}

/// CSRF helper surface used by generated backend, form, model, DB, and realtime flows.
class DVCSRF {
  const DVCSRF();

  static const fieldName = '_dv_csrf';
  static const headerName = 'x-dartvel-csrf-token';

  String token() {
    final random = math.Random.secure();
    const alphabet =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return String.fromCharCodes(
      List<int>.generate(
        32,
        (_) => alphabet.codeUnitAt(random.nextInt(alphabet.length)),
      ),
    );
  }

  bool validate(String? token, {String? bodyToken}) {
    if (token == null || !_isValidToken(token)) return false;
    if (bodyToken != null && bodyToken != token) return false;
    return true;
  }

  bool validateRequest({
    required String method,
    required String? headerToken,
    String? bodyToken,
  }) {
    if (!requiresValidation(method)) return true;
    return validate(headerToken, bodyToken: bodyToken);
  }

  bool requiresValidation(String method) {
    final normalized = method.toUpperCase();
    return normalized != 'GET' &&
        normalized != 'HEAD' &&
        normalized != 'OPTIONS';
  }

  bool _isValidToken(String token) =>
      token.length >= 32 && RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(token);
}

class DVFormControls {
  final Object? model;
  final void Function()? _onSubmit;
  final void Function()? _onReset;

  const DVFormControls(
    this.model, {
    void Function()? onSubmit,
    void Function()? onReset,
  }) : _onSubmit = onSubmit,
       _onReset = onReset;

  void submit() {
    _onSubmit?.call();
  }

  void reset() {
    _onReset?.call();
  }
}

typedef DVFormControlsFactory = DVFormControls Function(
  Object? model, {
  void Function()? onSubmit,
  void Function()? onReset,
});
final Map<Type, DVFormControlsFactory> formControlsFactories = {};

typedef DVModelFactory<T> = T Function();
typedef DVModelSerializer<T> = Map<String, Object?> Function(T model);
typedef DVModelDeserializer<T> = T Function(Map<String, Object?> json);

final Map<Type, Object? Function()> dvModelFactories = {};
final Map<Type, Map<String, Object?> Function(Object?)> dvModelSerializers = {};
final Map<Type, Object? Function(Map<String, Object?>)> dvModelDeserializers =
    {};

void registerFormControlsFactory<T>(DVFormControlsFactory factory) {
  formControlsFactories[T] = factory;
}

void registerDVModelFactory<T>(DVModelFactory<T> factory) {
  dvModelFactories[T] = () => factory();
}

T? createDVModel<T>() {
  final factory = dvModelFactories[T];
  if (factory == null) return null;
  return factory() as T;
}

void registerDVModelSerializer<T>(DVModelSerializer<T> serializer) {
  dvModelSerializers[T] = (Object? model) => serializer(model as T);
}

Map<String, Object?>? serializeDVModel<T>(T model) {
  final serializer = dvModelSerializers[T];
  if (serializer == null) return null;
  return serializer(model);
}

/// [value] as something `jsonEncode` can write: a model through its
/// registered serializer, found by its runtime type, and maps, lists and the
/// models inside them the same way, all the way down; a DateTime as ISO 8601.
///
/// A generated model's toJson is an extension member, which `jsonEncode`
/// cannot see -- so a backend function returning a model, or a model holding
/// another, failed with "Converting object to an encodable object failed".
/// Anything else is returned as it is, for `jsonEncode` to write or refuse.
Object? dvToEncodable(Object? value) {
  if (value == null || value is num || value is bool || value is String) {
    return value;
  }
  if (value is DateTime) return value.toIso8601String();
  if (value is Map) {
    return <String, Object?>{
      for (final MapEntry<Object?, Object?> entry in value.entries)
        '${entry.key}': dvToEncodable(entry.value),
    };
  }
  if (value is Iterable) {
    return <Object?>[for (final Object? item in value) dvToEncodable(item)];
  }
  final Map<String, Object?> Function(Object?)? serializer = dvModelSerializers[value.runtimeType];
  if (serializer != null) return dvToEncodable(serializer(value));
  return value;
}

/// The fields a generated form may show for each model type.
///
/// The serializer a form reads is the model's internal one and carries every
/// field, a `@DVModel.sensitiveField()` included, because it is also what
/// persistence and sync use. A form must not render, prefill or accept a
/// value for a sensitive field, so the generator registers the fields a form
/// may show -- everything but the sensitive ones, unless a field opted back
/// in with `@DVModel.sensitiveField(showInForms: true)` -- and the form keeps
/// to that set.
final Map<Type, Set<String>> dvModelFormFields = {};

/// Registers the fields a generated form may show for a [T].
void registerDVModelFormFields<T>(Iterable<String> fields) {
  dvModelFormFields[T] = Set<String>.unmodifiable(fields);
}

/// The write-only fields of each model type: its `@DVModel.sensitiveField()`s.
///
/// A write-only field works like a password field. A generated form draws an
/// input for it, obscured and always empty -- never prefilled, never filled
/// in from a read -- and on an edit says that leaving it empty keeps the
/// current value. Something typed into it is saved; nothing typed keeps what
/// the record already holds. [dvModelFormFields] stays the set of fields a
/// form may show and prefill, so a write-only field is in this set and not
/// in that one.
final Map<Type, Set<String>> dvModelWriteOnlyFields = {};

/// Registers the write-only fields of a [T].
void registerDVModelWriteOnlyFields<T>(Iterable<String> fields) {
  dvModelWriteOnlyFields[T] = Set<String>.unmodifiable(fields);
}

/// Registers how a [T] is rebuilt from a JSON map.
///
/// Serializing alone is one-way: a form can show a model's fields but cannot
/// hand back an edited one without this.
void registerDVModelDeserializer<T>(DVModelDeserializer<T> deserializer) {
  dvModelDeserializers[T] = (Map<String, Object?> json) => deserializer(json);
}

/// Rebuilds a [T] from [json], or null when no deserializer is registered.
T? deserializeDVModel<T>(Map<String, Object?> json) {
  final deserializer = dvModelDeserializers[T];
  if (deserializer == null) return null;
  return deserializer(json) as T;
}

/// How an edited [T] keeps the version its record was read at.
///
/// A generated model remembers the record it was loaded from beside itself,
/// and saves against that version. A form rebuilds the model it returns from
/// JSON, which remembers nothing, so without this every edit made in a form
/// would reach save as a model nobody read -- refused as a write with no read
/// version (`DV-HISTORY-001`).
typedef DVModelReadCarrier<T> = void Function(T read, T edited);

final Map<Type, void Function(Object? read, Object? edited)>
dvModelReadCarriers = {};

/// Registers how an edit of a [T] inherits the read of the [T] it edits.
void registerDVModelReadCarrier<T>(DVModelReadCarrier<T> carry) {
  dvModelReadCarriers[T] = (Object? read, Object? edited) =>
      carry(read as T, edited as T);
}

/// Makes [edited] carry the version [read] was loaded at, when [T] registered
/// a carrier; otherwise does nothing.
void carryDVModelRead<T>(T read, T edited) {
  if (identical(read, edited)) return;
  dvModelReadCarriers[T]?.call(read, edited);
}
