// The claim, as the Studio mount serves it: the setup page, the state the
// page asks for, and the claim endpoint behind the CSRF header.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

late SqliteDVDatabaseAdapter database;
late DVAdminServer server;
late String code;
late DVSessions sessions;
late LocalAuthProvider accounts;
late Directory root;

/// Every body the mount sent, so no test forgets to look for the code.
final List<String> bodies = <String>[];

Future<(int, String, Response?)> call(
  String method,
  String path, {
  Map<String, Object?>? body,
  Map<String, String> headers = const <String, String>{},
}) async {
  final Response? response = await server.respond(Request(
    method: method,
    url: Uri.parse('http://localhost:8080$path'),
    headers: Headers(<String, String>{
      if (body != null) 'content-type': 'application/json',
      ...headers,
    }),
    bodyStream: body == null
        ? const Stream<List<int>>.empty()
        : Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
  ));
  final String text =
      utf8.decode(await response?.body?.bytes() ?? const <int>[]);
  bodies.add(text);
  return (response?.status ?? 0, text, response);
}

const Map<String, String> csrf = <String, String>{
  'x-dartvel-csrf-token': 'cccccccccccccccccccccccccccccccc',
  'sec-fetch-site': 'same-origin',
};

Future<Map<String, String>> signedInAs(String email) async {
  final AuthUser user = (await accounts.signUp(email, 'a-long-enough-password'))!;
  final DVIssuedSession issued = await sessions.create(user.id);
  return <String, String>{...csrf, 'authorization': 'Bearer ${issued.token}'};
}

void main() {
  setUp(() async {
    bodies.clear();
    database = SqliteDVDatabaseAdapter.memory();
    sessions = DVSessions();
    DVSessionAuthentication.install(sessions: sessions);
    accounts = LocalAuthProvider();
    DVAuthEndpoints.install(
        credentials: DVCredentialGuard(provider: accounts, refusalFloor: .zero));
    root = Directory.systemTemp.createTempSync('dv_claim_');
    File('${root.path}/index.html')
        .writeAsStringSync('<html><head><title>Studio</title></head><body></body></html>');
    server = DVAdminServer(
      mount: const DVAdminMount(path: '/__studio', enabled: true, requiresAuth: true),
      root: root.path,
      webRoot: root.path,
      database: database,
      claim: DVStudioClaim(database, limiter: DVRateLimiter()),
    );
    code = (await server.announceSetupCode(announce: (_) {}))!;
  });

  tearDown(() {
    // No page, answer or error the mount sent carries the code.
    for (final String body in bodies) {
      expect(body, isNot(contains(code)));
      expect(body, isNot(contains(code.replaceAll('-', ''))));
    }
    DVAuthEndpoints.uninstall();
    DVSessionAuthentication.uninstall();
    database.close();
    root.deleteSync(recursive: true);
  });

  test('the server prints the code when it starts with no owner', () async {
    expect(code, matches(RegExp(r'^[A-Z2-9]{4}(-[A-Z2-9]{4}){6}$')));
  });

  test('every page of the mount is sent to the setup while a claim is open',
      () async {
    final (int status, String _, Response? response) = await call('GET', '/__studio/');
    expect(status, 302);
    expect(response!.headers.get('location'), '/__studio/setup');
  });

  test('the setup page is a page of the app with the claim form in it, and '
      'never the code', () async {
    final (int status, String html, Response? _) = await call('GET', '/__studio/setup');
    expect(status, 200);
    expect(html, contains('<title>Studio</title>'));
    expect(html, contains('Setup code'));
    expect(html, contains('Claim Studio'));
    // The state, for the app drawing the page, read on its first frame.
    expect(html, contains('data-dv-studio-setup="claim"'));
  });

  test('the page asks where the setup stands, and is told', () async {
    final (int status, String body, Response? _) = await call('GET', '/__studio/api/setup');
    expect(status, 200);
    expect(jsonDecode(body), <String, Object?>{'state': 'claim'});
  });

  test('a claim without the CSRF header is refused, and grants nothing',
      () async {
    final Map<String, String> headers = await signedInAs('ada@oakline.test');
    final (int status, String _, Response? _) = await call(
      'POST',
      '/__studio/api/claim',
      body: <String, Object?>{'code': code},
      headers: <String, String>{
        'authorization': headers['authorization']!,
      },
    );
    expect(status, 403);
    expect(await DVStudioGrants(database).list(), isEmpty);
  });

  test('a claim sent from another site is refused, header or not', () async {
    final Map<String, String> headers = await signedInAs('ada@oakline.test');
    for (final String site in <String>['cross-site', 'same-site']) {
      final (int status, String _, Response? _) = await call(
        'POST',
        '/__studio/api/claim',
        body: <String, Object?>{'code': code},
        headers: <String, String>{...headers, 'sec-fetch-site': site},
      );
      expect(status, 403, reason: site);
    }
    expect(await DVStudioGrants(database).list(), isEmpty);
  });

  test('a claim needs an account: sign in or sign up first', () async {
    final (int status, String _, Response? _) = await call(
        'POST', '/__studio/api/claim',
        body: <String, Object?>{'code': code}, headers: csrf);
    expect(status, 401);
    expect(await DVStudioGrants(database).list(), isEmpty);
  });

  test('signing up and signing in are answered at the mount while the claim '
      'is open', () async {
    final (int up, String upBody, Response? _) = await call(
      'POST',
      '/__studio/api/auth/sign-up',
      body: <String, Object?>{'email': 'new@oakline.test', 'password': 'a-long-enough-password'},
      headers: csrf,
    );
    expect(up, 200, reason: upBody);
    final (int signIn, String signInBody, Response? _) = await call(
      'POST',
      '/__studio/api/auth/sign-in',
      body: <String, Object?>{'email': 'new@oakline.test', 'password': 'a-long-enough-password'},
      headers: csrf,
    );
    expect(signIn, 200, reason: signInBody);
  });

  test('a wrong code is refused and grants nothing', () async {
    final Map<String, String> headers = await signedInAs('mallory@oakline.test');
    final (int status, String body, Response? _) = await call(
        'POST', '/__studio/api/claim',
        body: <String, Object?>{'code': 'AAAA-BBBB'}, headers: headers);
    expect(status, 403);
    expect(body, contains('wrong_code'));
    expect(await DVStudioGrants(database).list(), isEmpty);
  });

  test('too many attempts are answered 429', () async {
    final Map<String, String> headers = await signedInAs('mallory@oakline.test');
    int last = 0;
    for (int i = 0; i <= DVStudioClaim.defaultAttemptLimit.maxAttempts; i++) {
      (last, _, _) = await call('POST', '/__studio/api/claim',
          body: <String, Object?>{'code': 'WRONG'}, headers: headers);
    }
    expect(last, 429);
  });

  test('the right code makes the account the owner, and then the claim is '
      'over', () async {
    final Map<String, String> ada = await signedInAs('ada@oakline.test');
    final (int status, String body, Response? _) = await call(
        'POST', '/__studio/api/claim',
        body: <String, Object?>{'code': code}, headers: ada);
    expect(status, 200, reason: body);
    final List<DVStudioGrant> owners = await DVStudioGrants(database).list();
    expect(owners, hasLength(1));

    // The page now says Studio has an owner, to anybody.
    final (int page, String html, Response? _) = await call('GET', '/__studio/setup');
    expect(page, 200);
    expect(html, contains('Studio already has an owner'));
    expect(html, isNot(contains('Setup code')));
    expect(html, contains('data-dv-studio-setup="owned"'));
    final (int _, String state, Response? _) = await call('GET', '/__studio/api/setup');
    expect(jsonDecode(state), <String, Object?>{'state': 'owned'});

    // A second claim, even with the same code, is refused.
    final Map<String, String> bob = await signedInAs('bob@oakline.test');
    final (int again, String againBody, Response? _) = await call(
        'POST', '/__studio/api/claim',
        body: <String, Object?>{'code': code}, headers: bob);
    expect(again, 409);
    expect(againBody, contains('already has an owner'));
    expect(await DVStudioGrants(database).list(), hasLength(1));

    // And the mount is back to its sign-in for a stranger.
    final (int stranger, String _, Response? redirect) = await call('GET', '/__studio/');
    expect(stranger, 302);
    expect(redirect!.headers.get('location'), startsWith('/__studio/login'));
  });

  test('after a restart with an owner the server prints nothing and the '
      'claim stays shut', () async {
    await DVStudioGrants(database).grant('u-owner');
    final List<String> printed = <String>[];
    expect(await server.announceSetupCode(announce: printed.add), isNull);
    expect(printed, isEmpty);
    final Map<String, String> ada = await signedInAs('ada@oakline.test');
    final (int status, String _, Response? _) = await call(
        'POST', '/__studio/api/claim',
        body: <String, Object?>{'code': code}, headers: ada);
    expect(status, 409);
  });

  test('a development server with its own grant issues no code', () async {
    final DVAdminServer dev = DVAdminServer(
      mount: const DVAdminMount(path: '/__studio', enabled: true, requiresAuth: true),
      root: root.path,
      webRoot: root.path,
      database: SqliteDVDatabaseAdapter.memory(),
      devGrant: const DVStudioDevGrant('a-development-grant-token-of-length'),
    );
    expect(await dev.announceSetupCode(announce: (_) {}), isNull);
  });
}
