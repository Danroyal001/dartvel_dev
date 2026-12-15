// Sign-in limits, DV.RateLimiter and the authentication events on a real
// generated server, over HTTP.
//
// The core tests drive the endpoints in-process over memory; this proves what
// only the generated server decides:
//  * failed sign-ins are counted in the application's database, not in the
//    process, so a second instance or a restart does not reset a budget;
//  * DV.RateLimiter counts in the same place;
//  * the events reach a listener registered with DV.Events, and carry nothing
//    a credential could leak through.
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
import 'package:dartvel_core/dv.dart';

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

const String csrfToken = 'probe0csrf0token0that0is0long0enough';
const String password = 'correct horse battery staple';

Future<Map<String, Object?>> post(int port, String path, Map<String, Object?> body) async {
  final HttpClient http = HttpClient();
  try {
    final HttpClientRequest request =
        await http.openUrl('POST', Uri.parse('http://127.0.0.1:$port/api$path'));
    request.headers.set('x-dartvel-session-delivery', 'token');
    request.headers.set('x-dartvel-csrf-token', csrfToken);
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(body));
    final HttpClientResponse response = await request.close();
    final String text = await response.transform(utf8.decoder).join();
    return <String, Object?>{'status': response.statusCode, 'body': text};
  } finally {
    http.close(force: true);
  }
}

Future<void> main(List<String> args) async {
  final MemoryDVDatabaseAdapter database = MemoryDVDatabaseAdapter();
  const DVDatabase().configure(database);
  final Map<String, Object?> out = <String, Object?>{};
  final List<String> heard = <String>[];
  const DVEvents().listen<DVAuthEvent>((DVAuthEvent event) => heard.add('$event'));
  final dynamic handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  final int port = handle.port as int;
  try {
    out['signUp'] = (await post(port, '/auth/sign-up', <String, Object?>{'email': 'ada@bank.test', 'password': password}))['status'];
    final List<int> failures = <int>[];
    for (int i = 0; i < 5; i++) {
      failures.add((await post(port, '/auth/sign-in',
          <String, Object?>{'email': 'ada@bank.test', 'password': 'not the password $i'}))['status']! as int);
    }
    out['failures'] = failures;
    // The right password, after the budget is spent: refused before it is tried.
    final Map<String, Object?> locked =
        await post(port, '/auth/sign-in', <String, Object?>{'email': 'ada@bank.test', 'password': password});
    out['locked'] = locked['status'];
    out['lockedBody'] = locked['body'];
    // A different address is not locked out by the first one's failures.
    out['other'] = (await post(port, '/auth/sign-up', <String, Object?>{'email': 'grace@bank.test', 'password': password}))['status'];
    out['otherSignIn'] = (await post(port, '/auth/sign-in', <String, Object?>{'email': 'grace@bank.test', 'password': password}))['status'];
    out['rateHits'] = (await database.query('SELECT COUNT(*) AS n FROM dv_rate_hits'))[0]['n'];
    // DV.RateLimiter counts in the same database.
    final DVRateLimit twice = DVRateLimit.perMinute(2);
    final List<bool> allowed = <bool>[
      for (int i = 0; i < 4; i++) (await DV.RateLimiter.attempt<int>('probe:key', twice, () => i)).allowed,
    ];
    out['limiterAllowed'] = allowed;
    out['limiterRows'] = (await database.query(
        "SELECT COUNT(*) AS n FROM dv_rate_hits WHERE hit_key = 'probe:key'"))[0]['n'];
    out['heard'] = heard;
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
  late Map<String, Object?> r;

  setUpAll(() async {
    final String packages = await packagesDirectory();
    final Directory project = Directory.systemTemp.createTempSync('dv_limits_');
    addTearDown(() => project.deleteSync(recursive: true));
    void write(String relative, String content) {
      File(p.join(project.path, relative))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(content);
    }

    write('pubspec.yaml', '''
name: limits_probe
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
    ).timeout(const Duration(minutes: 4));
    final String? line = const LineSplitter()
        .convert('${result.stdout}')
        .where((String l) => l.startsWith('PROBE '))
        .firstOrNull;
    if (result.exitCode != 0 || line == null) {
      fail('the probe did not run (exit ${result.exitCode}):\n${result.stdout}\n${result.stderr}');
    }
    r = jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>;
  });

  test('failed sign-ins are refused as wrong credentials until the budget is spent, then locked out before the password is tried', () {
    expect(r['signUp'], 200);
    expect(r['failures'], <Object?>[400, 400, 400, 400, 400]);
    expect(r['locked'], 429, reason: 'the right password, after five failures');
  });

  test('one address\'s failures do not lock out another', () {
    expect(r['other'], 200);
    expect(r['otherSignIn'], 200);
  });

  test('the failures are counted in the database, where a second process and a restart see them', () {
    expect((r['rateHits']! as num).toInt(), greaterThanOrEqualTo(10),
        reason: 'five failures counted per account and per source');
  });

  test('DV.RateLimiter counts in the same database and holds to its limit', () {
    expect(r['limiterAllowed'], <Object?>[true, true, false, false]);
    expect((r['limiterRows']! as num).toInt(), 2, reason: 'refused attempts are not counted');
  });

  test('the listener heard what happened, and nothing it heard carries a credential', () {
    final List<Object?> heard = r['heard']! as List<Object?>;
    final String all = heard.join('\n');
    expect(heard.where((Object? e) => '$e'.startsWith('DVRegistered')), hasLength(2));
    expect(heard.where((Object? e) => '$e'.startsWith('DVLoginFailed')), hasLength(5));
    expect(heard.where((Object? e) => '$e'.startsWith('DVLockedOut')), hasLength(1));
    expect(all, isNot(contains('not the password')));
    expect(all, isNot(contains('correct horse')));
    expect(all, isNot(contains('dvs_')));
  });
}
