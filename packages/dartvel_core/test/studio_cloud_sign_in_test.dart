// Studio opened from Dartvel Cloud: "Open in Studio" signs the person in.
//
// Cloud signs a 60-second, single-use ES256 token for one person and one app
// and sends the browser to <origin>/__studio/cloud-sign-in?dvsso=<token>.
// The app holds only Cloud's public key. A token that verifies finds or
// creates the person by address, grants them Studio and starts a session; a
// token that does not -- another key, issuer, origin or app, expired, used
// twice -- lands on Studio's sign-in with a plain notice. Either way the
// answer is a redirect, so the token leaves the address bar.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'package:pointycastle/export.dart';
import 'package:test/test.dart';

const DVAdminMount _mount = DVAdminMount(
  path: '/__studio',
  enabled: true,
  requiresAuth: true,
);

const String _cloud = 'https://cloud.example';
const String _origin = 'https://shop.example';
const String _slug = 'shop';

final ECDomainParameters _curve = ECDomainParameters('prime256v1');

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

BigInt _bigInt(List<int> bytes) {
  BigInt result = BigInt.zero;
  for (final int byte in bytes) {
    result = (result << 8) | BigInt.from(byte);
  }
  return result;
}

List<int> _fixed(BigInt value) {
  final Uint8List bytes = Uint8List(32);
  BigInt remaining = value;
  for (int index = 31; index >= 0; index--) {
    bytes[index] = (remaining & BigInt.from(0xff)).toInt();
    remaining = remaining >> 8;
  }
  return bytes;
}

/// Cloud's side, as `DVCloudStudioSsoIssuer` in dartvel_cloud signs.
class _CloudIssuer {
  _CloudIssuer(int seed)
      : _privateKey = _bigInt(List<int>.generate(32, (int i) => (i * 7 + seed) & 0xff)) %
                (_curve.n - BigInt.one) +
            BigInt.one;

  final BigInt _privateKey;

  /// As Cloud's `GET /api/sso/key` publishes it.
  String get publicKey => _b64((_curve.G * _privateKey)!.getEncoded(false));

  String mint({
    String issuer = _cloud,
    String audience = _origin,
    String app = _slug,
    String email = 'maker@example.com',
    DateTime? now,
    int lifetimeSeconds = 60,
    String? id,
  }) {
    final int issuedAt = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch ~/ 1000;
    final Random random = Random.secure();
    final String payload = _b64(utf8.encode(jsonEncode(<String, Object?>{
      'v': 1,
      'iss': issuer,
      'aud': audience,
      'app': app,
      'acct': 'acme',
      'sub': 'usr_1',
      'email': email,
      'iat': issuedAt,
      'exp': issuedAt + lifetimeSeconds,
      'jti': id ??
          List<String>.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
              .join(),
    })));
    final String signed = 'dvsso.$payload';
    final ECDSASigner signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64))
      ..init(true, PrivateKeyParameter<ECPrivateKey>(ECPrivateKey(_privateKey, _curve)));
    final ECSignature signature =
        signer.generateSignature(Uint8List.fromList(ascii.encode(signed))) as ECSignature;
    return '$signed.${_b64(<int>[..._fixed(signature.r), ..._fixed(signature.s)])}';
  }
}

Request _get(String pathAndQuery, {String host = 'shop.example', Map<String, String>? headers}) =>
    Request(
      method: 'GET',
      // A server builds the URL from the address it bound; the browser's own
      // host is the Host header.
      url: Uri.parse('http://0.0.0.0:8080$pathAndQuery'),
      headers: Headers(<String, String>{'host': host, ...?headers}),
      bodyStream: const Stream<List<int>>.empty(),
    );

void main() {
  final _CloudIssuer cloud = _CloudIssuer(1);
  late Directory web;
  late SqliteDVDatabaseAdapter database;
  late DVDatabaseAuthProvider accounts;
  late DVStudioGrants grants;
  late DVAdminServer server;

  DVStudioCloudSignIn signIn({String? audience}) => DVStudioCloudSignIn.fromEnvironment(
        <String, String>{
          DVStudioCloudSignIn.issuerVariable: _cloud,
          DVStudioCloudSignIn.keyVariable: cloud.publicKey,
          DVStudioCloudSignIn.appVariable: _slug,
          DVStudioCloudSignIn.audienceVariable: ?audience,
        },
        database: database,
      )!;

  setUp(() {
    web = Directory.systemTemp.createTempSync('dartvel_cloud_sign_in_');
    File('${web.path}/index.html').writeAsStringSync(
        '<!doctype html><html><head><title>Shop</title></head><body></body></html>');
    addTearDown(() => web.deleteSync(recursive: true));
    database = SqliteDVDatabaseAdapter.memory();
    accounts = DVDatabaseAuthProvider(database);
    DVSessionAuthentication.install(sessions: DVSessions());
    DVAuthEndpoints.install(credentials: DVCredentialGuard(provider: accounts, refusalFloor: .zero));
    grants = DVStudioGrants(database)..install();
    server = DVAdminServer(
      mount: _mount,
      root: web.path,
      webRoot: web.path,
      database: database,
      cloudSignIn: signIn(),
    );
  });

  tearDown(() {
    DVAuthEndpoints.uninstall();
    DVSessionAuthentication.uninstall();
    DVAuthAuthorization.reset();
  });

  /// The session cookie a response set, as a browser sends it back.
  String cookieOf(Response response) => response.headers
      .getAll('set-cookie')
      .where((String cookie) => !cookie.contains('Max-Age=0'))
      .map((String cookie) => cookie.split(';').first)
      .join('; ');

  Future<bool> granted(String cookie) async {
    final Response? access =
        await server.respond(_get('/__studio/api/access', headers: <String, String>{'cookie': cookie}));
    return (jsonDecode(utf8.decode(await access!.body!.bytes())) as Map)['granted'] == true;
  }

  void expectRefused(Response? response) {
    expect(response?.status, 302);
    expect(response!.headers.get('location'), '/__studio/login?notice=cloud-sign-in');
    expect(response.headers.get('set-cookie'), isNull);
    expect(response.headers.get('cache-control'), 'no-store');
  }

  test('a token from Cloud creates the person, grants Studio, signs them in '
      'and drops the token from the address', () async {
    final Response? response =
        await server.respond(_get('/__studio/cloud-sign-in?dvsso=${cloud.mint()}'));

    expect(response?.status, 302);
    expect(response!.headers.get('location'), '/__studio/');
    expect(response.headers.get('cache-control'), 'no-store');
    final String cookie = cookieOf(response);
    expect(cookie, isNotEmpty);
    final AuthUser? person = await accounts.userByEmail('maker@example.com');
    expect(person, isNotNull);
    expect(await grants.isGranted(person!.id), isTrue);
    expect(await granted(cookie), isTrue);
    // And Studio itself opens for that browser.
    final Response? studio =
        await server.respond(_get('/__studio/', headers: <String, String>{'cookie': cookie}));
    expect(studio?.status, 200);
  });

  test('a person who already has an account is signed in as that account', () async {
    final AuthUser? existing = await accounts.signUp('maker@example.com', 'a-long-enough-password-1');

    final Response? response =
        await server.respond(_get('/__studio/cloud-sign-in?dvsso=${cloud.mint()}'));

    expect(response?.status, 302);
    expect(response!.headers.get('location'), '/__studio/');
    expect(await grants.isGranted(existing!.id), isTrue);
    expect((await grants.list()).map((DVStudioGrant grant) => grant.userId), <String>[existing.id]);
    // Their password still signs them in: nothing about the account changed.
    expect((await accounts.signIn('maker@example.com', 'a-long-enough-password-1'))?.id, existing.id);
  });

  test('a token works once', () async {
    final String token = cloud.mint();
    expect((await server.respond(_get('/__studio/cloud-sign-in?dvsso=$token')))!
        .headers.get('location'), '/__studio/');

    expectRefused(await server.respond(_get('/__studio/cloud-sign-in?dvsso=$token')));
  });

  test('a token is refused when signed by another key', () async {
    expectRefused(await server.respond(
        _get('/__studio/cloud-sign-in?dvsso=${_CloudIssuer(2).mint()}')));
    expect(await accounts.userByEmail('maker@example.com'), isNull);
  });

  test('a token is refused for another issuer, origin or app', () async {
    expectRefused(await server.respond(
        _get('/__studio/cloud-sign-in?dvsso=${cloud.mint(issuer: 'https://other-cloud.example')}')));
    expectRefused(await server.respond(
        _get('/__studio/cloud-sign-in?dvsso=${cloud.mint(audience: 'https://other.example')}')));
    expectRefused(await server.respond(
        _get('/__studio/cloud-sign-in?dvsso=${cloud.mint(app: 'other')}')));
    // The right token at the wrong host is a token for another origin.
    expectRefused(await server.respond(
        _get('/__studio/cloud-sign-in?dvsso=${cloud.mint()}', host: 'evil.example')));
    expect(await accounts.userByEmail('maker@example.com'), isNull);
  });

  test('an expired token is refused, with ten seconds of clock skew allowed', () async {
    final DateTime now = DateTime.now();
    expectRefused(await server.respond(_get(
        '/__studio/cloud-sign-in?dvsso=${cloud.mint(now: now.subtract(const Duration(seconds: 75)))}')));
    expect(
        (await server.respond(_get(
                '/__studio/cloud-sign-in?dvsso=${cloud.mint(now: now.subtract(const Duration(seconds: 65)))}')))!
            .headers
            .get('location'),
        '/__studio/');
  });

  test('a token from the future, or claiming a long life, is refused', () async {
    expectRefused(await server.respond(_get(
        '/__studio/cloud-sign-in?dvsso=${cloud.mint(now: DateTime.now().add(const Duration(minutes: 2)))}')));
    expectRefused(await server.respond(
        _get('/__studio/cloud-sign-in?dvsso=${cloud.mint(lifetimeSeconds: 3600)}')));
  });

  test('a missing, tampered or garbage token is refused without a stack trace', () async {
    final String token = cloud.mint();
    final List<String> parts = token.split('.');
    final String forged =
        '${parts[0]}.${_b64(utf8.encode(jsonEncode(<String, Object?>{'v': 1, 'email': 'attacker@example.com'})))}.${parts[2]}';
    for (final String query in <String>['', '?dvsso=', '?dvsso=nonsense', '?dvsso=$forged', '?dvsso=a.b.c']) {
      expectRefused(await server.respond(_get('/__studio/cloud-sign-in$query')));
    }
    expect(await accounts.userByEmail('attacker@example.com'), isNull);
  });

  test('the configured public origin is the audience when a proxy hides the host', () async {
    server = DVAdminServer(
      mount: _mount,
      root: web.path,
      webRoot: web.path,
      database: database,
      cloudSignIn: signIn(audience: '$_origin/'),
    );
    expect(
        (await server.respond(_get('/__studio/cloud-sign-in?dvsso=${cloud.mint()}', host: '127.0.0.1:8740')))!
            .headers
            .get('location'),
        '/__studio/');
  });

  test('the sign-in page a refused token lands on says so in words', () async {
    final Response? page = await server.respond(_get('/__studio/login?notice=cloud-sign-in'));
    expect(page?.status, 200);
    final String html = utf8.decode(await page!.body!.bytes());
    expect(html, contains('<p role="alert">'));
    expect(html, contains('did not sign you in'));
    final Response? plain = await server.respond(_get('/__studio/login'));
    expect(utf8.decode(await plain!.body!.bytes()), isNot(contains('did not sign you in')));
  });

  group('not configured', () {
    test('any of the three variables missing turns the route off', () {
      final Map<String, String> full = <String, String>{
        DVStudioCloudSignIn.issuerVariable: _cloud,
        DVStudioCloudSignIn.keyVariable: cloud.publicKey,
        DVStudioCloudSignIn.appVariable: _slug,
      };
      expect(DVStudioCloudSignIn.fromEnvironment(full), isNotNull);
      for (final String name in full.keys) {
        expect(DVStudioCloudSignIn.fromEnvironment(<String, String>{...full}..remove(name)), isNull,
            reason: name);
      }
      expect(
          DVStudioCloudSignIn.fromEnvironment(
              <String, String>{...full, DVStudioCloudSignIn.keyVariable: 'not-a-key'}),
          isNull);
    });

    test('the route answers as a page under the mount does for a stranger', () async {
      server = DVAdminServer(mount: _mount, root: web.path, webRoot: web.path, database: database);
      final Response? response =
          await server.respond(_get('/__studio/cloud-sign-in?dvsso=${cloud.mint()}'));
      // Sent to the sign-in like any other page, with nobody signed in.
      expect(response?.status, 302);
      expect(response!.headers.get('location'), startsWith('/__studio/login?from='));
      expect(response.headers.get('set-cookie'), isNull);
      expect(await accounts.userByEmail('maker@example.com'), isNull);
    });
  });

  group('the replay store in the database', () {
    test('a token id is refused on a second claim, by every store over the '
        'same database, until it expires', () async {
      final DateTime now = DateTime.utc(2026, 12, 3, 12);
      final DateTime until = now.add(const Duration(seconds: 70));
      final DVStudioCloudSignInDatabaseReplayStore first = DVStudioCloudSignInDatabaseReplayStore(database);
      final DVStudioCloudSignInDatabaseReplayStore second = DVStudioCloudSignInDatabaseReplayStore(database);

      expect(await first.claim('jti-1', until, now: now), isTrue);
      expect(await second.claim('jti-1', until, now: now), isFalse);
      expect(await second.claim('jti-2', until, now: now), isTrue);
      // Once expired, it is forgotten.
      expect(await first.claim('jti-1', until, now: until.add(const Duration(seconds: 1))), isTrue);
    });
  });
}
