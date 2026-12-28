/// `.dv` files in a project: each one gets its `.dart` file beside it.
///
/// `lib/src/user.dv` lowers to `lib/src/user.dart`, which is the file every
/// other library imports, Dart or `.dv`. The generated file starts with a
/// header naming its `.dv` file, its source map goes to
/// `.dart_tool/dartvel/dv/`, and a hand-written `.dart` file is never
/// overwritten. `dartvel build`, `dartvel dev` and `dartvel routes` run this
/// before anything else, so every other step only ever sees Dart.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'lowering.dart';
import 'source_map.dart';
import 'union_check.dart';

/// A diagnostic in a `.dv` file of the project.
final class DvProjectDiagnostic {
  const DvProjectDiagnostic({
    required this.path,
    required this.code,
    required this.message,
    required this.line,
    required this.column,
    required this.offset,
    required this.length,
    this.severity = DvSeverity.error,
  });

  /// The `.dv` file.
  final String path;
  final String code;
  final String message;
  final int line;
  final int column;
  final int offset;
  final int length;
  final DvSeverity severity;

  @override
  String toString() =>
      '${severity.name} - $path:$line:$column - $message - $code';
}

final class DvFile {
  DvFile({
    required this.dvPath,
    required this.dartPath,
    required this.lowered,
    required this.dart,
    required this.map,
  });
  final String dvPath;
  final String dartPath;
  final DvLowered lowered;

  /// The final Dart, after the union checker's additions.
  final String dart;

  /// From [dart] back to the .dv source.
  final DvSourceMap map;
}

final class DvProjectResult {
  DvProjectResult(this.files, this.diagnostics, this.written);
  final List<DvFile> files;
  final List<DvProjectDiagnostic> diagnostics;

  /// How many generated files changed on disk.
  final int written;

  Iterable<DvProjectDiagnostic> get errors =>
      diagnostics.where((d) => d.severity == DvSeverity.error);
}

const _skippedFolders = {'.dart_tool', '.git', 'node_modules', '.pub-cache'};

/// Every `.dv` file of the project at [root], sorted.
List<String> findDvFiles(String root) {
  final found = <String>[];
  void walk(Directory directory, {required bool top}) {
    final List<FileSystemEntity> entries;
    try {
      entries = directory.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final entry in entries) {
      final name = p.basename(entry.path);
      if (entry is Directory) {
        if (name.startsWith('.') || _skippedFolders.contains(name)) continue;
        // Flutter's build output at the project root, never a source folder
        // deeper down.
        if (top && name == 'build') continue;
        walk(entry, top: false);
      } else if (entry is File && name.endsWith('.dv')) {
        found.add(entry.path);
      }
    }
  }

  walk(Directory(root), top: true);
  return found..sort();
}

String dvDartPathFor(String dvPath) => p.setExtension(dvPath, '.dart');

String _mapPathFor(String root, String dartPath) => p.join(
  root,
  '.dart_tool',
  'dartvel',
  'dv',
  '${p.relative(dartPath, from: root)}.map',
);

String _manifestPath(String root) =>
    p.join(root, '.dart_tool', 'dartvel', 'dv', 'generated.json');

bool _isGenerated(String dartText, String dvPath) =>
    dartText.startsWith(dvHeader(dvPath));

/// Lowers every `.dv` file of the project at [root] in memory, runs the union
/// checker, and returns the result. [overrides] replaces the text of some
/// `.dv` files (an editor's unsaved buffers). Nothing is written.
Future<DvProjectResult> lowerDvProject(
  String root, {
  Map<String, String> overrides = const {},
  List<String>? only,
}) async {
  final paths = {...findDvFiles(root), ...overrides.keys}.toList()..sort();
  final sources = <String, String>{
    for (final path in paths)
      path: overrides[path] ?? File(path).readAsStringSync(),
  };

  // Every file's unions first, so `is` checks work across files.
  final declared = <String, Map<String, List<String>>>{};
  final allUnions = <String, List<String>>{};
  for (final entry in sources.entries) {
    final unions = declaredUnions(entry.value);
    declared[entry.key] = unions;
    allUnions.addAll(unions);
  }

  final diagnostics = <DvProjectDiagnostic>[];
  final lowered = <String, DvLowered>{};
  for (final path in only ?? paths) {
    final source = sources[path];
    if (source == null) continue;
    final dartPath = dvDartPathFor(path);
    final existing = File(dartPath);
    if (existing.existsSync() &&
        !_isGenerated(existing.readAsStringSync(), path)) {
      diagnostics.add(
        DvProjectDiagnostic(
          path: path,
          code: 'dv_file_conflict',
          message:
              '${p.basename(dartPath)} is a hand-written file; rename it or '
              'the .dv file, because ${p.basename(path)} generates a file of '
              'that name',
          line: 1,
          column: 1,
          offset: 0,
          length: 0,
        ),
      );
      continue;
    }
    final result = lowerDv(source, path: path, unions: allUnions);
    lowered[path] = result;
    for (final d in result.diagnostics) {
      diagnostics.add(
        DvProjectDiagnostic(
          path: path,
          code: d.code,
          message: d.message,
          line: d.line,
          column: d.column,
          offset: d.offset,
          length: d.length,
          severity: d.severity,
        ),
      );
    }
  }

  // The union checker, when any union exists.
  final maps = {for (final e in lowered.entries) e.key: e.value.map};
  if (allUnions.isNotEmpty && lowered.isNotEmpty) {
    final byDart = {
      for (final e in lowered.entries) dvDartPathFor(e.key): e.value.dart,
    };
    final check = await checkUnions(
      root: root,
      files: byDart,
      declared: {
        for (final e in declared.entries) dvDartPathFor(e.key): e.value,
      },
    );
    for (final finding in check.findings) {
      final dvPath = p.setExtension(finding.dartPath, '.dv');
      final result = lowered[dvPath];
      if (result == null) continue;
      final offset = result.map.toSource(finding.offset);
      final (line, column) = dvLineAndColumn(result.source, offset);
      diagnostics.add(
        DvProjectDiagnostic(
          path: dvPath,
          code: finding.code,
          message: finding.message,
          line: line,
          column: column,
          offset: offset,
          length: finding.length,
        ),
      );
    }
    check.edits.forEach((dartPath, edits) {
      final dvPath = p.setExtension(dartPath, '.dv');
      final result = lowered[dvPath];
      if (result == null) return;
      final map = result.map.then(applyEdits(result.dart, edits));
      maps[dvPath] = map;
    });
  }

  final files = [
    for (final MapEntry(key: path, value: result) in lowered.entries)
      DvFile(
        dvPath: path,
        dartPath: dvDartPathFor(path),
        lowered: result,
        dart: maps[path]!.output,
        map: maps[path]!,
      ),
  ];
  return DvProjectResult(files, diagnostics, 0);
}

/// Lowers every `.dv` file of the project at [root] and writes the `.dart`
/// files that changed, their source maps, and the list of generated files.
/// A generated file whose `.dv` file is gone is removed.
Future<DvProjectResult> buildDvProject(String root) async {
  final result = await lowerDvProject(root);
  var written = 0;
  final manifest = File(_manifestPath(root));
  final previous = <String>{};
  if (manifest.existsSync()) {
    try {
      previous.addAll(
        (jsonDecode(manifest.readAsStringSync()) as List).cast<String>(),
      );
    } on FormatException {
      // Rewritten below.
    }
  }
  final generated = <String>{};
  for (final file in result.files) {
    final target = File(file.dartPath);
    final relative = p.relative(file.dartPath, from: root);
    generated.add(relative);
    if (!target.existsSync() || target.readAsStringSync() != file.dart) {
      target.writeAsStringSync(file.dart);
      written++;
    }
    final map = file.map;
    {
      final mapFile = File(_mapPathFor(root, file.dartPath))
        ..parent.createSync(recursive: true);
      final json = jsonEncode(
        map.toV3(
          file: p.basename(file.dartPath),
          sourceUrl: p.relative(file.dvPath, from: mapFile.parent.path),
        ),
      );
      if (!mapFile.existsSync() || mapFile.readAsStringSync() != json) {
        mapFile.writeAsStringSync(json);
      }
    }
  }
  // Files generated last time whose .dv file is gone.
  for (final relative in previous.difference(generated)) {
    final dart = File(p.join(root, relative));
    final dv = p.setExtension(dart.path, '.dv');
    if (File(dv).existsSync() || !dart.existsSync()) continue;
    if (_isGenerated(dart.readAsStringSync(), dv)) {
      dart.deleteSync();
      final mapFile = File(_mapPathFor(root, dart.path));
      if (mapFile.existsSync()) mapFile.deleteSync();
    }
  }
  if (generated.isNotEmpty || previous.isNotEmpty) {
    manifest
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(generated.toList()..sort()));
  }
  return DvProjectResult(result.files, result.diagnostics, written);
}

/// Leaving `.dv`: replaces every `.dv` file with the Dart it lowers to, minus
/// the header, and removes the source maps. The project then builds with the
/// stock Dart and Flutter tools and no Dartvel. Nothing changes when any file
/// has a `.dv` error.
Future<DvProjectResult> convertDvProjectToDart(String root) async {
  final result = await lowerDvProject(root);
  if (result.errors.isNotEmpty) return result;
  for (final file in result.files) {
    final header = dvHeader(file.dvPath);
    final dart = file.dart.startsWith(header)
        ? file.dart.substring(header.length)
        : file.dart;
    File(file.dartPath).writeAsStringSync(dart);
    File(file.dvPath).deleteSync();
  }
  final maps = Directory(p.join(root, '.dart_tool', 'dartvel', 'dv'));
  if (maps.existsSync()) maps.deleteSync(recursive: true);
  return DvProjectResult(result.files, result.diagnostics, result.files.length);
}
