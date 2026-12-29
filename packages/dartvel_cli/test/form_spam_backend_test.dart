// Every form's spam protection on the generated server (dartvel.forms).
//
// A sign-up form is the one form every application with accounts serves, and
// the one bots fill most. The generated backend hands a form its signed stamp
// at GET /api/forms/stamp and refuses a sign-up from a browser that carries
// none, one submitted faster than a person could, one whose honeypot holds
// anything, and one stamp spent twice -- all with the same plain words. A
// caller that is not a browser is not filling a form and is not asked for one,
// and a project that opts out is not checked at all. A backend function
// checks proof that is present.
//
// Driven over HTTP against the generated backend in a child process, over a
// real SQLite file.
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

const String csrfToken = 'probe0csrf0token0that0is0long0enough';

Future<(int, Map<String, Object?>)> call(int port, String method, String path,
    {Object? body, bool browser = true, Map<String, String> headers = const <String, String>{}}) async {
  final HttpClient http = HttpClient();
  try {
    final HttpClientRequest request =
        await http.openUrl(method, Uri.parse('http://127.0.0.1:$port$path'));
    if (browser) {
      request.headers.set('sec-fetch-site', 'same-origin');
      request.headers.set('sec-fetch-mode', 'cors');
    } else {
      request.headers.set('x-dartvel-session-delivery', 'token');
    }
    headers.forEach(request.headers.set);
    if (method != 'GET') {
      request.headers.set('x-dartvel-csrf-token', csrfToken);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body ?? <String, Object?>{}));
    }
    final HttpClientResponse response = await request.close();
    final String text = await utf8.decodeStream(response);
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      json = null;
    }
    return (response.statusCode, json is Map ? Map<String, Object?>.from(json) : <String, Object?>{'text': text});
  } finally {
    http.close(force: true);
  }
}

Future<void> main() async {
  final String file = Platform.environment['PROBE_DATABASE']!;
  final dynamic handle = await gen.startBackend(
    host: '127.0.0.1',
    port: 0,
    defaultDatabase:
        DVDatabaseConnection(engine: DVDatabaseEngine.sqlite, database: file),
  );
  final int port = handle.port as int;
  final Map<String, Object?> out = <String, Object?>{};
  int accounts = 0;
  Map<String, Object?> account() => <String, Object?>{
        'email': 'person${accounts++}@example.com',
        'password': 'correct horse battery staple',
      };
  Future<String> stamp() async {
    final (int status, Map<String, Object?> body) = await call(port, 'GET', '/api/forms/stamp');
    out['stamp status'] ??= status;
    out['stamp body'] ??= body;
    return body['stamp'] as String;
  }

  Map<String, String> proof(String stamp, {String trap = ''}) =>
      <String, String>{'x-dartvel-form-stamp': stamp, 'x-dartvel-form-trap': trap};

  try {
    var (int status, Map<String, Object?> body) =
        await call(port, 'POST', '/api/auth/sign-up', body: account());
    out['browser, no proof'] = <Object?>[status, body['error'], body['message']];

    (status, body) = await call(port, 'POST', '/api/auth/sign-up',
        body: account(), headers: proof(await stamp()));
    out['browser, at once'] = <Object?>[status, body['error'], body['message']];

    final String good = await stamp();
    final String trapped = await stamp();
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    (status, body) = await call(port, 'POST', '/api/auth/sign-up',
        body: account(), headers: proof(trapped, trap: 'http://spam.example'));
    out['browser, honeypot filled'] = <Object?>[status, body['error'], body['message']];

    (status, body) = await call(port, 'POST', '/api/auth/sign-up',
        body: account(), headers: proof(good));
    out['browser, after the minimum'] = <Object?>[status];

    (status, body) = await call(port, 'POST', '/api/auth/sign-up',
        body: account(), headers: proof(good));
    out['browser, stamp spent twice'] = <Object?>[status, body['error']];

    (status, body) = await call(port, 'POST', '/api/auth/sign-up', body: account(), browser: false);
    out['not a browser, no proof'] = <Object?>[status];

    (status, body) = await call(port, 'GET', '/api/ping',
        headers: proof('v1.k1.1.forged.signature'));
    out['function, forged proof'] = <Object?>[status, body['error']];

    (status, body) = await call(port, 'GET', '/api/ping');
    out['function, no proof'] = <Object?>[status];

    (status, body) = await call(port, 'GET', '/api/contact', browser: false);
    out['required function, script with no proof'] = <Object?>[status, body['error']];

    (status, body) = await call(port, 'GET', '/api/contact');
    out['required function, browser with no proof'] = <Object?>[status, body['error']];

    final String fresh = await stamp();
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    (status, body) = await call(port, 'GET', '/api/contact', browser: false, headers: proof(fresh));
    out['required function, with proof'] = <Object?>[status];

    (status, body) = await call(port, 'GET', '/api/contact', browser: false, headers: proof(fresh));
    out['required function, proof spent twice'] = <Object?>[status, body['error']];

    (status, body) = await call(port, 'GET', '/api/feed',
        headers: proof('v1.k1.1.forged.signature'));
    out['unchecked function, forged proof'] = <Object?>[status];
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

/// A generated project whose pubspec's `dartvel.forms` is [forms].
Future<Directory> generateProject(String name, String forms) async {
  final String packages = await packagesDirectory();
  final Directory project = Directory.systemTemp.createTempSync('dv_$name');
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: ${name}_probe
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
$forms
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
  write('lib/backend/functions/contact.get.dart', '''
import 'package:dartvel_core/dartvel.dart';

/// A public form's function: a script posting straight to it is refused.
@DVBackendFunction(formProof: DVFormCheck.required)
Future<String> _contact(DVContext context) async => 'sent';
''');
  write('lib/backend/functions/feed.get.dart', '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction(formProof: DVFormCheck.off)
Future<String> _feed(DVContext context) async => 'items';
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
    <String>['pub', 'get', '--offline'],
    workingDirectory: project.path,
  );
  if (resolved.exitCode != 0) {
    throw StateError('dart pub get failed:\n${resolved.stderr}');
  }
  return project;
}

Future<Map<String, Object?>> probe(Directory project) async {
  final String database = p.join(project.path, 'dartvel_data', 'data.db');
  Directory(p.dirname(database)).createSync(recursive: true);
  final ProcessResult result = await Process.run(
    Platform.resolvedExecutable,
    <String>['run', 'bin/probe.dart'],
    workingDirectory: project.path,
    environment: <String, String>{
      'PROBE_DATABASE': database,
      'DARTVEL_SIGNING_KEYS': 'k1:${'s' * 40}',
    },
  ).timeout(const Duration(minutes: 4));
  final String? line = const LineSplitter()
      .convert('${result.stdout}')
      .where((String l) => l.startsWith('PROBE '))
      .firstOrNull;
  if (result.exitCode != 0 || line == null) {
    fail('the probe did not run (exit ${result.exitCode}):\n'
        '${result.stdout}\n${result.stderr}');
  }
  return jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>;
}

void main() {
  final Map<String, Directory> projects = <String, Directory>{};

  setUpAll(() async {
    projects['on'] = await generateProject('forms_on', '  forms:\n    minimumSeconds: 1');
    projects['off'] = await generateProject('forms_off', '  forms:\n    spamProtection: false');
  });

  tearDownAll(() {
    for (final Directory project in projects.values) {
      if (project.existsSync()) project.deleteSync(recursive: true);
    }
  });

  const String retry = 'That did not go through. Wait a moment, then try again.';

  test('sign-up refuses a bot\'s submission and takes a person\'s', () async {
    final Map<String, Object?> r = await probe(projects['on']!);
    expect(r['stamp status'], 200);
    expect((r['stamp body']! as Map<String, Object?>)['minimumMs'], 1000);
    expect(r['browser, no proof'], <Object?>[422, 'form_refused', retry]);
    expect(r['browser, at once'], <Object?>[422, 'form_refused', retry]);
    expect(r['browser, honeypot filled'], <Object?>[422, 'form_refused', retry]);
    expect(r['browser, after the minimum'], <Object?>[200]);
    expect(r['browser, stamp spent twice'], <Object?>[422, 'form_refused']);
    expect(r['not a browser, no proof'], <Object?>[200]);
    expect(r['function, forged proof'], <Object?>[422, 'form_refused']);
    expect(r['function, no proof'], <Object?>[200]);
    expect(r['required function, script with no proof'], <Object?>[422, 'form_refused']);
    expect(r['required function, browser with no proof'], <Object?>[422, 'form_refused']);
    expect(r['required function, with proof'], <Object?>[200]);
    expect(r['required function, proof spent twice'], <Object?>[422, 'form_refused']);
    expect(r['unchecked function, forged proof'], <Object?>[200]);
  });

  test('a project that opted out is not checked', () async {
    final Map<String, Object?> r = await probe(projects['off']!);
    expect((r['stamp body']! as Map<String, Object?>)['enabled'], isFalse);
    expect(r['browser, no proof'], <Object?>[200, null, null]);
    expect(r['browser, at once'], <Object?>[200, null, null]);
  });
}
