// A failed DV.transaction in a generated backend takes back the file and the
// cache entry the function wrote inside it.
//
// The specification's own example puts `DV.FileStorage.put` inside a
// transaction. This generates a real backend, starts it and calls two
// functions over HTTP: one writes a file and a cache entry in a transaction and
// fails or not, the other says what is there afterwards. Nothing is asserted on
// generated text.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _probe = r'''
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

const String csrf = 'probe0csrf0token0that0is0long0enough';

Future<Map<String, Object?>> post(int port, String path, Object body) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request =
        await client.postUrl(Uri.parse('http://127.0.0.1:$port$path'));
    final List<int> bytes = utf8.encode(jsonEncode(body));
    request.headers.set('x-dartvel-csrf-token', csrf);
    request.headers.contentType = ContentType.json;
    request.contentLength = bytes.length;
    request.add(bytes);
    final HttpClientResponse response = await request.close();
    return <String, Object?>{
      'status': response.statusCode,
      'text': await response.transform(utf8.decoder).join(),
    };
  } finally {
    client.close(force: true);
  }
}

Future<void> main(List<String> arguments) async {
  const DVDatabase().configure(MemoryDVDatabaseAdapter());
  final dynamic handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  final int port = handle.port as int;
  final List<Object?> out = <Object?>[];
  try {
    out.add(await post(port, '/api/publish', <String, Object?>{'name': 'a', 'fail': true}));
    out.add(await post(port, '/api/state', <String, Object?>{'name': 'a'}));
    out.add(await post(port, '/api/publish', <String, Object?>{'name': 'b', 'fail': false}));
    out.add(await post(port, '/api/state', <String, Object?>{'name': 'b'}));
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
  final Directory project = Directory.systemTemp.createTempSync('dv_txn_rollback_');
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: txn_probe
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
  write('lib/backend/functions/publish.post.dart', r'''
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';

@DVBackendFunction()
Future<String> _publish(String name, bool fail) async {
  try {
    await DV.transaction((DVContext context) async {
      await DV.FileStorage.put('reports/$name.txt', utf8.encode('report'));
      await DV.Cache.set('report:$name', 'built');
      if (fail) throw StateError('the charge failed');
    });
    return 'committed';
  } on StateError {
    return 'rolled back';
  }
}
''');
  write('lib/backend/functions/state.post.dart', r'''
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';

@DVBackendFunction()
Future<String> _state(String name) async =>
    '${await DV.FileStorage.exists('reports/$name.txt')}|${await DV.Cache.has('report:$name')}';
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
    throw StateError('dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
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
  late List<Map<String, Object?>> answers;

  setUpAll(() async {
    project = await backendProject(await packagesDirectory());
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart'],
      workingDirectory: project.path,
      includeParentEnvironment: false,
      environment: <String, String>{
        for (final String key in <String>['PATH', 'HOME', 'PUB_CACHE', 'TMPDIR'])
          if (Platform.environment[key] != null) key: Platform.environment[key]!,
      },
    ).timeout(const Duration(minutes: 3));
    final String? line = const LineSplitter()
        .convert('${result.stdout}')
        .where((String l) => l.startsWith('PROBE '))
        .firstOrNull;
    if (result.exitCode != 0 || line == null) {
      fail('the probe did not run (exit ${result.exitCode}):\n${result.stdout}\n${result.stderr}');
    }
    answers = (jsonDecode(line.substring('PROBE '.length)) as List<Object?>).cast<Map<String, Object?>>();
  });

  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  test('a function whose transaction fails answers, and leaves no file and no cache entry', () {
    expect(answers[0]['status'], 200, reason: '${answers[0]}');
    expect(answers[0]['text'], 'rolled back');
    expect(answers[1]['text'], 'false|false', reason: 'the receipt and the cache entry were taken back');
  });

  test('a function whose transaction commits keeps both', () {
    expect(answers[2]['text'], 'committed');
    expect(answers[3]['text'], 'true|true');
  });
}
