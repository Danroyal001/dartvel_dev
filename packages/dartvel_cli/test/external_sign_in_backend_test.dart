// Signing in with an external OAuth 2.0 provider, through the generated
// backend: the routes are served, outside the API base path, over the
// database store the generated server installs, and the session they issue
// is the one every other route authenticates.
//
// Driven over HTTP against the generated backend in a child process, with the
// provider played by an HttpServer in the same process. The silent failures:
//  * routes not generated, so the button 404s (or falls through to a page);
//  * routes generated under /api, so the callback URL registered with the
//    provider moves with the API base path;
//  * no store installed, so every sign-in answers not_configured, or links
//    kept in memory, so a restart opens a second account for the same person;
//  * a session issued that the rest of the API does not accept.
@Timeout(Duration(minutes: 15))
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

/// The provider: token and user-info endpoints; codes are minted by the probe.
final Map<String, String> codes = <String, String>{};

Future<HttpServer> fakeProvider() async {
  final HttpServer server = await HttpServer.bind('127.0.0.1', 0);
  server.listen((HttpRequest request) async {
    final String body = await utf8.decodeStream(request);
    request.response.headers.contentType = ContentType.json;
    if (request.uri.path == '/token') {
      final Map<String, String> form = Uri.splitQueryString(body);
      final String? subject = codes.remove(form['code']);
      if (subject == null || form['client_secret'] != 'probe-secret' ||
          (form['code_verifier'] ?? '').length < 43) {
        request.response.statusCode = 400;
        request.response.write('{"error":"invalid_grant"}');
      } else {
        request.response.write(jsonEncode(<String, Object?>{
          'access_token': 'token-$subject', 'token_type': 'Bearer', 'expires_in': 300}));
      }
    } else if (request.uri.path == '/userinfo') {
      final String subject =
          (request.headers.value('authorization') ?? '').replaceFirst('Bearer token-', '');
      request.response.write(jsonEncode(<String, Object?>{
        'sub': subject, 'name': 'Person $subject', 'email': 'p$subject@example.com'}));
    } else {
      request.response.statusCode = 404;
    }
    await request.response.close();
  });
  return server;
}

Future<({int status, String location, List<String> cookies, String body})> get(
    int port, String path, {String cookie = ''}) async {
  final HttpClient http = HttpClient();
  try {
    final HttpClientRequest request =
        await http.getUrl(Uri.parse('http://127.0.0.1:$port$path'));
    request.followRedirects = false;
    request.headers.set('sec-fetch-mode', 'navigate');
    if (cookie.isNotEmpty) request.headers.set('cookie', cookie);
    final HttpClientResponse response = await request.close();
    final String body = await utf8.decodeStream(response);
    return (
      status: response.statusCode,
      location: response.headers.value('location') ?? '',
      cookies: response.headers['set-cookie'] ?? const <String>[],
      body: body,
    );
  } finally {
    http.close(force: true);
  }
}

String jar(List<String> cookies) => cookies
    .map((String c) => c.split(';').first)
    .where((String pair) => !pair.endsWith('='))
    .join('; ');

Future<Map<String, Object?>> signIn(int port, String subject) async {
  final started = await get(port, '/auth/external/360/start?return=%2Fapp');
  final Uri authorize = Uri.parse(started.location);
  final String state = authorize.queryParameters['state']!;
  codes['code-$subject-$state'] = subject;
  final back = await get(port,
      '/auth/external/360/callback?code=code-$subject-$state&state=$state',
      cookie: jar(started.cookies));
  final session = await get(port, '/api/auth/session', cookie: jar(back.cookies));
  return <String, Object?>{
    'startStatus': started.status,
    'authorizeHost': authorize.host,
    'challengeMethod': authorize.queryParameters['code_challenge_method'],
    'callbackStatus': back.status,
    'callbackLocation': back.location,
    'sessionStatus': session.status,
    'session': session.body,
  };
}

Future<void> main() async {
  final String file = Platform.environment['PROBE_DATABASE']!;
  final HttpServer provider = await fakeProvider();
  final String base = 'http://127.0.0.1:${provider.port}';
  final Map<String, Object?> out = <String, Object?>{};
  Future<void> run(String round) async {
    DVExternalSignIn.reset();
    DVExternalSignIn.register(DVExternalProvider(
      id: '360',
      label: 'Sign in with 360',
      config: DVOAuth2Config(
        clientId: 'probe',
        clientSecret: 'probe-secret',
        authorizationEndpoint: Uri.parse('$base/authorize'),
        tokenEndpoint: Uri.parse('$base/token'),
        userInfoEndpoint: Uri.parse('$base/userinfo'),
        redirectUri: Uri.parse('http://127.0.0.1/auth/external/360/callback'),
        scopes: const <String>['profile', 'email'],
      ),
    ));
    final dynamic handle = await gen.startBackend(
      host: '127.0.0.1',
      port: 0,
      defaultDatabase: DVDatabaseConnection(engine: DVDatabaseEngine.sqlite, database: file),
    );
    final int port = handle.port as int;
    try {
      out['$round list'] = (await get(port, '/auth/external')).body;
      out['$round unknown'] = (await get(port, '/auth/external/nope/start')).status;
      out['$round underApi'] = (await get(port, '/api/auth/external/360/start')).status;
      out['$round forged'] = (await get(port, '/auth/external/360/callback?code=x&state=y')).location;
      out['$round signIn'] = await signIn(port, '7');
    } finally {
      await handle.stop();
    }
  }
  try {
    await run('first');
    // A restart: the link must come back from the database.
    await run('second');
  } finally {
    await provider.close(force: true);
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

Future<Directory> generateProject() async {
  final String packages = await packagesDirectory();
  final Directory project = Directory.systemTemp.createTempSync('dv_external');
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: external_probe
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
Future<String> _ping(DVContext context) async => 'pong';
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
    <String>['pub', 'get', '--offline'],
    workingDirectory: project.path,
  );
  if (resolved.exitCode != 0) throw StateError('dart pub get failed:\n${resolved.stderr}');
  return project;
}

void main() {
  late Directory project;
  late Map<String, Object?> r;

  setUpAll(() async {
    project = await generateProject();
    final String database = p.join(project.path, 'dartvel_data', 'data.db');
    Directory(p.dirname(database)).createSync(recursive: true);
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart'],
      workingDirectory: project.path,
      environment: <String, String>{'PROBE_DATABASE': database},
    ).timeout(const Duration(minutes: 6));
    final String? line = const LineSplitter()
        .convert('${result.stdout}')
        .where((String l) => l.startsWith('PROBE '))
        .firstOrNull;
    if (result.exitCode != 0 || line == null) {
      fail('the probe did not run (exit ${result.exitCode}):\n${result.stdout}\n${result.stderr}');
    }
    r = jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>;
  });

  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  test('the providers are listed at /auth/external', () {
    final Map<String, Object?> list = jsonDecode(r['first list']! as String) as Map<String, Object?>;
    expect(list['providers'], <Object?>[
      <String, Object?>{'id': '360', 'label': 'Sign in with 360', 'start': '/auth/external/360/start', 'available': true},
    ]);
  });

  test('an unregistered provider is 404, and nothing is served under the API path', () {
    expect(r['first unknown'], 404);
    expect(r['first underApi'], 404);
  });

  test('a forged callback is refused to the sign-in page', () {
    expect(r['first forged'], '/login?external_error=state_mismatch');
  });

  test('start, callback, and the session the rest of the API accepts', () {
    final Map<String, Object?> first = r['first signIn']! as Map<String, Object?>;
    expect(first['startStatus'], 303);
    expect(first['authorizeHost'], '127.0.0.1');
    expect(first['challengeMethod'], 'S256');
    expect(first['callbackStatus'], 303);
    expect(first['callbackLocation'], '/app');
    expect(first['sessionStatus'], 200);
    expect(first['session'], contains('p7@example.com'));
  });

  test('after a restart the same person is the same account, from the database', () {
    final Map<String, Object?> first = r['first signIn']! as Map<String, Object?>;
    final Map<String, Object?> second = r['second signIn']! as Map<String, Object?>;
    expect(second['callbackLocation'], '/app',
        reason: 'not email_in_use: the link survived the restart');
    String userId(Object? body) =>
        ((jsonDecode(body! as String) as Map<String, Object?>)['user']! as Map<String, Object?>)['id']!
            as String;
    expect(userId(second['session']), userId(first['session']));
  });
}
