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

/// An `export` directive: its URI, and its `show`/`hide` combinators.
final RegExp _exportPattern = RegExp(
  r'''^\s*export\s+['"]([^'"]+)['"]([^;]*);''',
  multiLine: true,
);

/// The names of [names] an export with [combinators] passes on: `show`
/// passes only what it lists, `hide` everything it does not.
Set<String> _passedThrough(Set<String> names, String combinators) {
  Set<String> listed(String keyword) => <String>{
    for (final RegExpMatch m in RegExp(
      '\\b$keyword\\s+([\\w\$\\s,]+?)(?=\\s*(?:\\bshow\\b|\\bhide\\b|\$))',
    ).allMatches(combinators.trim()))
      ...m
          .group(1)!
          .split(',')
          .map((String n) => n.trim())
          .where((String n) => n.isNotEmpty),
  };
  final bool shows = RegExp(r'\bshow\b').hasMatch(combinators);
  final Set<String> shown = listed('show');
  final Set<String> hidden = listed('hide');
  return <String>{
    for (final String name in names)
      if ((!shows || shown.contains(name)) && !hidden.contains(name)) name,
  };
}

/// Package URIs, sorted, for every file of [packageName] that [source]
/// imports and that declares one of the type names in [types].
///
/// A relative import, a `package:` import of [packageName], and a `package:`
/// import of another package the application resolves (a sibling module, a
/// path package) are followed. A file that declares the type is imported; a
/// barrel that only exports it is followed through its `export`s (and their
/// `show`/`hide`) to the file that declares it, and that file is imported
/// instead of the barrel, since the barrel may carry server code into the
/// client. Dartvel's own types need nothing: the client
/// already imports its barrel, which declares none of them.
///
/// Names in [alreadyImported] are skipped: the application's own data models
/// reach the client from `models.g.dart`, and importing them again from the
/// file a function reached them through (`models_server.g.dart`, behind
/// `dartvel_server.dart`) makes every such name ambiguous.
List<String> dvClientTypeImports({
  required String source,
  required String sourcePath,
  required String projectRoot,
  required String packageName,
  required List<String> types,
  Set<String> alreadyImported = const <String>{},
}) {
  final Set<String> wanted = <String>{
    for (final String type in types)
      for (final RegExpMatch m in RegExp(r'[A-Za-z_$][\w$]*').allMatches(type))
        if (!_known.contains(m.group(0)) &&
            !alreadyImported.contains(m.group(0)))
          m.group(0)!,
  };
  if (wanted.isEmpty) return const <String>[];

  final String lib = p.join(projectRoot, 'lib');
  final Set<String> found = <String>{};
  final Set<String> visited = <String>{};

  // The file a URI names, and the package URI the client imports it by:
  // [from] is the file and URI the directive was written in.
  ({String file, String uri})? locate(
    String uri,
    ({String file, String uri}) from,
  ) {
    if (uri.startsWith('package:$packageName/')) {
      return (
        file: p.joinAll(<String>[
          lib,
          ...uri.substring('package:$packageName/'.length).split('/'),
        ]),
        uri: uri,
      );
    }
    if (uri.startsWith('package:')) {
      final String? file = _packageFile(uri, projectRoot);
      return file == null ? null : (file: file, uri: uri);
    }
    if (uri.contains(':')) return null;
    final String file = p.normalize(
      p.joinAll(<String>[p.dirname(from.file), ...uri.split('/')]),
    );
    if (from.uri.startsWith('package:')) {
      return (file: file, uri: Uri.parse(from.uri).resolve(uri).toString());
    }
    // Relative to the function file itself: only a file of the
    // application's own lib/ has a package URI to import it by.
    if (!p.isWithin(lib, file)) return null;
    return (
      file: file,
      uri:
          'package:$packageName/${p.split(p.relative(file, from: lib)).join('/')}',
    );
  }

  // Imports the library that declares each wanted name. A library that
  // only re-exports one -- `package:hotel_core/server.dart` exporting
  // `shared/views.dart` -- is followed to the file that declares it, and that
  // file is what the client imports: the barrel may carry server code the
  // browser cannot compile.
  void visit(({String file, String uri}) library, Set<String> names) {
    if (names.isEmpty || !visited.add('${library.file}|${names.join(',')}')) {
      return;
    }
    final File declared = File(library.file);
    if (!declared.existsSync()) return;
    final String text = declared.readAsStringSync();
    final Set<String> declaredHere = <String>{
      for (final String name in names)
        if (RegExp(
          r'^(?:(?:abstract|sealed|final|base|interface|mixin)\s+)*'
          '(?:class|enum|mixin|typedef|extension\\s+type)\\s+(?:const\\s+)?'
          '${RegExp.escape(name)}\\b',
          multiLine: true,
        ).hasMatch(text))
          name,
    };
    if (declaredHere.isNotEmpty) found.add(library.uri);
    final Set<String> rest = names.difference(declaredHere);
    if (rest.isEmpty) return;
    for (final RegExpMatch m in _exportPattern.allMatches(text)) {
      final ({String file, String uri})? target = locate(m.group(1)!, library);
      if (target == null) continue;
      final Set<String> passed = _passedThrough(rest, m.group(2) ?? '');
      visit(target, passed);
    }
  }

  final ({String file, String uri}) self = (file: sourcePath, uri: '');
  for (final RegExpMatch m in _importPattern.allMatches(source)) {
    final ({String file, String uri})? library = locate(m.group(1)!, self);
    if (library == null) continue;
    visit(library, wanted);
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
