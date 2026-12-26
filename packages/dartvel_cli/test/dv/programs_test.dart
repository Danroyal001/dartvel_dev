// The .dv programs under test/dv/programs, lowered by the project build the
// CLI runs, then checked by the stock Dart tools: `dart analyze` must report
// nothing, and each program's output must match its .out file.
@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:dartvel_cli/src/dv/project.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final _programs = Directory(p.join('test', 'dv', 'programs'));

void main() {
  late Directory package;
  late DvProjectResult result;

  setUpAll(() async {
    package = Directory.systemTemp.createTempSync('dv_programs_');
    File(p.join(package.path, 'pubspec.yaml')).writeAsStringSync(
      'name: dv_programs\npublish_to: none\n'
      "environment:\n  sdk: '>=3.14.0 <4.0.0'\n",
    );
    for (final entity in _programs.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relative = p.relative(entity.path, from: _programs.path);
      File(p.join(package.path, relative))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(entity.readAsStringSync());
    }
    final get = await Process.run(Platform.resolvedExecutable, [
      'pub',
      'get',
      '--offline',
    ], workingDirectory: package.path);
    expect(get.exitCode, 0, reason: '${get.stdout}${get.stderr}');
    result = await buildDvProject(package.path);
  });

  tearDownAll(() => package.deleteSync(recursive: true));

  test('every program lowers with no .dv errors', () {
    expect(result.errors, isEmpty, reason: result.errors.join('\n'));
    expect(
      File(p.join(package.path, 'lib', 'people.dart')).existsSync(),
      isTrue,
    );
  });

  test('dart analyze reports no issues in the generated Dart', () async {
    final analyze = await Process.run(Platform.resolvedExecutable, [
      'analyze',
      '--fatal-infos',
      '.',
    ], workingDirectory: package.path);
    expect(analyze.exitCode, 0, reason: '${analyze.stdout}${analyze.stderr}');
    expect('${analyze.stdout}', contains('No issues found'));
  });

  for (final expected
      in _programs
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.out'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path))) {
    final name = p.basenameWithoutExtension(expected.path);
    test('$name prints what it should', () async {
      final run = await Process.run(Platform.resolvedExecutable, [
        'run',
        p.join('bin', '$name.dart'),
      ], workingDirectory: package.path);
      expect(run.exitCode, 0, reason: '${run.stderr}');
      expect('${run.stdout}', expected.readAsStringSync());
    });
  }

  test('a generated file carries the header and has a source map', () {
    final dart = File(p.join(package.path, 'bin', 'data_class.dart'))
        .readAsStringSync();
    expect(dart, startsWith('// Generated from data_class.dv by dartvel.'));
    expect(
      File(
        p.join(
          package.path,
          '.dart_tool',
          'dartvel',
          'dv',
          'bin',
          'data_class.dart.map',
        ),
      ).existsSync(),
      isTrue,
    );
  });
}
