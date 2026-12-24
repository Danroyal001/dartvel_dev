// Signing in with an external OAuth 2.0 provider: DVExternalSignIn's start and
// callback routes, against a fake provider.
//
// The failures worth testing are the ones that still end signed in:
//  * login CSRF: a callback whose state is not the one this browser started
//    (no cookie, another browser's cookie, a replayed state) signs nobody in;
//  * account takeover by e-mail: a provider account whose address matches a
//    local account that is not linked to it is refused, never merged;
//  * an open redirect through `return`;
//  * the PKCE verifier or a token reaching the browser, or the provider's
//    error text echoed back;
//  * a second factor skipped because the sign-in did not use a password;
//  * a second account opened for a person who signs in twice.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:test/test.dart';

const String _secret = 'client-secret-0123456789';

/// A provider that issues codes and answers token and user-info requests,
/// recording what it was sent.
class FakeProvider {
  final Map<String, ({String challenge, String redirect, String subject})> codes =
      <String, ({String challenge, String redirect, String subject})>{};
  final List<DVHttpRequest> received = <DVHttpRequest>[];
  final Map<String, String> tokens = <String, String>{};
  Map<String, Map<String, Object?>> people = <String, Map<String, Object?>>{
    '42': <String, Object?>{'sub': '42', 'name': 'Ada Obi', 'email': 'ada@example.com'},
    '43': <String, Object?>{'sub': '43', 'name': 'Bola', 'email': 'owner@example.com'},
    '44': <String, Object?>{'sub': '44', 'name': 'No Mail'},
  };
  bool failTokens = false;
  int issued = 0;

  final DVOAuth2Config config = DVOAuth2Config(
    clientId: 'app-client',
    clientSecret: _secret,
    authorizationEndpoint: Uri.parse('https://id.example/w360-auth/authorize'),
    tokenEndpoint: Uri.parse('https://id.example/wp-json/w360-auth/v1/token'),
    userInfoEndpoint: Uri.parse('https://id.example/wp-json/w360-auth/v1/userinfo'),
    redirectUri: Uri.parse('https://app.example/auth/external/360/callback'),
    scopes: const <String>['profile', 'email'],
  );

  /// What the provider's own authorize page does once [subject] approves.
  String approve(Uri authorizeUrl, String subject) {
    final Map<String, String> q = authorizeUrl.queryParameters;
    final String code = 'code-${issued++}';
    codes[code] = (challenge: q['code_challenge']!, redirect: q['redirect_uri']!, subject: subject);
    return code;
  }

  Future<DVHttpResponse> send(DVHttpRequest request) async {
    received.add(request);
    if (request.url == config.tokenEndpoint) {
      final Map<String, String> form = Uri.splitQueryString(utf8.decode(request.body));
      final issuedCode = codes.remove(form['code']);
      if (failTokens ||
          issuedCode == null ||
          form['client_secret'] != _secret ||
          form['redirect_uri'] != issuedCode.redirect ||
          DVOAuth2Client.codeChallengeFor(form['code_verifier'] ?? '') != issuedCode.challenge) {
        return const DVHttpResponse(
            statusCode: 400,
            body: '{"error":"invalid_grant","error_description":"secret detail <script>"}');
      }
      final String token = 'at-${tokens.length}';
      tokens[token] = issuedCode.subject;
      return DVHttpResponse(
          statusCode: 200,
          body: jsonEncode(<String, Object?>{
            'access_token': token,
            'token_type': 'Bearer',
            'expires_in': 300,
            'scope': 'profile email',
          }));
    }
    if (request.url == config.userInfoEndpoint) {
      final String? subject = tokens[(request.headers['authorization'] ?? '').replaceFirst('Bearer ', '')];
      if (subject == null) return const DVHttpResponse(statusCode: 401, body: '');
      return DVHttpResponse(statusCode: 200, body: jsonEncode(people[subject]));
    }
    return const DVHttpResponse(statusCode: 404, body: '');
  }
}

class _AlwaysTotp extends DVSecondFactors {
  _AlwaysTotp()
      : super(
          store: DVDatabaseSecondFactorStore(MemoryDVDatabaseAdapter()),
          cipher: DVFieldCipher.secure(DVFieldKeyring(<DVFieldKey>[
            DVFieldKey('k1', Uint8List.fromList(List<int>.generate(32, (int i) => i))),
          ])),
          issuer: 'App',
        );

  @override
  Future<bool> hasTotp(String userId) async => true;
}

/// One browser: keeps the cookies it is given.
class Browser {
  Browser({this.origin = 'http://localhost:8080'});

  final String origin;
  final Map<String, String> cookies = <String, String>{};

  Request get(String pathAndQuery) => Request(
        method: 'GET',
        url: Uri.parse('$origin$pathAndQuery'),
        headers: Headers(<String, String>{
          'sec-fetch-mode': 'navigate',
          if (cookies.isNotEmpty)
            'cookie': cookies.entries.map((MapEntry<String, String> e) => '${e.key}=${e.value}').join('; '),
        }),
        bodyStream: const Stream<List<int>>.empty(),
      );

  void keep(Response response) {
    for (final String line in setCookies(response)) {
      final String pair = line.split(';').first;
      final int equals = pair.indexOf('=');
      final String name = pair.substring(0, equals);
      final String value = pair.substring(equals + 1);
      if (value.isEmpty || line.contains('Max-Age=0')) {
        cookies.remove(name);
      } else {
        cookies[name] = value;
      }
    }
  }
}

List<String> setCookies(Response response) => response.headers.getAll('set-cookie').toList();

String location(Response response) => response.headers.get('location') ?? '';

void main() {
  group('on tenant subdomains', tenantSubdomains);
  late FakeProvider provider;
  late DVDatabaseAuthProvider accounts;
  late DVSessions sessions;
  late MemoryDVDatabaseAdapter database;

  setUp(() {
    provider = FakeProvider();
    database = MemoryDVDatabaseAdapter();
    accounts = DVDatabaseAuthProvider(database, hasher: DVPasswordHasher(iterations: 1000));
    sessions = DVSessions();
    DVSessionAuthentication.install(sessions: sessions);
    DVAuthEndpoints.install(
      credentials: DVCredentialGuard(provider: accounts, refusalFloor: Duration.zero),
    );
    DVExternalSignIn.reset();
    DVExternalSignIn.useStore(DVDatabaseExternalIdentityStore(database));
    DVExternalSignIn.register(DVExternalProvider(
      id: '360',
      label: 'Sign in with 360',
      config: provider.config,
      transport: provider.send,
    ));
  });

  tearDown(() {
    DVExternalSignIn.reset();
    DVAuthEndpoints.uninstall();
    DVSessionAuthentication.uninstall();
  });

  /// Starts in [browser]; answers the provider's authorize URL.
  Future<Uri> start(Browser browser, {String query = ''}) async {
    final Response started =
        await DVExternalSignIn.start(browser.get('/auth/external/360/start$query'), '360');
    expect(started.status, 303);
    browser.keep(started);
    return Uri.parse(location(started));
  }

  Future<Response> finish(Browser browser, Uri authorize, String subject) async {
    final String code = provider.approve(authorize, subject);
    final String state = authorize.queryParameters['state']!;
    final Response back = await DVExternalSignIn.callback(
        browser.get('/auth/external/360/callback?code=$code&state=$state'), '360');
    browser.keep(back);
    return back;
  }

  Future<String?> signedInAs(Browser browser) async {
    final String? token = DVSessionAuthentication.installed!.cookie.read(
        browser.cookies.entries.map((MapEntry<String, String> e) => '${e.key}=${e.value}').join('; '),
        development: true);
    if (token == null) return null;
    final DVSession? session = (await sessions.check(token)).session;
    return session == null || session.mfaPending ? null : session.userId;
  }

  test('start sends the browser to the provider with PKCE S256 and a state bound by cookie',
      () async {
    final Browser browser = Browser();
    final Uri authorize = await start(browser, query: '?return=%2Fapp%2Fdeals');
    expect(authorize.host, 'id.example');
    expect(authorize.path, '/w360-auth/authorize');
    final Map<String, String> q = authorize.queryParameters;
    expect(q['response_type'], 'code');
    expect(q['client_id'], 'app-client');
    expect(q['redirect_uri'], 'https://app.example/auth/external/360/callback');
    expect(q['code_challenge_method'], 'S256');
    expect(q['code_challenge'], isNotEmpty);
    expect(q['scope'], 'profile email');
    expect(q.containsKey('client_secret'), isFalse);
    expect(q.containsKey('code_verifier'), isFalse);
    expect(browser.cookies['dv_external_state'], q['state'],
        reason: 'the state is carried by this browser and nobody else');
  });

  test('the state cookie is __Host-, Secure, HttpOnly and Lax over https', () async {
    final Response started = await DVExternalSignIn.start(
        Browser(origin: 'https://app.example').get('/auth/external/360/start'), '360');
    final String cookie = setCookies(started).single;
    expect(cookie, startsWith('__Host-dv_external_state='));
    expect(cookie, contains('Secure'));
    expect(cookie, contains('HttpOnly'));
    expect(cookie, contains('SameSite=Lax'));
    expect(cookie, contains('Path=/'));
    expect(cookie, isNot(contains('Domain=')));
  });

  test('a first sign-in opens an account, links it, signs in and returns', () async {
    final Browser browser = Browser();
    final List<DVExternalSignInResult> seen = <DVExternalSignInResult>[];
    DVExternalSignIn.onSignedIn((DVExternalSignInResult r) async => seen.add(r));
    final Response back = await finish(browser, await start(browser, query: '?return=/app'), '42');
    expect(back.status, 303);
    expect(location(back), '/app');
    final String? userId = await signedInAs(browser);
    expect(userId, isNotNull);
    final AuthUser? user = await accounts.userById(userId!);
    expect(user!.email, 'ada@example.com');
    expect(user.name, 'Ada Obi');
    expect(browser.cookies.containsKey('dv_external_state'), isFalse,
        reason: 'the state cookie is spent');
    expect(seen.single.accountCreated, isTrue);
    expect(seen.single.newlyLinked, isTrue);
    expect(seen.single.profile.subject, '42');
    final List<DVExternalIdentity> links = await DVExternalSignIn.identitiesOf(userId);
    expect(links.single.providerId, '360');
    expect(links.single.subject, '42');
  });

  test('a second sign-in finds the same account by subject, not a new one', () async {
    final Browser first = Browser();
    await finish(first, await start(first), '42');
    final String? before = await signedInAs(first);
    // The provider now reports another address: the link is the subject.
    provider.people['42'] = <String, Object?>{'sub': '42', 'name': 'Ada', 'email': 'new@example.com'};
    final Browser second = Browser();
    await finish(second, await start(second), '42');
    expect(await signedInAs(second), before);
    expect(await accounts.userByEmail('new@example.com'), isNull);
  });

  test('an address a local account already has is refused, never merged', () async {
    final AuthUser owner = (await accounts.signUp('owner@example.com', 'correct horse battery'))!;
    final Browser browser = Browser();
    final Response back = await finish(browser, await start(browser), '43');
    expect(back.status, 303);
    expect(location(back), '/login?external_error=email_in_use');
    expect(await signedInAs(browser), isNull);
    expect(await DVExternalSignIn.identitiesOf(owner.id), isEmpty);
  });

  test('signed in already, the provider account is connected to this account', () async {
    final AuthUser owner = (await accounts.signUp('owner@example.com', 'correct horse battery'))!;
    final Browser browser = Browser();
    final DVIssuedSession issued = await sessions.create(owner.id);
    browser.cookies['dv_session'] = issued.token;
    expect(await signedInAs(browser), owner.id, reason: 'the test browser is signed in');
    final Response back = await finish(browser, await start(browser, query: '?return=/account'), '43');
    expect(location(back), '/account');
    expect((await DVExternalSignIn.identitiesOf(owner.id)).single.subject, '43');
    // And from now on 360 alone signs this person in.
    final Browser later = Browser();
    await finish(later, await start(later), '43');
    expect(await signedInAs(later), owner.id);
  });

  test('a callback with no state cookie (another browser, login CSRF) signs nobody in', () async {
    final Browser attacker = Browser();
    final Uri authorize = await start(attacker);
    final String code = provider.approve(authorize, '42');
    final Browser victim = Browser();
    final Response back = await DVExternalSignIn.callback(
        victim.get('/auth/external/360/callback?code=$code&state=${authorize.queryParameters['state']}'),
        '360');
    expect(location(back), '/login?external_error=state_mismatch');
    expect(setCookies(back).where((String c) => c.startsWith('dv_session=') && !c.contains('Max-Age=0')),
        isEmpty);
    expect(provider.received, isEmpty, reason: 'no code is exchanged for a forged callback');
  });

  test('a state is spent once: replaying the callback is refused', () async {
    final Browser browser = Browser();
    final Uri authorize = await start(browser);
    final String state = authorize.queryParameters['state']!;
    final String code = provider.approve(authorize, '42');
    final String carried = browser.cookies['dv_external_state']!;
    final Response first = await DVExternalSignIn.callback(
        browser.get('/auth/external/360/callback?code=$code&state=$state'), '360');
    expect(first.status, 303);
    browser.cookies['dv_external_state'] = carried;
    final Response again = await DVExternalSignIn.callback(
        browser.get('/auth/external/360/callback?code=$code&state=$state'), '360');
    expect(location(again), '/login?external_error=state_mismatch');
  });

  test('a state older than the pending lifetime is refused', () async {
    DateTime now = DateTime.utc(2026, 12, 23, 12);
    DVExternalSignIn.clock = () => now;
    final Browser browser = Browser();
    final Uri authorize = await start(browser);
    now = now.add(DVExternalSignIn.pendingLifetime + const Duration(seconds: 1));
    final Response back = await finish(browser, authorize, '42');
    expect(location(back), '/login?external_error=state_mismatch');
    expect(await signedInAs(browser), isNull);
  });

  test('a refused exchange says provider_failed and nothing the provider said', () async {
    provider.failTokens = true;
    final Browser browser = Browser();
    final Response back = await finish(browser, await start(browser), '42');
    expect(location(back), '/login?external_error=provider_failed');
    expect(location(back), isNot(contains('script')));
    expect(await signedInAs(browser), isNull);
  });

  test('the person cancelling at the provider is cancelled, not an error page', () async {
    final Browser browser = Browser();
    final Uri authorize = await start(browser);
    final Response back = await DVExternalSignIn.callback(
        browser.get('/auth/external/360/callback?error=access_denied&state=${authorize.queryParameters['state']}'),
        '360');
    expect(location(back), '/login?external_error=cancelled');
  });

  test('the token exchange carries the verifier and the secret in the form body', () async {
    final Browser browser = Browser();
    await finish(browser, await start(browser), '42');
    final DVHttpRequest exchange = provider.received.first;
    expect(exchange.url, provider.config.tokenEndpoint);
    final Map<String, String> form = Uri.splitQueryString(utf8.decode(exchange.body));
    expect(form['grant_type'], 'authorization_code');
    expect(form['client_id'], 'app-client');
    expect(form['client_secret'], _secret);
    expect(form['code_verifier'], hasLength(greaterThanOrEqualTo(43)));
    final DVHttpRequest userInfo = provider.received[1];
    expect(userInfo.method, 'GET');
    expect(userInfo.headers['authorization'], startsWith('Bearer at-'));
  });

  test('return is same-origin only', () async {
    for (final String evil in <String>[
      'https://evil.example/',
      '//evil.example/',
      '/\\evil.example',
      'javascript:alert(1)',
      'app',
    ]) {
      final Browser browser = Browser();
      final Response back = await finish(
          browser, await start(browser, query: '?return=${Uri.encodeQueryComponent(evil)}'), '42');
      expect(location(back), '/', reason: evil);
    }
    expect(DVExternalSignIn.safeReturn('/app?tab=1'), '/app?tab=1');
  });

  test('an account with a second factor gets a session that authenticates nothing yet', () async {
    DVAuthEndpoints.install(
      credentials: DVCredentialGuard(provider: accounts, refusalFloor: Duration.zero),
      secondFactors: _AlwaysTotp(),
    );
    final Browser browser = Browser();
    final Response back = await finish(browser, await start(browser, query: '?return=/app'), '42');
    expect(location(back), startsWith('/login?second_factor=1'));
    expect(Uri.parse(location(back)).queryParameters['return'], '/app');
    expect(await signedInAs(browser), isNull, reason: 'mfa pending is not signed in');
  });

  test('no e-mail from the provider: no account', () async {
    final Browser browser = Browser();
    final Response back = await finish(browser, await start(browser), '44');
    expect(location(back), '/login?external_error=no_email');
  });

  test('an application hook can refuse, with its own code', () async {
    DVExternalSignIn.onSignedIn((DVExternalSignInResult r) async {
      throw const DVExternalSignInRefusal('not_invited');
    });
    final Browser browser = Browser();
    final Response back = await finish(browser, await start(browser), '42');
    expect(location(back), '/login?external_error=not_invited');
    expect(await signedInAs(browser), isNull);
  });

  test('the sign-in page errors go to is configurable', () async {
    DVExternalSignIn.useSignInPage('/sign-in');
    final Response back = await DVExternalSignIn.callback(
        Browser().get('/auth/external/360/callback?code=x&state=y'), '360');
    expect(location(back), '/sign-in?external_error=state_mismatch');
    expect(() => DVExternalSignIn.useSignInPage('https://evil.example/'), throwsArgumentError);
  });

  test('an unknown provider is 404; the list names the registered ones', () async {
    expect((await DVExternalSignIn.start(Browser().get('/auth/external/x/start'), 'x')).status, 404);
    expect((await DVExternalSignIn.callback(Browser().get('/auth/external/x/callback'), 'x')).status,
        404);
    final Response listed = await DVExternalSignIn.list(Browser().get('/auth/external'));
    final Map<String, Object?> body =
        jsonDecode(utf8.decode(await listed.body!.bytes())) as Map<String, Object?>;
    expect(body['providers'], <Object?>[
      <String, Object?>{'id': '360', 'label': 'Sign in with 360', 'start': '/auth/external/360/start', 'available': true},
    ]);
    expect(DVExternalSignIn.startPath('360', returnTo: '/app'), '/auth/external/360/start?return=%2Fapp');
    expect(DVExternalSignIn.startPath('360', returnTo: 'https://evil.example'),
        '/auth/external/360/start');
  });

  test('starts are limited per source', () async {
    DVExternalSignIn.startsPerSource = 3;
    for (int i = 0; i < 3; i++) {
      expect((await DVExternalSignIn.start(Browser().get('/auth/external/360/start'), '360')).status,
          303);
    }
    expect((await DVExternalSignIn.start(Browser().get('/auth/external/360/start'), '360')).status,
        429);
  });

  group('a provider that is not ready', () {
    late int checks;
    late bool up;
    late DateTime now;
    final Uri discovery = Uri.parse('https://id.example/wp-json/w360-auth/v1/discovery');

    setUp(() {
      checks = 0;
      up = false;
      now = DateTime.utc(2026, 12, 23, 12);
      DVExternalSignIn.clock = () => now;
      DVExternalSignIn.register(DVExternalProvider(
        id: '360',
        label: 'Sign in with 360',
        config: provider.config,
        availabilityUrl: discovery,
        transport: (DVHttpRequest request) async {
          if (request.url == discovery) {
            checks++;
            expect(request.method, 'GET');
            return DVHttpResponse(statusCode: up ? 200 : 404, body: up ? '{}' : '');
          }
          return provider.send(request);
        },
      ));
    });

    test('start does not send anybody to a dead page', () async {
      final Response started =
          await DVExternalSignIn.start(Browser().get('/auth/external/360/start'), '360');
      expect(started.status, 303);
      expect(location(started), '/login?external_error=provider_unavailable');
      expect(setCookies(started), isEmpty, reason: 'nothing was started');
    });

    test('the answer is cached: a minute while down, ten while up', () async {
      expect(await DVExternalSignIn.available('360'), isFalse);
      expect(await DVExternalSignIn.available('360'), isFalse);
      expect(checks, 1);
      up = true;
      now = now.add(const Duration(seconds: 61));
      expect(await DVExternalSignIn.available('360'), isTrue);
      expect(checks, 2);
      up = false;
      now = now.add(const Duration(minutes: 9));
      expect(await DVExternalSignIn.available('360'), isTrue, reason: 'still cached');
      now = now.add(const Duration(minutes: 2));
      expect(await DVExternalSignIn.available('360'), isFalse);
      expect(checks, 3);
    });

    test('up, it starts as usual', () async {
      up = true;
      final Response started =
          await DVExternalSignIn.start(Browser().get('/auth/external/360/start'), '360');
      expect(Uri.parse(location(started)).host, 'id.example');
    });

    test('a check that hangs or throws counts as down', () async {
      DVExternalSignIn.availabilityTimeout = const Duration(milliseconds: 50);
      DVExternalSignIn.register(DVExternalProvider(
        id: 'slow',
        label: 'Slow',
        config: provider.config,
        availabilityUrl: discovery,
        transport: (DVHttpRequest request) =>
            Future<DVHttpResponse>.delayed(const Duration(seconds: 5),
                () => const DVHttpResponse(statusCode: 200, body: '{}')),
      ));
      DVExternalSignIn.register(DVExternalProvider(
        id: 'broken',
        label: 'Broken',
        config: provider.config,
        availabilityUrl: discovery,
        transport: (DVHttpRequest request) async => throw StateError('no route'),
      ));
      expect(await DVExternalSignIn.available('slow'), isFalse);
      expect(await DVExternalSignIn.available('broken'), isFalse);
    });

    test('the list says whether each provider is available', () async {
      final Response listed = await DVExternalSignIn.list(Browser().get('/auth/external'));
      final Map<String, Object?> body =
          jsonDecode(utf8.decode(await listed.body!.bytes())) as Map<String, Object?>;
      expect((body['providers']! as List<Object?>).single,
          containsPair('available', false));
    });

    test('with no availability URL a provider is always available', () async {
      DVExternalSignIn.register(DVExternalProvider(
          id: 'plain', label: 'Plain', config: provider.config, transport: provider.send));
      expect(await DVExternalSignIn.available('plain'), isTrue);
      expect(await DVExternalSignIn.available('nobody'), isFalse);
    });
  });

  test('without a store the routes refuse rather than sign in', () async {
    DVExternalSignIn.reset();
    DVExternalSignIn.register(DVExternalProvider(
        id: '360', label: '360', config: provider.config, transport: provider.send));
    final Response started =
        await DVExternalSignIn.start(Browser().get('/auth/external/360/start'), '360');
    expect(location(started), '/login?external_error=not_configured');
  });

  test('a provider id must be a path segment and the config must have user info', () {
    expect(
        () => DVExternalProvider(id: '../x', label: 'x', config: provider.config),
        throwsArgumentError);
    expect(
        () => DVExternalProvider(
            id: 'x',
            label: 'x',
            config: DVOAuth2Config(
              clientId: 'c',
              authorizationEndpoint: Uri.parse('https://id.example/a'),
              tokenEndpoint: Uri.parse('https://id.example/t'),
              redirectUri: Uri.parse('https://app.example/cb'),
            )),
        throwsArgumentError);
  });
}

// Sign in with an external provider on a tenant's subdomain (hotel-dv's
// "Sign in with 360" on grand.app.example). The provider sends everybody back
// to the one callback registered with it, on the bare host, where the state
// cookie set on the tenant's host is not sent: every sign-in that started on
// a tenant failed with state_mismatch, and had it gone through, the person
// would have been signed in (and joined, by the application's hook) on the
// bare site rather than on their tenant.
void tenantSubdomains() {
  late FakeProvider provider;
  late DVSessions sessions;
  late MemoryDVDatabaseAdapter database;

  setUp(() {
    provider = FakeProvider();
    database = MemoryDVDatabaseAdapter();
    sessions = DVSessions();
    DVSessionAuthentication.install(sessions: sessions);
    DVAuthEndpoints.install(
      credentials: DVCredentialGuard(
          provider: DVDatabaseAuthProvider(database,
              hasher: DVPasswordHasher(iterations: 1000)),
          refusalFloor: Duration.zero),
    );
    DVExternalSignIn.reset();
    DVExternalSignIn.useStore(DVDatabaseExternalIdentityStore(database));
    DVExternalSignIn.register(DVExternalProvider(
      id: '360',
      label: 'Sign in with 360',
      config: provider.config,
      transport: provider.send,
    ));
  });

  tearDown(() {
    DVExternalSignIn.reset();
    DVAuthEndpoints.uninstall();
    DVSessionAuthentication.uninstall();
    DVTenants.reset();
  });

  // As the generated routes call them: inside the request's tenant scope.
  Future<Response> route(Request request,
          Future<Response> Function(Request, String) handler) =>
      dvWithRequestTenant(request, () => handler(request, '360'));

  test('a sign-in started on a tenant comes back to the tenant, signed in there',
      () async {
    // One person, one browser: a cookie jar per host, as browsers keep
    // host-only cookies.
    final Browser onTenant = Browser(origin: 'https://grand.app.example');
    final Browser onSite = Browser(origin: 'https://app.example');
    final List<String> tenantsSeen = <String>[];
    DVExternalSignIn.onSignedIn((DVExternalSignInResult r) async =>
        tenantsSeen.add(const DVTenants().currentTenant));

    final Response started = await route(
        onTenant.get('/auth/external/360/start?return=/rooms'),
        DVExternalSignIn.start);
    onTenant.keep(started);
    final Uri authorize = Uri.parse(location(started));
    expect(authorize.queryParameters['redirect_uri'],
        'https://app.example/auth/external/360/callback',
        reason: 'the provider knows one callback');

    final String code = provider.approve(authorize, '42');
    final String state = authorize.queryParameters['state']!;
    final Response atSite = await route(
        onSite.get('/auth/external/360/callback?code=$code&state=$state'),
        DVExternalSignIn.callback);
    expect(atSite.status, 303);
    expect(location(atSite),
        'https://grand.app.example/auth/external/360/callback?code=$code&state=$state');
    expect(setCookies(atSite).where((String c) => c.contains('dv_session')),
        isEmpty, reason: 'nobody is signed in on the bare site');

    final Uri forwarded = Uri.parse(location(atSite));
    final Response atTenant = await route(
        onTenant.get('${forwarded.path}?${forwarded.query}'),
        DVExternalSignIn.callback);
    onTenant.keep(atTenant);
    expect(atTenant.status, 303);
    expect(location(atTenant), '/rooms');
    expect(tenantsSeen, <String>['grand'],
        reason: "the application's hook runs as the tenant it started on");
    final String? token = DVSessionAuthentication.installed!.cookie.read(
        onTenant.cookies.entries
            .map((MapEntry<String, String> e) => '${e.key}=${e.value}')
            .join('; '),
        development: false);
    final DVSession? session = token == null ? null : (await sessions.check(token)).session;
    expect(session?.tenant, 'grand');
  });

  test('a forwarded callback in a browser that did not start it signs nobody in',
      () async {
    // Login CSRF across hosts: somebody else's code and state, opened in
    // this browser, has no state cookie on the tenant's host to match.
    final Browser attacker = Browser(origin: 'https://grand.app.example');
    final Browser victim = Browser(origin: 'https://grand.app.example');
    final Response started = await route(
        attacker.get('/auth/external/360/start'), DVExternalSignIn.start);
    final Uri authorize = Uri.parse(location(started));
    final String code = provider.approve(authorize, '42');
    final String state = authorize.queryParameters['state']!;

    final Response atSite = await route(
        Browser(origin: 'https://app.example')
            .get('/auth/external/360/callback?code=$code&state=$state'),
        DVExternalSignIn.callback);
    final Uri forwarded = Uri.parse(location(atSite));
    final Response atTenant = await route(
        victim.get('${forwarded.path}?${forwarded.query}'),
        DVExternalSignIn.callback);

    expect(location(atTenant), contains('external_error=state_mismatch'));
  });

  test('only a subdomain of the callback host is sent the code', () async {
    // The host a start was made on is the request's; a made-up Host header
    // must not become where the provider's code is forwarded.
    final Browser elsewhere = Browser(origin: 'https://evil.example');
    final Response started = await route(
        elsewhere.get('/auth/external/360/start'), DVExternalSignIn.start);
    final Uri authorize = Uri.parse(location(started));
    final String code = provider.approve(authorize, '42');
    final String state = authorize.queryParameters['state']!;

    final Response atSite = await route(
        Browser(origin: 'https://app.example')
            .get('/auth/external/360/callback?code=$code&state=$state'),
        DVExternalSignIn.callback);

    expect(location(atSite), isNot(contains('evil.example')));
    expect(location(atSite), contains('external_error=state_mismatch'));
  });
}
