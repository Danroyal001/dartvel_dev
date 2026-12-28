// Change detection: a compile is keyed on the Dart files its entry reaches,
// so an edit to a file it never reads keeps it.
//
// A backend function's source is copied into .dart_tool by the generator and
// never imported by the web app, yet editing one recompiled the web app (five
// minutes of dart2js and dart2wasm on dartvel.dev) because the web key held
// every file under lib/. A page edit recompiled the backend the same way.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/build_cache.dart';
import 'package:dartvel_cli/src/build/server_compile.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;

  void write(String relative, String content) => File(p.join(root.path, relative))
    ..createSync(recursive: true)
    ..writeAsStringSync(content);

  String webKey({List<String> arguments = const <String>['build', 'web', '--release']}) => dvWebBuildKey(
        projectRoot: root.path,
        flutterArguments: arguments,
        platform: 'web-server',
        profile: 'release',
        dartvelVersion: 'test',
        flutterVersion: 'test',
      );

  String serverKey() => dvServerCompileKey(
      root: root.path, defines: const <String, String>{}, units: true, dartVersion: 'Dart 3.14.2');

  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_closure_keys_');
    addTearDown(() => root.deleteSync(recursive: true));
    write('pubspec.yaml', 'name: app\n');
    write('pubspec.lock', 'packages: {}\n');
    write(
        '.dart_tool/package_config.json',
        jsonEncode(<String, Object?>{
          'configVersion': 2,
          'packages': <Object?>[
            <String, Object?>{'name': 'app', 'rootUri': '../', 'packageUri': 'lib/'},
          ],
        }));
    write('lib/main.dart', "import 'dartvel_client/dartvel_client.dart';\nvoid main() {}\n");
    write('lib/dartvel_client/dartvel_client.dart', "export 'routes.g.dart';\nexport 'models.g.dart';\n");
    write('lib/dartvel_client/routes.g.dart', "import '../pages/index.dart';\n");
    write('lib/dartvel_client/models.g.dart', "import '../models/note.dart';\n");
    write('lib/dartvel_client/models_server.g.dart', "import '../models/note.dart';\n");
    write('lib/pages/index.dart', "const String title = 'Welcome';\n");
    write('lib/models/note.dart', 'class Note {}\n');
    write('lib/backend/functions/contact.dart', "String contact() => 'Thank you';\n");
    write('.dart_tool/dartvel_backend_routes.g.dart',
        "import 'package:app/dartvel_client/models_server.g.dart';\nimport 'dartvel_backend_fn0.g.dart';\n");
    write('.dart_tool/dartvel_backend_fn0.g.dart', "String dvBackendFn0() => 'Thank you';\n");
  });

  group('the web compile', () {
    test('keeps its key when only a backend function the app never imports changes', () {
      final String before = webKey();
      write('lib/backend/functions/contact.dart', "String contact() => 'Thanks';\n");
      write('.dart_tool/dartvel_backend_fn0.g.dart', "String dvBackendFn0() => 'Thanks';\n");
      expect(webKey(), before);
    });

    test('keeps its key for a new Dart file nothing imports', () {
      final String before = webKey();
      write('lib/scratch.dart', 'int x = 1;\n');
      expect(webKey(), before);
    });

    test('changes for a page, a model or the barrel it reaches', () {
      for (final String file in <String>[
        'lib/pages/index.dart',
        'lib/models/note.dart',
        'lib/dartvel_client/dartvel_client.dart',
      ]) {
        final String before = webKey();
        write(file, '${File(p.join(root.path, file)).readAsStringSync()}// edited\n');
        expect(webKey(), isNot(before), reason: file);
      }
    });

    test('changes when a reached file starts importing one it did not', () {
      write('lib/extra.dart', 'int extra = 1;\n');
      final String before = webKey();
      write('lib/pages/index.dart', "import '../extra.dart';\nconst String title = 'Welcome';\n");
      final String importing = webKey();
      expect(importing, isNot(before));
      write('lib/extra.dart', 'int extra = 2;\n');
      expect(webKey(), isNot(importing));
    });

    test('changes for any file of lib/ that is not Dart (l10n, data read as assets)', () {
      final String before = webKey();
      write('lib/l10n/app_en.arb', '{"hello":"Hello"}');
      expect(webKey(), isNot(before));
    });

    test('compiles from --target when the build names one', () {
      write('lib/main_other.dart', "import 'backend/functions/contact.dart';\nvoid main() {}\n");
      final List<String> other = <String>['build', 'web', '--release', '--target', 'lib/main_other.dart'];
      final String before = webKey(arguments: other);
      write('lib/backend/functions/contact.dart', "String contact() => 'Thanks';\n");
      expect(webKey(arguments: other), isNot(before));
    });

    test('reads a --dart-define-from-file file', () {
      write('defines.json', '{"A":"1"}');
      final List<String> arguments = <String>['build', 'web', '--dart-define-from-file=defines.json'];
      final String before = webKey(arguments: arguments);
      write('defines.json', '{"A":"2"}');
      expect(webKey(arguments: arguments), isNot(before));
    });

    test('a file whose directives cannot be read keys on every file of lib/, as before', () {
      write('lib/pages/index.dart', r"import '${odd}.dart';");
      final String before = webKey();
      write('lib/backend/functions/contact.dart', "String contact() => 'Thanks';\n");
      expect(webKey(), isNot(before));
    });

    test('without a package configuration, every file of lib/ counts', () {
      File(p.join(root.path, '.dart_tool', 'package_config.json')).deleteSync();
      final String before = webKey();
      write('lib/backend/functions/contact.dart', "String contact() => 'Thanks';\n");
      expect(webKey(), isNot(before));
    });
  });

  group('the backend compile', () {
    test('keeps its key when only a page the backend never imports changes', () {
      final String before = serverKey();
      write('lib/pages/index.dart', "const String title = 'Hello';\n");
      expect(serverKey(), before);
    });

    test('changes for a generated backend function or a model the backend reaches', () {
      String before = serverKey();
      write('.dart_tool/dartvel_backend_fn0.g.dart', "String dvBackendFn0() => 'Thanks';\n");
      expect(serverKey(), isNot(before));
      before = serverKey();
      write('lib/models/note.dart', 'class Note { int rank = 0; }\n');
      expect(serverKey(), isNot(before));
    });
  });
}
