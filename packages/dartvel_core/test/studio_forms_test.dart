// The Forms screen changes the spam protection every form has without a
// rebuild, kept as one record of Studio's settings.
//
// The silent failures worth a test:
//  * a setting saved but not put in place until the next deploy;
//  * a secret written into the settings, where anyone with a backup reads it;
//  * a challenge saved that this server cannot run, so every form breaks at
//    the next start;
//  * a new table for one record, beside the settings table Studio has;
//  * a restart that forgets what was saved.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Request _request(String method, String path, {Object? json}) => Request(
      method: method,
      url: Uri.parse('http://localhost:8080$path'),
      headers: Headers(<String, String>{
        if (json != null) 'content-type': 'application/json',
        'x-dartvel-csrf-token': 'abcdefghijklmnopqrstuvwxyz012345',
      }),
      bodyStream: json == null
          ? const Stream<List<int>>.empty()
          : Stream<List<int>>.value(utf8.encode(jsonEncode(json))),
    );

void main() {
  late Directory root;
  late MemoryDVDatabaseAdapter database;

  DVAdminServer server() => DVAdminServer(
        mount: const DVAdminMount(path: '/__studio', enabled: true, requiresAuth: true),
        root: root.path,
        authenticated: (Request _) async => true,
        database: database,
        environment: const <String, String>{'TURNSTILE_SECRET': 'shh'},
      );

  Future<(int, Map<String, Object?>)> call(DVAdminServer on, String method,
      {Object? json}) async {
    final Response response =
        (await on.respond(_request(method, '/__studio/api/forms', json: json)))!;
    return (
      response.status,
      (jsonDecode(utf8.decode(await response.body!.bytes())) as Map)
          .cast<String, Object?>(),
    );
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('dartvel_studio_forms_');
    File('${root.path}/index.html').writeAsStringSync('<title>Studio</title>');
    addTearDown(() => root.deleteSync(recursive: true));
    database = MemoryDVDatabaseAdapter();
    DVFormProtection.configure(DVFormsConfig.read(<String, Object?>{'minimumSeconds': 3}),
        environment: const <String, String>{});
    addTearDown(DVFormProtection.uninstall);
  });

  test('reads what the project asked for until Studio saves something',
      () async {
    final (int status, Map<String, Object?> body) = await call(server(), 'GET');
    expect(status, 200);
    expect(body['saved'], isNull);
    expect((body['effective']! as Map)['minimumSeconds'], 3);
    expect(body['providers'], containsAll(<String>['turnstile', 'hcaptcha', 'recaptcha']));
  });

  test('a saved setting is in place at once, and kept as one settings record',
      () async {
    final DVAdminServer studio = server();
    final (int status, Map<String, Object?> body) = await call(studio, 'PUT',
        json: <String, Object?>{
          'minimumSeconds': 5,
          'challenge': <String, Object?>{
            'provider': 'turnstile',
            'siteKey': '0x4AAA',
            'secret': r'${TURNSTILE_SECRET}',
          },
        });
    expect(status, 200, reason: '$body');
    expect(DVFormProtection.installed!.stamps.minimumTime, const Duration(seconds: 5));
    expect(DVFormProtection.installed!.challenge, isNotNull);
    final List<Map<String, Object?>> rows = await database.query(
        'SELECT * FROM $dvStudioSettingsTable WHERE key = ?', <Object?>['forms']);
    expect(rows, hasLength(1));
    expect('${rows.single['value']}', isNot(contains('shh')),
        reason: 'the variable is named, the secret never kept');
  });

  test('a secret written out, or one this server does not have, is refused '
      'and nothing changes', () async {
    final DVAdminServer studio = server();
    final (int written, Map<String, Object?> why) = await call(studio, 'PUT',
        json: <String, Object?>{
          'challenge': <String, Object?>{
            'provider': 'hcaptcha',
            'siteKey': 'site',
            'secret': 'the-secret-itself',
          },
        });
    expect(written, 400);
    expect('${why['message']}', contains('environment variable'));
    final (int missing, Map<String, Object?> named) = await call(studio, 'PUT',
        json: <String, Object?>{
          'challenge': <String, Object?>{
            'provider': 'hcaptcha',
            'siteKey': 'site',
            'secret': r'${HCAPTCHA_SECRET}',
          },
        });
    expect(missing, 400);
    expect('${named['message']}', contains('HCAPTCHA_SECRET'));
    expect(DVFormProtection.installed!.stamps.minimumTime, const Duration(seconds: 3));
    expect((await call(studio, 'GET')).$2['saved'], isNull);
  });

  test('removed, the project\'s settings come back', () async {
    final DVAdminServer studio = server();
    await call(studio, 'PUT', json: <String, Object?>{'spamProtection': false});
    expect(DVFormProtection.installed!.enabled, isFalse);
    final (int status, Map<String, Object?> body) = await call(studio, 'DELETE');
    expect(status, 200);
    expect(body['saved'], isNull);
    expect(DVFormProtection.installed!.enabled, isTrue);
    expect(DVFormProtection.installed!.stamps.minimumTime, const Duration(seconds: 3));
  });

  test('a server that starts again puts the saved setting back in place',
      () async {
    await call(server(), 'PUT', json: <String, Object?>{'minimumSeconds': 7});
    // A new process: the project's settings, then Studio's on top.
    DVFormProtection.configure(DVFormsConfig.read(<String, Object?>{'minimumSeconds': 3}),
        environment: const <String, String>{});
    final DVAdminServer restarted = server();
    await restarted.respond(_request('GET', '/__studio/api/access'));
    expect(DVFormProtection.installed!.stamps.minimumTime, const Duration(seconds: 7));
  });
}
