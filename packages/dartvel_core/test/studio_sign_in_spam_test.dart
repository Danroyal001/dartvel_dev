// Studio's sign-in is a form like the application's own, so it is checked
// like the application's own sign-in: a filled honeypot or a forged stamp is
// refused before a password is tried. Without this the one form that guards
// the whole admin was the one form a bot could hammer with no proof at all.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Request _post(String path, Map<String, String> headers) => Request(
      method: 'POST',
      url: Uri.parse('http://localhost:8080$path'),
      headers: Headers(<String, String>{
        'content-type': 'application/json',
        'sec-fetch-mode': 'cors',
        'origin': 'http://localhost:8080',
        'x-dartvel-csrf-token': 'token',
        'cookie': 'dartvel_csrf=token',
        ...headers,
      }),
      bodyStream: Stream<List<int>>.value(utf8.encode(
          jsonEncode(<String, String>{'email': 'a@b.c', 'password': 'pw'}))),
    );

void main() {
  late Directory root;
  late DVAdminServer server;

  setUp(() {
    root = Directory.systemTemp.createTempSync('dartvel_sign_in_spam_');
    File('${root.path}/index.html').writeAsStringSync('<title>Studio</title>');
    addTearDown(() => root.deleteSync(recursive: true));
    server = DVAdminServer(
      mount: const DVAdminMount(path: '/__studio', enabled: true, requiresAuth: true),
      root: root.path,
      webRoot: root.path,
      authenticated: (Request _) async => false,
      database: MemoryDVDatabaseAdapter(),
    );
    DVFormProtection.install(DVFormProtection(
        stamps: DVFormStamps(keys: DVSigningKeys.single('k' * 40))));
    addTearDown(DVFormProtection.uninstall);
  });

  Future<Response?> signIn(Map<String, String> headers) =>
      server.respond(_post('/__studio/api/auth/sign-in', headers));

  test('a filled honeypot is refused before the password is tried', () async {
    final Response? reply = await signIn(<String, String>{
      DVFormProtection.trapHeader: 'http://spam.example',
    });
    expect(reply?.status, 422);
    expect(await utf8.decodeStream(reply!.body!.stream), contains('form_refused'));
  });

  test('a forged stamp is refused', () async {
    final Response? reply = await signIn(<String, String>{
      DVFormProtection.stampHeader: 'forged',
      DVFormProtection.trapHeader: '',
    });
    expect(reply?.status, 422);
  });

  test('a sign-in with a good stamp goes on to the password check', () async {
    final String stamp = DVFormProtection.installed!.stamps.issue();
    final Response? reply = await signIn(<String, String>{
      DVFormProtection.stampHeader: stamp,
      DVFormProtection.trapHeader: '',
    });
    expect(reply?.status, isNot(422),
        reason: 'no minimum time on a sign-in: a password manager is fast');
  });
}
