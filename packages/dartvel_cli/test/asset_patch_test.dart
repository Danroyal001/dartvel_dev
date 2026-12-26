// An asset-only edit keeps Flutter's compile: the last build's output is
// restored and the changed asset files are written over their copies, which
// Flutter makes byte for byte (build/web/assets/<asset path>).
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dartvel_cli/src/build/asset_patch.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late Directory output;
  void write(String relative, String content) => File(p.join(root.path, relative))
    ..createSync(recursive: true)
    ..writeAsStringSync(content);
  String sha(String content) => sha256.convert(content.codeUnits).toString();

  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_asset_patch_');
    addTearDown(() => root.deleteSync(recursive: true));
    write('pubspec.yaml', '''
name: app
flutter:
  assets:
    - assets/
    - path: data/prices.json
  fonts:
    - family: Brand
      fonts:
        - asset: fonts/brand.ttf
''');
    write('assets/hello.txt', 'hello v1');
    write('data/prices.json', '{"a":1}');
    write('fonts/brand.ttf', 'font v1');
    output = Directory(p.join(root.path, 'build', 'web'));
    write('build/web/main.dart.js', 'compiled');
    write('build/web/assets/assets/hello.txt', 'hello v1');
    write('build/web/assets/data/prices.json', '{"a":1}');
    write('build/web/assets/fonts/brand.ttf', 'font v1');
  });

  Map<String, String> before() => <String, String>{
        'assets/hello.txt': sha('hello v1'),
        'data/prices.json': sha('{"a":1}'),
        'fonts/brand.ttf': sha('font v1'),
        'lib/main.dart': sha('void main() {}'),
      };

  test('writes each changed asset over its copy and nothing else', () {
    write('assets/hello.txt', 'hello v2');
    write('data/prices.json', '{"a":2}');
    expect(
        dvPatchChangedAssets(
            projectRoot: root.path,
            output: output,
            changed: const <String>['assets/hello.txt', 'data/prices.json'],
            previous: before()),
        isTrue);
    expect(File(p.join(output.path, 'assets', 'assets', 'hello.txt')).readAsStringSync(), 'hello v2');
    expect(File(p.join(output.path, 'assets', 'data', 'prices.json')).readAsStringSync(), '{"a":2}');
    expect(File(p.join(output.path, 'main.dart.js')).readAsStringSync(), 'compiled');
  });

  for (final (String why, List<String> changed) in <(String, List<String>)>[
    ('Dart changed too', <String>['assets/hello.txt', 'lib/main.dart']),
    ('a font (Flutter may subset it)', <String>['fonts/brand.ttf']),
    ('an asset was added', <String>['assets/new.txt (added)']),
    ('an asset was removed', <String>['assets/hello.txt (removed)']),
    ('the pubspec changed', <String>['pubspec.yaml']),
    ('nothing changed', <String>[]),
  ]) {
    test('refuses when $why, and touches nothing', () {
      write('assets/hello.txt', 'hello v2');
      expect(
          dvPatchChangedAssets(projectRoot: root.path, output: output, changed: changed, previous: before()), isFalse);
      expect(File(p.join(output.path, 'assets', 'assets', 'hello.txt')).readAsStringSync(), 'hello v1');
    });
  }

  test('refuses when the copy in the output is not the old file byte for byte', () {
    write('build/web/assets/assets/hello.txt', 'transformed by the build');
    write('assets/hello.txt', 'hello v2');
    expect(
        dvPatchChangedAssets(
            projectRoot: root.path, output: output, changed: const <String>['assets/hello.txt'], previous: before()),
        isFalse);
  });

  test('refuses when the pubspec declares asset transformers', () {
    write('pubspec.yaml', '''
name: app
flutter:
  assets:
    - path: assets/
      transformers:
        - package: vector_graphics_compiler
''');
    write('assets/hello.txt', 'hello v2');
    expect(
        dvPatchChangedAssets(
            projectRoot: root.path, output: output, changed: const <String>['assets/hello.txt'], previous: before()),
        isFalse);
  });

  test('refuses a file outside every declared asset path', () {
    write('notes/readme.txt', 'x');
    expect(
        dvPatchChangedAssets(
            projectRoot: root.path,
            output: output,
            changed: const <String>['notes/readme.txt'],
            previous: <String, String>{'notes/readme.txt': sha('x')}),
        isFalse);
  });
}
