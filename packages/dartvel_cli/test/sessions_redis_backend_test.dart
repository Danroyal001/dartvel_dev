// `dartvel.sessions: driver: redis` on a real generated server.
//
// The core tests prove the store against Redis. This proves what only the
// generated server decides: that the block reaches the process, that a sign-in
// made by one process is a signed-in request on a second, separate process
// that shares nothing but Redis (the whole point of the driver), and that a
// process told to use Redis and given none does not start on sessions of its
// own.
@Timeout(Duration(minutes: 12))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../dartvel_core/test/support/local_redis.dart';

const String _probe = r'''
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

const String csrfToken = 'probe0csrf0token0that0is0long0enough';

Future<Map<String, Object?>> call(int port, String method, String path,
    {Map<String, Object?>? body, String? token}) async {
  final HttpClient http = HttpClient();
  try {
    final HttpClientRequest request =
        await http.openUrl(method, Uri.parse('http://127.0.0.1:$port/api$path'));
    request.headers.set('x-dartvel-session-delivery', 'token');
    request.headers.set('x-dartvel-csrf-token', csrfToken);
    if (token != null) request.headers.set('authorization', 'Bearer $token');
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final HttpClientResponse response = await request.close();
    final String text = await response.transform(utf8.decoder).join();
    return <String, Object?>{'status': response.statusCode, 'body': text};
  } finally {
    http.close(force: true);
  }
}

Future<void> main(List<String> args) async {
  const DVDatabase().configure(MemoryDVDatabaseAdapter());
  final Map<String, Object?> out = <String, Object?>{};
  final dynamic handle;
  try {
    handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  } on Object catch (error) {
    stdout.writeln('PROBE ${jsonEncode(<String, Object?>{'startError': '$error'})}');
    exit(0);
  }
  final int port = handle.port as int;
  try {
    if (args.first == 'sign-in') {
      await call(port, 'POST', '/auth/sign-up',
          body: <String, Object?>{'email': 'ada@bank.test', 'password': 'correct horse battery staple'});
      final Map<String, Object?> signedIn = await call(port, 'POST', '/auth/sign-in',
          body: <String, Object?>{'email': 'ada@bank.test', 'password': 'correct horse battery staple'});
      out['status'] = signedIn['status'];
      out['token'] = (jsonDecode(signedIn['body']! as String) as Map)['token'];
      out['own'] = (await call(port, 'GET', '/auth/session', token: out['token'] as String))['status'];
    } else if (args.first == 'use') {
      out['status'] = (await call(port, 'GET', '/auth/session', token: args[1]))['status'];
    } else if (args.first == 'sign-out') {
      out['status'] = (await call(port, 'POST', '/auth/sign-out', token: args[1], body: <String, Object?>{}))['status'];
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

void main() {
  late Directory project;
  late LocalRedis redis;
  tearDownAll(() => redis.stop());

  Future<Map<String, Object?>> run(
    List<String> args, {
    Map<String, String> environment = const <String, String>{},
  }) async {
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart', ...args],
      workingDirectory: project.path,
      environment: environment,
    ).timeout(const Duration(minutes: 4));
    final String? line = const LineSplitter()
        .convert('${result.stdout}')
        .where((String l) => l.startsWith('PROBE '))
        .firstOrNull;
    if (result.exitCode != 0 || line == null) {
      fail('the probe did not run (exit ${result.exitCode}):\n${result.stdout}\n${result.stderr}');
    }
    return jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>;
  }

  setUpAll(() async {
    redis = (await LocalRedis.start())!;
    final String packages = await packagesDirectory();
    project = Directory.systemTemp.createTempSync('dv_sessions_redis_');
    addTearDown(() => project.deleteSync(recursive: true));
    void write(String relative, String content) {
      File(p.join(project.path, relative))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(content);
    }

    write('pubspec.yaml', '''
name: sessions_probe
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
  seo:
    siteName: Probe Bank
  auth:
    emailVerification: off
  sessions:
    driver: redis
    url: \${REDIS_URL}
    prefix: "probe:"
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
      throw StateError('dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
    }
    final ProcessResult resolved = await Process.run(
        Platform.resolvedExecutable, <String>['pub', 'get'],
        workingDirectory: project.path);
    if (resolved.exitCode != 0) throw StateError('dart pub get failed:\n${resolved.stderr}');
  });

  test('a sign-in is a signed-in request on a second process that shares only Redis', () async {
    final Map<String, String> environment = <String, String>{'REDIS_URL': redis.url};
    final Map<String, Object?> first = await run(<String>['sign-in'], environment: environment);
    expect(first['status'], 200);
    expect(first['own'], 200, reason: 'the process that signed them in sees the session');
    final String token = first['token']! as String;

    // A different process, a different (empty) database: only Redis is shared.
    final Map<String, Object?> second =
        await run(<String>['use', token], environment: environment);
    expect(second['status'], 200, reason: 'sessions are in Redis, not in the first process');

    // And a sign-out on the second ends it for the first.
    await run(<String>['sign-out', token], environment: environment);
    final Map<String, Object?> third =
        await run(<String>['use', token], environment: environment);
    expect(third['status'], 401);
  });

  test('the session is in Redis under the configured prefix, and its token is not', () async {
    final Map<String, Object?> signedIn = await run(
      <String>['sign-in'],
      environment: <String, String>{'REDIS_URL': redis.url},
    );
    final String token = signedIn['token']! as String;
    final ProcessResult keys = await Process.run('redis-cli', <String>['-p', '${redis.port}', 'KEYS', '*']);
    expect('${keys.stdout}', contains('probe:session:h:'),
        reason: 'the prefix names the application, the store adds its own part');
    expect('${keys.stdout}', isNot(contains(token)));
  });

  test('told to use Redis and given no url, the process does not start', () async {
    final Map<String, Object?> out = await run(<String>['sign-in']);
    expect(out['startError'], allOf(contains('DV-SESSION-007'), contains('REDIS_URL')));
  });
}
