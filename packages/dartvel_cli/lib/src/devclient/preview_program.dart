/// A project's pages as bytecode for a release build of Dartvel Preview.
///
/// A store build of Preview cannot be restarted into a project's code the way
/// a development build is, because it has no Dart VM service and no kernel
/// loader. It carries an interpreter instead (dart_eval, with flutter_eval's
/// Flutter bridges and Preview's own bridges for Dartvel's primitives).
/// `dartvel dev` compiles the project's UI code against exactly what that
/// build bridges, and serves the bytecode on the pairing server.
///
/// Only the UI is compiled: the pages, the widgets and the project's own
/// libraries. The generated client's runtime (router, auth, sync, backend
/// calls) is Preview's job in Preview, so the barrel a page imports is
/// pointed at Preview's stand-in for it. Anything the project reaches for
/// that the build does not bridge -- a package, a `dart:` library, a Dartvel
/// API -- is refused here, with the piece named, never sent to fail on the
/// device.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../generators/annotation_args.dart';
import '../generators/route_utils.dart';
import 'preview_bindings.g.dart';

export 'preview_bindings.g.dart' show dvPreviewBridgesDigest;

/// The library Preview's stand-in for the generated barrel lives at.
const String dvPreviewBarrelLibrary = 'package:dartvel_flutter/preview.dart';

/// What to do when Preview cannot run a project.
const String dvPreviewDevelopmentBuildAdvice =
    'Make a development build of this project for the device '
    '(dartvel build <target> --profile development) and pair it with '
    'dartvel dev: it carries every plugin the project uses.';

/// One page, as Preview lists it.
class DVPreviewRoute {
  const DVPreviewRoute({required this.path, this.title, this.showAppBar = false});

  final String path;
  final String? title;
  final bool showAppBar;

  Map<String, Object?> toJson() => <String, Object?>{
        'path': path,
        if (title != null) 'title': title,
        if (showAppBar) 'showAppBar': true,
      };
}

/// What compiling for Preview produced.
sealed class DVPreviewBuild {
  const DVPreviewBuild();

  /// What the program endpoint answers with, at [sequence].
  Map<String, Object?> toJson({required int sequence});
}

class DVPreviewCompiled extends DVPreviewBuild {
  const DVPreviewCompiled({
    required this.name,
    required this.library,
    required this.bytecode,
    required this.routes,
  });

  final String name;

  /// The entry library: `dvPreviewStart()` runs the project's `main` and
  /// says whether it called `DV.run()`; `dvPreviewPage(context, path)`
  /// builds a page.
  final String library;
  final Uint8List bytecode;
  final List<DVPreviewRoute> routes;

  @override
  Map<String, Object?> toJson({required int sequence}) => <String, Object?>{
        'sequence': sequence,
        'name': name,
        'library': library,
        'program': base64Encode(bytecode),
        'routes': <Object?>[for (final DVPreviewRoute r in routes) r.toJson()],
      };
}

class DVPreviewRefused extends DVPreviewBuild {
  const DVPreviewRefused(this.message, {this.missing = const <String>[]});

  final String message;

  /// Each thing the project uses that Preview does not bridge, with where.
  final List<String> missing;

  @override
  Map<String, Object?> toJson({required int sequence}) => <String, Object?>{
        'sequence': sequence,
        'refusal': <String, Object?>{'message': message, 'missing': missing},
      };
}

/// The declarations of what Preview bridges, decoded once per process.
class DVPreviewBindings {
  DVPreviewBindings._(this._json, this.libraries);

  factory DVPreviewBindings.embedded() =>
      _embedded ??= DVPreviewBindings.fromJson(utf8.decode(
          gzip.decode(base64Decode(dvPreviewBindingsPacked))));

  factory DVPreviewBindings.fromJson(String source) {
    final Map<String, Object?> json =
        (jsonDecode(source) as Map).cast<String, Object?>();
    final Set<String> libraries = <String>{
      for (final Object? c in json['classes'] as List? ?? const [])
        ?_library((c as Map)['type']?['type']),
      for (final Object? e in json['enums'] as List? ?? const [])
        ?_library((e as Map)['type']),
      for (final Object? f in json['functions'] as List? ?? const [])
        if ((f as Map)['library'] is String) f['library'] as String,
      for (final Object? s in json['sources'] as List? ?? const [])
        if ((s as Map)['uri'] is String) s['uri'] as String,
      for (final Object? key
          in (json['exportedLibMappings'] as Map? ?? const {}).keys)
        '$key',
    };
    return DVPreviewBindings._(json, libraries);
  }

  static DVPreviewBindings? _embedded;

  final Map<String, Object?> _json;

  /// Every library a project may import in Preview, besides its own.
  final Set<String> libraries;

  static String? _library(Object? typeRef) {
    if (typeRef is! Map) return null;
    final Object? unresolved = typeRef['unresolved'];
    return unresolved is Map && unresolved['library'] is String
        ? unresolved['library'] as String
        : null;
  }

  void _defineOn(Compiler compiler) {
    for (final Object? c in _json['classes'] as List? ?? const []) {
      compiler.defineBridgeClass(
          BridgeClassDef.fromJson((c as Map).cast<String, dynamic>()));
    }
    for (final Object? e in _json['enums'] as List? ?? const []) {
      compiler.defineBridgeEnum(
          BridgeEnumDef.fromJson((e as Map).cast<String, dynamic>()));
    }
    for (final Object? f in _json['functions'] as List? ?? const []) {
      compiler.defineBridgeTopLevelFunction(BridgeFunctionDeclaration.fromJson(
          (f as Map).cast<String, dynamic>()));
    }
    for (final Object? s in _json['sources'] as List? ?? const []) {
      final Map<Object?, Object?> source = s as Map;
      compiler.addSource(
          DartSource(source['uri']! as String, source['source']! as String));
    }
    final Map<Object?, Object?> mappings =
        _json['exportedLibMappings'] as Map? ?? const {};
    mappings.forEach((Object? library, Object? export) =>
        compiler.addExportedLibraryMapping('$library', '$export'));
  }
}

/// `dart:` libraries the interpreter has. `dart:io`, `dart:ffi`,
/// `dart:isolate` and the web libraries are not among them.
const Set<String> _dartLibraries = <String>{
  'dart:core', 'dart:async', 'dart:math', 'dart:convert', 'dart:collection',
  'dart:typed_data', 'dart:ui',
};

/// Compiles the project at [root] for Preview.
///
/// [previewBridges] is the digest the device sent; a Preview built against a
/// different set of bridges than this dartvel is refused before compiling,
/// since bytecode for one would fail on the other partway through a page.
DVPreviewBuild dvCompilePreviewProgram(
  String root, {
  String? previewBridges,
  DVPreviewBindings? bindings,
}) {
  if (previewBridges != null && previewBridges != dvPreviewBridgesDigest) {
    return const DVPreviewRefused(
      'This Preview and this dartvel were built with different versions of '
      'the interpreter bridges. Update Preview and dartvel to the same '
      'release.',
    );
  }
  final YamlMap? pubspec = _pubspec(root);
  final Object? declaredName = pubspec?['name'];
  if (declaredName is! String || declaredName.isEmpty) {
    return const DVPreviewRefused('pubspec.yaml has no name.');
  }
  final String name = declaredName;
  final String lib = p.join(root, 'lib');
  if (!File(p.join(lib, 'dartvel_client', 'dartvel_client.dart')).existsSync()) {
    return const DVPreviewRefused(
        'The generated client is missing. Run dartvel routes (dartvel dev '
        'runs it when it starts).');
  }
  final Object? section = pubspec?['dartvel'];
  final Object? pagesSetting = section is YamlMap ? section['pagesDir'] : null;
  final String pagesDir = pagesSetting is String ? pagesSetting : 'lib/pages';

  final DVPreviewBindings bridged = bindings ?? DVPreviewBindings.embedded();

  // The project's own code, as Preview runs it.
  final Map<String, String> files = <String, String>{};
  for (final FileSystemEntity entity
      in Directory(lib).listSync(recursive: true, followLinks: false)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final String rel = p.relative(entity.path, from: lib).replaceAll(r'\', '/');
    if (!_runsInPreview(rel)) continue;
    files[rel] = entity.readAsStringSync();
  }
  files['dartvel_client/dartvel_client.dart'] = <String>[
    '// Preview: the generated barrel, pointed at what Preview bridges.',
    "export '$dvPreviewBarrelLibrary';",
    if (files.containsKey('dartvel_client/widgets.g.dart'))
      "export 'widgets.g.dart';",
  ].join('\n');

  // Every import must be the project's own, or something Preview bridges.
  final List<String> missing = <String>[];
  final RegExp directive =
      RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''', multiLine: true);
  final List<String> ordered = files.keys.toList()..sort();
  for (final String rel in ordered) {
    for (final Match match in directive.allMatches(files[rel]!)) {
      final String uri = match.group(1)!;
      if (!uri.startsWith('package:') && !uri.startsWith('dart:')) continue;
      if (uri.startsWith('package:$name/')) continue;
      if (_dartLibraries.contains(uri) || bridged.libraries.contains(uri)) {
        continue;
      }
      missing.add('$uri (imported by lib/$rel)');
    }
  }
  if (missing.isNotEmpty) {
    return DVPreviewRefused(
      'This project imports libraries this Preview does not carry. '
      '$dvPreviewDevelopmentBuildAdvice',
      missing: missing,
    );
  }

  final List<({DVPreviewRoute route, String body})> pages = _pages(
    root: root,
    lib: lib,
    pagesDir: pagesDir,
    files: files,
  );
  files['dartvel_preview_entry.dart'] = _entry(name, pages);

  final Compiler compiler = Compiler()
    ..entrypoints.add('package:$name/dartvel_preview_entry.dart');
  bridged._defineOn(compiler);
  final Program program;
  try {
    program = compiler.compileSources(<DartSource>[
      for (final MapEntry<String, String> file in files.entries)
        DartSource('package:$name/${file.key}', file.value,
            languageVersion: Version(3, 14, 0)),
    ]);
  } on Object catch (error) {
    return DVPreviewRefused(
      'This project uses something this Preview does not bridge. '
      '$dvPreviewDevelopmentBuildAdvice',
      missing: <String>[_compileErrorText(error, name)],
    );
  }
  return DVPreviewCompiled(
    name: name,
    library: 'package:$name/dartvel_preview_entry.dart',
    bytecode: program.write(),
    routes: <DVPreviewRoute>[for (final page in pages) page.route],
  );
}

/// Whether the file at [rel] (under lib/) is part of what Preview runs.
///
/// Backend functions run on the server `dartvel dev` starts, not on the
/// device. Of the generated client, only the page bodies and the generated
/// widgets are the project's own code; the rest is the runtime Preview
/// stands in for.
bool _runsInPreview(String rel) {
  if (rel.startsWith('backend/')) return false;
  if (!rel.startsWith('dartvel_client/')) return true;
  if (rel == 'dartvel_client/widgets.g.dart') return true;
  return rel.startsWith('dartvel_client/pages/') && rel.endsWith('.g.dart');
}

final RegExp _bodyOf = RegExp(r'^// The body of (\S+?),? in a library', multiLine: true);

/// The pages, in route order, each with the library its body is in.
List<({DVPreviewRoute route, String body})> _pages({
  required String root,
  required String lib,
  required String pagesDir,
  required Map<String, String> files,
}) {
  final List<({DVPreviewRoute route, String body})> pages =
      <({DVPreviewRoute route, String body})>[];
  for (final String rel in files.keys) {
    if (!rel.startsWith('dartvel_client/pages/')) continue;
    final Match? header = _bodyOf.firstMatch(files[rel]!);
    if (header == null) continue;
    final String source = header.group(1)!;
    final File page = File(p.join(root, source));
    if (!page.existsSync()) continue;
    final String text = page.readAsStringSync();
    final String? args = dvAnnotationArgs(text, 'DVPage');
    final String route = RouteUtils.routeFor(source, pagesDir);
    pages.add((
      route: DVPreviewRoute(
        path: route,
        title: args == null ? null : _stringArg(args, 'title'),
        showAppBar: args != null &&
            RegExp(r'\bshowAppBar\s*:\s*true\b').hasMatch(args),
      ),
      body: rel,
    ));
  }
  pages.sort((a, b) => a.route.path.compareTo(b.route.path));
  return pages;
}

String? _stringArg(String args, String name) {
  final Match? match = RegExp('\\b$name\\s*:\\s*([\'"])(.*?)\\1').firstMatch(args);
  return match?.group(2);
}

String _entry(String name, List<({DVPreviewRoute route, String body})> pages) {
  final StringBuffer out = StringBuffer()
    ..writeln('// Written by dartvel dev for Dartvel Preview.')
    ..writeln("import 'package:flutter/widgets.dart';")
    ..writeln("import 'package:$name/dartvel_client/dartvel_client.dart';")
    ..writeln("import 'package:$name/main.dart' as app;");
  for (int i = 0; i < pages.length; i++) {
    out.writeln("import 'package:$name/${pages[i].body}' as page$i;");
  }
  out
    ..writeln()
    ..writeln('bool dvPreviewStart() {')
    ..writeln('  app.main();')
    ..writeln('  return DV.started;')
    ..writeln('}')
    ..writeln()
    ..writeln('Widget dvPreviewPage(BuildContext context, String path) {')
    ..writeln('  switch (path) {');
  for (int i = 0; i < pages.length; i++) {
    final String path = pages[i].route.path.replaceAll(r'$', r'\$');
    out
      ..writeln("    case '$path':")
      ..writeln('      return page$i.dvPageBody(context);');
  }
  out
    ..writeln('  }')
    ..writeln("  return DVText('No page at \$path');")
    ..writeln('}');
  return out.toString();
}

/// The compiler's complaint, in the project's terms: the first line, with
/// the package path turned back into the file the developer edits.
String _compileErrorText(Object error, String name) {
  String text = '$error'.trim();
  final int newline = text.indexOf('\n');
  if (newline >= 0) text = text.substring(0, newline);
  return text
      .replaceFirst(RegExp(r'^(CompileError|Exception):\s*'), '')
      .replaceAll('package:$name/', 'lib/');
}

YamlMap? _pubspec(String root) {
  final File file = File(p.join(root, 'pubspec.yaml'));
  if (!file.existsSync()) return null;
  final Object? yaml = loadYaml(file.readAsStringSync());
  return yaml is YamlMap ? yaml : null;
}
