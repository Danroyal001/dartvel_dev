import 'dart:io';

import 'package:dartvel_cli/src/dv/project.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_project_');
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
      "name: dv_project\nenvironment:\n  sdk: '>=3.14.0 <4.0.0'\n",
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  File file(String path) => File(p.join(root.path, path));
  void write(String path, String text) => file(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  test('a project with no .dv file is left exactly as it was', () async {
    write('lib/a.dart', 'int a = 1;\n');
    final result = await buildDvProject(root.path);
    expect(result.files, isEmpty);
    expect(file('lib/a.dart').readAsStringSync(), 'int a = 1;\n');
    expect(
      Directory(p.join(root.path, '.dart_tool', 'dartvel', 'dv')).existsSync(),
      isFalse,
    );
  });

  test('a hand-written .dart file beside a .dv file of the same name is an '
      'error, and is not overwritten', () async {
    write('lib/a.dart', 'int a = 1;\n');
    write('lib/a.dv', 'int a = 2\n');
    final result = await buildDvProject(root.path);
    expect(result.errors.single.code, 'dv_file_conflict');
    expect(file('lib/a.dart').readAsStringSync(), 'int a = 1;\n');
  });

  test('a generated file whose .dv file is gone is removed', () async {
    write('lib/a.dv', 'int a = 2\n');
    await buildDvProject(root.path);
    expect(file('lib/a.dart').existsSync(), isTrue);
    file('lib/a.dv').deleteSync();
    await buildDvProject(root.path);
    expect(file('lib/a.dart').existsSync(), isFalse);
  });

  test('an unchanged file is not rewritten', () async {
    write('lib/a.dv', 'int a = 2\n');
    await buildDvProject(root.path);
    final before = file('lib/a.dart').lastModifiedSync();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    final again = await buildDvProject(root.path);
    expect(file('lib/a.dart').lastModifiedSync(), before);
    expect(again.written, 0);
  });

  test('build output and hidden folders are skipped', () async {
    write('build/x.dv', 'int a = 2\n');
    write('.dart_tool/y.dv', 'int a = 2\n');
    final result = await buildDvProject(root.path);
    expect(result.files, isEmpty);
  });

  test(
    'toDart replaces every .dv file with its Dart and removes the maps',
    () async {
      write('lib/a.dv', 'int a = 2\n');
      final result = await convertDvProjectToDart(root.path);
      expect(result.errors, isEmpty);
      expect(file('lib/a.dv').existsSync(), isFalse);
      expect(file('lib/a.dart').readAsStringSync(), 'int a = 2;\n');
    },
  );
}
