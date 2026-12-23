// An application's own @DVCommand functions, run as `dartvel <name>` inside
// the application's runtime.
//
// A command in an application is the one-off script that used to live in
// tool/: it wants the database, the modules and the policies the server
// has, without bootstrapping them by hand. So the generated server entry
// takes `--dartvel-command <name> ...`: it makes the same start a worker
// makes (stores from DATABASE_URL, cache, modules, jobs, policies), runs the
// @DVBoot steps for the command entry and no others, runs the command and
// exits with its status -- serving nothing. `dartvel <name>` in the project
// runs that.
//
// This generates a real backend project (no Flutter, so it is cheap) with a
// backend function, two boot steps and a command, and runs the server entry
// and the CLI as processes, asserting on what the command saw and printed.
@Timeout(Duration(minutes: 15))
library;

import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory project;
  late String cliPackage;
  late String cliKernel;

  setUpAll(() async {
    final Uri cli = (await Isolate.resolvePackageUri(
      Uri.parse('package:dartvel_cli/src/generators/routes_generator.dart'),
    ))!;
    final String packages = p.dirname(p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))));
    cliPackage = p.join(packages, 'dartvel_cli');

    project = Directory.systemTemp.createTempSync('dv_app_commands_');
    void write(String relative, String content) {
      final File file = File(p.join(project.path, relative));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    final String deps = '''
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
''';
    write('pubspec.yaml', '''
name: app_commands
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
$deps''');
    write('pubspec_overrides.yaml', 'dependency_overrides:\n$deps');
    write('lib/backend/functions/ping.get.dart', '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _ping() async => 'pong';
''');
    write('lib/boot.dart', r'''
import 'package:dartvel_core/dartvel.dart';

@DVBoot(entries: <DVEntryKind>{.command})
void _commandBoot(DVBoot boot) {
  print('boot command ${(boot.entry as DVCommandEntry).name}');
}

@DVBoot(entries: <DVEntryKind>{.server})
void _serverBoot(DVBoot boot) {
  print('boot server');
}
''');
    write('lib/commands/reindex.dart', r'''
import 'package:dartvel_core/dartvel.dart';

@DVCommand(description: 'Reindex one tenant')
Future<int> _reindex(String tenant, {bool dryRun = false}) async {
  print('reindex $tenant dryRun=$dryRun database=${const DVDatabase().configuredAdapter != null}');
  return dryRun ? 3 : 0;
}
''');

    final ProcessResult generated = await Process.run(
      Platform.resolvedExecutable,
      <String>[
        '--packages=${p.join(cliPackage, '.dart_tool', 'package_config.json')}',
        p.join(cliPackage, 'bin', 'routes.dart'),
      ],
      workingDirectory: project.path,
    );
    if (generated.exitCode != 0) {
      fail('dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
    }
    final ProcessResult resolved = await Process.run(
      Platform.resolvedExecutable,
      <String>['pub', 'get'],
      workingDirectory: project.path,
    );
    if (resolved.exitCode != 0) fail('dart pub get failed:\n${resolved.stderr}');

    final Directory kernelDir = Directory.systemTemp.createTempSync('dv_cli_kernel_');
    addTearDown(() => kernelDir.deleteSync(recursive: true));
    cliKernel = p.join(kernelDir.path, 'dartvel.dill');
    final ProcessResult compiled = await Process.run(
      Platform.resolvedExecutable,
      <String>['compile', 'kernel', p.join(cliPackage, 'bin', 'dartvel.dart'), '-o', cliKernel],
      workingDirectory: cliPackage,
    );
    if (compiled.exitCode != 0) fail('could not compile the CLI:\n${compiled.stdout}${compiled.stderr}');
  });

  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  Map<String, String> environment() => <String, String>{
        for (final String key in <String>['PATH', 'HOME', 'PUB_CACHE', 'TMPDIR'])
          if (Platform.environment[key] != null) key: Platform.environment[key]!,
        'DATABASE_URL': 'sqlite://${p.join(project.path, 'data.db')}',
      };

  String withoutHooks(Object? text) => '$text'.replaceAll('Running build hooks...', '');

  test('an application with backend functions and a command gets both', () {
    expect(File(p.join(project.path, '.dart_tool', 'dartvel_server.dart')).existsSync(), isTrue);
    expect(File(p.join(project.path, 'lib', 'dartvel_client', 'commands.g.dart')).existsSync(), isTrue);
  });

  test('the server entry runs a command in the runtime, after the command entry\'s boot steps only', () async {
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', '.dart_tool/dartvel_server.dart', '--dartvel-command', 'reindex', 'acme', '--dry-run'],
      workingDirectory: project.path,
      environment: environment(),
      includeParentEnvironment: false,
    );
    expect(withoutHooks(result.stderr), '');
    expect(result.stdout, 'boot command reindex\nreindex acme dryRun=true database=true\n');
    expect(result.exitCode, 3);
  });

  test('dartvel <name> in the project runs the application\'s command', () async {
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>[cliKernel, 'reindex', 'acme'],
      workingDirectory: project.path,
      environment: environment(),
      includeParentEnvironment: false,
    );
    expect(result.stdout, endsWith('boot command reindex\nreindex acme dryRun=false database=true\n'));
    expect(result.exitCode, 0);
  });

  test('a usage error is the command\'s, exit 64, with nothing booted', () async {
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>[cliKernel, 'reindex'],
      workingDirectory: project.path,
      environment: environment(),
      includeParentEnvironment: false,
    );
    expect(result.exitCode, 64);
    expect(result.stderr, contains('Missing argument <tenant>.'));
    expect(result.stdout, isNot(contains('boot')));
  });

  test('a name neither the CLI nor the application has is still the CLI\'s usage error', () async {
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>[cliKernel, 'nosuch'],
      workingDirectory: project.path,
      environment: environment(),
      includeParentEnvironment: false,
    );
    expect(result.exitCode, 64);
    expect(result.stderr, contains('Could not find a command named "nosuch".'));
  });
}
