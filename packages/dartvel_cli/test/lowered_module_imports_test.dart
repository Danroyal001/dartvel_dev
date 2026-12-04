// A backend function keeps its file's imports, minus any that reach Flutter.
// A mounted module is a Flutter package -- it has pages -- but its server
// half (generated server models, access checks, rules) has no Flutter in it.
// Judged as a whole package, every import of a module's server library was
// dropped from the lowered function, and the backend failed to compile with
// "Method not found" for names the source file plainly imported.
import 'dart:io';

import 'package:dartvel_cli/src/generators/job_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

late Directory app;

void write(String path, String contents) => File(p.join(app.path, path))
  ..createSync(recursive: true)
  ..writeAsStringSync(contents);

String? reached(String uri) => JobGenerator.flutterReachedThrough(
      uri,
      from: p.join(app.path, 'lib', 'backend', 'functions', 'f.dart'),
      root: app.path,
      pkgName: 'shop',
    );

void main() {
  setUp(() {
    app = Directory.systemTemp.createTempSync('dartvel_lowered_imports_');
    write('.dart_tool/package_config.json', '''
{"configVersion": 2, "packages": [
  {"name": "shop", "rootUri": "../", "packageUri": "lib/"},
  {"name": "shop_core", "rootUri": "../modules/core/", "packageUri": "lib/"},
  {"name": "fancy_ui", "rootUri": "../vendor/fancy_ui/", "packageUri": "lib/"}
]}''');
    write('modules/core/pubspec.yaml', 'name: shop_core\ndependencies:\n  flutter:\n    sdk: flutter\ndartvel:\n  module:\n    id: core\n');
    write('modules/core/lib/server.dart', "import 'package:dartvel_core/dartvel.dart';\nimport 'rules.dart';\nimport 'dartvel_client/dartvel_server.dart';\n");
    write('modules/core/lib/rules.dart', 'int add(int a, int b) => a + b;\n');
    write('modules/core/lib/ui.dart', "import 'package:flutter/widgets.dart';\n");
    write('modules/core/lib/mixed.dart', "import 'rules.dart';\nimport 'ui.dart';\n");
    write('vendor/fancy_ui/pubspec.yaml', 'name: fancy_ui\ndependencies:\n  flutter:\n    sdk: flutter\n');
    write('vendor/fancy_ui/lib/plain.dart', 'int one() => 1;\n');
  });
  tearDown(() => app.deleteSync(recursive: true));

  test('a mounted module\'s server library is kept', () {
    expect(reached('package:shop_core/server.dart'), isNull);
    expect(reached('package:shop_core/rules.dart'), isNull);
  });

  test('a module library that reaches Flutter, directly or through another, is still left out', () {
    expect(reached('package:shop_core/ui.dart'), isNotNull);
    expect(reached('package:shop_core/mixed.dart'), isNotNull);
  });

  test('a Flutter package that is not a Dartvel project is still judged whole', () {
    expect(reached('package:fancy_ui/plain.dart'), isNotNull);
  });
}
