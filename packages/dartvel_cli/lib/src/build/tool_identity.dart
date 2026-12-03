/// The name of the code this build is running, for a cache whose values that
/// code computes (each route's SSR document, the data-page theme).
///
/// `dartvelCliVersion` does not name it: a checkout of Dartvel changes the
/// code under one version all day, and a value worked out by yesterday's code
/// would be handed back. Under `dart run` the sources name it: every package
/// dartvel_cli depends on (from the project's package graph), by the content
/// of its `lib/` and pubspec where it is a path dependency and by its pinned
/// root where it is hosted, with the Dart SDK. The compiled snapshot does
/// not: `dart run` rewrites it on the run after a change, in other bytes than
/// the first compile, and a cache keyed on it missed on every second build.
/// An installed `dartvel` (no package config) is named by its executable.
/// Code run straight from its sources with neither gets no name, and those
/// caches stay off for it.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:path/path.dart' as p;

/// [dvToolIdentityOf] for this process, worked out once.
String? dvToolIdentity() {
  if (!_identified) {
    _identity = dvToolIdentityOf(script: Platform.script, packageConfig: Platform.packageConfig);
    _identified = true;
  }
  return _identity;
}

String? _identity;
bool _identified = false;

/// A SHA-256 naming the code of [package] (dartvel_cli): from its sources
/// when [packageConfig] (a `package_config.json` URI) and the package graph
/// beside it list it, else of the compiled code at [script] (a snapshot or an
/// executable); null when [script] is a Dart source, not a file, or missing.
String? dvToolIdentityOf({required Uri script, String? packageConfig, String package = 'dartvel_cli'}) {
  if (packageConfig != null) {
    final String? fromSources = _fromSources(Uri.parse(packageConfig), package);
    if (fromSources != null) return fromSources;
  }
  if (script.scheme != 'file') return null;
  final String path = script.toFilePath();
  if (path.endsWith('.dart')) return null;
  final File file = File(path);
  if (!file.existsSync()) return null;
  try {
    return sha256.convert(file.readAsBytesSync()).toString();
  } on FileSystemException {
    return null;
  }
}

String? _fromSources(Uri configUri, String package) {
  if (configUri.scheme != 'file') return null;
  try {
    final File config = File(configUri.toFilePath());
    final File graph = File(p.join(config.parent.path, 'package_graph.json'));
    if (!config.existsSync() || !graph.existsSync()) return null;
    final Map<String, String> roots = <String, String>{};
    for (final Object? entry in (jsonDecode(config.readAsStringSync()) as Map)['packages'] as List<Object?>) {
      if (entry is! Map || entry['name'] is! String || entry['rootUri'] is! String) continue;
      roots[entry['name'] as String] = configUri.resolve(entry['rootUri'] as String).toFilePath();
    }
    final Map<String, List<String>> dependsOn = <String, List<String>>{};
    for (final Object? entry in (jsonDecode(graph.readAsStringSync()) as Map)['packages'] as List<Object?>) {
      if (entry is! Map || entry['name'] is! String) continue;
      dependsOn[entry['name'] as String] = <String>[
        for (final Object? name in (entry['dependencies'] as List<Object?>? ?? const <Object?>[]))
          if (name is String) name,
      ];
    }
    if (!dependsOn.containsKey(package) || !roots.containsKey(package)) return null;
    // Every package the CLI's code can come from: what it depends on, all
    // the way down (not its dev dependencies, and not the app's).
    final Set<String> closure = <String>{};
    final List<String> pending = <String>[package];
    while (pending.isNotEmpty) {
      final String name = pending.removeLast();
      if (closure.add(name)) pending.addAll(dependsOn[name] ?? const <String>[]);
    }
    final List<int> parts = <int>[];
    void text(String label, String value) => parts
      ..addAll(utf8.encode('$label\u0000$value'))
      ..add(0);
    text('dart', Platform.version);
    for (final String name in closure.toList()..sort()) {
      final String? root = roots[name];
      if (root == null) {
        text('missing', name);
        continue;
      }
      final List<String> segments = p.split(root);
      // A hosted or git package is pinned: its root names its version.
      if (segments.contains('hosted') || segments.contains('git')) {
        text('pinned', '$name $root');
        continue;
      }
      text('path', name);
      final File pubspec = File(p.join(root, 'pubspec.yaml'));
      if (pubspec.existsSync()) text('pubspec', sha256.convert(pubspec.readAsBytesSync()).toString());
      final Directory lib = Directory(p.join(root, 'lib'));
      if (!lib.existsSync()) continue;
      final List<File> files = <File>[
        for (final FileSystemEntity entity in lib.listSync(recursive: true))
          if (entity is File) entity,
      ]..sort((File a, File b) => a.path.compareTo(b.path));
      for (final File file in files) {
        text(p.relative(file.path, from: root), sha256.convert(file.readAsBytesSync()).toString());
      }
    }
    return sha256.convert(parts).toString();
  } on Object {
    // An unreadable or unexpected config: fall back to the compiled code.
    return null;
  }
}
