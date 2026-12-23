// Commands moved onto @DVCommand print exactly what the hand-written ones
// printed.
//
// test/fixtures/cli_baseline/ holds the output of the CLI binary built from
// the commit before each move (204bacab5 for doctor, explain, spec and
// flags; c43777c37 for mcp, migrate-code and routes), captured with that
// binary rather than written by hand. Each case here runs the same command
// line against today's CLI and compares bytes.
// Output that depends on the machine (doctor's tool versions and the whole
// of `flutter doctor -v`) is not captured; the lines that come from Dartvel
// itself are.
@Timeout(Duration(minutes: 10))
library;

import 'dart:io';
import 'dart:isolate';

import 'package:dartvel_cli/dartvel_client/commands.g.dart' show dartvelCommands;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

late String cliRoot;

/// Today's CLI, compiled once for the whole file: a `dart run` per case
/// recompiles it every time.
late String cliKernel;
late Directory empty;

Future<ProcessResult> dartvel(List<String> args) => Process.run(
      Platform.resolvedExecutable,
      <String>[cliKernel, ...args],
      workingDirectory: empty.path,
    );

String baseline(String name) => File(p.join(cliRoot, 'test', 'fixtures', 'cli_baseline', name)).readAsStringSync();

void main() {
  setUpAll(() async {
    final Uri library = (await Isolate.resolvePackageUri(Uri.parse('package:dartvel_cli/dartvel_impl.dart')))!;
    cliRoot = p.dirname(p.dirname(library.toFilePath()));
    final Directory kernelDir = Directory.systemTemp.createTempSync('dv_cli_kernel_');
    addTearDown(() => kernelDir.deleteSync(recursive: true));
    cliKernel = p.join(kernelDir.path, 'dartvel.dill');
    final ProcessResult compiled = await Process.run(
      Platform.resolvedExecutable,
      <String>['compile', 'kernel', p.join(cliRoot, 'bin', 'dartvel.dart'), '-o', cliKernel],
      workingDirectory: cliRoot,
    );
    if (compiled.exitCode != 0) fail('could not compile the CLI:\n${compiled.stdout}${compiled.stderr}');
    empty = Directory.systemTemp.createTempSync('dv_moved_');
  });

  tearDownAll(() => empty.deleteSync(recursive: true));

  test('the moved commands come from the generated table', () {
    final Set<String> names = <String>{for (final command in dartvelCommands) command.name};
    expect(names, containsAll(<String>['version', 'doctor', 'explain', 'spec status', 'flags list', 'flags prune', 'mcp', 'migrate-code', 'routes']));
  });

  // Each line: fixture file, then the arguments.
  const Map<String, List<String>> cases = <String, List<String>>{
    'help_doctor.txt': <String>['help', 'doctor'],
    'doctor_target_visionos.txt': <String>['doctor', '--target', 'visionos'],
    'doctor_modules.txt': <String>['doctor', '--modules'],
    'doctor_target_bogus.txt': <String>['doctor', '--target', 'bogus'],
    'help_explain.txt': <String>['help', 'explain'],
    'explain.txt': <String>['explain'],
    'explain_code.txt': <String>['explain', 'DV-WINDOW-004'],
    'explain_two.txt': <String>['explain', 'DV-WINDOW', 'ignored'],
    'help_spec.txt': <String>['help', 'spec'],
    'help_spec_status.txt': <String>['help', 'spec', 'status'],
    'spec.txt': <String>['spec'],
    'spec_status_missing.txt': <String>['spec', 'status'],
    'help_flags.txt': <String>['help', 'flags'],
    'help_flags_list.txt': <String>['help', 'flags', 'list'],
    'help_flags_prune.txt': <String>['help', 'flags', 'prune'],
    'flags_list_no_project.txt': <String>['flags', 'list'],
    // Moved in phase 5; captured from the CLI built at c43777c37.
    'help_mcp.txt': <String>['help', 'mcp'],
    'help_migrate_code.txt': <String>['help', 'migrate-code'],
    'migrate_code_no_project.txt': <String>['migrate-code'],
    'help_routes.txt': <String>['help', 'routes'],
  };

  for (final MapEntry<String, List<String>> entry in cases.entries) {
    test('dartvel ${entry.value.join(' ')} prints what it printed before the move', () async {
      final ProcessResult result = await dartvel(entry.value);
      // The directory it ran in is a fresh temporary one each time.
      expect(
        'exit ${result.exitCode}\n--- stdout\n${result.stdout}--- stderr\n${(result.stderr as String).replaceAll('Running build hooks...', '')}'
            .replaceAll(empty.path, '<cwd>'),
        baseline(entry.key),
      );
    });
  }
}
