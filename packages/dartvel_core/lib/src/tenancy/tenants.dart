import 'dart:async';

import '../admin/studio_access.dart' show dvEraseStudioGrantsOfTenant;
import '../auth/session_authentication.dart' show DVSessionAuthentication;
import '../auth/sessions.dart' show DVSessions;
import '../database/adapter.dart' show DVDatabase;
import '../database/records.dart' show DVFilter, DVRecordAdapter;
import '../modules/modules.dart' show DVModule, DVModuleDataMode, dvModuleRegistry;

/// How tenant data is separated.
enum DVTenantIsolation {
  /// One database, one schema, rows scoped by a tenant column.
  sharedDatabase,

  /// One database, a schema per tenant.
  schemaPerTenant,

  /// A database per tenant.
  databasePerTenant,
}

/// What a generated query names, for the tenant the current work is for.
///
/// Called by every generated model statement. Under [DVTenantIsolation
/// .sharedDatabase] this is the table's own name and the separation is the
/// column, so nothing changes for the strategy almost everyone uses.
///
/// Under [DVTenantIsolation.schemaPerTenant] the name is qualified, which is
/// the whole of that strategy: one database, a schema each. Under
/// [DVTenantIsolation.databasePerTenant] it is not, because there the
/// connection differs and qualifying the name as well would look for a
/// schema inside the tenant's own database, which is not where its tables
/// are.
///
/// This is what those two strategies were missing. The enum values existed,
/// [DVTenants.qualifierFor] built the name correctly and was unit tested,
/// and nothing anywhere called it -- so configuring either produced exactly
/// the queries sharedDatabase produces against exactly the same database.
/// Every query returned rows and the separation somebody selected was simply
/// not there.
String dvTenantTable(String table) {
  const DVTenants tenants = DVTenants();
  if (tenants.isolation != DVTenantIsolation.schemaPerTenant) return table;
  final String? qualifier = tenants.qualifierFor(tenants.currentTenant);
  return qualifier == null ? table : '$qualifier.$table';
}

/// The tables whose rows belong to a tenant, registered by the generated
/// client.
///
/// Held rather than derived because the check runs in the database layer,
/// which has no idea what a model is. The generated registration is the only
/// place that knows, and it runs before anything queries.
final Set<String> _scopedTables = <String>{};

/// Records which tables carry the tenant column. Called by generated code.
///
/// Added rather than replaced, because more than one generated client runs
/// in a process: an application registers its own and every module it mounts
/// registers the module's, and a call that replaced would leave whichever
/// ran last as the only scoped set -- so the other's tables would go
/// unchecked, silently, on the strategy where the column is the only thing
/// separating tenants.
void dvRegisterTenantScopedTables(Set<String> tables) {
  _scopedTables.addAll(tables);
}

/// Forgets every registered table. Called by [DVTenants.reset].
void dvResetTenantScopedTables() {
  _scopedTables.clear();
  _moduleScopedTables.clear();
}

/// A mounted module's tenant-scoped tables, by module id, as the module's
/// own model declares them.
final Map<String, Set<String>> _moduleScopedTables = <String, Set<String>>{};

/// Records which of module [moduleId]'s tables carry the tenant column.
/// Called by a module's generated client.
///
/// The names are the module's own (`orders`); what they are in the
/// application is the mount's decision, made at run time (`store_orders`
/// for a schema-isolated module), so they are resolved when read, not here.
/// A module's client used to register an empty set for that reason, which
/// left every module table out of the unscoped-SQL check and out of any
/// list of a tenant's tables.
void dvRegisterModuleTenantScopedTables(String moduleId, Set<String> tables) {
  (_moduleScopedTables[moduleId] ??= <String>{}).addAll(tables);
}

/// Where each tenant-scoped table is: the application's own, and each
/// module's under the name its mount gives it, in the database it uses. A
/// remote module has no tables here. `ownDatabase` is the module whose own
/// database (`database-isolated`) holds the table; null for the application's.
List<({String table, DVModule? ownDatabase})> dvTenantScopedTableLocations() {
  final List<({String table, DVModule? ownDatabase})> found =
      <({String table, DVModule? ownDatabase})>[
    for (final String table in _scopedTables) (table: table, ownDatabase: null),
  ];
  for (final MapEntry<String, Set<String>> module in _moduleScopedTables.entries) {
    final DVModule? mounted = dvModuleRegistry.maybeGet(module.key);
    // A module nobody mounted is its own application, in the configured
    // database under its plain names.
    final DVModuleDataMode mode = mounted?.dataMode ?? DVModuleDataMode.shared;
    if (mode == DVModuleDataMode.remote) continue;
    for (final String name in module.value) {
      found.add((
        table: mounted?.table(name) ?? name,
        ownDatabase: mode == DVModuleDataMode.databaseIsolated ? mounted : null,
      ));
    }
  }
  return found;
}

/// The tables currently registered as tenant-scoped in the application's
/// database: its own, and those of modules that keep their tables there.
Set<String> get dvTenantScopedTables => Set<String>.unmodifiable(<String>{
      for (final ({String table, DVModule? ownDatabase}) location
          in dvTenantScopedTableLocations())
        if (location.ownDatabase == null) location.table,
    });

/// The scoped tables a statement names without scoping by tenant.
///
/// Generated model queries carry the predicate. Everything else does not: a
/// report, a dashboard count, a join the generator cannot express, a query
/// written before the model was scoped. Each returns rows, the numbers look
/// plausible, and one tenant is shown another tenant's data.
///
/// Deliberately coarse. It knows which tables are scoped because the
/// generator registered them, and it looks for the column in the statement.
/// A false positive is a refusal somebody reads and fixes; a false negative
/// leaves today's behaviour exactly as it is. What it must never do is guess
/// quietly in the direction of allowing.
///
/// Only under [DVTenantIsolation.sharedDatabase]. Under the other two the
/// separation is the schema or the connection, and a predicate on a column
/// that is not there would fail every query.
List<String> dvUnscopedTablesIn(String sql) {
  if (const DVTenants().isolation != DVTenantIsolation.sharedDatabase) {
    return const <String>[];
  }
  final Set<String> tables =
      _moduleScopedTables.isEmpty ? _scopedTables : dvTenantScopedTables;
  if (tables.isEmpty) return const <String>[];
  final String lower = sql.toLowerCase();
  if (lower.contains(dvTenantColumnName)) return const <String>[];
  return <String>[
    for (final String table in tables)
      // On a word boundary: "orders" inside "workorders" is a different
      // table, and refusing it would teach people to reach for the escape
      // hatch out of habit.
      if (RegExp('(?<![A-Za-z0-9_])${RegExp.escape(table.toLowerCase())}'
              '(?![A-Za-z0-9_])')
          .hasMatch(lower))
        table,
  ];
}

/// The column a tenant-scoped row carries, as the check looks for it.
const String dvTenantColumnName = 'dv_tenant';

/// Where a request's tenant is read from.
enum DVTenantSource {
  /// The leftmost host label: `acme.example.com` is `acme`.
  subdomain,

  /// A request header, `X-Tenant` by default.
  header,

  /// The first path segment: `/acme/orders` is `acme`.
  pathPrefix,

  /// A query parameter, `tenant` by default.
  queryParameter,
}

/// Resolves a tenant from a request, and holds the tenant the current work is
/// running for.
///
/// `DV.currentTenant` is an alias for [currentTenant].
class DVTenants {
  const DVTenants();

  /// The tenant used when nothing resolves one.
  static const String defaultTenant = 'default';

  static String _current = defaultTenant;
  static DVTenantIsolation _isolation = DVTenantIsolation.sharedDatabase;
  static DVTenantSource _source = DVTenantSource.subdomain;
  static String _headerName = 'x-tenant';
  static String _queryParameterName = 'tenant';
  static Set<String> _ignoredHostLabels = const <String>{'www'};

  /// A dotted-quad host.
  static final RegExp _ipv4 = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
  static String? Function(Uri uri, Map<String, String> headers)? _resolver;
  static String? _siteUrl;

  /// Whether requests name tenants at all. False for an application that
  /// declares no `dartvel.tenancy`: it serves one tenant, whatever host it is
  /// reached at.
  static bool _resolvesRequests = true;

  /// A tenant id that can be a host label: what `{tenant}` may become.
  static final RegExp _hostLabel = RegExp(r'^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$');

  /// Host labels that are never a tenant. `www.example.com` is the site, not a
  /// tenant called "www".
  static Set<String> get ignoredHostLabels => _ignoredHostLabels;

  DVTenantIsolation get isolation => _isolation;
  DVTenantSource get source => _source;

  /// Whether [resolve] reads a tenant from requests. An application that
  /// declares no `dartvel.tenancy` turns this off at startup, so a request
  /// to `shop.example.com` is not a tenant called "shop".
  bool get resolvesRequests => _resolvesRequests;

  /// The header a tenant is read from with [DVTenantSource.header].
  String get headerName => _headerName;

  /// Whether an application resolver decides the tenant, from anything in
  /// the request.
  bool get hasResolver => _resolver != null;

  /// Zone key carrying the tenant through [withTenant] scopes.
  static const Symbol _zoneTenant = #dartvelTenant;

  /// The tenant the current work is running for.
  ///
  /// A [withTenant] scope wins over the process-wide tenant: zone values
  /// follow async work across awaits, so a callback keeps its tenant through
  /// its whole body and concurrent scopes cannot bleed into each other.
  String get currentTenant =>
      (Zone.current[_zoneTenant] as String?) ?? _current;

  /// Whether a [withTenant] scope is carrying the tenant for this work.
  ///
  /// What reads it is code deciding whether to write the process-wide
  /// tenant. Under a scope that write reaches every other request in the
  /// isolate and belongs to none of them.
  static bool get hasScope => Zone.current[_zoneTenant] != null;

  set currentTenant(String tenant) {
    final trimmed = tenant.trim();
    _current = trimmed.isEmpty ? defaultTenant : trimmed;
  }

  /// Each tenant's default locale, by tenant id.
  ///
  /// A multi-tenant application serves companies whose users mostly share a
  /// language, and the application's fallback is the wrong answer for a
  /// French tenant's visitor who sent no Accept-Language. This sits between
  /// the visitor's own signals and the application's fallback in
  /// `dvNegotiateLocale`: it never overrides what a person asked for.
  static final Map<String, String> _localeDefaults = <String, String>{};

  /// Sets [tenant]'s default locale.
  static void setLocaleDefault(String tenant, String locale) {
    _localeDefaults[tenant.trim()] = locale.trim();
  }

  /// Forgets every tenant's default. Tests use this.
  static void clearLocaleDefaults() => _localeDefaults.clear();

  /// [tenant]'s default locale, or null when it has none.
  String? localeDefaultFor(String tenant) => _localeDefaults[tenant.trim()];

  /// The current tenant's default locale, or null.
  String? get currentLocaleDefault => localeDefaultFor(currentTenant);

  /// Configures resolution. [resolver] overrides [source] entirely, for hosts
  /// that map tenants some other way (a lookup table, a signed token).
  /// [resolvesRequests] false makes every request name no tenant (a
  /// single-tenant application); a [source] or [resolver] turns it back on.
  void configure({
    DVTenantIsolation? isolation,
    DVTenantSource? source,
    String? headerName,
    String? queryParameterName,
    Set<String>? ignoredHostLabels,
    String? Function(Uri uri, Map<String, String> headers)? resolver,
    String? siteUrl,
    bool? resolvesRequests,
  }) {
    // Naming where tenants come from is asking for them to be read.
    if (source != null || resolver != null) _resolvesRequests = true;
    if (resolvesRequests != null) _resolvesRequests = resolvesRequests;
    if (siteUrl != null) _siteUrl = _checkedSiteUrl(siteUrl);
    if (isolation != null) _isolation = isolation;
    if (source != null) _source = source;
    if (headerName != null) _headerName = headerName.toLowerCase();
    if (queryParameterName != null) _queryParameterName = queryParameterName;
    if (ignoredHostLabels != null) {
      _ignoredHostLabels = ignoredHostLabels
          .map((String label) => label.toLowerCase())
          .toSet();
    }
    if (resolver != null) _resolver = resolver;
  }

  /// The tenants' public address, `dartvel.tenancy.siteUrl`: an http(s)
  /// origin with `{tenant}` once in its host, such as
  /// `https://{tenant}.example.com`. Null when none is configured.
  String? get siteUrlTemplate => _siteUrl;

  /// The current tenant's public origin: [siteUrlTemplate] with its id, or
  /// null for the default tenant (the site, at `dartvel.seo.siteUrl`) and
  /// when no template is configured. What the framework's absolute links on
  /// a tenant's behalf use -- the link in a password-reset mail, a page's
  /// canonical link and sitemap -- so each tenant's people are sent to their
  /// own address rather than the bare one.
  String? get siteUrl => siteUrlFor(currentTenant);

  /// [tenant]'s public origin, as [siteUrl] describes. Null too for an id
  /// that cannot be a host label: from a header or a query a tenant id is
  /// whatever a client sent, and written into a host it would send the link
  /// anywhere.
  String? siteUrlFor(String tenant) {
    final String? template = _siteUrl;
    final String id = tenant.trim().toLowerCase();
    if (template == null || id == defaultTenant || !_hostLabel.hasMatch(id)) {
      return null;
    }
    return template.replaceFirst('{tenant}', id);
  }

  static String _checkedSiteUrl(String written) {
    final String template = written.trim().replaceAll(RegExp(r'/+$'), '');
    const String sentinel = 'dvtenantlabel';
    final Uri? probe = Uri.tryParse(template.replaceAll('{tenant}', sentinel));
    final bool origin = probe != null &&
        (probe.scheme == 'https' || probe.scheme == 'http') &&
        probe.host.isNotEmpty &&
        probe.path.isEmpty &&
        !probe.hasQuery &&
        !probe.hasFragment &&
        probe.userInfo.isEmpty;
    final int marks = '{tenant}'.allMatches(template).length;
    // A whole label of the host: in a path, a port or half a label it would
    // not be the tenant's address.
    final bool wholeLabel =
        probe != null && probe.host.split('.').contains(sentinel);
    if (!origin || marks != 1 || !wholeLabel) {
      throw ArgumentError.value(
          written,
          'siteUrl',
          'is the tenants\' address: an http(s) origin with {tenant} once in '
              'its host, such as https://{tenant}.example.com');
    }
    return template;
  }

  /// Restores the defaults. Intended for tests.
  static void reset() {
    dvResetTenantScopedTables();
    _current = defaultTenant;
    _isolation = DVTenantIsolation.sharedDatabase;
    _source = DVTenantSource.subdomain;
    _headerName = 'x-tenant';
    _queryParameterName = 'tenant';
    _ignoredHostLabels = const <String>{'www'};
    _resolver = null;
    _siteUrl = null;
    _resolvesRequests = true;
  }

  /// The tenant [uri] and [headers] identify, or null when they identify none.
  ///
  /// Returning null rather than [defaultTenant] keeps "no tenant in the
  /// request" distinguishable from "the tenant is literally default", which a
  /// caller may want to reject rather than serve.
  String? resolve(Uri uri, {Map<String, String> headers = const {}}) {
    if (!_resolvesRequests) return null;
    final normalizedHeaders = <String, String>{
      for (final MapEntry<String, String> entry in headers.entries)
        entry.key.toLowerCase(): entry.value,
    };

    final resolver = _resolver;
    if (resolver != null) {
      return _normalize(resolver(uri, normalizedHeaders));
    }

    switch (_source) {
      case DVTenantSource.subdomain:
        // An address is not a name and has no subdomain. `127.0.0.1` has
        // four labels, and read as one every request to a server by its
        // address ran on a tenant called "127". IPv6 hosts carry colons, which
        // no DNS name does.
        if (uri.host.contains(':') || _ipv4.hasMatch(uri.host)) return null;
        final labels = uri.host.split('.');
        // A tenant subdomain needs a domain under it: `acme.example.com` has
        // one, `example.com` and `localhost` do not.
        if (labels.length < 3) return null;
        final label = labels.first.toLowerCase();
        if (_ignoredHostLabels.contains(label)) return null;
        return _normalize(label);
      case DVTenantSource.header:
        return _normalize(normalizedHeaders[_headerName]);
      case DVTenantSource.pathPrefix:
        final segments = uri.pathSegments;
        return segments.isEmpty ? null : _normalize(segments.first);
      case DVTenantSource.queryParameter:
        return _normalize(uri.queryParameters[_queryParameterName]);
    }
  }

  /// Closes [tenant]: removes its rows from every tenant-scoped data model's
  /// table (the application's, and every mounted module's, in whichever
  /// database the module keeps them), every session issued on it, and every
  /// Studio grant on it. The modules it switched off for itself are
  /// forgotten too. Answers how many data model rows went.
  ///
  /// What stays is what is not the tenant's: accounts are the application's
  /// (a person may work for two tenants), so an application that wants a
  /// tenant's people gone deletes their accounts itself, knowing who else
  /// they work for. Cached entries expire on their own time-to-live, and
  /// jobs already queued for the tenant find no rows when they run.
  ///
  /// [sessions] defaults to the sessions the server's sign-in uses. The
  /// [defaultTenant] is not removable: it is where every request that names
  /// no tenant runs, and a single-tenant application's whole data. Only
  /// [DVTenantIsolation.sharedDatabase]: under the other two the tenant is a
  /// schema or a database, which is dropped where it was created.
  Future<int> remove(String tenant, {DVSessions? sessions}) async {
    final String id = tenant.trim();
    if (id.isEmpty) {
      throw ArgumentError.value(tenant, 'tenant', 'must not be empty');
    }
    if (id == defaultTenant) {
      throw ArgumentError.value(tenant, 'tenant',
          'is the default tenant, where every request that names none runs');
    }
    if (isolation != DVTenantIsolation.sharedDatabase) {
      throw UnsupportedError(
          'DV.Tenants.remove removes rows under shared-database isolation. '
          'Under ${isolation.name} drop the tenant\'s schema or database.');
    }
    final DVFilter theirs = DVFilter.equals(dvTenantColumnName, id);
    int removed = 0;
    final List<String> failed = <String>[];
    for (final ({String table, DVModule? ownDatabase}) location
        in dvTenantScopedTableLocations()) {
      final DVRecordAdapter records = DVRecordAdapter.over(
          location.ownDatabase?.database ?? const DVDatabase().adapter);
      final int count;
      try {
        count = await records.count(location.table, where: theirs);
      } on Object {
        // A data model never used has no table yet, so nothing of anyone's.
        continue;
      }
      if (count == 0) continue;
      try {
        await records.delete(location.table, where: theirs);
        removed += count;
      } on Object catch (error) {
        failed.add('${location.table}: $error');
      }
    }
    // Then who could still act on it, so a failure above leaves a tenant
    // that can be removed again rather than one nobody can sign in to.
    if (failed.isNotEmpty) {
      throw StateError('Tenant "$id" was not fully removed; these tables '
          'kept its rows: ${failed.join('; ')}. Run DV.Tenants.remove again.');
    }
    final DVSessions? signedIn = sessions ??
        (DVSessionAuthentication.installed == null
            ? null
            : DVSessionAuthentication.sessions);
    await signedIn?.eraseTenant(id);
    await dvEraseStudioGrantsOfTenant(const DVDatabase().adapter, id);
    await dvModuleRegistry.forgetTenant(id);
    return removed;
  }

  /// Resolves the tenant for [uri] and makes it current, returning what it
  /// resolved to. Falls back to [defaultTenant] when the request names none.
  String adopt(Uri uri, {Map<String, String> headers = const {}}) {
    final resolved = resolve(uri, headers: headers) ?? defaultTenant;
    currentTenant = resolved;
    return resolved;
  }

  /// Runs [callback] with [tenant] current for its entire execution.
  ///
  /// The tenant is carried by a zone value rather than set-and-restored
  /// around the call: an async callback crosses awaits, and a synchronous
  /// restore would strip its tenant at the first one while the work is still
  /// running. Outside the scope nothing changes, throw or not.
  R withTenant<R>(String tenant, R Function() callback) {
    final trimmed = tenant.trim();
    return runZoned(
      callback,
      zoneValues: <Object?, Object?>{
        _zoneTenant: trimmed.isEmpty ? defaultTenant : trimmed,
      },
    );
  }

  /// The database or schema name for [tenant] under the configured isolation.
  ///
  /// Under [DVTenantIsolation.sharedDatabase] there is nothing to qualify, so
  /// this returns null and callers scope by column instead.
  String? qualifierFor(String tenant, {String base = 'dartvel'}) {
    switch (_isolation) {
      case DVTenantIsolation.sharedDatabase:
        return null;
      case DVTenantIsolation.schemaPerTenant:
      case DVTenantIsolation.databasePerTenant:
        return '${base}_${_slug(tenant)}';
    }
  }

  static String? _normalize(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// Tenant ids reach SQL identifiers under per-schema and per-database
  /// isolation, so anything that is not a plain identifier character is
  /// replaced rather than passed through.
  static String _slug(String tenant) {
    final slug = tenant
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    if (slug.isEmpty) {
      throw ArgumentError.value(
        tenant,
        'tenant',
        'A tenant id needs at least one letter, digit or underscore to be '
            'usable as a schema or database name.',
      );
    }
    return slug;
  }
}
