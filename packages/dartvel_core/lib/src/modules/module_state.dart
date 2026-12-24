import 'dart:async';
import 'dart:convert';

import '../database/adapter.dart';
import '../observability/observability.dart';
import 'module_store.dart';
import 'modules.dart';

/// What a module asks to be told about its own life, named in its pubspec:
///
/// ```yaml
/// dartvel:
///   module:
///     hooks:
///       install: installInvoicing
///       uninstall: uninstallInvoicing
/// ```
///
/// Each name is a top-level function in the module's main library; the
/// generated registration passes them here. A hook may be asynchronous and
/// the transition waits for it.
class DVModuleHooks {
  const DVModuleHooks({
    this.install,
    this.enable,
    this.disable,
    this.uninstall,
    this.upgrade,
  });

  /// The first time the module is switched on, and again after it was
  /// uninstalled. Create what the module needs that its data models do not.
  final FutureOr<void> Function(DVModule module)? install;

  /// Every time the module is switched on, after [install] when both run.
  final FutureOr<void> Function(DVModule module)? enable;

  /// Every time the module is switched off, including on the way to being
  /// uninstalled.
  final FutureOr<void> Function(DVModule module)? disable;

  /// Before the framework deletes the module's data, so the hook can still
  /// read what it is about to lose (to archive it, or to tidy what another
  /// system holds).
  final FutureOr<void> Function(DVModule module)? uninstall;

  /// When the version the application now carries differs from the one
  /// that was installed.
  final FutureOr<void> Function(DVModule module, DVModuleUpgrade upgrade)?
      upgrade;
}

/// The two versions an upgrade runs between.
class DVModuleUpgrade {
  const DVModuleUpgrade({required this.from, required this.to});

  /// The version that was installed.
  final String from;

  /// The version the application now carries.
  final String to;

  @override
  String toString() => '$from -> $to';
}

/// What the framework remembers about one module between runs.
///
/// Framework-only: kept by a [DVModuleStateStore], read and changed through
/// `DV.Modules.enable/disable/uninstall` and `DV.Modules.<id>.settings`.
class DVModuleState {
  const DVModuleState({
    required this.id,
    this.enabled = true,
    this.installedVersion,
    this.settings = const <String, Object?>{},
  });

  /// Reads one from what [toJson] wrote.
  factory DVModuleState.fromJson(Map<String, Object?> json) {
    final Object? settings = json['settings'];
    return DVModuleState(
      id: '${json['id']}',
      enabled: json['enabled'] != false,
      installedVersion: json['installedVersion'] as String?,
      settings: settings is Map
          ? <String, Object?>{
              for (final MapEntry<Object?, Object?> e in settings.entries)
                '${e.key}': e.value,
            }
          : const <String, Object?>{},
    );
  }

  final String id;

  /// Whether the module is switched on.
  final bool enabled;

  /// The version that was installed, or null when the module is not
  /// installed (never was, or was uninstalled).
  final String? installedVersion;

  /// Saved settings. Keys missing here read the declared default.
  final Map<String, Object?> settings;

  bool get installed => installedVersion != null;

  DVModuleState copyWith({
    bool? enabled,
    String? installedVersion,
    bool clearInstalledVersion = false,
    Map<String, Object?>? settings,
  }) =>
      DVModuleState(
        id: id,
        enabled: enabled ?? this.enabled,
        installedVersion: clearInstalledVersion
            ? null
            : (installedVersion ?? this.installedVersion),
        settings: settings ?? this.settings,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'enabled': enabled,
        'installedVersion': installedVersion,
        'settings': settings,
      };
}

/// Where module state is kept between runs.
///
/// Framework-and-host: the generated server keeps it in the framework
/// database, so switching a module on or off needs no rebuild and survives a
/// restart; a client is handed the server's answer. Applications never name
/// this.
abstract class DVModuleStateStore {
  /// Framework-only: the store a server keeps module state in.
  ///
  /// [database] when the server has one (the configured adapter otherwise);
  /// with no database at all, state lives in memory for the run, and a
  /// warning says so: an application without a database still starts, its
  /// modules still switch on and off, and a restart brings every module
  /// back to what its declaration says.
  factory DVModuleStateStore.forServer(DVDatabaseAdapter? database) {
    final DVDatabaseAdapter? adapter =
        database ?? const DVDatabase().configuredAdapter;
    if (adapter != null) return DVDatabaseModuleStateStore(adapter);
    DVObservability.log(
      'No database is configured, so module state (on, off, removed, '
      'settings) is kept in memory and is lost when the server restarts.',
      level: DVLogLevel.warn,
      tag: 'modules',
    );
    return DVMemoryModuleStateStore();
  }

  /// Every module's state that has been saved.
  Future<Map<String, DVModuleState>> load();

  /// Saves one module's state, replacing what was there.
  Future<void> save(DVModuleState state);
}

/// A store that forgets on exit: tests, and a process that was handed its
/// state by another (a browser client handed the server's).
class DVMemoryModuleStateStore
    implements DVModuleStateStore, DVModuleTenantSwitchStore {
  DVMemoryModuleStateStore([Map<String, DVModuleState>? initial])
      : states = <String, DVModuleState>{...?initial};

  /// What each tenant switched off, by tenant.
  final Map<String, Set<String>> tenantSwitches = <String, Set<String>>{};

  @override
  Future<Map<String, Set<String>>> loadTenantSwitches() async =>
      <String, Set<String>>{
        for (final MapEntry<String, Set<String>> e in tenantSwitches.entries)
          e.key: <String>{...e.value},
      };

  @override
  Future<void> saveTenantSwitch(String tenant, String moduleId,
      {required bool enabled}) async {
    if (enabled) {
      tenantSwitches[tenant]?.remove(moduleId);
    } else {
      (tenantSwitches[tenant] ??= <String>{}).add(moduleId);
    }
  }

  /// What was saved, by module id.
  final Map<String, DVModuleState> states;

  @override
  Future<Map<String, DVModuleState>> load() async =>
      Map<String, DVModuleState>.of(states);

  @override
  Future<void> save(DVModuleState state) async => states[state.id] = state;
}

/// A store over any string key/value persistence: a file, a framework
/// table, browser storage. Everything is one JSON document under one key,
/// because module state is small and is read whole at boot.
class DVKeyValueModuleStateStore implements DVModuleStateStore {
  DVKeyValueModuleStateStore({required this.read, required this.write});

  /// Returns the saved document, or null when nothing was saved yet.
  final FutureOr<String?> Function() read;

  /// Replaces the saved document.
  final FutureOr<void> Function(String document) write;

  @override
  Future<Map<String, DVModuleState>> load() async {
    final String? raw = await read();
    if (raw == null || raw.trim().isEmpty) return <String, DVModuleState>{};
    final Object? decoded = jsonDecode(raw);
    if (decoded is! Map) return <String, DVModuleState>{};
    return <String, DVModuleState>{
      for (final MapEntry<Object?, Object?> e in decoded.entries)
        if (e.value is Map)
          '${e.key}': DVModuleState.fromJson(
              Map<String, Object?>.from(e.value! as Map)),
    };
  }

  @override
  Future<void> save(DVModuleState state) async {
    final Map<String, DVModuleState> all = await load();
    all[state.id] = state;
    await write(jsonEncode(<String, Object?>{
      for (final MapEntry<String, DVModuleState> e in all.entries)
        e.key: e.value.toJson(),
    }));
  }
}

/// Why a transition was refused: other modules stand in the way.
class DVModuleDependencyException implements Exception {
  DVModuleDependencyException(this.id, this.action, this.blocking);

  /// The module that was asked to change.
  final String id;

  /// `disable`, `enable` or `uninstall`.
  final String action;

  /// The modules in the way: for disable and uninstall, the ones that
  /// require [id]; for enable, the requirements that are not on.
  final List<String> blocking;

  @override
  String toString() => switch (action) {
        'enable' => 'DVModuleDependencyException: "$id" requires '
            '${blocking.join(', ')}, which ${blocking.length == 1 ? 'is' : 'are'} '
            'not enabled. Enable ${blocking.length == 1 ? 'it' : 'them'} first.',
        _ => 'DVModuleDependencyException: cannot $action "$id" because '
            '${blocking.join(', ')} ${blocking.length == 1 ? 'requires' : 'require'} '
            'it. ${action == 'uninstall' ? 'Uninstall' : 'Disable'} '
            '${blocking.length == 1 ? 'that one' : 'those'} first.',
      };
}

/// Why a transition was refused: the module is declared `required`, which
/// is what an application's core module says.
class DVModuleRequiredException implements Exception {
  DVModuleRequiredException(this.id, this.action);

  final String id;
  final String action;

  @override
  String toString() => 'DVModuleRequiredException: "$id" is required by this '
      'application (dartvel.module.required), so it cannot be ${action}d.';
}

/// The type of a declared module setting.
enum DVModuleSettingType { string, int, double, bool, choice }

/// One setting a module declares under `dartvel.module.settings`.
class DVModuleSetting {
  const DVModuleSetting({
    required this.key,
    required this.type,
    required this.label,
    this.defaultValue,
    this.help,
    this.options = const <String>[],
  });

  /// Reads a declaration: `{type: int, default: 750, label: ..., help: ...,
  /// options: [...]}`. A bare value is a default whose type is its own.
  factory DVModuleSetting.fromDeclaration(String key, Object? declared) {
    final Map<Object?, Object?> spec = declared is Map
        ? declared
        : <Object?, Object?>{'default': declared};
    final Object? fallback = spec['default'];
    final Object? typeName = spec['type'];
    final List<String> options = <String>[
      if (spec['options'] is List)
        for (final Object? o in spec['options']! as List) '$o',
    ];
    final DVModuleSettingType type = switch ('${typeName ?? ''}') {
      'string' || 'text' => DVModuleSettingType.string,
      'int' || 'integer' => DVModuleSettingType.int,
      'double' || 'number' => DVModuleSettingType.double,
      'bool' || 'boolean' => DVModuleSettingType.bool,
      'choice' || 'select' => DVModuleSettingType.choice,
      '' => options.isNotEmpty
          ? DVModuleSettingType.choice
          : switch (fallback) {
              final int _ => DVModuleSettingType.int,
              final double _ => DVModuleSettingType.double,
              final bool _ => DVModuleSettingType.bool,
              _ => DVModuleSettingType.string,
            },
      final String other => throw ArgumentError.value(other, 'type',
          'Setting "$key" has a type that is not one of string, int, double, bool or choice'),
    };
    final Object? label = spec['label'];
    return DVModuleSetting(
      key: key,
      type: type,
      label: label == null || '$label'.trim().isEmpty
          ? _labelFromKey(key)
          : '$label',
      defaultValue: fallback,
      help: spec['help'] == null ? null : '${spec['help']}',
      options: options,
    );
  }

  final String key;
  final DVModuleSettingType type;

  /// The words a settings form shows for it.
  final String label;
  final Object? defaultValue;
  final String? help;

  /// The allowed values of a [DVModuleSettingType.choice].
  final List<String> options;

  /// What this setting takes, in the words a person reads in a refusal.
  String get kind => switch (type) {
        DVModuleSettingType.string => 'text',
        DVModuleSettingType.int => 'a whole number',
        DVModuleSettingType.double => 'a number',
        DVModuleSettingType.bool => 'yes or no',
        DVModuleSettingType.choice => options.isEmpty
            ? 'one of its choices'
            : 'one of ${options.join(', ')}',
      };

  /// Whether [value] is one this setting can hold. Null always is: it means
  /// back to the default.
  bool accepts(Object? value) => switch (type) {
        _ when value == null => true,
        DVModuleSettingType.string => value is String,
        DVModuleSettingType.int => value is int,
        DVModuleSettingType.double => value is num,
        DVModuleSettingType.bool => value is bool,
        DVModuleSettingType.choice =>
          value is String && (options.isEmpty || options.contains(value)),
      };

  static String _labelFromKey(String key) {
    final String spaced = key
        .replaceAllMapped(RegExp('([a-z0-9])([A-Z])'),
            (Match m) => '${m[1]} ${m[2]}')
        .replaceAll(RegExp('[_-]+'), ' ')
        .trim()
        .toLowerCase();
    return spaced.isEmpty
        ? key
        : spaced[0].toUpperCase() + spaced.substring(1);
  }
}

/// A module's settings: declared in its pubspec, saved by the framework,
/// edited in Studio's Modules screen.
///
/// `DV.Modules.<id>.settings.get<String>('currency')` reads the saved value
/// or the declared default; [set] checks the value against the declaration
/// and saves it, so no rebuild is needed to change one.
class DVModuleSettings {
  DVModuleSettings(this._module, this.fields);

  final DVModule _module;

  /// Every declared setting, in declaration order.
  final List<DVModuleSetting> fields;

  DVModuleSetting? field(String key) {
    for (final DVModuleSetting f in fields) {
      if (f.key == key) return f;
    }
    return null;
  }

  /// The saved value of [key], or its declared default.
  T? get<T>(String key) {
    final Map<String, Object?> saved = _module.savedSettings;
    final Object? value =
        saved.containsKey(key) ? saved[key] : field(key)?.defaultValue;
    if (value is T) return value;
    if (T == double && value is num) return value.toDouble() as T;
    return null;
  }

  /// Every setting with its current value.
  Map<String, Object?> get values => <String, Object?>{
        for (final DVModuleSetting f in fields) f.key: get<Object?>(f.key),
      };

  /// Saves [value] for [key]. Null puts the default back. An undeclared key
  /// or a value of the wrong type is an [ArgumentError] and nothing is saved.
  Future<void> set(String key, Object? value) {
    final DVModuleSetting? declared = field(key);
    if (declared == null) {
      return Future<void>.error(ArgumentError.value(key, 'key',
          'Module "${_module.id}" declares no setting by that name. Declared: '
              '${fields.isEmpty ? '(none)' : fields.map((DVModuleSetting f) => f.key).join(', ')}'));
    }
    if (!declared.accepts(value)) {
      return Future<void>.error(ArgumentError.value(value, key,
          'Setting "$key" of module "${_module.id}" takes ${declared.kind}'));
    }
    return _module.saveSetting(key, value);
  }
}

/// A named place modules add to: a menu, the dashboard, the reports list,
/// anything an application or module chooses to open up.
///
/// Typed, so what goes in is what comes out. Two slots with the same name
/// are the same slot; give a slot of your own a dotted name to keep it
/// apart (`invoicing.documentActions`).
class DVModuleSlot<T> {
  const DVModuleSlot(this.name);

  final String name;

  @override
  bool operator ==(Object other) =>
      other is DVModuleSlot<T> && other.name == name;

  @override
  int get hashCode => Object.hash(T, name);

  @override
  String toString() => 'DVModuleSlot<$T>($name)';
}

/// One thing added to a slot, with who added it.
class DVModuleContribution<T> {
  const DVModuleContribution({
    required this.value,
    required this.moduleId,
    required this.order,
  });

  final T value;

  /// The module that added it, or null when the application did.
  final String? moduleId;

  /// Lower comes first; ties keep the order they were added in.
  final int order;
}

/// A [DVModuleStateStore] that also keeps the modules each tenant switched
/// off for itself (`dvModuleRegistry.disable(id, tenant: ...)`). The
/// database and memory stores do; with another store a tenant's switch
/// lasts until the process restarts.
abstract interface class DVModuleTenantSwitchStore {
  /// Every tenant's switched-off modules, by tenant.
  Future<Map<String, Set<String>>> loadTenantSwitches();

  /// Records [tenant]'s switch for module [moduleId].
  Future<void> saveTenantSwitch(String tenant, String moduleId,
      {required bool enabled});
}
