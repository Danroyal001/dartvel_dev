// What a generated backend and client do with `@DVBackendFunction(offline: true)`.
//
// The server half is run for real: the backend is generated, started and sent
// requests, and the test counts how often the function ran. The silent failure
// it guards is a resend -- a till whose answer was lost sends the order again
// with the same key -- placing a second order. The client half is read from
// the generated text: an offline function's call goes through the device
// queue, and one that is not offline does not.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _probe = r'''
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

const String csrf = 'probe0csrf0token0that0is0long0enough';

Future<Map<String, Object?>> send(int port, String target, Object? body, String? key) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request =
        await client.openUrl('POST', Uri.parse('http://127.0.0.1:$port$target'));
    request.headers.set('x-dartvel-csrf-token', csrf);
    if (key != null) request.headers.set('x-dartvel-idempotency-key', key);
    final List<int> bytes = utf8.encode(jsonEncode(body));
    request.headers.contentType = ContentType.json;
    request.contentLength = bytes.length;
    request.add(bytes);
    final HttpClientResponse response = await request.close();
    return <String, Object?>{
      'status': response.statusCode,
      'replayed': response.headers.value('x-dartvel-replayed'),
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
  final List<Object?> cases = jsonDecode(arguments.first) as List<Object?>;
  final List<Object?> out = <Object?>[];
  try {
    for (final Object? entry in cases) {
      final Map<String, Object?> c = entry! as Map<String, Object?>;
      out.add(await send(port, c['target']! as String, c['body'], c['key'] as String?));
    }
  } finally {
    await handle.stop();
  }
  stdout.writeln('PROBE ${jsonEncode(out)}');
  exit(0);
}
''';

const String _counter = r'''
int placed = 0;
''';

final Map<String, String> _functions = <String, String>{
  'lib/counter.dart': _counter,
  'take_order.post': r'''
import 'package:dartvel_core/dartvel.dart';
import 'package:offline_probe/counter.dart';

@DVBackendFunction(offline: true)
Future<Map<String, Object?>> _takeOrder(String dish) async {
  placed++;
  return <String, Object?>{'number': placed, 'dish': dish};
}
''',
  'note.post': r'''
import 'package:dartvel_core/dartvel.dart';
import 'package:offline_probe/counter.dart';

@DVBackendFunction()
Future<Map<String, Object?>> _note(String text) async {
  placed++;
  return <String, Object?>{'number': placed};
}
''',
};

final List<Map<String, Object?>> _cases = <Map<String, Object?>>[
  <String, Object?>{'target': '/api/take_order', 'body': <String, Object?>{'dish': 'rice'}, 'key': 'k-1'},
  // The answer was lost: the same call again, with the same key.
  <String, Object?>{'target': '/api/take_order', 'body': <String, Object?>{'dish': 'rice'}, 'key': 'k-1'},
  <String, Object?>{'target': '/api/take_order', 'body': <String, Object?>{'dish': 'beans'}, 'key': 'k-2'},
  <String, Object?>{'target': '/api/take_order', 'body': <String, Object?>{'dish': 'yam'}},
];

Future<String> _packagesDirectory() async {
  final Uri cli = (await Isolate.resolvePackageUri(
    Uri.parse('package:dartvel_cli/src/generators/routes_generator.dart'),
  ))!;
  return p.dirname(p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))));
}

void main() {
  group('the generated route', () {
    late Directory project;
    late List<Map<String, Object?>> answers;

    setUpAll(() async {
      final String packages = await _packagesDirectory();
      project = Directory.systemTemp.createTempSync('dv_offline_fn_');
      void write(String relative, String content) {
        File(p.join(project.path, relative))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(content);
      }

      write('pubspec.yaml', '''
name: offline_probe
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
      _functions.forEach((String name, String source) =>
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
        fail('dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
      }
      final ProcessResult resolved = await Process.run(
          Platform.resolvedExecutable, <String>['pub', 'get'],
          workingDirectory: project.path);
      if (resolved.exitCode != 0) fail('dart pub get failed:\n${resolved.stderr}');
      final ProcessResult result = await Process.run(
        Platform.resolvedExecutable,
        <String>['run', 'bin/probe.dart', jsonEncode(_cases)],
        workingDirectory: project.path,
      ).timeout(const Duration(minutes: 4));
      final String? line = const LineSplitter()
          .convert('${result.stdout}')
          .where((String l) => l.startsWith('PROBE '))
          .firstOrNull;
      if (result.exitCode != 0 || line == null) {
        fail('the probe did not run (exit ${result.exitCode}):\n${result.stdout}\n${result.stderr}');
      }
      answers = (jsonDecode(line.substring('PROBE '.length)) as List<Object?>)
          .cast<Map<String, Object?>>();
    });

    tearDownAll(() {
      if (project.existsSync()) project.deleteSync(recursive: true);
    });

    Map<String, Object?> body(int index) =>
        jsonDecode(answers[index]['text']! as String) as Map<String, Object?>;

    test('a resend with the same key gets the first answer and does not run again', () {
      expect(answers[0]['status'], 200, reason: '${answers[0]}');
      expect(body(0)['number'], 1);
      expect(answers[1]['status'], 200, reason: '${answers[1]}');
      expect(body(1)['number'], 1, reason: 'the order was placed once');
      expect(answers[1]['replayed'], '1');
    });

    test('a new key, and a call with no key, run the function', () {
      expect(body(2)['number'], 2);
      expect(body(3)['number'], 3);
      expect(answers[3]['replayed'], isNull);
    });
  });

  group('the generated client', () {
    late Directory root;
    late String client;

    Future<String> generate(Map<String, String> functions) async {
      root = await Directory.systemTemp.createTemp('dv_offline_client_');
      Directory(p.join(root.path, '.dart_tool')).createSync();
      Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
      Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
      functions.forEach((String name, String source) {
        File(p.join(root.path, 'lib/backend/functions/$name.dart'))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(source);
      });
      await BackendGenerator.generate(
        root: root.path,
        backendDir: 'lib/backend',
        pkgName: 'offline_app',
        buildId: 'test-build',
        backendHost: '127.0.0.1',
        backendPort: 3000,
        apiBasePath: '/api',
      );
      return File(p.join(root.path, 'lib/dartvel_client/functions.g.dart'))
          .readAsStringSync();
    }

    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    String bodyOf(String name) {
      final int start = client.indexOf(' $name(');
      expect(start, greaterThan(-1), reason: name);
      return client.substring(start, client.indexOf('\n}\n', start));
    }

    test('an offline function is sent through the device queue, by its name', () async {
      client = await generate(<String, String>{
        'take_order.post': "import '../../dartvel_client/dartvel_client.dart';\n"
            '@DVBackendFunction(offline: true)\n'
            "Future<Map<String, Object?>> _takeOrder(String dish) async => <String, Object?>{'dish': dish};\n",
        'note.post': "import '../../dartvel_client/dartvel_client.dart';\n"
            '@DVBackendFunction()\n'
            'Future<String> _note(String text) async => text;\n',
      });
      expect(bodyOf('takeOrder'), contains("DVOfflineCalls.call('takeOrder'"));
      expect(bodyOf('takeOrder'), contains('DVBackendFunctionException.throwUnlessSuccess(r)'));
      expect(bodyOf('note'), isNot(contains('DVOfflineCalls')));
      // The runtime sends what a previous session left through this.
      expect(client, contains('dvQueuedCallSend'));
    });

    test('a GET cannot be offline: a read has nothing to keep', () async {
      await expectLater(
        generate(<String, String>{
          'menu.get': "import '../../dartvel_client/dartvel_client.dart';\n"
              '@DVBackendFunction(offline: true)\n'
              'Future<String> _menu() async => "";\n',
        }),
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message', contains('offline'))),
      );
    });

    test('a file cannot be kept on the queue', () async {
      await expectLater(
        generate(<String, String>{
          'upload.post': "import '../../dartvel_client/dartvel_client.dart';\n"
              '@DVBackendFunction(offline: true)\n'
              'Future<String> _upload(DVFile photo) async => "";\n',
        }),
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message', contains('offline'))),
      );
    });
  });
}
