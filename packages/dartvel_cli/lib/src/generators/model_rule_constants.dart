/// Reaching the constants `@DVModel.validate(rules: ..., messages: ...)`
/// names, from the generated data model.
///
/// The generated model copies a model's source rather than importing it, so a
/// rule list written out (`[DVRule.required]`) is carried over as it is, but
/// a constant the model file declares or imports (`rules: emailRules`) is not
/// in scope there. Each such constant is found in this package -- the model
/// file itself, or a library of this package it imports -- and the generated
/// file imports that library under a prefix of its own and names the
/// constant through it. One that cannot be found is refused by name, rather
/// than generated into code that does not compile.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

/// What the generated model imports for the rule constants its models name.
class DVRuleConstants {
  DVRuleConstants({required this.root, required this.packageName});

  /// The project root.
  final String root;

  /// The project's package name, for `package:` URIs into its lib/.
  final String packageName;

  /// The libraries to import, by URI, with the prefix each is imported under.
  final Map<String, String> imports = <String, String>{};

  static final RegExp _identifier = RegExp(r'^(?:([A-Za-z_]\w*)\.)?([A-Za-z_]\w*)$');
  static final RegExp _directive = RegExp(
    r'''^\s*import\s+['"]([^'"]+)['"](?:\s+as\s+(\w+))?[^;]*;''',
    multiLine: true,
  );

  /// The import lines, for the generated file's header.
  String get importLines => <String>[
        for (final MapEntry<String, String> entry in imports.entries)
          "import '${entry.key}' as ${entry.value};",
      ].join('\n');

  /// [expression] as the generated model can write it: a literal as it is,
  /// a constant through the prefix of the library declaring it.
  ///
  /// [modelFile] is the model's file and [source] its text, [field] the field
  /// the annotation stands over, for the refusal.
  String reach(String expression, {required File modelFile, required String source, required String field}) {
    final String written = expression.trim();
    final String bare = written.startsWith('const ') ? written.substring(6).trim() : written;
    final RegExpMatch? name = _identifier.firstMatch(bare);
    if (name == null) return written;
    final String? prefix = name.group(1);
    final String constant = name.group(2)!;
    final String where = p.relative(modelFile.path, from: root).replaceAll(r'\', '/');

    Never refuse(String why) => throw StateError(
          'Dartvel: $where, field `$field`: @DVModel.validate names `$bare`, '
          'which the generated data model cannot reach: $why. Declare the '
          'constant in this file or in a library of this package that it '
          'imports, or write the list out.',
        );

    String through(File library) {
      final String text = library.readAsStringSync();
      if (RegExp(r'''^\s*import\s+['"]package:flutter/''', multiLine: true).hasMatch(text)) {
        refuse('${p.relative(library.path, from: root).replaceAll(r'\', '/')} imports Flutter, '
            'and the server copy of the data models is compiled without it');
      }
      final String uri = 'package:$packageName/'
          '${p.relative(library.path, from: p.join(root, 'lib')).replaceAll(r'\', '/')}';
      final String as = imports.putIfAbsent(uri, () => 'dvrules${imports.length}');
      return '$as.$constant';
    }

    final List<RegExpMatch> directives = _directive.allMatches(source).toList();
    if (prefix != null) {
      final RegExpMatch? named = directives.where((RegExpMatch d) => d.group(2) == prefix).firstOrNull;
      if (named == null) refuse('no import is named `$prefix`');
      final File? library = _local(named.group(1)!, modelFile);
      if (library == null || !_declares(library.readAsStringSync(), constant)) {
        refuse('`$prefix` is not a library of this package that declares `$constant`');
      }
      return through(library);
    }
    if (_declares(source, constant)) return through(modelFile);
    for (final RegExpMatch directive in directives) {
      if (directive.group(2) != null) continue;
      final File? library = _local(directive.group(1)!, modelFile);
      if (library != null && _declares(library.readAsStringSync(), constant)) return through(library);
    }
    refuse('neither the file nor a library of this package it imports declares it');
  }

  /// [uri] as a file of this package, or null for a `dart:` library, another
  /// package, or a file that is not there.
  File? _local(String uri, File from) {
    final String path;
    if (uri.startsWith('package:$packageName/')) {
      path = p.join(root, 'lib', uri.substring('package:$packageName/'.length));
    } else if (!uri.contains(':')) {
      path = p.normalize(p.join(from.parent.path, uri));
    } else {
      return null;
    }
    final File file = File(path);
    return file.existsSync() ? file : null;
  }

  /// Whether [source] declares a top-level constant named [constant].
  static bool _declares(String source, String constant) => RegExp(
        '^(?:const|final)\\b[^;=]*\\b${RegExp.escape(constant)}\\s*=',
        multiLine: true,
      ).hasMatch(source);
}
