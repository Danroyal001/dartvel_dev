// context.lifecycle.request on the generated backend, observed by the
// function it was handed to.
//
// The handler set received, executing, preparingResponse and failed, and
// stopped there: a function that listened never saw its request finish. This
// generates a real backend, starts it in a child process, calls functions
// that record every state their request moves through, and reads the record.
//
// The silent failures:
//  * a request that never reaches a terminal state, so an observer waiting
//    for it to finish waits forever;
//  * completed reported before a streamed body has been sent;
//  * a failed request reported completed because a 500 went out.
@Timeout(Duration(minutes: 12))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _log = '''
/// What each probed request reported, in order.
final List<String> dvProbeSeen = <String>[];
''';

const String _probe = r'''
import 'dart:convert';
import 'dart:io';

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

Future<Map<String, Object?>> call(int port, String path) async {
  final HttpClient http = HttpClient();
  try {
    final HttpClientRequest request =
        await http.getUrl(Uri.parse('http://127.0.0.1:$port/api$path'));
    final HttpClientResponse response = await request.close();
    final String text = await response.transform(utf8.decoder).join();
    return <String, Object?>{'status': response.statusCode, 'body': text};
  } finally {
    http.close(force: true);
  }
}

Future<void> main() async {
  final Map<String, Object?> out = <String, Object?>{};
  final dynamic handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  final int port = handle.port as int;
  try {
    out['track'] = await call(port, '/track');
    out['feed'] = await call(port, '/feed');
    out['broken'] = await call(port, '/broken');
    // The lifecycle's listeners run asynchronously; give them a turn.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    out['seen'] = jsonDecode((await call(port, '/seen'))['body']! as String);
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
  return p.dirname(
    p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))),
  );
}

Future<ProcessResult> _generate(String packages, String project) {
  final String cliPackage = p.join(packages, 'dartvel_cli');
  return Process.run(
    Platform.resolvedExecutable,
    <String>[
      '--packages=${p.join(cliPackage, '.dart_tool', 'package_config.json')}',
      p.join(cliPackage, 'bin', 'routes.dart'),
    ],
    workingDirectory: project,
  );
}

Directory _project(String packages, Map<String, String> files) {
  final Directory project =
      Directory.systemTemp.createTempSync('dv_request_lifecycle_');
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: lifecycle_probe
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
  files.forEach(write);
  return project;
}

void main() {
  late Directory project;
  late Map<String, Object?> r;

  setUpAll(() async {
    final String packages = await packagesDirectory();
    project = _project(packages, <String, String>{
      'lib/lifecycle_log.dart': _log,
      'lib/backend/functions/track.get.dart': '''
import 'package:dartvel_core/dartvel.dart';
import 'package:lifecycle_probe/lifecycle_log.dart';

@DVBackendFunction()
Future<String> _track(DVContext context) async {
  context.lifecycle.request
      .listen((DVRequestLifecycle state) => dvProbeSeen.add('track:\${state.name}'));
  context.afterCommit(() => dvProbeSeen.add('track:afterCommit'));
  return 'tracked';
}
''',
      'lib/backend/functions/feed.get.dart': '''
import 'package:dartvel_core/dartvel.dart';
import 'package:lifecycle_probe/lifecycle_log.dart';

@DVBackendFunction()
Stream<String> _feed(DVContext context) async* {
  context.lifecycle.request
      .listen((DVRequestLifecycle state) => dvProbeSeen.add('feed:\${state.name}'));
  dvProbeSeen.add('feed:first');
  yield 'first';
  await Future<void>.delayed(const Duration(milliseconds: 50));
  dvProbeSeen.add('feed:second');
  yield 'second';
}
''',
      'lib/backend/functions/broken.get.dart': '''
import 'package:dartvel_core/dartvel.dart';
import 'package:lifecycle_probe/lifecycle_log.dart';

@DVBackendFunction()
Future<String> _broken(DVContext context) async {
  context.lifecycle.request
      .listen((DVRequestLifecycle state) => dvProbeSeen.add('broken:\${state.name}'));
  context.compensate(() => dvProbeSeen.add('broken:compensate'));
  throw StateError('the probe failing on purpose');
}
''',
      'lib/backend/functions/seen.get.dart': '''
import 'package:dartvel_core/dartvel.dart';
import 'package:lifecycle_probe/lifecycle_log.dart';

@DVBackendFunction()
Future<List<String>> _seen() async => dvProbeSeen;
''',
      'bin/probe.dart': _probe,
    });
    final ProcessResult generated = await _generate(packages, project.path);
    if (generated.exitCode != 0) {
      throw StateError(
          'dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
    }
    final ProcessResult resolved = await Process.run(
        Platform.resolvedExecutable, <String>['pub', 'get'],
        workingDirectory: project.path);
    if (resolved.exitCode != 0) {
      throw StateError('dart pub get failed:\n${resolved.stderr}');
    }
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart'],
      workingDirectory: project.path,
    ).timeout(const Duration(minutes: 4));
    final String? line = const LineSplitter()
        .convert('${result.stdout}')
        .where((String l) => l.startsWith('PROBE '))
        .firstOrNull;
    if (result.exitCode != 0 || line == null) {
      fail('the probe did not run (exit ${result.exitCode}):\n'
          '${result.stdout}\n${result.stderr}');
    }
    r = jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>;
  });

  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  List<String> seen(String function) => <String>[
        for (final String entry in (r['seen']! as List<Object?>).cast<String>())
          if (entry.startsWith('$function:'))
            entry.substring(function.length + 1),
      ];

  test('a function that returns reaches completed, last', () {
    expect((r['track']! as Map)['status'], 200);
    expect(seen('track'), contains('completed'));
    expect(seen('track').last, 'completed');
    expect(
      seen('track').indexOf('preparingResponse'),
      lessThan(seen('track').indexOf('completed')),
    );
  });

  test('a streamed response is completed only after its last value is sent',
      () {
    expect((r['feed']! as Map)['body'], contains('second'));
    expect(seen('feed'), contains('completed'));
    expect(
      seen('feed').indexOf('second'),
      lessThan(seen('feed').indexOf('completed')),
    );
  });

  test('a function that throws ends failed, and never completed', () {
    expect((r['broken']! as Map)['status'], 500);
    expect(seen('broken'), contains('failed'));
    expect(seen('broken'), isNot(contains('completed')));
    expect(seen('broken').last, 'failed');
  });
}
