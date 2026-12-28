/// What changed since the last build, said out loud.
///
/// Every slow stage of a web-server build is keyed on the content of its
/// inputs (build_cache.dart), so it already runs only when one of them
/// changed. This is the other half: naming the inputs that changed, so a
/// build says "Flutter web build: kept, none of its inputs changed" after a
/// backend edit, or which file sent the backend compile running, and which
/// routes' server documents differ from the last build's, so a deploy can
/// check those routes instead of every route.
///
/// The inputs of each stage's last run are kept in
/// `.dart_tool/dartvel/inputs/<stage>.json` (label to content hash). The
/// report of a build is `build/dartvel_build_changes.json`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// The inputs each stage ran with last, kept between builds.
final class DVStageInputs {
  DVStageInputs(this.directory);

  /// Where they are kept: `.dart_tool/dartvel/inputs` in a project.
  final String directory;

  /// The inputs of a project at [root].
  factory DVStageInputs.of(String root) => DVStageInputs(p.join(root, '.dart_tool', 'dartvel', 'inputs'));

  File _file(String stage) => File(p.join(directory, '$stage.json'));

  /// The labels of [inputs] that differ from the last saved run of [stage],
  /// sorted, with `(added)` or `(removed)` after those that are new or gone;
  /// null when there is no earlier run to compare with.
  List<String>? changedSince(String stage, Map<String, String> inputs) {
    final Map<String, String>? before = _read(stage);
    if (before == null) return null;
    final List<String> changed = <String>[
      for (final MapEntry<String, String> input in inputs.entries)
        if (!before.containsKey(input.key))
          '${input.key} (added)'
        else if (before[input.key] != input.value)
          input.key,
      for (final String label in before.keys)
        if (!inputs.containsKey(label)) '$label (removed)',
    ]..sort();
    return changed;
  }

  /// Keeps [inputs] as the last run of [stage], and the cache [key] that run
  /// was stored under.
  void save(String stage, Map<String, String> inputs, {String? key}) {
    final File file = _file(stage);
    file.parent.createSync(recursive: true);
    final File temporary = File('${file.path}.tmp')..writeAsStringSync(jsonEncode(inputs));
    temporary.renameSync(file.path);
    final File keyFile = File(p.join(directory, '$stage.key'));
    if (key == null) {
      if (keyFile.existsSync()) keyFile.deleteSync();
    } else {
      keyFile.writeAsStringSync(key);
    }
  }

  /// The cache key of the last saved run of [stage], or null.
  String? lastKey(String stage) {
    final File keyFile = File(p.join(directory, '$stage.key'));
    return keyFile.existsSync() ? keyFile.readAsStringSync().trim() : null;
  }

  /// The inputs of the last saved run of [stage], or null.
  Map<String, String>? lastInputs(String stage) => _read(stage);

  Map<String, String>? _read(String stage) {
    final File file = _file(stage);
    if (!file.existsSync()) return null;
    try {
      final Object? decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return null;
      return <String, String>{
        for (final MapEntry<Object?, Object?> entry in decoded.entries) '${entry.key}': '${entry.value}',
      };
    } on FormatException {
      return null;
    }
  }
}

/// One line on a stage: kept or run, and which inputs changed.
String dvStageSummary(String stage, {required bool reused, required List<String>? changed}) {
  if (reused && (changed == null || changed.isEmpty)) return '$stage: kept, none of its inputs changed.';
  if (reused) return '$stage: kept, an earlier build had exactly these inputs.';
  if (changed == null) return '$stage: runs (no earlier build to compare with).';
  if (changed.isEmpty) return '$stage: runs (its last output is no longer in the cache).';
  const int shown = 5;
  final String names = changed.length <= shown + 1
      ? changed.join(', ')
      : '${changed.take(shown).join(', ')} and ${changed.length - shown} more';
  return '$stage: runs, ${changed.length} input${changed.length == 1 ? '' : 's'} changed: $names.';
}

/// A hash of each route's entry in a routes manifest
/// (`build/web/dartvel_routes.json`), and of everything outside the routes
/// under `*`; null when [manifest] is missing or unreadable.
Map<String, String>? dvRouteDocumentHashes(File manifest) {
  if (!manifest.existsSync()) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(manifest.readAsStringSync());
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  String hash(Object? value) => sha256.convert(utf8.encode(jsonEncode(value))).toString();
  final Object? routes = decoded['routes'];
  return <String, String>{
    '*': hash(<String, Object?>{
      for (final MapEntry<Object?, Object?> entry in decoded.entries)
        if (entry.key != 'routes') '${entry.key}': entry.value,
    }),
    if (routes is Map)
      for (final MapEntry<Object?, Object?> route in routes.entries) '${route.key}': hash(route.value),
  };
}

/// Which routes' server documents differ between two builds.
final class DVRouteChanges {
  const DVRouteChanges({required this.changed, required this.unchanged, required this.all});

  /// The routes whose entry differs, was added or was removed, sorted.
  final List<String> changed;

  /// How many routes are the same.
  final int unchanged;

  /// True when something every route shares changed (the site's name, the
  /// server settings), or there is no earlier build: check every route.
  final bool all;

  Map<String, Object?> toJson() => <String, Object?>{'all': all, 'changed': changed, 'unchanged': unchanged};
}

/// The routes of [after] whose entry differs from [before]'s.
///
/// [serverChanged]: the backend program was compiled again, and a
/// web-server binary renders pages on request, so a route whose stored
/// document is the same can still be served differently: every route is to
/// be checked.
DVRouteChanges dvChangedRoutes(Map<String, String>? before, Map<String, String> after, {bool serverChanged = false}) {
  final List<String> routes = <String>[...after.keys.where((String key) => key != '*')]..sort();
  if (before == null || serverChanged) return DVRouteChanges(changed: routes, unchanged: 0, all: true);
  final bool shared = before['*'] != after['*'];
  final List<String> changed = <String>[
    for (final String route in routes)
      if (shared || before[route] != after[route]) route,
    for (final String route in before.keys)
      if (route != '*' && !after.containsKey(route)) route,
  ]..sort();
  return DVRouteChanges(changed: changed, unchanged: routes.length - changed.where(after.containsKey).length, all: shared);
}

/// A stage's line in the report.
final class DVStageReport {
  const DVStageReport({required this.reused, required this.changed});

  final bool reused;

  /// The inputs that changed since its last run; null when there was none.
  final List<String>? changed;

  Map<String, Object?> toJson() => <String, Object?>{'reused': reused, 'changed': changed};
}

/// Writes the build's report to [file] (`build/dartvel_build_changes.json`).
///
/// [profile] is the build's (`release`, `profile` or `development`), so a
/// deploy can refuse to ship a development binary as production.
void dvWriteBuildChanges(File file,
    {required Map<String, DVStageReport> stages, DVRouteChanges? routes, String profile = 'release'}) {
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(<String, Object?>{
    'profile': profile,
    'stages': <String, Object?>{
      for (final MapEntry<String, DVStageReport> stage in stages.entries) stage.key: stage.value.toJson(),
    },
    if (routes != null) 'routes': routes.toJson(),
  }));
}

/// A build's report read back: which profile made the binary, and which
/// routes' server documents changed.
final class DVBuildChangesReport {
  const DVBuildChangesReport({required this.profile, this.routes});

  /// `release` for a report written before profiles were recorded.
  final String profile;

  final DVRouteChanges? routes;

  /// The report at [file], or null when it is missing or unreadable.
  static DVBuildChangesReport? read(File file) {
    if (!file.existsSync()) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(file.readAsStringSync());
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;
    final Object? routes = decoded['routes'];
    final Object? profile = decoded['profile'];
    return DVBuildChangesReport(
      profile: profile is String ? profile : 'release',
      routes: routes is Map
          ? DVRouteChanges(
              changed: <String>[
                for (final Object? route in routes['changed'] is List ? routes['changed'] as List<Object?> : const <Object?>[])
                  '$route',
              ],
              unchanged: routes['unchanged'] is int ? routes['unchanged'] as int : 0,
              all: routes['all'] == true,
            )
          : null,
    );
  }
}

/// The report's name in `build/`.
const String dvBuildChangesFile = 'dartvel_build_changes.json';
