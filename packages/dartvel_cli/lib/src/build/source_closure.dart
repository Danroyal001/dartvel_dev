/// Which Dart files a compile can read: the import graph from its entry
/// points, among the files of the project and its path dependencies.
///
/// A compile's output depends on every library it reaches through
/// `import`, `export` and `part`, and on nothing else of the project's Dart:
/// Dart has no other way to read source at compile time. So a stage keyed
/// on the files its entry reaches, rather than on all of `lib/`, is still
/// never stale, and an edit to a file the stage never reads keeps it. That
/// is what lets a backend-only edit keep Flutter's web compile, which never
/// imports a backend function's source (the generator copies its body into
/// `.dart_tool`).
///
/// The directives are read by a scanner that stops at the first
/// declaration, which is where Dart requires directives to end. Every URI of
/// a conditional import (`if (dart.library.io) 'io.dart'`) is followed, so
/// the closure covers every platform's choice. Anything the scanner does not
/// fully understand returns null, and the caller keys on every file as it
/// did before: a wrong guess would be a stale build.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A package the closure follows into: its name, root and `lib/` directory.
typedef DVLocalPackage = ({String name, String root, String lib});

/// The files a compile from some entry points reads.
final class DVSourceClosure {
  const DVSourceClosure(this.files);

  /// Absolute paths, sorted, each a file that exists or a file a directive
  /// names that is missing (a missing file is part of the key too).
  final List<String> files;
}

/// The URIs of [source]'s `import`, `export` and `part` directives, every
/// configuration's included, or null when its directives cannot be read
/// with certainty.
List<String>? dvDirectiveUris(String source) => _DirectiveScanner(source).scan();

/// The Dart files reachable from [entries] (absolute paths) through
/// directives, following `package:` URIs into [packages] only. A `package:`
/// URI of any other package, and every `dart:` URI, is outside the closure:
/// a hosted package is pinned by the lockfile and the SDK by its version.
///
/// [virtual] gives the text of entries that are not on disk (yet), keyed by
/// absolute path. Null when any reached file's directives cannot be read.
DVSourceClosure? dvSourceClosure({
  required List<String> entries,
  required List<DVLocalPackage> packages,
  Map<String, String> virtual = const <String, String>{},
}) {
  final Map<String, DVLocalPackage> byName = <String, DVLocalPackage>{
    for (final DVLocalPackage package in packages) package.name: package,
  };
  final Set<String> seen = <String>{};
  final List<String> pending = <String>[for (final String entry in entries) p.normalize(p.absolute(entry))];
  while (pending.isNotEmpty) {
    final String path = pending.removeLast();
    if (!seen.add(path)) continue;
    final String? text;
    if (virtual.containsKey(path)) {
      text = virtual[path];
    } else {
      final File file = File(path);
      if (!file.existsSync()) continue; // recorded as missing by the key
      try {
        text = utf8.decode(file.readAsBytesSync(), allowMalformed: true);
      } on FileSystemException {
        return null;
      }
    }
    final List<String>? uris = dvDirectiveUris(text!);
    if (uris == null) return null;
    for (final String uri in uris) {
      final Uri parsed;
      try {
        parsed = Uri.parse(uri);
      } on FormatException {
        return null;
      }
      if (parsed.scheme == 'dart' || parsed.scheme == 'dart-ext') continue;
      if (parsed.scheme == 'package') {
        final List<String> segments = parsed.pathSegments;
        if (segments.length < 2) return null;
        final DVLocalPackage? package = byName[segments.first];
        if (package == null) continue; // hosted or SDK: pinned elsewhere
        pending.add(p.normalize(p.joinAll(<String>[package.lib, ...segments.skip(1)])));
        continue;
      }
      if (parsed.hasScheme && parsed.scheme != 'file') return null;
      final String target = parsed.scheme == 'file' ? parsed.toFilePath() : p.join(p.dirname(path), p.fromUri(parsed));
      pending.add(p.normalize(target));
    }
  }
  return DVSourceClosure(seen.toList()..sort());
}

/// The project at [projectRoot] and the packages it depends on by path,
/// as [dvSourceClosure] follows them, from its package configuration. Null
/// when the configuration cannot be read.
List<DVLocalPackage>? dvLocalPackages(String projectRoot, List<({String name, String root})> pathDependencies) {
  final File config = File(p.join(projectRoot, '.dart_tool', 'package_config.json'));
  final Map<String, String> packageUris = <String, String>{};
  String? ownName;
  if (!config.existsSync()) return null;
  {
    try {
      final Object? decoded = jsonDecode(config.readAsStringSync());
      final Object? listed = decoded is Map ? decoded['packages'] : null;
      if (listed is List) {
        for (final Object? package in listed) {
          if (package is! Map) continue;
          final Object? name = package['name'];
          final Object? rootUri = package['rootUri'];
          if (name is! String) continue;
          packageUris[name] = package['packageUri'] is String ? package['packageUri'] as String : 'lib/';
          if (rootUri is String) {
            final Uri uri = Uri.parse(rootUri);
            final String root = uri.isAbsolute
                ? (uri.scheme == 'file' ? uri.toFilePath() : '')
                : p.normalize(p.join(projectRoot, '.dart_tool', uri.toFilePath()));
            if (root.isNotEmpty && p.equals(p.normalize(root), p.normalize(projectRoot))) ownName = name;
          }
        }
      }
    } on FormatException {
      return null;
    }
  }
  // Without the project's own package, its `package:` imports cannot be
  // followed: not certain.
  if (ownName == null) return null;
  return <DVLocalPackage>[
    (name: ownName, root: projectRoot, lib: p.normalize(p.join(projectRoot, packageUris[ownName] ?? 'lib/'))),
    for (final ({String name, String root}) dependency in pathDependencies)
      (
        name: dependency.name,
        root: dependency.root,
        lib: p.normalize(p.join(dependency.root, packageUris[dependency.name] ?? 'lib/')),
      ),
  ];
}

/// Reads directives from the top of a Dart file until the first token that
/// is not part of one.
final class _DirectiveScanner {
  _DirectiveScanner(this.text);

  final String text;
  int at = 0;

  List<String>? scan() {
    final List<String> uris = <String>[];
    if (text.startsWith('﻿')) at = 1;
    if (text.startsWith('#!', at)) {
      final int end = text.indexOf('\n', at);
      at = end < 0 ? text.length : end + 1;
    }
    while (true) {
      if (!_skipTrivia()) return null;
      if (at >= text.length) return uris;
      if (text.codeUnitAt(at) == 0x40 /* @ */ ) {
        if (!_skipAnnotation()) return null;
        continue;
      }
      final String? word = _peekWord();
      switch (word) {
        case 'library':
          at += word!.length;
          if (!_skipToSemicolon(null)) return null;
        case 'import' || 'export':
          at += word!.length;
          if (!_skipTrivia()) return null;
          // `import augment 'x.dart'` and anything else unusual: not certain.
          final String? uri = _readString();
          if (uri == null) return null;
          uris.add(uri);
          if (!_skipToSemicolon(uris)) return null;
        case 'part':
          at += word!.length;
          if (!_skipTrivia()) return null;
          if (_peekWord() == 'of') {
            // `part of 'owner.dart';` or `part of name;`: the owner is the
            // file that names this one, already in the closure.
            if (!_skipToSemicolon(<String>[])) return null;
          } else {
            final String? uri = _readString();
            if (uri == null) return null;
            uris.add(uri);
            if (!_skipToSemicolon(null)) return null;
          }
        default:
          // The first declaration: directives are over. `augment` (a
          // library augmentation) is not one this scanner can be sure of.
          if (word == 'augment') return null;
          return uris;
      }
    }
  }

  /// Skips whitespace and comments; false on an unterminated comment.
  bool _skipTrivia() {
    while (at < text.length) {
      final int c = text.codeUnitAt(at);
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
        at++;
      } else if (text.startsWith('//', at)) {
        final int end = text.indexOf('\n', at);
        at = end < 0 ? text.length : end + 1;
      } else if (text.startsWith('/*', at)) {
        int depth = 0;
        while (at < text.length) {
          if (text.startsWith('/*', at)) {
            depth++;
            at += 2;
          } else if (text.startsWith('*/', at)) {
            depth--;
            at += 2;
            if (depth == 0) break;
          } else {
            at++;
          }
        }
        if (depth != 0) return false;
      } else {
        return true;
      }
    }
    return true;
  }

  static bool _isWordChar(int c) =>
      (c >= 0x61 && c <= 0x7A) || (c >= 0x41 && c <= 0x5A) || (c >= 0x30 && c <= 0x39) || c == 0x5F || c == 0x24;

  String? _peekWord() {
    int end = at;
    while (end < text.length && _isWordChar(text.codeUnitAt(end))) {
      end++;
    }
    return end == at ? null : text.substring(at, end);
  }

  /// `@name`, `@a.b`, optionally with arguments in balanced parentheses.
  bool _skipAnnotation() {
    at++; // @
    while (at < text.length) {
      final int c = text.codeUnitAt(at);
      if (_isWordChar(c) || c == 0x2E /* . */ ) {
        at++;
      } else {
        break;
      }
    }
    final int save = at;
    if (!_skipTrivia()) return false;
    if (at < text.length && text.codeUnitAt(at) == 0x3C /* < */ ) {
      // Type arguments (`@Native<Void Function()>(...)`): balanced angle
      // brackets, which hold types and never a string.
      int depth = 0;
      while (at < text.length) {
        final int c = text.codeUnitAt(at++);
        if (c == 0x3C) depth++;
        if (c == 0x3E) depth--;
        if (c == 0x27 || c == 0x22 || c == 0x3B) return false;
        if (depth == 0) break;
      }
      if (depth != 0 || !_skipTrivia()) return false;
    }
    if (at < text.length && text.codeUnitAt(at) == 0x28 /* ( */ ) return _skipParens();
    at = save;
    return true;
  }

  /// From an opening parenthesis to its match, over strings and comments.
  bool _skipParens() {
    int depth = 0;
    while (at < text.length) {
      if (!_skipTrivia()) return false;
      if (at >= text.length) return false;
      final int c = text.codeUnitAt(at);
      if (c == 0x27 ||
          c == 0x22 ||
          (c == 0x72 && at + 1 < text.length && (text.codeUnitAt(at + 1) == 0x27 || text.codeUnitAt(at + 1) == 0x22))) {
        if (_readString(allowInterpolation: true) == null) return false;
        continue;
      }
      at++;
      if (c == 0x28) depth++;
      if (c == 0x29) {
        depth--;
        if (depth == 0) return true;
      }
    }
    return false;
  }

  /// To the directive's `;`. Strings met outside parentheses are the URIs of
  /// its configurations (`if (...) 'uri'`), added to [uris] when given;
  /// parentheses (the conditions) are skipped whole.
  bool _skipToSemicolon(List<String>? uris) {
    while (true) {
      if (!_skipTrivia()) return false;
      if (at >= text.length) return false;
      final int c = text.codeUnitAt(at);
      if (c == 0x3B /* ; */ ) {
        at++;
        return true;
      }
      if (c == 0x28) {
        if (!_skipParens()) return false;
        continue;
      }
      if (c == 0x27 ||
          c == 0x22 ||
          (c == 0x72 && at + 1 < text.length && (text.codeUnitAt(at + 1) == 0x27 || text.codeUnitAt(at + 1) == 0x22))) {
        final String? value = _readString();
        if (value == null) return false;
        if (uris == null) return false; // a string where none belongs
        uris.add(value);
        continue;
      }
      if (_isWordChar(c) || c == 0x2C /* , */ || c == 0x2E || c == 0x3D /* = */ ) {
        at++;
        continue;
      }
      return false;
    }
  }

  /// One string literal, or adjacent ones, as their value. Null when it is
  /// not a plain literal (an interpolation, unless [allowInterpolation], or
  /// an unterminated string).
  String? _readString({bool allowInterpolation = false}) {
    final StringBuffer value = StringBuffer();
    bool any = false;
    while (true) {
      final int save = at;
      if (any && !_skipTrivia()) return null;
      if (at >= text.length) {
        at = save;
        break;
      }
      bool raw = false;
      if (text.codeUnitAt(at) == 0x72 /* r */ && at + 1 < text.length) {
        raw = true;
        at++;
      }
      final int quote = at < text.length ? text.codeUnitAt(at) : 0;
      if (quote != 0x27 && quote != 0x22) {
        at = save;
        break;
      }
      final String q = String.fromCharCode(quote);
      final String delimiter = text.startsWith('$q$q$q', at) ? '$q$q$q' : q;
      at += delimiter.length;
      final int start = at;
      while (true) {
        if (at >= text.length) return null;
        if (!raw && text.codeUnitAt(at) == 0x5C /* \ */ ) {
          if (!allowInterpolation) return null; // escapes in a URI: not certain
          at += 2;
          continue;
        }
        if (!raw && text.codeUnitAt(at) == 0x24 /* $ */ && !allowInterpolation) return null;
        if (delimiter.length == 1 && (text.codeUnitAt(at) == 0x0A)) return null;
        if (text.startsWith(delimiter, at)) break;
        at++;
      }
      value.write(text.substring(start, at));
      at += delimiter.length;
      any = true;
    }
    return any ? value.toString() : null;
  }
}
