// How `dartvel build` starts the generator.
//
// `dart run dartvel_cli:dartvel routes` spent seven of its fourteen seconds
// before generating anything: pub checked the resolution and ran the build
// hooks, which the `dart run` that started the build had just done. When the
// build is itself that CLI's snapshot, generation runs the same snapshot; any
// other way the build was started keeps `dart run`, which picks the project's
// own dartvel_cli.
import 'dart:io';

import 'package:dartvel_cli/src/build/generation_command.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory project;
  setUp(() => project = Directory.systemTemp.createTempSync('generation_command'));
  tearDown(() => project.deleteSync(recursive: true));

  const List<String> routes = <String>['routes', '--render', 'gui'];

  test("the project's own snapshot, started by dart run, generates without dart run", () {
    final File snapshot = File(p.join(project.path, '.dart_tool', 'pub', 'bin', 'dartvel_cli', 'dartvel.dart-3.13.4.snapshot'))
      ..createSync(recursive: true);
    final (String executable, List<String> arguments) =
        dvGenerationCommand(projectRoot: project.path, script: snapshot.uri, arguments: routes);
    expect(executable, 'dart');
    expect(arguments, <String>[snapshot.path, ...routes]);
  });

  test('anything else keeps dart run, which finds the project\'s own dartvel_cli', () {
    final File elsewhere = File(p.join(project.path, 'other', '.dart_tool', 'pub', 'bin', 'dartvel_cli', 'dartvel.dart-3.13.4.snapshot'))
      ..createSync(recursive: true);
    final File source = File(p.join(project.path, 'bin', 'dartvel.dart'))..createSync(recursive: true);
    final File installed = File(p.join(project.path, 'dartvel'))..createSync();
    final File otherTool = File(p.join(project.path, '.dart_tool', 'pub', 'bin', 'other_cli', 'tool.dart-3.13.4.snapshot'))
      ..createSync(recursive: true);
    for (final Uri script in <Uri>[
      elsewhere.uri, // another project's dartvel_cli
      source.uri, // run from its sources
      installed.uri, // an installed dartvel, which may not be this project's version
      otherTool.uri,
      File(p.join(project.path, '.dart_tool', 'pub', 'bin', 'dartvel_cli', 'gone.snapshot')).uri,
    ]) {
      final (String executable, List<String> arguments) =
          dvGenerationCommand(projectRoot: project.path, script: script, arguments: routes);
      expect(executable, 'dart', reason: '$script');
      expect(arguments, <String>['run', 'dartvel_cli:dartvel', ...routes], reason: '$script');
    }
  });
}
