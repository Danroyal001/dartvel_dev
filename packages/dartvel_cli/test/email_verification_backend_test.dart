// E-mail verification through a real generated server, over HTTP, once per
// policy.
//
// The core tests drive the endpoints in-process; this proves what only the
// generated server decides: the routes exist and are CSRF-checked, the mail
// goes through the generated template with the link under the project's site
// URL, signing keys are installed (here from DARTVEL_SIGNING_KEYS, so the
// link is checkable), and `off` really answers 404 at the router.
//
// The silent failures worth a test:
//  * a link in the mail that points at no page, or at another host;
//  * the confirm endpoint reachable without the CSRF header;
//  * `required` signing somebody in, or `off` still mailing;
//  * a verified account that still reads as unverified after the confirm.
@Timeout(Duration(minutes: 14))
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
const String password = 'correct horse battery staple';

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
  // The application passes its provider and nothing else.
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
  Map<String, Object?> credentialsOf(String email) =>
      <String, Object?>{'email': email, 'password': password};
  String? linkQuery() {
    if (mail.sent.isEmpty) return null;
    final RegExpMatch? match =
        RegExp(r'https://bank\.example(/[^\s?]*)\?(\S+)').firstMatch(mail.sent.last.text);
    out['linkPath'] = match?.group(1);
    return match?.group(2);
  }

  try {
    out['policy'] = DVAuthEndpoints.emailVerification.name;
    out['up'] = await post('/auth/sign-up', body: credentialsOf('ada@bank.test'));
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
    final String? query = linkQuery();
    final String ada = tokenOf(out['up']! as Map<String, Object?>);
    out['accountBefore'] = ada == 'dvs_missing'
        ? null
        : await call(port, 'GET', '/auth/account', bearer: ada);
    out['signInBefore'] = await post('/auth/sign-in', body: credentialsOf('ada@bank.test'));
    if (query != null) {
      out['confirmNoCsrf'] =
          await post('/auth/verify-email', body: <String, Object?>{'query': query}, csrf: false);
      out['confirmForged'] = await post('/auth/verify-email',
          body: <String, Object?>{'query': query.replaceFirst('dv_sig=', 'dv_sig=A')});
      out['confirm'] = await post('/auth/verify-email',
          bearer: ada == 'dvs_missing' ? null : ada, body: <String, Object?>{'query': query});
      out['confirmAgain'] =
          await post('/auth/verify-email', body: <String, Object?>{'query': query});
      final String rotated = tokenOf(out['confirm']! as Map<String, Object?>);
      out['accountAfter'] = rotated == 'dvs_missing'
          ? null
          : await call(port, 'GET', '/auth/account', bearer: rotated);
      out['signInAfter'] = await post('/auth/sign-in', body: credentialsOf('ada@bank.test'));
    }
    out['resendKnown'] = await post('/auth/verify-email/resend',
        body: <String, Object?>{'email': 'ada@bank.test'});
    out['resendUnknown'] = await post('/auth/verify-email/resend',
        body: <String, Object?>{'email': 'nobody@bank.test'});
    out['resendNoCsrf'] = await post('/auth/verify-email/resend',
        body: <String, Object?>{'email': 'nobody@bank.test'}, csrf: false);
    await DVAuthEndpoints.mailIdle();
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

Future<_Run> _run(String packages, String policy) async {
  final Directory project = Directory.systemTemp.createTempSync('dv_verify_$policy');
  addTearDown(() => project.deleteSync(recursive: true));
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: verify_probe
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
    emailVerification: $policy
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
    <String>['run', 'bin/probe.dart', policy],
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
    fail('the $policy probe did not run (exit ${result.exitCode}):\n${result.stdout}\n${result.stderr}');
  }
  return _Run(jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>);
}

void main() {
  late _Run optional;
  late _Run required;
  late _Run off;

  setUpAll(() async {
    final String packages = await packagesDirectory();
    optional = await _run(packages, 'optional');
    required = await _run(packages, 'required');
    off = await _run(packages, 'off');
  });

  group('optional', () {
    test('sign-up signs the person in and mails one link, to the new address only', () {
      expect(optional.r['policy'], 'optional');
      expect(optional.status('up'), 200, reason: '${optional.at('up')}');
      expect(optional.r['mailCount'], 1);
      final Map<String, Object?> mail = optional.r['mail']! as Map<String, Object?>;
      expect(mail['to'], <Object?>['ada@bank.test']);
      expect(mail['from'], 'accounts@bank.test');
      expect(mail['subject'], contains('Probe Bank'));
      expect(mail['subject'], isNot(contains('dv_sig')));
    });

    test('the link is under the site URL, at the confirm page', () {
      expect(optional.r['linkPath'], '/verify-email');
      final String text = (optional.r['mail']! as Map<String, Object?>)['text']! as String;
      expect(text, contains('https://bank.example/verify-email?'));
      expect(text, isNot(contains('ada@bank.test')), reason: 'no address in the link');
    });

    test('the account reads as unverified until the link is spent, then verified', () {
      expect(((optional.json('accountBefore')['account']!) as Map)['emailVerified'], isFalse);
      expect(optional.status('confirm'), 200, reason: '${optional.at('confirm')}');
      expect(optional.json('confirm')['verified'], isTrue);
      expect(((optional.json('accountAfter')['account']!) as Map)['emailVerified'], isTrue);
    });

    test('spending it rotates the session it was spent with', () {
      expect(optional.json('confirm')['token'], isA<String>());
      expect(optional.json('confirm')['token'], isNot(optional.json('up')['token']));
    });

    test('the endpoint needs the CSRF header, and a forged or spent link is one refusal', () {
      expect(optional.status('confirmNoCsrf'), 403);
      expect(optional.status('confirmForged'), 400);
      expect(optional.status('confirmAgain'), 400);
      expect(optional.body('confirmForged'), optional.body('confirmAgain'));
      expect(optional.json('confirmAgain')['error'], 'invalid_link');
    });

    test('resend answers the same for an address with an account and one without, and needs the CSRF header', () {
      expect(optional.status('resendKnown'), 202);
      expect(optional.status('resendUnknown'), 202);
      expect(optional.body('resendKnown'), optional.body('resendUnknown'));
      expect(optional.status('resendNoCsrf'), 403);
    });

    test('no link or address reaches the logs', () {
      final String logs = (optional.r['logs']! as List<Object?>).join('\n');
      expect(logs, isNot(contains('dv_sig')));
      expect(logs, isNot(contains('ada@bank.test')));
    });
  });

  group('required', () {
    test('sign-up holds the account: 202, a mail, and no session', () {
      expect(required.status('up'), 202, reason: '${required.at('up')}');
      expect(required.json('up')['verificationRequired'], isTrue);
      expect(required.json('up').containsKey('token'), isFalse);
      expect(required.r['mailCount'], 1);
    });

    test('sign-in is refused until the address is confirmed, then works', () {
      expect(required.status('signInBefore'), 403);
      expect(required.json('signInBefore')['error'], 'email_not_verified');
      expect(required.status('confirm'), 200, reason: '${required.at('confirm')}');
      expect(required.status('signInAfter'), 200);
    });
  });

  group('off', () {
    test('sends nothing, and the endpoints are not there', () {
      expect(off.status('up'), 200);
      expect(off.r['mailCount'], 0);
      expect(off.status('resendKnown'), 404);
      expect(off.status('resendUnknown'), 404);
    });
  });
}
