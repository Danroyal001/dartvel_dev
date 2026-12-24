import 'dart:async';

import '../database/adapter.dart';
import '../lifecycle/lifecycle.dart';
import '../observability/logging.dart' show DVLogLevel;
import '../observability/observability.dart' show DVObservability;
import '../web/rendered_page_cache.dart' show dvPurgeRenderedPages;
import '../tenancy/tenants.dart' show DVTenants;
import 'module_state.dart';


/// Where a module's data lives, as the parent declared it.
///
/// `dartvel.modules.<id>.data` in the parent's pubspec. The mode has been
/// read, carried into the generated registry and checked against the
/// deployment for a while; these are what it does once the application is
/// running.
enum DVModuleDataMode {
  /// The parent's database, the parent's tables. The default.
  shared,

  /// The parent's database, the module's own tables within it.
  schemaIsolated,

  /// A database of the module's own, configured by whoever mounts it.
  databaseIsolated,

  /// Somewhere else entirely: the module's own deployment owns the data and
  /// answers for it. There is no local table to read.
  remote,
}


/// How a module's own look combines with the application's.
///
/// `dartvel.modules.<id>.theme` in the parent's pubspec. The parent's theme
/// is its MaterialApp's, which is application code; the module's is whatever
/// the module declares. The mode is therefore a rule for combining two
/// things rather than a switch on one.
enum DVModuleThemeMode {
  /// The application's theme. The module contributes nothing. The default.
  inherit,

  /// The application's theme with the module's own decisions applied over
  /// it: what the module did not say, the application still says.
  extend,

  /// The module's theme, in place of the application's.
  override,

  /// The module's theme, and no path back to the application's -- not even
  /// through the values the module left at their defaults.
  isolated,
}


/// How a module's chrome combines with the application's.
///
/// `dartvel.modules.<id>.shell` in the parent's pubspec. Four different
/// pictures on screen: the application's chrome, the module's inside it, the
/// module's instead of the page's, or none -- which is what a kiosk screen or
/// an embedded panel actually wants.
enum DVModuleShellMode {
  /// The page's own chrome, and nothing added. The default.
  inherit,

  /// The module's chrome around the page, keeping the page's own inside it.
  extend,

  /// The module's chrome in place of the page's.
  override,

  /// No chrome at all: the page's body and nothing around it.
  none,
}

/// A mounted Dartvel module.
///
/// A module is a full Dartvel application boundary configured under
/// `dartvel.module` / `dartvel.modules` in `pubspec.yaml`. The parent
/// application reaches it through the generated `DV.Modules.<id>` accessor.
///
/// Module code must not hard-code its mount point: [mountPath] is assigned by
/// the parent at registration, so the same module can be mounted anywhere.
class DVModule {
  DVModule({
    required this.id,
    required String mountPath,
    Map<String, Object?> config = const <String, Object?>{},
    Map<String, String> assets = const <String, String>{},
    this.hooks = const DVModuleHooks(),
  })  : _mountPath = mountPath,
        config = Map.unmodifiable(config),
        assets = Map.unmodifiable(assets);

  /// The module identifier, matching the generated `DV.Modules.<id>`.
  final String id;

  /// The install, enable, disable, uninstall and upgrade hooks the module
  /// named under `dartvel.module.hooks`.
  final DVModuleHooks hooks;

  DVModuleRegistry? _registry;
  DVModuleState? _state;
  String? _failure;

  /// The module's display name (`dartvel.module.name`), or its id.
  String get name {
    final Object? declared = config['name'];
    return declared == null || '$declared'.trim().isEmpty ? id : '$declared';
  }

  /// What the module says it does (`dartvel.module.description`).
  String? get description {
    final Object? declared = config['description'];
    return declared == null || '$declared'.trim().isEmpty ? null : '$declared';
  }

  /// The version this build carries (`dartvel.module.version`).
  String? get version {
    final Object? declared = config['version'];
    return declared == null || '$declared'.trim().isEmpty ? null : '$declared';
  }

  /// The ids of the modules this one needs (`dartvel.module.dependsOn`).
  List<String> get dependsOn {
    final Object? declared = config['dependsOn'];
    if (declared is! List) return const <String>[];
    return <String>[
      for (final Object? id in declared)
        if ('$id'.trim().isNotEmpty) '$id'.trim(),
    ];
  }

  /// Whether the application cannot run without this module
  /// (`dartvel.module.required`), so it can be neither disabled nor removed.
  bool get isRequired => config['required'] == true;

  /// Whether the module is switched on. A disabled module's pages answer
  /// 404, its contributions are hidden and its topic subscriptions are quiet;
  /// the rest of the application keeps working.
  ///
  /// True for every registered module until the framework restores saved
  /// state, which is how modules behaved before they could be switched off.
  bool get enabled {
    if (_failure != null) return false;
    final DVModuleState? state = _state;
    return state == null || (state.enabled && state.installed);
  }

  /// Whether the module is installed: switched on at least once and not
  /// uninstalled since.
  bool get installed => _state?.installed ?? true;

  /// Why the last transition failed, when a hook threw.
  String? get failure => _failure;

  DVModuleSettings? _settings;

  /// This module's settings, declared under `dartvel.module.settings`.
  DVModuleSettings get settings => _settings ??= DVModuleSettings(this, <DVModuleSetting>[
        if (config['settings'] is Map)
          for (final MapEntry<Object?, Object?> e
              in (config['settings']! as Map).entries)
            DVModuleSetting.fromDeclaration('${e.key}', e.value),
      ]);

  /// Framework-only: the settings saved for this module.
  Map<String, Object?> get savedSettings =>
      _state?.settings ?? const <String, Object?>{};

  /// Framework-only: saves one setting. Use [settings] instead.
  Future<void> saveSetting(String key, Object? value) async {
    final DVModuleState state = _state ?? _defaultState();
    final Map<String, Object?> next = Map<String, Object?>.of(state.settings);
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    _state = state.copyWith(settings: next);
    await _registry?._persist(this);
  }

  String get _currentVersion => version ?? '0.0.0';

  DVModuleState _defaultState() =>
      DVModuleState(id: id, installedVersion: version ?? '0.0.0');

  final List<_OwnedData> _ownedData = <_OwnedData>[];

  /// Names data this module owns and how to delete all of it, so uninstalling
  /// the module removes it. The generated registration calls this for every
  /// data model the module declares; a module may call it for anything else
  /// it keeps (files, a search index).
  void ownsData(String label, FutureOr<void> Function() purge) {
    _ownedData.removeWhere((_OwnedData d) => d.label == label);
    _ownedData.add(_OwnedData(label, purge));
  }

  /// The labels of the data this module owns, for a confirmation that says
  /// what an uninstall will delete.
  List<String> get ownedData =>
      <String>[for (final _OwnedData d in _ownedData) d.label];

  /// Adds [value] to [slot] on behalf of this module. It is listed while the
  /// module is enabled and hidden while it is not. Lower [order] first.
  void contribute<T>(DVModuleSlot<T> slot, T value, {int order = 0}) {
    final DVModuleRegistry? registry = _registry;
    if (registry == null) {
      throw StateError('Module "$id" is not registered, so it has nowhere to '
          'contribute to.');
    }
    registry._addContribution(slot, value, id, order);
  }

  /// Subscribes to [topic] on behalf of this module: [listener] hears
  /// nothing while the module is disabled.
  void Function() subscribe(
    String topic,
    FutureOr<void> Function(Object? payload) listener,
  ) {
    final DVModuleRegistry? registry = _registry;
    if (registry == null) {
      throw StateError('Module "$id" is not registered, so it cannot '
          'subscribe to "$topic".');
    }
    return registry.subscribe(topic, (Object? payload) {
      if (!enabled) return null;
      return listener(payload);
    });
  }

  String _mountPath;

  /// Where the parent mounted this module, e.g. `/store`.
  String get mountPath => _mountPath;

  /// Configuration the parent passed at mount time.
  final Map<String, Object?> config;

  /// Where this module's backend functions answer, when they are not the
  /// parent's.
  ///
  /// A split-backend or federated module runs its functions as its own
  /// service, and the module's generated client asks here before falling
  /// back to the application's own base. Null when the parent serves them,
  /// which is what lets the caller tell the two cases apart -- answering
  /// with the parent's address would make them identical to anything reading
  /// this, and a module calling the wrong service does not crash, it gets a
  /// 404 from an application that was built and deployed and looks right.
  String? get apiBase {
    final Object? declared = config['backend'];
    if (declared == null) return null;
    final String value = '$declared'.trim();
    return value.isEmpty ? null : value;
  }

  /// The globals this module shares with whatever mounted it.
  ///
  /// `dartvel.module.globals.export` in the module's own pubspec. Empty is
  /// the default and means nothing is shared: the specification isolates
  /// module globals and asks for sharing to be written down, because a
  /// parent reaching into a module's state turns anything the module keeps
  /// into somebody's dependency without its author knowing.
  List<String> get exportedGlobals => _globalNames('export');

  /// The application globals this module may read.
  ///
  /// `dartvel.modules.<id>.globals.inherit` in the parent's pubspec: the
  /// parent decides what it hands down, and the module reads it without
  /// naming the parent, so the same module standing alone reads its own.
  List<String> get inheritedGlobals => _globalNames('inherit');

  List<String> _globalNames(String key) {
    final Object? globals = config['globals'];
    if (globals is! Map) return const <String>[];
    final Object? names = globals[key];
    if (names is! List) return const <String>[];
    return <String>[
      for (final Object? name in names)
        if ('$name'.trim().isNotEmpty) '$name'.trim(),
    ];
  }

  /// The module's own asset paths, each mapped to the path that finds it
  /// once the module is mounted.
  ///
  /// Flutter serves another package's asset under `packages/<name>/`, so a
  /// module standing alone and the same module mounted ask for the same
  /// file by different names. Module code asks by its own name and gets
  /// the right one, which is what keeps the mount point out of the code.
  final Map<String, String> assets;

  /// Where [path] is served from now: the mounted path when this module was
  /// mounted, and [path] itself when it is running on its own.
  String asset(String path) => assets[path] ?? path;

  final _lifecycle = DVMutableLifecycleSignal<DVModuleLifecycle>(
    DVModuleLifecycle.discovered,
  );

  /// `DV.Modules.<id>.lifecycle` — observed, never assigned by app code.
  DVLifecycleSignal<DVModuleLifecycle> get lifecycle => _lifecycle;

  /// Resolves a path within this module against its mount point, so module
  /// code can build URLs without knowing where it was mounted.
  String resolve(String path) {
    final base = _mountPath.endsWith('/')
        ? _mountPath.substring(0, _mountPath.length - 1)
        : _mountPath;
    final suffix = path.startsWith('/') ? path : '/$path';
    return '$base$suffix';
  }




  /// How this module's chrome combines with the application's.
  ///
  /// Defaults to [DVModuleShellMode.inherit]. An unrecognised value is
  /// refused rather than falling back, for the same reason [dataMode] and
  /// [themeMode] refuse one.
  DVModuleShellMode get shellMode {
    final Object? declared = config['shell'];
    if (declared == null) return DVModuleShellMode.inherit;
    return switch ('$declared'.trim()) {
      '' || 'inherit' => DVModuleShellMode.inherit,
      'extend' => DVModuleShellMode.extend,
      'override' => DVModuleShellMode.override,
      'none' => DVModuleShellMode.none,
      final String other => throw StateError(
          'Module "$id" declares shell mode "$other", which is not one of '
          'inherit, extend, override or none.',
        ),
    };
  }

  /// How this module's look combines with the application's.
  ///
  /// Defaults to [DVModuleThemeMode.inherit]. An unrecognised value is
  /// refused rather than falling back, for the same reason [dataMode] refuses
  /// one: a typo in a pubspec should not quietly become a decision.
  DVModuleThemeMode get themeMode {
    final Object? declared = config['theme'];
    if (declared == null) return DVModuleThemeMode.inherit;
    return switch ('$declared'.trim()) {
      '' || 'inherit' => DVModuleThemeMode.inherit,
      'extend' => DVModuleThemeMode.extend,
      'override' => DVModuleThemeMode.override,
      'isolated' => DVModuleThemeMode.isolated,
      final String other => throw StateError(
          'Module "$id" declares theme mode "$other", which is not one of '
          'inherit, extend, override or isolated.',
        ),
    };
  }

  /// Where this module's data lives, as the parent declared it.
  ///
  /// Defaults to [DVModuleDataMode.shared], which is the specification's
  /// default. An unrecognised value is refused rather than falling back:
  /// falling back would put a module's tables in the parent's database
  /// because somebody mistyped a word in a pubspec, and nothing would say so.
  DVModuleDataMode get dataMode {
    final Object? declared = config['data'];
    if (declared == null) return DVModuleDataMode.shared;
    return switch ('$declared'.trim()) {
      '' || 'shared' => DVModuleDataMode.shared,
      'schema-isolated' => DVModuleDataMode.schemaIsolated,
      'database-isolated' => DVModuleDataMode.databaseIsolated,
      'remote' => DVModuleDataMode.remote,
      final String other => throw StateError(
          'Module "$id" declares data mode "$other", which is not one of '
          'shared, schema-isolated, database-isolated or remote. A mode '
          'nobody recognises is not treated as shared: that would put this '
          "module's tables in the application's database because of a typo.",
        ),
    };
  }

  /// The table a model of this module's actually reads and writes.
  ///
  /// Shared modules use the name the model declared, because that is what
  /// the parent's migration created. A schema-isolated module's tables carry
  /// its id, so a module with an Order model mounted into an application
  /// that also has orders reads its own rows rather than somebody else's --
  /// which is what it did before, silently, because both queried `orders`.
  ///
  /// A prefix rather than a real database schema: SQLite is the zero-config
  /// local default and has no schemas, so a schema would mean two naming
  /// rules that have to agree, and the day they disagree is the day the
  /// migration writes one table and the query reads another.
  String table(String name) {
    switch (dataMode) {
      case DVModuleDataMode.shared:
      case DVModuleDataMode.databaseIsolated:
        // Nothing to disambiguate from in either case: the parent's
        // migration made this table, or the module has the database to
        // itself. Prefixing an isolated database would also make the same
        // module read different tables standing alone and mounted.
        return name;
      case DVModuleDataMode.schemaIsolated:
        if (!_identifier.hasMatch(id)) {
          throw ArgumentError.value(
            id,
            'id',
            'A schema-isolated module\'s id becomes part of a table name, so '
                'it has to be a plain SQL identifier. Rename the module, or '
                'give it data mode database-isolated.',
          );
        }
        return '${id}_$name';
      case DVModuleDataMode.remote:
        throw StateError(
          'Module "$id" is mounted with data mode remote, so "$name" is not '
          'a table in this application. Its own deployment owns that data; '
          "ask it through the module's API rather than the database.",
        );
    }
  }

  DVDatabaseAdapter? _database;

  /// Framework-and-host: the database this module reads, for a module that
  /// was mounted with a database of its own.
  ///
  /// Whoever mounts a database-isolated module has to say where its data
  /// lives; nothing else can know.
  void useDatabase(DVDatabaseAdapter adapter) => _database = adapter;

  /// The database this module's models read and write.
  ///
  /// Shared and schema-isolated modules share the application's connection
  /// and differ only in table names. A database-isolated one uses the
  /// adapter it was given, and never quietly falls back to the
  /// application's: a module writing into the parent's database while its
  /// declaration says it does not is a data leak that reads as working.
  DVDatabaseAdapter get database {
    switch (dataMode) {
      case DVModuleDataMode.shared:
      case DVModuleDataMode.schemaIsolated:
        return const DVDatabase().adapter;
      case DVModuleDataMode.databaseIsolated:
        final DVDatabaseAdapter? own = _database;
        if (own == null) {
          throw StateError(
            'Module "$id" is mounted with data mode database-isolated and no '
            'database was configured for it. Call '
            'DV.Modules.$id.useDatabase(...) with the adapter its data lives '
            "in. It does not fall back to the application's: a module "
            'writing into a database its declaration says it does not use is '
            'a leak that looks like it is working.',
          );
        }
        return own;
      case DVModuleDataMode.remote:
        throw StateError(
          'Module "$id" is mounted with data mode remote, so it has no local '
          "database. Its own deployment owns its data; call the module's API.",
        );
    }
  }

  static final RegExp _identifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  /// Framework-only: advances this module's lifecycle state.
  void setLifecycle(DVModuleLifecycle state) => _lifecycle.set(state);

  /// Framework-only: re-mounts the module at a different path.
  void setMountPath(String path) => _mountPath = path;
}

/// Thrown when a module is requested that was never registered.
class DVUnknownModuleException implements Exception {
  DVUnknownModuleException(this.id, this.known);

  final String id;
  final List<String> known;

  @override
  String toString() {
    final available = known.isEmpty ? '(none registered)' : known.join(', ');
    return 'DVUnknownModuleException: no module "$id". Registered: $available. '
        'Modules are declared under dartvel.modules in pubspec.yaml and '
        'reached through the generated DV.Modules.<id> accessor.';
  }
}

/// The registry behind `DV.Modules`.
///
/// The generator emits typed `DV.Modules.<id>` accessors on top of this; the
/// registry itself stays string-keyed so the runtime does not need to know the
/// set of modules ahead of time.
class DVModuleRegistry {
  DVModuleRegistry();

  final _modules = <String, DVModule>{};

  /// Ids of every registered module, in registration order.
  List<String> get ids => List.unmodifiable(_modules.keys);

  /// Every registered module, in registration order.
  List<DVModule> get all => List.unmodifiable(_modules.values);

  /// Whether [id] is registered.
  bool has(String id) => _modules.containsKey(id);

  /// The module registered as [id].
  ///
  /// Throws [DVUnknownModuleException] rather than returning null, because a
  /// missing module is a configuration error the developer needs to see.
  DVModule call(String id) => get(id);

  /// The module registered as [id]. See [call].
  DVModule get(String id) {
    final module = _modules[id];
    if (module == null) {
      throw DVUnknownModuleException(id, ids);
    }
    return module;
  }

  /// The module registered as [id], or null when absent.
  DVModule? maybeGet(String id) => _modules[id];

  /// Framework-only: registers a module discovered from `pubspec.yaml`.
  ///
  /// Re-registering an id replaces the entry, so hot restart does not
  /// accumulate stale modules.
  DVModule register({
    required String id,
    required String mountPath,
    Map<String, Object?> config = const <String, Object?>{},
    Map<String, String> assets = const <String, String>{},
    DVModuleHooks hooks = const DVModuleHooks(),
  }) {
    final module = DVModule(
        id: id, mountPath: mountPath, config: config, assets: assets, hooks: hooks)
      .._registry = this;
    _modules[id] = module;
    _contributions.updateAll((String _, List<_Contribution> list) =>
        list..removeWhere((_Contribution c) => c.moduleId == id));
    // What registering a module actually says about it. The signal was
    // created at discovered and moved by nothing: twelve states, one of them
    // ever produced, so an application waiting for a module to be usable
    // waited forever and the signal reported one permanently being
    // discovered.
    //
    // The answer depends on where the module runs, and calling every
    // registered module active would be a claim the parent cannot make. A
    // federated module is built and deployed somewhere else; the parent
    // holds its routes so it can send readers there, and whether it is up is
    // not something this process knows. Saying active for it would report a
    // module that may be down.
    //
    //   embedded and backendOnly -- compiled into this artifact, running
    //     here, so active.
    //   splitBackend -- its pages are compiled in and running here; only its
    //     functions answer elsewhere, so active as well.
    //   federated -- mounted, and running somewhere this process cannot see.
    //
    // A registration with no deployment declared stays discovered, because
    // the registry has been handed something it cannot place and a guess
    // would be the whole problem again.
    //
    // Only these, deliberately. resolving, validating, loading and mounting
    // are build-time phases -- the build found the module, checked it,
    // generated it and mounted it long before this process started -- and a
    // runtime signal reporting `resolving` for something resolved at build
    // time is theatre, which is why the page signal does not emit the states
    // belonging to a route transition either.
    switch ('${config['deployment'] ?? ''}') {
      case 'embedded':
      case 'backendOnly':
      case 'splitBackend':
        module.setLifecycle(DVModuleLifecycle.active);
      case 'federated':
        module.setLifecycle(DVModuleLifecycle.mounted);
    }
    return module;
  }

  final Map<String, List<FutureOr<void> Function(Object? payload)>>
      _subscribers = <String, List<FutureOr<void> Function(Object? payload)>>{};

  /// Calls [listener] with whatever is published to [topic], and returns the
  /// function that stops it.
  ///
  /// How one module tells the others something without importing them. A
  /// store module that confirms a payment publishes `commerce.purchase`, and
  /// whichever analytics modules the application mounted report it; mount
  /// none and the publish reaches nobody. A topic's name and the shape of its
  /// payload are the publishing module's to document, and a payload is plain
  /// data -- maps, lists, strings, numbers -- so neither side needs the
  /// other's types.
  void Function() subscribe(
    String topic,
    FutureOr<void> Function(Object? payload) listener,
  ) {
    (_subscribers[topic] ??= <FutureOr<void> Function(Object? payload)>[])
        .add(listener);
    return () => _subscribers[topic]?.remove(listener);
  }

  /// Hands [payload] to every subscriber of [topic], in subscription order,
  /// and completes when the last has finished.
  ///
  /// Each subscriber is started before this returns, so one that is
  /// synchronous has run by then: a publisher may pass a map round for
  /// subscribers to fill in and read it on the next line.
  ///
  /// A subscriber that throws is reported to [onError] and does not keep the
  /// rest from hearing: what a subscriber does with the news is its own
  /// business, and the publisher's work has already happened.
  Future<void> publish(
    String topic,
    Object? payload, {
    void Function(Object error, StackTrace stack)? onError,
  }) {
    final List<FutureOr<void> Function(Object? payload)> listeners =
        List<FutureOr<void> Function(Object? payload)>.of(
            _subscribers[topic] ??
                const <FutureOr<void> Function(Object? payload)>[]);
    final List<Future<void>> pending = <Future<void>>[];
    for (final FutureOr<void> Function(Object? payload) listener
        in listeners) {
      try {
        final FutureOr<void> result = listener(payload);
        if (result is Future<void>) {
          pending.add(result.catchError((Object error, StackTrace stack) {
            onError?.call(error, stack);
          }));
        }
      } on Object catch (error, stack) {
        onError?.call(error, stack);
      }
    }
    return Future.wait<void>(pending).then((_) {});
  }

  // ---------------------------------------------------------------------
  // Switching modules on and off, the way plugins are.
  // ---------------------------------------------------------------------

  DVModuleStateStore _store = DVMemoryModuleStateStore();
  final StreamController<DVModule> _changes =
      StreamController<DVModule>.broadcast();

  /// Announces a module whenever it is enabled, disabled, uninstalled or its
  /// settings change, so a menu or a Studio screen can rebuild.
  Stream<DVModule> get changes => _changes.stream;

  /// Framework-only: the module that owns each mounted page, by route
  /// pattern. The generated registration sets it, so the router and the
  /// server answer a switched-off module's pages with not found.
  Map<String, String> routeOwners = const <String, String>{};

  /// Framework-and-host: how a client asks its server which modules are on.
  /// The generated runtime installs it; null on the server, which decides.
  Future<void> Function()? refreshFromServer;

  /// Asks the server again which modules are switched on, where this
  /// process mirrors one. Studio calls it after changing a module; nothing
  /// happens on the server itself.
  Future<void> refresh() async => await refreshFromServer?.call();

  /// Framework-only: what a client needs to know about each module, as the
  /// server sends it: whether it is on and whether it is installed. Settings
  /// stay on the server.
  Map<String, Object?> publicStates() => <String, Object?>{
        for (final DVModule m in _modules.values)
          // As the asking tenant has it: the server answers this per request.
          m.id: <String, Object?>{'enabled': isEnabled(m.id), 'installed': m.installed},
      };

  /// Framework-only: takes on what [publicStates] sent, without running any
  /// hook. Ids this process does not know are ignored.
  void adoptPublic(Map<String, Object?> wire) {
    adopt(<String, DVModuleState>{
      for (final MapEntry<String, Object?> e in wire.entries)
        if (e.value is Map && _modules.containsKey(e.key))
          e.key: DVModuleState(
            id: e.key,
            enabled: (e.value! as Map)['enabled'] != false,
            installedVersion: (e.value! as Map)['installed'] == false
                ? null
                : (_modules[e.key]!.version ?? '0.0.0'),
            settings: _modules[e.key]!.savedSettings,
          ),
    });
  }

  /// Whether the module [id] is switched on, for the tenant the current work
  /// is for: on for the application and not switched off by that tenant
  /// ([disable] with `tenant:`). False for an unknown id.
  bool isEnabled(String id) => isEnabledFor(id, const DVTenants().currentTenant);

  /// Whether the module [id] is on for [tenant].
  bool isEnabledFor(String id, String tenant) =>
      (_modules[id]?.enabled ?? false) &&
      !(_tenantOff[tenant]?.contains(id) ?? false);

  /// Modules each tenant switched off for itself, by tenant.
  final Map<String, Set<String>> _tenantOff = <String, Set<String>>{};

  /// Forgets every switch [tenant] made, for a tenant being removed
  /// (`DV.Tenants.remove`): a tenant opened later under the name starts with
  /// the modules as the application has them.
  Future<void> forgetTenant(String tenant) async {
    final Set<String> off = _tenantOff.remove(tenant) ?? const <String>{};
    final DVModuleStateStore store = _store;
    if (store is DVModuleTenantSwitchStore) {
      for (final String id in off) {
        await (store as DVModuleTenantSwitchStore)
            .saveTenantSwitch(tenant, id, enabled: true);
      }
    }
  }

  /// The modules [tenant] switched off for itself.
  Set<String> switchedOffBy(String tenant) =>
      Set<String>.unmodifiable(_tenantOff[tenant] ?? const <String>{});

  Future<void> _switchForTenant(String id, String tenant, {required bool on}) async {
    final DVModule m = get(id);
    if (on) {
      final List<String> off = <String>[
        for (final String r in m.dependsOn)
          if (!isEnabledFor(r, tenant)) r,
      ];
      if (off.isNotEmpty) throw DVModuleDependencyException(id, 'enable', off);
      _tenantOff[tenant]?.remove(id);
    } else {
      if (m.isRequired) throw DVModuleRequiredException(id, 'disable');
      final List<String> needing = <String>[
        for (final String d in dependentsOf(id))
          if (isEnabledFor(d, tenant)) d,
      ];
      if (needing.isNotEmpty) {
        throw DVModuleDependencyException(id, 'disable', needing);
      }
      (_tenantOff[tenant] ??= <String>{}).add(id);
    }
    final DVModuleStateStore store = _store;
    if (store is DVModuleTenantSwitchStore) {
      await (store as DVModuleTenantSwitchStore)
          .saveTenantSwitch(tenant, id, enabled: on);
    }
    dvPurgeRenderedPages();
    _changes.add(m);
  }

  /// Whether the module [id] is installed. False for an unknown id.
  bool isInstalled(String id) => _modules[id]?.installed ?? false;

  /// The ids of the registered modules that require [id].
  List<String> dependentsOf(String id) => <String>[
        for (final DVModule m in _modules.values)
          if (m.dependsOn.contains(id)) m.id,
      ];

  /// The ids [id] requires.
  List<String> dependenciesOf(String id) => get(id).dependsOn;

  /// The module whose pages answer at [path], when that module is disabled;
  /// null when [path] belongs to an enabled module or to the application.
  ///
  /// [owners] maps each route pattern a module contributes to that module's
  /// id, and defaults to [routeOwners]: two modules can share a mount point
  /// and only the route knows its owner.
  String? disabledOwnerOf(String path, [Map<String, String>? owners]) {
    for (final MapEntry<String, String> route
        in (owners ?? routeOwners).entries) {
      if (_routeMatches(route.key, path) && !isEnabled(route.value)) {
        return route.value;
      }
    }
    return null;
  }

  static bool _routeMatches(String pattern, String path) {
    final List<String> want =
        pattern.split('/').where((String s) => s.isNotEmpty).toList();
    final List<String> have = Uri.parse(path)
        .path
        .split('/')
        .where((String s) => s.isNotEmpty)
        .toList();
    for (int i = 0; i < want.length; i++) {
      final String segment = want[i];
      if (segment.startsWith(':') && segment.endsWith('(.*)')) return true;
      if (segment == '*') return true;
      if (i >= have.length) return false;
      if (segment.startsWith(':')) continue;
      if (segment != have[i]) return false;
    }
    return want.length == have.length;
  }

  /// Framework-only: restores saved state from [store] and brings every
  /// module to it, running install, enable and upgrade hooks as needed.
  ///
  /// Requirements are handled before the modules that need them. A module
  /// whose requirement is off is off too. A module whose hook throws is left
  /// off with its lifecycle at failed and [DVModule.failure] saying why; the
  /// rest still start.
  Future<void> boot(DVModuleStateStore store) async {
    _store = store;
    _tenantOff.clear();
    if (store is DVModuleTenantSwitchStore) {
      try {
        for (final MapEntry<String, Set<String>> e
            in (await (store as DVModuleTenantSwitchStore).loadTenantSwitches()).entries) {
          _tenantOff[e.key] = <String>{...e.value};
        }
      } on Object catch (error) {
        _stateProblem('Tenant module switches could not be read: $error');
      }
    }
    Map<String, DVModuleState> saved;
    try {
      saved = await store.load();
      stateProblem = null;
    } on Object catch (error) {
      // A database that is down must not stop the server starting. The
      // modules come up as their declarations say, and the state is read
      // again on the next start.
      saved = <String, DVModuleState>{};
      _stateProblem('Module state could not be read, so every module is as '
          'its declaration says until the next start: $error');
    }
    for (final DVModule m in _inRequirementOrder()) {
      final DVModuleState state = saved[m.id] ??
          DVModuleState(id: m.id, enabled: m.config['enabled'] != false);
      m._state = state;
      m._failure = null;
      final bool requirementsOn = m.dependsOn.every(isEnabled);
      if (state.enabled && !requirementsOn) {
        m._state = state.copyWith(enabled: false);
        _settle(m);
        await _persist(m, announce: false, tolerate: true);
        continue;
      }
      if (m._failure == null &&
          state.enabled &&
          (!state.installed || state.installedVersion != m._currentVersion)) {
        if (await _switchOn(m, state, announceEnable: !state.installed)) {
          await _persist(m, announce: false, tolerate: true);
        }
        continue;
      }
      _settle(m);
    }
  }

  /// Switches the module [id] on, installing it first when it is not
  /// installed and upgrading it when its version changed.
  ///
  /// Refused with [DVModuleDependencyException] while a module it requires is
  /// off.
  Future<void> enable(String id, {String? tenant}) async {
    if (tenant != null) return _switchForTenant(id, tenant, on: true);
    final DVModule m = get(id);
    if (m.enabled) return;
    final List<String> off = <String>[
      for (final String r in m.dependsOn)
        if (!isEnabled(r)) r,
    ];
    if (off.isNotEmpty) throw DVModuleDependencyException(id, 'enable', off);
    final DVModuleState from = m._state ?? m._defaultState();
    if (await _switchOn(m, from, announceEnable: true)) {
      await _persist(m);
    } else {
      _changes.add(m);
      throw StateError('Module "$id" could not be enabled: ${m.failure}');
    }
  }

  /// Switches the module [id] off. The application keeps working; the
  /// module's pages, contributions and subscriptions go away until it is
  /// enabled again, and its data stays.
  ///
  /// Refused with [DVModuleRequiredException] for a required module and with
  /// [DVModuleDependencyException] while an enabled module requires it.
  Future<void> disable(String id, {String? tenant}) async {
    if (tenant != null) return _switchForTenant(id, tenant, on: false);
    final DVModule m = get(id);
    if (m.isRequired) throw DVModuleRequiredException(id, 'disable');
    if (!m.enabled) return;
    final List<String> needing = <String>[
      for (final String d in dependentsOf(id))
        if (isEnabled(d)) d,
    ];
    if (needing.isNotEmpty) {
      throw DVModuleDependencyException(id, 'disable', needing);
    }
    await m.hooks.disable?.call(m);
    m._state = (m._state ?? m._defaultState()).copyWith(enabled: false);
    _settle(m);
    await _persist(m);
  }

  /// Disables the module [id], runs its uninstall hook, deletes the data it
  /// owns and forgets its settings. Enabling it again installs it fresh.
  ///
  /// Refused with [DVModuleRequiredException] for a required module and with
  /// [DVModuleDependencyException] while an installed module requires it --
  /// installed, not only enabled, because a switched-off module's data can
  /// still point at this one's.
  Future<void> uninstall(String id) async {
    final DVModule m = get(id);
    if (m.isRequired) throw DVModuleRequiredException(id, 'uninstall');
    final List<String> needing = <String>[
      for (final String d in dependentsOf(id))
        if (isInstalled(d)) d,
    ];
    if (needing.isNotEmpty) {
      throw DVModuleDependencyException(id, 'uninstall', needing);
    }
    if (m.enabled) await m.hooks.disable?.call(m);
    if (m.installed) {
      await m.hooks.uninstall?.call(m);
      for (final _OwnedData data in m._ownedData) {
        await data.purge();
      }
    }
    m._state = DVModuleState(id: id, enabled: false);
    m._failure = null;
    _settle(m);
    await _persist(m);
  }

  /// Framework-only: every module's saved state, as a client is handed it.
  Map<String, DVModuleState> get states => <String, DVModuleState>{
        for (final DVModule m in _modules.values)
          m.id: m._state ?? m._defaultState(),
      };

  /// Framework-only: takes on state decided elsewhere (a browser client
  /// mirroring its server) without running any hook, since the server ran
  /// them.
  void adopt(Map<String, DVModuleState> states) {
    states.forEach((String id, DVModuleState state) {
      final DVModule? m = _modules[id];
      if (m == null) return;
      m._state = state;
      m._failure = null;
      _settle(m);
      _changes.add(m);
    });
    dvPurgeRenderedPages();
  }

  /// Brings [m] on from [from]: install when it is not installed, upgrade
  /// when its version changed, then the enable hook when [announceEnable].
  /// Returns false, leaving [from] as the saved state and the module failed,
  /// when a hook throws.
  Future<bool> _switchOn(DVModule m, DVModuleState from,
      {required bool announceEnable}) async {
    try {
      if (!from.installed) {
        await m.hooks.install?.call(m);
      } else if (from.installedVersion != m._currentVersion) {
        await m.hooks.upgrade?.call(
            m,
            DVModuleUpgrade(
                from: from.installedVersion!, to: m._currentVersion));
      }
      if (announceEnable) await m.hooks.enable?.call(m);
    } on Object catch (error) {
      m._state = from;
      m._failure = '$error';
      m.setLifecycle(DVModuleLifecycle.failed);
      return false;
    }
    m._state = from.copyWith(enabled: true, installedVersion: m._currentVersion);
    m._failure = null;
    _settle(m);
    return true;
  }

  /// Puts the lifecycle where the state says.
  void _settle(DVModule m) {
    if (m._failure != null) {
      m.setLifecycle(DVModuleLifecycle.failed);
    } else if (!m.installed) {
      m.setLifecycle(DVModuleLifecycle.unloaded);
    } else if (!m.enabled) {
      m.setLifecycle(DVModuleLifecycle.suspended);
    } else {
      m.setLifecycle(m.config['deployment'] == 'federated'
          ? DVModuleLifecycle.mounted
          : DVModuleLifecycle.active);
    }
  }

  /// Why module state could not be read or kept, when it could not: a
  /// database that is down at start. Null when it was. Studio shows it.
  String? stateProblem;

  void _stateProblem(String message) {
    stateProblem = message;
    DVObservability.log(message, level: DVLogLevel.warn, tag: 'modules');
  }

  /// Saves [m]'s state. At boot ([tolerate]) a store that fails is reported
  /// and the module keeps running as decided; a change someone asked for
  /// (enable, disable, uninstall, a setting) throws, so they know it was
  /// not kept.
  Future<void> _persist(DVModule m,
      {bool announce = true, bool tolerate = false}) async {
    final DVModuleState? state = m._state;
    if (state != null) {
      try {
        await _store.save(state);
      } on Object catch (error) {
        if (!tolerate) rethrow;
        _stateProblem('Module state for "${m.id}" could not be kept: $error');
      }
    }
    // A kept page may show this module's page, menu entry or card; none of
    // it is current any more.
    dvPurgeRenderedPages();
    if (announce) _changes.add(m);
  }

  /// Modules ordered so every requirement comes before what requires it. A
  /// module in a requirement cycle, or requiring a module that is not
  /// mounted, is left off with a failure that says so.
  List<DVModule> _inRequirementOrder() {
    final List<DVModule> ordered = <DVModule>[];
    final Set<String> done = <String>{};
    final Set<String> visiting = <String>{};
    void visit(DVModule m) {
      if (done.contains(m.id)) return;
      if (!visiting.add(m.id)) {
        m._failure = 'Module "${m.id}" is part of a requirement cycle.';
        return;
      }
      for (final String r in m.dependsOn) {
        final DVModule? requirement = _modules[r];
        if (requirement != null) visit(requirement);
      }
      visiting.remove(m.id);
      done.add(m.id);
      ordered.add(m);
    }

    _modules.values.forEach(visit);
    return ordered;
  }

  // ---------------------------------------------------------------------
  // Extension points.
  // ---------------------------------------------------------------------

  final Map<String, List<_Contribution>> _contributions =
      <String, List<_Contribution>>{};
  int _contributionSequence = 0;

  /// Adds [value] to [slot] on behalf of the application: always listed.
  /// A module contributes through `DV.Modules.<id>.contribute`, so its
  /// additions disappear when it is disabled.
  void contribute<T>(DVModuleSlot<T> slot, T value, {int order = 0}) =>
      _addContribution(slot, value, null, order);

  void _addContribution<T>(
      DVModuleSlot<T> slot, T value, String? moduleId, int order) {
    (_contributions[slot.name] ??= <_Contribution>[])
        .add(_Contribution(value, moduleId, order, _contributionSequence++));
    final DVModule? owner = moduleId == null ? null : _modules[moduleId];
    if (owner != null) _changes.add(owner);
  }

  /// What has been added to [slot] by the application and by enabled
  /// modules, lowest order first.
  List<T> contributions<T>(DVModuleSlot<T> slot) => <T>[
        for (final DVModuleContribution<T> c in contributionsWithOwners(slot))
          c.value,
      ];

  /// [contributions] with the module that added each.
  List<DVModuleContribution<T>> contributionsWithOwners<T>(
      DVModuleSlot<T> slot) {
    final List<_Contribution> live = <_Contribution>[
      for (final _Contribution c
          in _contributions[slot.name] ?? const <_Contribution>[])
        if (c.value is T && (c.moduleId == null || isEnabled(c.moduleId!))) c,
    ]..sort((_Contribution a, _Contribution b) {
        final int byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.sequence.compareTo(b.sequence);
      });
    return <DVModuleContribution<T>>[
      for (final _Contribution c in live)
        DVModuleContribution<T>(
            value: c.value as T, moduleId: c.moduleId, order: c.order),
    ];
  }

  /// Test-only: empties the registry.
  void resetForTesting() {
    _modules.clear();
    _tenantOff.clear();
    _subscribers.clear();
    _contributions.clear();
    _store = DVMemoryModuleStateStore();
  }
}

class _Contribution {
  _Contribution(this.value, this.moduleId, this.order, this.sequence);
  final Object? value;
  final String? moduleId;
  final int order;
  final int sequence;
}

class _OwnedData {
  _OwnedData(this.label, this.purge);
  final String label;
  final FutureOr<void> Function() purge;
}

/// Where a server answers [DVModuleRegistry.publicStates], under its API
/// base path, for a client to mirror.
const String dvModuleStatePath = '/_dv/module-state';

/// The process-wide module registry.
///
/// `DV.Modules` is this object rather than one of its own: a second registry
/// would be a second answer to "what was this module mounted as", and the
/// two would agree until the day they did not.
final DVModuleRegistry dvModuleRegistry = DVModuleRegistry();

/// How a module's generated models reach their data.
///
/// A module's models are generated from the module's own project, standing
/// alone, so the mount-time answer cannot be written into them: the same
/// module is mounted into different applications with different modes. They
/// ask here instead, by their own module id, which the module's own pubspec
/// declares.
///
/// A module nobody mounted is its own application: plain table names in the
/// configured database, which is what makes `dart test` inside a module
/// work without a parent.
class DVModuleData {
  const DVModuleData(this.moduleId);

  /// The module's own id, from `dartvel.module.id` in its pubspec.
  final String moduleId;

  DVModule? get _mounted => dvModuleRegistry.maybeGet(moduleId);

  /// The table [name] resolves to, given how this module was mounted.
  String table(String name) => _mounted?.table(name) ?? name;

  /// The database this module's models read and write.
  DVDatabaseAdapter get database =>
      _mounted?.database ?? const DVDatabase().adapter;
}
