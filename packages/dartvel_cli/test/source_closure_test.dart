import 'dart:io';

import 'package:dartvel_cli/src/build/source_closure.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The closure decides which edits keep a compile, so a file it misses is a
/// stale build. Every directive form Dart allows is followed, and anything
/// the scanner is unsure of gives up (null) rather than guessing.
void main() {
  group('directive URIs', () {
    test('imports, exports and parts, with prefixes, combinators and deferred', () {
      expect(
        dvDirectiveUris('''
// leading comment
/* block /* nested */ comment */
library app;
import 'a.dart';
import "b.dart" as b show X, Y hide Z;
import 'c.dart' deferred as c;
export 'd.dart' show D;
part 'e.dart';
part of 'other.dart';
class A {}
import 'never.dart';
'''),
        <String>['a.dart', 'b.dart', 'c.dart', 'd.dart', 'e.dart'],
      );
    });

    test('every URI of a conditional import, not only the first', () {
      expect(
        dvDirectiveUris("import 'stub.dart' if (dart.library.io) 'io.dart' if (dart.library.js_interop) 'web.dart';\n"
            "export 'x.dart' if (dart.library.io == 'true') 'y.dart';\n"),
        <String>['stub.dart', 'io.dart', 'web.dart', 'x.dart', 'y.dart'],
      );
    });

    test('annotations, a script line, a BOM and raw strings', () {
      expect(
        dvDirectiveUris("﻿#!/usr/bin/env dart\n@TestOn('vm')\n@Deprecated('x (y)')\nlibrary;\nimport r'a.dart';\n"),
        <String>['a.dart'],
      );
    });

    test('an annotation with type arguments before the first declaration', () {
      expect(dvDirectiveUris("import 'dart:ffi';\n@Native<Void Function(Pointer<Int8>)>(symbol: 'f')\nexternal void f();\n"),
          <String>['dart:ffi']);
    });

    test('stops at the first declaration, whatever follows', () {
      expect(dvDirectiveUris("import 'a.dart';\nvoid main() { print('import \"b.dart\";'); }\n"), <String>['a.dart']);
      expect(dvDirectiveUris(''), isEmpty);
    });

    test('gives up on what it cannot be sure of', () {
      expect(dvDirectiveUris(r"import '$x.dart';"), isNull);
      expect(dvDirectiveUris("import 'a.dart'"), isNull); // no semicolon
      expect(dvDirectiveUris("/* unterminated\nimport 'a.dart';"), isNull);
      expect(dvDirectiveUris("import augment 'a.dart';"), isNull);
      expect(dvDirectiveUris("augment library 'a.dart';"), isNull);
    });
  });

  group('the closure', () {
    late Directory root;
    void write(String relative, String content) => File(p.join(root.path, relative))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
    List<String> names(DVSourceClosure closure) =>
        <String>[for (final String file in closure.files) p.relative(file, from: root.path)];

    setUp(() {
      root = Directory.systemTemp.createTempSync('dv_closure_');
      addTearDown(() => root.deleteSync(recursive: true));
    });

    List<DVLocalPackage> packages() => <DVLocalPackage>[
          (name: 'app', root: root.path, lib: p.join(root.path, 'lib')),
          (name: 'local', root: p.join(root.path, 'local'), lib: p.join(root.path, 'local', 'lib')),
        ];

    test('follows relative, package: and part URIs into the project and path packages only', () {
      write('lib/main.dart', "import 'package:flutter/widgets.dart';\nimport 'dart:io';\n"
          "import 'pages/home.dart';\nimport 'package:local/local.dart';\n");
      write('lib/pages/home.dart', "import '../shared.dart' if (dart.library.io) 'package:app/io.dart';\npart 'home.g.dart';\n");
      write('lib/pages/home.g.dart', "part of 'home.dart';\n");
      write('lib/shared.dart', 'int shared = 1;\n');
      write('lib/io.dart', 'int io = 1;\n');
      write('lib/backend/functions/contact.dart', 'int unreached = 1;\n');
      write('local/lib/local.dart', "export 'src/inner.dart';\n");
      write('local/lib/src/inner.dart', 'int inner = 1;\n');
      final DVSourceClosure closure =
          dvSourceClosure(entries: <String>[p.join(root.path, 'lib', 'main.dart')], packages: packages())!;
      expect(names(closure), <String>[
        'lib/io.dart',
        'lib/main.dart',
        'lib/pages/home.dart',
        'lib/pages/home.g.dart',
        'lib/shared.dart',
        'local/lib/local.dart',
        'local/lib/src/inner.dart',
      ]);
    });

    test('a missing file a directive names is kept, so creating it changes the key', () {
      write('lib/main.dart', "import 'later.dart';\n");
      final DVSourceClosure closure =
          dvSourceClosure(entries: <String>[p.join(root.path, 'lib', 'main.dart')], packages: packages())!;
      expect(names(closure), <String>['lib/later.dart', 'lib/main.dart']);
    });

    test('an entry given as text, not yet on disk', () {
      write('.dart_tool/routes.g.dart', "import 'package:app/models.dart';\n");
      write('lib/models.dart', 'int m = 1;\n');
      final String entry = p.join(root.path, '.dart_tool', 'entry.dart');
      final DVSourceClosure closure = dvSourceClosure(
          entries: <String>[entry],
          packages: packages(),
          virtual: <String, String>{entry: "import 'routes.g.dart';\n"})!;
      expect(names(closure), <String>['.dart_tool/entry.dart', '.dart_tool/routes.g.dart', 'lib/models.dart']);
    });

    test('one unreadable file anywhere makes the whole closure unknown', () {
      write('lib/main.dart', "import 'odd.dart';\n");
      write('lib/odd.dart', r"import '${x}.dart';");
      expect(dvSourceClosure(entries: <String>[p.join(root.path, 'lib', 'main.dart')], packages: packages()), isNull);
    });
  });
}
