// What a generated backend does with the types a function's parameters declare.
//
// A missing `int` used to be 0, a missing `String` "", a bad `bool` false and
// a `DateTime` or `List<int>` parameter a 500, each without a word. This
// generates a real backend, starts it and sends requests, asserting on what
// the server answered and on what the function received -- never on the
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
  final dynamic handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  final int port = handle.port as int;
  final List<Object?> cases = jsonDecode(arguments.first) as List<Object?>;
  final List<Object?> out = <Object?>[];
  try {
    for (final Object? entry in cases) {
      final Map<String, Object?> c = entry! as Map<String, Object?>;
      out.add(await send(port, c['method']! as String, c['target']! as String, c['body']));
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
  final Directory project = Directory.systemTemp.createTempSync('dv_param_types_');
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: param_types_probe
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
  write('lib/backend/functions/typed.get.dart', r'''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _typed(String name, int count, bool flag, double ratio, DateTime when,
        List<int> ids, String? note, int? limit) async =>
    '$name|$count|$flag|$ratio|${when.year}|${ids.fold<int>(0, (int a, int b) => a + b)}|$note|$limit';
''');
  write('lib/backend/functions/typedpost.post.dart', r'''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _typedPost(String name, int count) async => '$name|$count';
''');
  write('lib/backend/functions/defaults.get.dart', r'''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _defaults({int page = 3, String label = 'x', String? note, bool? active}) async =>
    '$page|$label|$note|$active';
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

const String _all = 'name=ada&count=3&flag=yes&ratio=1.5&when=2026-12-01&ids=1,2,3';

final List<Map<String, Object?>> _cases = <Map<String, Object?>>[
  <String, Object?>{'method': 'GET', 'target': '/api/typed?$_all'},
  <String, Object?>{'method': 'GET', 'target': '/api/typed?$_all&note=hi&limit=7'},
  <String, Object?>{'method': 'GET', 'target': '/api/typed?name=&count=3&flag=0&ratio=2&when=2026-12-01&ids=&limit='},
  <String, Object?>{'method': 'GET', 'target': '/api/typed'},
  <String, Object?>{'method': 'GET', 'target': '/api/typed?${_all.replaceFirst('count=3&', '')}'},
  <String, Object?>{'method': 'GET', 'target': '/api/typed?${_all.replaceFirst('count=3', 'count=abc')}'},
  <String, Object?>{'method': 'GET', 'target': '/api/typed?${_all.replaceFirst('flag=yes', 'flag=maybe')}'},
  <String, Object?>{'method': 'GET', 'target': '/api/typed?${_all.replaceFirst('2026-12-01', 'soon')}'},
  <String, Object?>{'method': 'GET', 'target': '/api/typed?${_all.replaceFirst('ids=1,2,3', 'ids=1,x,3')}'},
  <String, Object?>{'method': 'GET', 'target': '/api/typed?$_all&limit=abc'},
  <String, Object?>{'method': 'POST', 'target': '/api/typedpost', 'body': <String, Object?>{'name': 'ada', 'count': 2}},
  <String, Object?>{'method': 'POST', 'target': '/api/typedpost', 'body': <String, Object?>{'name': 'ada'}},
  <String, Object?>{
    'method': 'POST',
    'target': '/api/typedpost',
    'body': <String, Object?>{'name': <String, Object?>{'a': 1}, 'count': 2},
  },
  <String, Object?>{'method': 'GET', 'target': '/api/defaults'},
  <String, Object?>{'method': 'GET', 'target': '/api/defaults?page=9&label=y&note=n&active=true'},
  <String, Object?>{'method': 'GET', 'target': '/api/defaults?page=&label='},
  <String, Object?>{'method': 'GET', 'target': '/api/defaults?page=nine'},
];

void main() {
  late Directory project;
  late List<Map<String, Object?>> answers;

  setUpAll(() async {
    project = await backendProject(await packagesDirectory());
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart', jsonEncode(_cases)],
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
    answers = (jsonDecode(line.substring('PROBE '.length)) as List<Object?>)
        .cast<Map<String, Object?>>();
  });

  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  String text(int index) => answers[index]['text']! as String;
  Map<String, Object?> refusal(int index) {
    expect(answers[index]['status'], 422, reason: 'case $index: ${answers[index]}');
    return jsonDecode(answers[index]['text']! as String) as Map<String, Object?>;
  }

  Map<String, Object?> errorsOf(int index) => refusal(index)['errors']! as Map<String, Object?>;

  test('every parameter reaches the function as its own type', () {
    expect(answers[0]['status'], 200, reason: '${answers[0]}');
    expect(text(0), 'ada|3|true|1.5|2026|6|null|null');
    expect(text(1), 'ada|3|true|1.5|2026|6|hi|7');
  });

  test('an empty text is a value, a blank list is empty and a blank nullable number is null', () {
    expect(answers[2]['status'], 200, reason: '${answers[2]}');
    expect(text(2), '|3|false|2.0|2026|0|null|null');
  });

  test('a request that sends none of the required parameters is told which', () {
    expect(errorsOf(3).keys, containsAll(<String>['name', 'count', 'flag', 'ratio', 'when']));
    expect(errorsOf(3).keys, isNot(contains('note')), reason: 'a nullable parameter may be absent');
    expect(errorsOf(3).keys, isNot(contains('limit')));
    expect(errorsOf(3).keys, isNot(contains('ids')), reason: 'a missing list is an empty list');
  });

  test('a missing number is a 422 and not zero', () {
    expect(errorsOf(4)['count'], <Object?>['count is required.']);
  });

  test('a value of the wrong type is a 422 naming the parameter', () {
    expect(errorsOf(5)['count'], <Object?>['count has to be a whole number.']);
    expect(errorsOf(6)['flag'], <Object?>['flag has to be true or false.']);
    expect(errorsOf(7)['when'], <Object?>['when has to be a date.']);
    expect(errorsOf(8).keys, contains('ids.1'), reason: 'the element is named by its path');
    expect(errorsOf(9)['limit'], <Object?>['limit has to be a whole number.']);
    expect(refusal(5)['error'], contains('count'));
  });

  test('the same holds for a JSON body', () {
    expect(answers[10]['status'], 200, reason: '${answers[10]}');
    expect(text(10), 'ada|2');
    expect(errorsOf(11)['count'], <Object?>['count is required.']);
    expect(errorsOf(12)['name'], <Object?>['name has to be text.']);
  });

  test('a parameter with a default takes it when the request says nothing, and a blank number too; a blank text is the text', () {
    expect(text(13), '3|x|null|null');
    expect(text(14), '9|y|n|true');
    expect(text(15), '3||null|null');
    expect(errorsOf(16)['page'], <Object?>['page has to be a whole number.']);
  });
}
