/// The imports the generated client needs for the types a backend function
/// names.
///
/// functions.g.dart copies a function's return and parameter types into the
/// client's signatures. It imported none of them, so a function returning a
/// type of the application's own generated a client that did not compile.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Names the client already has without an import: `dart:core` and the
/// collection types the signatures are built from.
const Set<String> _known = <String>{
  'bool',
  'double',
  'dynamic',
  'int',
  'num',
  'void',
  'Never',
  'Null',
  'Object',
  'String',
  'Function',
  'Record',
  'Symbol',
  'Type',
  'Future',
  'FutureOr',
  'Stream',
  'Iterable',
  'List',
  'Map',
  'Set',
  'DateTime',
  'Duration',
  'Uri',
  'BigInt',
  'RegExp',
};

final RegExp _importPattern = RegExp(
  r'''^\s*import\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

/// Package URIs, sorted, for every file of [packageName] that [source]
/// imports and that declares one of the type names in [types].
///
/// A relative import, a `package:` import of [packageName], and a `package:`
/// import of another package the application resolves (a sibling module, a
/// path package) are followed, each only when the file itself declares the
/// type: a barrel that merely exports it is not imported, since it may carry
/// server code into the client. Dartvel's own types need nothing: the client
/// already imports its barrel, which declares none of them.
List<String> dvClientTypeImports({
  required String source,
  required String sourcePath,
  required String projectRoot,
  required String packageName,
  required List<String> types,
}) {
  final Set<String> wanted = <String>{
    for (final String type in types)
      for (final RegExpMatch m in RegExp(r'[A-Za-z_$][\w$]*').allMatches(type))
        if (!_known.contains(m.group(0))) m.group(0)!,
  };
  if (wanted.isEmpty) return const <String>[];

  final String lib = p.join(projectRoot, 'lib');
  final Set<String> found = <String>{};
  for (final RegExpMatch m in _importPattern.allMatches(source)) {
    final String uri = m.group(1)!;
    final String? file;
    if (uri.startsWith('package:$packageName/')) {
      file = p.joinAll(<String>[
        lib,
        ...uri.substring('package:$packageName/'.length).split('/'),
      ]);
    } else if (!uri.contains(':')) {
      file = p.normalize(
        p.joinAll(<String>[p.dirname(sourcePath), ...uri.split('/')]),
      );
    } else if (uri.startsWith('package:')) {
      file = _packageFile(uri, projectRoot);
    } else {
      file = null;
    }
    if (file == null) continue;
    final bool own = p.isWithin(lib, file);
    if (!own && !uri.startsWith('package:')) continue;
    final File declared = File(file);
    if (!declared.existsSync()) continue;
    final String text = declared.readAsStringSync();
    final bool declares = wanted.any(
      (String name) => RegExp(
        r'^(?:(?:abstract|sealed|final|base|interface|mixin)\s+)*'
        '(?:class|enum|mixin|typedef|extension\\s+type)\\s+(?:const\\s+)?'
        '${RegExp.escape(name)}\\b',
        multiLine: true,
      ).hasMatch(text),
    );
    if (!declares) continue;
    found.add(
      own
          ? 'package:$packageName/${p.split(p.relative(file, from: lib)).join('/')}'
          : uri,
    );
  }
  return found.toList()..sort();
}

/// Package library directories by name, from the nearest
/// `.dart_tool/package_config.json` at or above a project root. A mounted
/// module has none of its own: the application that mounts it resolves it.
final Map<String, Map<String, String>> _configs =
    <String, Map<String, String>>{};

Map<String, String> _packageDirs(
  String projectRoot,
) => _configs.putIfAbsent(p.normalize(p.absolute(projectRoot)), () {
  var dir = Directory(p.normalize(p.absolute(projectRoot)));
  while (true) {
    final File config = File(
      p.join(dir.path, '.dart_tool', 'package_config.json'),
    );
    if (config.existsSync()) {
      try {
        final Object? json = jsonDecode(config.readAsStringSync());
        final Uri base = config.parent.uri;
        return <String, String>{
          for (final Object? entry
              in ((json as Map)['packages'] as List? ?? const <Object?>[]))
            if (entry is Map &&
                entry['name'] is String &&
                entry['rootUri'] is String)
              entry['name'] as String: p.fromUri(
                base
                    .resolve(
                      '${(entry['rootUri'] as String).replaceFirst(RegExp(r'/*$'), '')}/',
                    )
                    .resolve((entry['packageUri'] as String?) ?? 'lib/'),
              ),
        };
      } on FormatException {
        return const <String, String>{};
      }
    }
    if (dir.parent.path == dir.path) return const <String, String>{};
    dir = dir.parent;
  }
});

/// The file a `package:` URI names, or null when the package is unknown.
String? _packageFile(String uri, String projectRoot) {
  final String rest = uri.substring('package:'.length);
  final int slash = rest.indexOf('/');
  if (slash < 0) return null;
  final String? libDir = _packageDirs(projectRoot)[rest.substring(0, slash)];
  return libDir == null
      ? null
      : p.joinAll(<String>[libDir, ...rest.substring(slash + 1).split('/')]);
}
