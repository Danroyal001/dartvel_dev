// Password reset through a real generated server, over HTTP, with the feature
// on and off.
//
// The core tests drive the endpoints in-process; this proves what only the
// generated server decides: the routes exist and are CSRF-checked, the mail
// goes through the generated template with the link under the project's site
// URL, the signing keys are installed (here from DARTVEL_SIGNING_KEYS), and
// `passwordReset: false` really answers 404 at the router.
//
// The silent failures worth a test:
//  * a link in the mail that points at no page, or at another host;
//  * either endpoint reachable without the CSRF header;
//  * a session that survives the reset;
//  * a refused password spending the link;
//  * the link, the password or the address in a log.
@Timeout(Duration(minutes: 12))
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
import 'package:dartvel_core/dv.dart';

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

const String csrfToken = 'probe0csrf0token0that0is0long0enough';
const String oldPassword = 'correct horse battery staple';
const String newPassword = 'a completely different passphrase';

Future<Map<String, Object?>> call(int port, String method, String path,
    {String? bearer, Object? body, bool csrf = true}) async {
  final HttpClient http = HttpClient();
  try {
    final HttpClientRequest request =
        await http.openUrl(method, Uri.parse('http://127.0.0.1:$port/api$path'));
    request.headers.set('x-dartvel-session-delivery', 'token');
    if (bearer != null) request.headers.set('authorization', 'Bearer $bearer');
    if (method != 'GET') {
      if (csrf) request.headers.set('x-dartvel-csrf-token', csrfToken);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body ?? <String, Object?>{}));
    }
    final HttpClientResponse response = await request.close();
    final String text = await response.transform(utf8.decoder).join();
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      json = null;
    }
    return <String, Object?>{'status': response.statusCode, 'body': text, 'json': json};
  } finally {
    http.close(force: true);
  }
}

String tokenOf(Map<String, Object?> answer) {
  final Object? json = answer['json'];
  final Object? token = json is Map ? json['token'] : null;
  return token is String ? token : 'dvs_missing';
}

Future<void> main(List<String> args) async {
  const DVDatabase().configure(MemoryDVDatabaseAdapter());
  final Map<String, Object?> out = <String, Object?>{};
  final DVMemoryMailProvider mail = DVMemoryMailProvider();
  const DVNotificationsService().mail.useProvider(mail);
  const DVNotificationsService().useMailSender(const DVMailAddress('accounts@bank.test'));
  DVAuthEndpoints.install(
    credentials: DVCredentialGuard(
      provider: DVDatabaseAuthProvider(const DVDatabase().configuredAdapter!,
          hasher: DVPasswordHasher(iterations: 1000)),
      velocity: DVVelocityLimiter(
        perAccount: const DVVelocityBudget(50, Duration(minutes: 15)),
        perSource: const DVVelocityBudget(1000, Duration(minutes: 15)),
      ),
      refusalFloor: Duration.zero,
    ),
  );
  final dynamic handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  final int port = handle.port as int;
  Future<Map<String, Object?>> post(String path,
          {String? bearer, Map<String, Object?>? body, bool csrf = true}) =>
      call(port, 'POST', path, bearer: bearer, body: body, csrf: csrf);
  Map<String, Object?> creds(String password) =>
      <String, Object?>{'email': 'ada@bank.test', 'password': password};

  try {
    out['enabled'] = DVAuthEndpoints.passwordResetEnabled;
    await post('/auth/sign-up', body: creds(oldPassword));
    final Map<String, Object?> session = await post('/auth/sign-in', body: creds(oldPassword));
    final String ada = tokenOf(session);
    out['sessionBefore'] = await call(port, 'GET', '/auth/account', bearer: ada);
    out['forgotKnown'] = await post('/auth/password/forgot', body: <String, Object?>{'email': 'ada@bank.test'});
    out['forgotUnknown'] = await post('/auth/password/forgot', body: <String, Object?>{'email': 'nobody@bank.test'});
    out['forgotNoCsrf'] =
        await post('/auth/password/forgot', body: <String, Object?>{'email': 'ada@bank.test'}, csrf: false);
    await DVAuthEndpoints.mailIdle();
    out['mailCount'] = mail.sent.length;
    out['mail'] = mail.sent.isEmpty
        ? null
        : <String, Object?>{
            'to': <String>[for (final DVMailAddress a in mail.sent.last.to) a.email],
            'from': mail.sent.last.from.email,
            'subject': mail.sent.last.subject,
            'text': mail.sent.last.text,
          };
    final RegExpMatch? match = mail.sent.isEmpty
        ? null
        : RegExp(r'https://bank\.example(/[^\s?]*)\?(\S+)').firstMatch(mail.sent.last.text);
    out['linkPath'] = match?.group(1);
    final String? query = match?.group(2);
    if (query != null) {
      out['resetNoCsrf'] = await post('/auth/password/reset',
          body: <String, Object?>{'query': query, 'password': newPassword}, csrf: false);
      out['resetForged'] = await post('/auth/password/reset', body: <String, Object?>{
        'query': query.replaceFirst('dv_sig=', 'dv_sig=A'),
        'password': newPassword,
      });
      out['resetWeak'] =
          await post('/auth/password/reset', body: <String, Object?>{'query': query, 'password': 'short'});
      out['reset'] =
          await post('/auth/password/reset', body: <String, Object?>{'query': query, 'password': newPassword});
      out['replay'] = await post('/auth/password/reset',
          body: <String, Object?>{'query': query, 'password': 'yet another long passphrase'});
      out['sessionAfter'] = await call(port, 'GET', '/auth/account', bearer: ada);
      out['signInOld'] = await post('/auth/sign-in', body: creds(oldPassword));
      out['signInNew'] = await post('/auth/sign-in', body: creds(newPassword));
    }
    out['logs'] = <String>[
      for (final DVLogRecord record in DV.ObservabilityAndLogging.recentLogs)
        '${record.message} ${record.context} ${record.error}',
    ];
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

class _Run {
  _Run(this.r);

  final Map<String, Object?> r;

  Map<String, Object?> at(String key) => r[key]! as Map<String, Object?>;
  int status(String key) => at(key)['status']! as int;
  String body(String key) => at(key)['body']! as String;
  Map<String, Object?> json(String key) => at(key)['json']! as Map<String, Object?>;
}

Future<_Run> _run(String packages, bool enabled) async {
  final Directory project = Directory.systemTemp.createTempSync('dv_reset_$enabled');
  addTearDown(() => project.deleteSync(recursive: true));
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: reset_probe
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
    siteUrl: https://bank.example
  auth:
    emailVerification: off
    passwordReset: $enabled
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
  final ProcessResult result = await Process.run(
    Platform.resolvedExecutable,
    <String>['run', 'bin/probe.dart'],
    workingDirectory: project.path,
    environment: const <String, String>{
      'DARTVEL_SIGNING_KEYS': 'probe1:probe-signing-secret-that-is-long-enough-to-use',
    },
  ).timeout(const Duration(minutes: 4));
  final String? line = const LineSplitter()
      .convert('${result.stdout}')
      .where((String l) => l.startsWith('PROBE '))
      .firstOrNull;
  if (result.exitCode != 0 || line == null) {
    fail('the probe did not run (exit ${result.exitCode}):\n${result.stdout}\n${result.stderr}');
  }
  return _Run(jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>);
}

void main() {
  late _Run on;
  late _Run off;

  setUpAll(() async {
    final String packages = await packagesDirectory();
    on = await _run(packages, true);
    off = await _run(packages, false);
  });

  group('on', () {
    test('asking mails one link, to the address that has an account, and answers every address alike', () {
      expect(on.r['enabled'], isTrue);
      expect(on.status('forgotKnown'), 202, reason: '${on.at('forgotKnown')}');
      expect(on.body('forgotKnown'), on.body('forgotUnknown'));
      expect(on.status('forgotUnknown'), 202);
      expect(on.r['mailCount'], 1);
      final Map<String, Object?> mail = on.r['mail']! as Map<String, Object?>;
      expect(mail['to'], <Object?>['ada@bank.test']);
      expect(mail['from'], 'accounts@bank.test');
      expect(mail['subject'], contains('Probe Bank'));
      expect(mail['subject'], isNot(contains('dv_sig')));
    });

    test('the link is under the site URL at /reset-password, and carries no address', () {
      expect(on.r['linkPath'], '/reset-password');
      final String text = (on.r['mail']! as Map<String, Object?>)['text']! as String;
      expect(text, contains('https://bank.example/reset-password?'));
      expect(text, isNot(contains('ada@bank.test')));
    });

    test('both endpoints need the CSRF header', () {
      expect(on.status('forgotNoCsrf'), 403);
      expect(on.status('resetNoCsrf'), 403);
    });

    test('a forged link and a refused password change nothing, and a good link sets the password once', () {
      expect(on.status('resetForged'), 400);
      expect(on.json('resetForged')['error'], 'invalid_link');
      expect(on.status('resetWeak'), 400);
      expect(on.json('resetWeak')['error'], 'weak_password');
      expect(on.status('reset'), 200, reason: '${on.at('reset')}');
      expect(on.json('reset')['reset'], isTrue);
      expect(on.json('reset').containsKey('token'), isFalse, reason: 'a reset signs nobody in');
      expect(on.status('replay'), 400);
      expect(on.body('resetForged'), on.body('replay'));
    });

    test('the session of before is gone, the old password is refused and the new one signs in', () {
      expect(on.status('sessionBefore'), 200);
      expect(on.status('sessionAfter'), 401);
      expect(on.status('signInOld'), 400);
      expect(on.status('signInNew'), 200);
    });

    test('no link, password or address reaches the logs', () {
      final String logs = (on.r['logs']! as List<Object?>).join('\n');
      expect(logs, isNot(contains('dv_sig')));
      expect(logs, isNot(contains('ada@bank.test')));
      expect(logs, isNot(contains('completely different')));
    });
  });

  group('off', () {
    test('sends nothing, and the endpoints are not there', () {
      expect(off.r['enabled'], isFalse);
      expect(off.status('forgotKnown'), 404);
      expect(off.status('forgotUnknown'), 404);
      expect(off.r['mailCount'], 0);
    });
  });
}
