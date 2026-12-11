// A generated backend whose database is down still starts.
//
// The signing keys of signed links (verification, reset, one-time) are kept in
// the application's database when DARTVEL_SIGNING_KEYS is not set, and the
// generated server loaded them before serving. A database that was down, or
// refused the table, aborted the whole start from inside that load, so a
// backend that used to start and report the failure on the routes that need
// the database stopped before it served anything -- including the routes that
// never touch it.
//
// This generates a real backend and starts it over a database whose every
// call fails with an error that quotes what it was given. The silent failures:
//
//  * a process that does not start, or that starts with signing keys it made
//    up for itself because the real ones could not be read;
//  * a signed link made anyway, with no key behind it;
//  * the database's error, which can carry what it was writing, in the log;
//  * keys in the environment ignored because the database was tried first.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String secret = 'CARD-4111111111111111';

const String _probe = r'''
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

const String secret = 'CARD-4111111111111111';

/// A database that is down, and says so with the values it was given.
class Broken implements DVDatabaseAdapter {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('database down while writing $secret');
}

Future<void> main() async {
  final String mode = Platform.environment['PROBE_DB'] ?? 'memory';
  const DVDatabase().configure(
    mode == 'broken' ? Broken() : MemoryDVDatabaseAdapter(),
  );
  final dynamic handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  final Map<String, Object?> out = <String, Object?>{'started': true};
  try {
    out['installed'] = DVSignedRoutes.isInstalled;
    try {
      out['link'] = DVSignedRoutes.current.sign(
        '/download?file=1',
        expires: const Duration(minutes: 5),
      );
    } on Object catch (error) {
      out['refusal'] = '$error';
    }
  } finally {
    await handle.stop();
  }
  stdout.writeln('PROBE ${jsonEncode(out)}');
  exit(0);
}
''';

Future<String> packagesDirectory() async {
  final Uri cli = (await Isolate.resolvePackageUri(
    Uri.parse('package:dartvel_cli/src/generators/routes_generator.dart'),
  ))!;
  return p.dirname(p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))));
}

Future<Directory> backendProject(String packages) async {
  final Directory project =
      Directory.systemTemp.createTempSync('dv_signing_startup_');
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: signing_probe
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
dartvel:
  backendHost: 127.0.0.1
''');
  write('pubspec_overrides.yaml', '''
dependency_overrides:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
''');
  write('lib/backend/functions/ping.get.dart', '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _ping() async => 'pong';
''');
  write('bin/probe.dart', _probe);

  final String cliPackage = p.join(packages, 'dartvel_cli');
  final ProcessResult generated = await Process.run(
    Platform.resolvedExecutable,
    <String>[
      '--packages=${p.join(cliPackage, '.dart_tool', 'package_config.json')}',
      p.join(cliPackage, 'bin', 'routes.dart'),
    ],
    workingDirectory: project.path,
  );
  if (generated.exitCode != 0) {
    throw StateError(
        'dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
  }
  final ProcessResult resolved = await Process.run(
    Platform.resolvedExecutable,
    <String>['pub', 'get'],
    workingDirectory: project.path,
  );
  if (resolved.exitCode != 0) {
    throw StateError('dart pub get failed:\n${resolved.stderr}');
  }
  return project;
}

void main() {
  late Directory project;

  setUpAll(() async {
    project = await backendProject(await packagesDirectory());
  });

  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  Future<(Map<String, Object?>, String)> probe(
    Map<String, String> environment,
  ) async {
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart'],
      workingDirectory: project.path,
      includeParentEnvironment: false,
      environment: <String, String>{
        for (final String key in <String>['PATH', 'HOME', 'PUB_CACHE', 'TMPDIR'])
          if (Platform.environment[key] != null) key: Platform.environment[key]!,
        ...environment,
      },
    ).timeout(const Duration(minutes: 3));
    final String output = '${result.stdout}\n${result.stderr}';
    final String? line = const LineSplitter()
        .convert('${result.stdout}')
        .where((String l) => l.startsWith('PROBE '))
        .firstOrNull;
    if (result.exitCode != 0 || line == null) {
      fail('the probe did not run (exit ${result.exitCode}):\n$output');
    }
    return (
      jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>,
      output,
    );
  }

  test('a database that is down does not stop the server starting, and signed '
      'links refuse instead of being made with no key', () async {
    final (Map<String, Object?> r, String output) =
        await probe(const <String, String>{'PROBE_DB': 'broken'});

    expect(r['started'], isTrue);
    expect(r['installed'], isFalse);
    expect(r['link'], isNull);
    expect(r['refusal'], contains('DARTVEL_SIGNING_KEYS'));
    // It says that signing is off, and not what the database was given.
    expect(output, contains('signed links'));
    expect(output, isNot(contains(secret)));
    expect(jsonEncode(r), isNot(contains(secret)));
  });

  test('a database that works keeps the keys the server makes in it', () async {
    final (Map<String, Object?> r, String _) =
        await probe(const <String, String>{'PROBE_DB': 'memory'});

    expect(r['installed'], isTrue);
    expect(r['link'], contains('dv_sig='));
  });

  test('keys in the environment are used without asking a database that is '
      'down', () async {
    final (Map<String, Object?> r, String output) = await probe(
      <String, String>{
        'PROBE_DB': 'broken',
        'DARTVEL_SIGNING_KEYS': 'k1:${'s' * 40}',
      },
    );

    expect(r['installed'], isTrue);
    expect(r['link'], contains('dv_sig='));
    expect(output, isNot(contains(secret)));
  });
}
