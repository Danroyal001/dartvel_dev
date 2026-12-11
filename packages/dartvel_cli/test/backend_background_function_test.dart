// What a generated backend does with `@DVBackendFunction(background: true, ...)`.
//
// This generates a real backend, starts it and sends requests, asserting on
// what the server answered and on what the functions did afterwards -- never
// on the generated text. The silent failures:
//
//  * a background function that runs in the request, so the caller waits for
//    it and a failure is the caller's;
//  * retries that are not the declared number, or a failed call that is
//    dropped instead of dead-lettered;
//  * a timeout that is declared and never applied;
//  * a durable function accepted on a queue that loses it at a restart;
//  * the function's own validation skipped because the call was queued.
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

Future<Map<String, Object?>> send(int port, String method, String target, Object? body) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request =
        await client.openUrl(method, Uri.parse('http://127.0.0.1:$port$target'));
    request.headers.set('x-dartvel-csrf-token', csrf);
    if (body != null) {
      final List<int> bytes = utf8.encode(jsonEncode(body));
      request.headers.contentType = ContentType.json;
      request.contentLength = bytes.length;
      request.add(bytes);
    }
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
  // No role declared: this process is the whole deployment, so it runs the
  // calls it takes.
  final dynamic handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  final int port = handle.port as int;
  final List<Object?> cases = jsonDecode(arguments.first) as List<Object?>;
  final String outFile = Platform.environment['BG_OUT']!;
  final List<Object?> out = <Object?>[];
  try {
    for (final Object? entry in cases) {
      final Map<String, Object?> c = entry! as Map<String, Object?>;
      switch (c['step']) {
        case 'persistentQueue':
          const DVQueues().useAdapter(DVDatabaseQueueAdapter(SqliteDVDatabaseAdapter.memory()));
          out.add(<String, Object?>{'durable': const DVQueues().isDurable});
        case 'wait':
          await Future<void>.delayed(Duration(milliseconds: c['ms']! as int));
          out.add(<String, Object?>{});
        case 'report':
          final Map<String, Object?> dead = <String, Object?>{};
          for (final String queue in (c['queues']! as List<Object?>).cast<String>()) {
            dead[queue] = <Object?>[
              for (final DVJobEnvelope<DVJobPayload> job in await const DVQueues().deadLetters(queue))
                <String, Object?>{'attempts': job.attempts, 'error': job.lastError},
            ];
          }
          out.add(<String, Object?>{
            'log': File(outFile).existsSync() ? File(outFile).readAsLinesSync() : <String>[],
            'dead': dead,
          });
        default:
          out.add(await send(port, c['method']! as String, c['target']! as String, c['body']));
      }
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

Future<Directory> backendProject(String packages, Map<String, String> functions) async {
  final Directory project = Directory.systemTemp.createTempSync('dv_background_');
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: background_probe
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
  functions.forEach((String name, String source) =>
      write(name.startsWith('lib/') ? name : 'lib/backend/functions/$name.dart', source));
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

const String _record = r'''
import 'dart:io';

void record(String line) =>
    File(Platform.environment['BG_OUT']!).writeAsStringSync('$line\n', mode: FileMode.append);
''';

final Map<String, String> _functions = <String, String>{
  'lib/record.dart': _record,
  'report.post': r'''
import 'package:dartvel_core/dartvel.dart';
import 'package:background_probe/record.dart';

@DVBackendFunction(background: true, retries: 1, queue: 'reports')
Future<void> _report(String reportId, int pages) async => record('report:$reportId:$pages');
''',
  'flaky.post': r'''
import 'package:dartvel_core/dartvel.dart';
import 'package:background_probe/record.dart';

@DVBackendFunction(background: true, retries: 2, queue: 'flaky', backoff: Duration(milliseconds: 100))
Future<void> _flaky() async {
  record('flaky');
  throw StateError('always');
}
''',
  'slow.post': r'''
import 'package:dartvel_core/dartvel.dart';
import 'package:background_probe/record.dart';

@DVBackendFunction(background: true, retries: 0, queue: 'slow', timeout: Duration(milliseconds: 200))
Future<void> _slow() async {
  record('slow');
  await Future<void>.delayed(const Duration(seconds: 20));
  record('slow finished');
}
''',
  'pay.post': r'''
import 'package:dartvel_core/dartvel.dart';
import 'package:background_probe/record.dart';

@DVBackendFunction(background: true, durable: true)
Future<void> _pay(String orderId) async => record('pay:$orderId');
''',
  'inline.post': r'''
import 'package:dartvel_core/dartvel.dart';
import 'package:background_probe/record.dart';

@DVBackendFunction()
Future<void> _inline(String name) async => record('inline:$name');
''',
};

final List<Map<String, Object?>> _cases = <Map<String, Object?>>[
  <String, Object?>{'method': 'POST', 'target': '/api/report', 'body': <String, Object?>{'reportId': 'r1', 'pages': 3}},
  <String, Object?>{'method': 'POST', 'target': '/api/report', 'body': <String, Object?>{'pages': 3}},
  <String, Object?>{'method': 'POST', 'target': '/api/flaky', 'body': <String, Object?>{}},
  <String, Object?>{'method': 'POST', 'target': '/api/slow', 'body': <String, Object?>{}},
  <String, Object?>{'method': 'POST', 'target': '/api/pay', 'body': <String, Object?>{'orderId': 'o1'}},
  // The calls above sit on the in-memory queue; let the server's own worker take
  // them before the queue is swapped for a persistent one.
  <String, Object?>{'step': 'wait', 'ms': 3500},
  // The dead letters of the queue the calls were on, before it is swapped.
  <String, Object?>{
    'step': 'report',
    'queues': <String>['reports', 'flaky', 'slow', 'default'],
  },
  <String, Object?>{'step': 'persistentQueue'},
  <String, Object?>{'method': 'POST', 'target': '/api/pay', 'body': <String, Object?>{'orderId': 'o2'}},
  <String, Object?>{'method': 'POST', 'target': '/api/inline', 'body': <String, Object?>{'name': 'x'}},
  <String, Object?>{'step': 'wait', 'ms': 2500},
  <String, Object?>{
    'step': 'report',
    'queues': <String>['reports', 'flaky', 'slow', 'default'],
  },
];

void main() {
  late Directory project;
  late Directory out;
  late List<Map<String, Object?>> answers;

  setUpAll(() async {
    project = await backendProject(await packagesDirectory(), _functions);
    out = Directory.systemTemp.createTempSync('dv_background_out_');
    final String outFile = p.join(out.path, 'log.txt');
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart', jsonEncode(_cases)],
      workingDirectory: project.path,
      includeParentEnvironment: false,
      environment: <String, String>{
        for (final String key in <String>['PATH', 'HOME', 'PUB_CACHE', 'TMPDIR'])
          if (Platform.environment[key] != null) key: Platform.environment[key]!,
        'BG_OUT': outFile,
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
    if (out.existsSync()) out.deleteSync(recursive: true);
  });

  Map<String, Object?> body(int index) => jsonDecode(answers[index]['text']! as String) as Map<String, Object?>;
  List<String> log() => (answers[11]['log']! as List<Object?>).cast<String>();
  List<Object?> dead(String queue) => (answers[6]['dead']! as Map<String, Object?>)[queue]! as List<Object?>;

  test('a background function is taken and answered 202 with the job, on the queue it declared', () {
    expect(answers[0]['status'], 202, reason: '${answers[0]}');
    expect(body(0)['queue'], 'reports');
    expect(body(0)['jobId'], isA<String>());
  });

  test('its own validation still runs before anything is queued', () {
    expect(answers[1]['status'], 422, reason: '${answers[1]}');
    expect((body(1)['errors']! as Map<String, Object?>).keys, contains('reportId'));
    expect(log().where((String l) => l.startsWith('report:')), <String>['report:r1:3'],
        reason: 'the refused call never ran');
  });

  test('the call runs once, from the queue, with the arguments as typed values', () {
    expect(log().where((String l) => l.startsWith('report:')), <String>['report:r1:3']);
    expect(dead('reports'), isEmpty);
  });

  test('retries are the attempts after the first, and a call that keeps failing is dead-lettered', () {
    expect(answers[2]['status'], 202);
    expect(log().where((String l) => l == 'flaky'), hasLength(3), reason: 'one attempt and two retries');
    expect(dead('flaky'), hasLength(1));
    expect((dead('flaky').single! as Map<String, Object?>)['error'], contains('always'));
  });

  test('a run past its timeout is a failed attempt, and the function stops being waited for', () {
    expect(log(), contains('slow'));
    expect(log(), isNot(contains('slow finished')));
    expect(dead('slow'), hasLength(1));
    expect((dead('slow').single! as Map<String, Object?>)['error'], contains('ran longer than'));
  });

  test('a durable function is refused while the queue lives in the process, and taken once it persists', () {
    expect(answers[4]['status'], 503, reason: '${answers[4]}');
    expect(body(4)['error'], contains('DATABASE_URL'));
    expect(answers[7]['durable'], isTrue);
    expect(answers[8]['status'], 202, reason: '${answers[8]}');
    expect(log().where((String l) => l.startsWith('pay:')), <String>['pay:o2'],
        reason: 'the refused call was never queued, so it never ran');
  });

  test('a function that is not background still runs in the request', () {
    expect(answers[9]['status'], 200, reason: '${answers[9]}');
    expect(log(), contains('inline:x'));
  });
}
