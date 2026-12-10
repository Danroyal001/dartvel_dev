import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const String _secret = 'k1-secret-that-is-at-least-thirty-two-chars-long';
const String _otherSecret = 'k2-another-secret-that-is-long-enough-to-use';

void main() {
  late DateTime now;
  late DVSignedRoutes routes;
  late DVMemorySignedRouteStore store;

  DVSignedRoutes build({DVSigningKeys? keys, DVSignedRouteStore? usedStore}) =>
      DVSignedRoutes(
        keys: keys ?? DVSigningKeys.single(_secret),
        store: usedStore ?? store,
        clock: () => now,
      );

  setUp(() {
    now = DateTime.utc(2026, 12, 10, 12);
    store = DVMemorySignedRouteStore(clock: () => now);
    routes = build();
  });

  /// [link] with one query parameter replaced, added or removed.
  String withParameter(String link, String name, String? value) {
    final Uri uri = Uri.parse(link);
    final List<MapEntry<String, String>> entries = <MapEntry<String, String>>[
      for (final MapEntry<String, List<String>> e in uri.queryParametersAll.entries)
        if (e.key != name) for (final String v in e.value) MapEntry<String, String>(e.key, v),
      if (value != null) MapEntry<String, String>(name, value),
    ];
    return uri
        .replace(
          query: entries
              .map((MapEntry<String, String> e) =>
                  '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
              .join('&'),
        )
        .toString();
  }

  group('signing a route', () {
    test('keeps the path and the route\'s own query, and adds an expiry, a key id and a signature', () {
      final String link = routes.sign('/verify-email?token=abc',
          expires: const Duration(hours: 24));
      final Uri uri = Uri.parse(link);
      expect(uri.path, '/verify-email');
      expect(uri.queryParameters['token'], 'abc');
      expect(uri.queryParameters[DVSignedRoutes.signatureParameter], isNotEmpty);
      expect(uri.queryParameters[DVSignedRoutes.keyParameter], 'k1');
      expect(
        int.parse(uri.queryParameters[DVSignedRoutes.expiresParameter]!),
        now.add(const Duration(hours: 24)).millisecondsSinceEpoch ~/ 1000,
      );
    });

    test('the signature is URL-safe and not the key', () {
      final String link =
          routes.sign('/x', expires: const Duration(minutes: 5));
      final String signature =
          Uri.parse(link).queryParameters[DVSignedRoutes.signatureParameter]!;
      expect(signature, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
      expect(link, isNot(contains(_secret)));
    });

    test('with an origin the link is absolute', () {
      final DVSignedRoutes absolute = DVSignedRoutes(
        keys: DVSigningKeys.single(_secret),
        origin: Uri.parse('https://example.com'),
        clock: () => now,
      );
      expect(
        absolute.sign('/verify-email?token=1', expires: const Duration(hours: 1)),
        startsWith('https://example.com/verify-email?'),
      );
    });

    test('the same route signed twice gives different links only when once is asked for', () {
      final String a = routes.sign('/x', expires: const Duration(hours: 1));
      final String b = routes.sign('/x', expires: const Duration(hours: 1));
      expect(a, b, reason: 'a plain link is a pure function of route and expiry');
      final String c = routes.sign('/x', expires: const Duration(hours: 1), once: true);
      final String d = routes.sign('/x', expires: const Duration(hours: 1), once: true);
      expect(c, isNot(d), reason: 'each once link has its own nonce, so each is spent separately');
    });

    test('refuses a lifetime that is not positive or longer than the maximum', () {
      expect(() => routes.sign('/x', expires: Duration.zero), throwsArgumentError);
      expect(() => routes.sign('/x', expires: const Duration(seconds: -5)),
          throwsArgumentError);
      expect(() => routes.sign('/x', expires: const Duration(days: 400)),
          throwsArgumentError);
    });

    test('refuses a route that is not a path on this application', () {
      for (final String route in <String>[
        'https://evil.example/x',
        '//evil.example/x',
        'x',
        '',
        '/\\evil.example',
        '/x#fragment',
      ]) {
        expect(() => routes.sign(route, expires: const Duration(hours: 1)),
            throwsArgumentError, reason: route);
      }
    });

    test('refuses a route that already carries a parameter of its own that a signature owns', () {
      expect(
        () => routes.sign('/x?dv_sig=1', expires: const Duration(hours: 1)),
        throwsArgumentError,
      );
      expect(
        () => routes.sign('/x?dv_exp=1', expires: const Duration(hours: 1)),
        throwsArgumentError,
      );
    });
  });

  group('verifying', () {
    test('a good link verifies, and gives back the route and its parameters without the signature material', () async {
      final String link = routes.sign('/verify-email?token=abc&to=a%20b',
          expires: const Duration(hours: 1));
      final DVSignedRouteResult result = await routes.verify(link);
      expect(result.isValid, isTrue);
      expect(result.failure, isNull);
      expect(result.path, '/verify-email');
      expect(result.parameters, <String, String>{'token': 'abc', 'to': 'a b'});
      expect(result.expiresAt, now.add(const Duration(hours: 1)));
      expect(result.once, isFalse);
    });

    test('verifies a bare path and query as a request carries it, and an absolute link', () async {
      final String link =
          routes.sign('/p?x=1', expires: const Duration(hours: 1));
      expect((await routes.verify(link)).isValid, isTrue);
      expect((await routes.verify('https://anywhere.example$link')).isValid, isTrue);
      expect((await routes.verify(Uri.parse(link))).isValid, isTrue);
    });

    test('a link that is not once verifies as often as it is followed', () async {
      final String link = routes.sign('/p', expires: const Duration(hours: 1));
      for (int i = 0; i < 5; i++) {
        expect((await routes.verify(link)).isValid, isTrue);
      }
    });

    test('is refused at its expiry, not after it', () async {
      final String link = routes.sign('/p', expires: const Duration(minutes: 10));
      now = now.add(const Duration(minutes: 10)).subtract(const Duration(seconds: 1));
      expect((await routes.verify(link)).isValid, isTrue);
      now = now.add(const Duration(seconds: 1));
      final DVSignedRouteResult result = await routes.verify(link);
      expect(result.isValid, isFalse);
      expect(result.failure, DVSignedRouteFailure.expired);
    });

    test('a link for another method is refused', () async {
      final String link = routes.sign('/p', expires: const Duration(hours: 1));
      final DVSignedRouteResult result = await routes.verify(link, method: 'POST');
      expect(result.failure, DVSignedRouteFailure.badSignature);
    });

    test('a link signed for POST verifies for POST', () async {
      final String link =
          routes.sign('/p', expires: const Duration(hours: 1), method: 'POST');
      expect((await routes.verify(link, method: 'POST')).isValid, isTrue);
      expect((await routes.verify(link)).isValid, isFalse);
    });
  });

  group('tampering', () {
    late String link;
    setUp(() {
      link = routes.sign('/account/delete?token=abc', expires: const Duration(hours: 1));
    });

    Future<void> refused(String tampered, DVSignedRouteFailure failure, {String? reason}) async {
      final DVSignedRouteResult result = await routes.verify(tampered);
      expect(result.isValid, isFalse, reason: reason);
      expect(result.failure, failure, reason: reason);
    }

    test('a different path', () => refused(link.replaceFirst('/account/delete', '/account/profile'),
        DVSignedRouteFailure.badSignature));

    test('a changed parameter', () => refused(withParameter(link, 'token', 'abd'),
        DVSignedRouteFailure.badSignature));

    test('an added parameter', () => refused(withParameter(link, 'admin', '1'),
        DVSignedRouteFailure.badSignature));

    test('a removed parameter', () => refused(withParameter(link, 'token', null),
        DVSignedRouteFailure.badSignature));

    test('a longer expiry', () async {
      final int expires = int.parse(
          Uri.parse(link).queryParameters[DVSignedRoutes.expiresParameter]!);
      await refused(withParameter(link, DVSignedRoutes.expiresParameter, '${expires + 86400}'),
          DVSignedRouteFailure.badSignature);
    });

    test('a signature with one character changed', () async {
      final String signature =
          Uri.parse(link).queryParameters[DVSignedRoutes.signatureParameter]!;
      final String flipped =
          '${signature.substring(0, 10)}${signature[10] == 'A' ? 'B' : 'A'}${signature.substring(11)}';
      await refused(withParameter(link, DVSignedRoutes.signatureParameter, flipped),
          DVSignedRouteFailure.badSignature);
    });

    test('a signature that is the wrong length, empty, or not base64', () async {
      for (final String signature in <String>['', 'short', 'A' * 400, '!!!!' * 11]) {
        await refused(withParameter(link, DVSignedRoutes.signatureParameter, signature),
            DVSignedRouteFailure.badSignature, reason: signature);
      }
    });

    test('no signature at all', () => refused(withParameter(link, DVSignedRoutes.signatureParameter, null),
        DVSignedRouteFailure.malformed));

    test('no expiry', () => refused(withParameter(link, DVSignedRoutes.expiresParameter, null),
        DVSignedRouteFailure.malformed));

    test('an expiry that is not a number', () => refused(
        withParameter(link, DVSignedRoutes.expiresParameter, 'tomorrow'), DVSignedRouteFailure.malformed));

    test('a plain route nobody signed', () => refused('/account/delete?token=abc',
        DVSignedRouteFailure.malformed));

    test('a second signature appended, which a lenient parser would read first or last', () async {
      final String valid = Uri.parse(link).queryParameters[DVSignedRoutes.signatureParameter]!;
      await refused('$link&${DVSignedRoutes.signatureParameter}=$valid',
          DVSignedRouteFailure.malformed, reason: 'duplicate dv_sig');
      await refused('$link&${DVSignedRoutes.expiresParameter}=9999999999',
          DVSignedRouteFailure.malformed, reason: 'duplicate dv_exp');
    });

    test('a repeated route parameter', () => refused('$link&token=evil',
        DVSignedRouteFailure.badSignature));

    test('input that is not a link at all never throws', () async {
      for (final String junk in <String>[
        '',
        '%',
        '/p?%zz=1',
        ':::',
        '/p?dv_exp=1&dv_kid=&dv_sig=',
        '\u0000',
        '/p?${'a=1&' * 5000}',
      ]) {
        final DVSignedRouteResult result = await routes.verify(junk);
        expect(result.isValid, isFalse, reason: junk);
      }
    });

    test('the same route signed by a different deployment', () async {
      final DVSignedRoutes other = build(keys: DVSigningKeys.single(_otherSecret));
      final String foreign = other.sign('/account/delete?token=abc', expires: const Duration(hours: 1));
      await refused(foreign, DVSignedRouteFailure.badSignature);
    });

    test('the signature is compared over its whole length in constant time', () async {
      final String signature =
          Uri.parse(link).queryParameters[DVSignedRoutes.signatureParameter]!;
      DVSecretHash.debugLastCompared = 0;
      await routes.verify(withParameter(link, DVSignedRoutes.signatureParameter,
          'A${signature.substring(1)}'));
      expect(DVSecretHash.debugLastCompared, signature.length,
          reason: 'a first-character mismatch must still examine every character');
    });
  });

  group('once', () {
    test('verifies the first time and is refused after', () async {
      final String link = routes.sign('/reset?token=t', expires: const Duration(hours: 1), once: true);
      final DVSignedRouteResult first = await routes.verify(link);
      expect(first.isValid, isTrue);
      expect(first.once, isTrue);
      final DVSignedRouteResult second = await routes.verify(link);
      expect(second.failure, DVSignedRouteFailure.alreadyUsed);
    });

    test('checking without consuming leaves it usable, and sees that it was used once it was', () async {
      final String link = routes.sign('/reset', expires: const Duration(hours: 1), once: true);
      expect((await routes.verify(link, consume: false)).isValid, isTrue);
      expect((await routes.verify(link, consume: false)).isValid, isTrue);
      expect((await routes.verify(link)).isValid, isTrue);
      expect((await routes.verify(link, consume: false)).failure,
          DVSignedRouteFailure.alreadyUsed);
    });

    test('a bad signature never spends it', () async {
      final String link = routes.sign('/reset?token=t', expires: const Duration(hours: 1), once: true);
      final String broken = withParameter(link, 'token', 'u');
      expect((await routes.verify(broken)).isValid, isFalse);
      expect((await routes.verify(link)).isValid, isTrue,
          reason: 'forging a request must not burn the real link');
    });

    test('an expired link never spends it', () async {
      final String link = routes.sign('/reset', expires: const Duration(minutes: 1), once: true);
      now = now.add(const Duration(minutes: 2));
      expect((await routes.verify(link)).failure, DVSignedRouteFailure.expired);
      expect(store.recordCount, 0);
    });

    test('removing the nonce to make a once link reusable breaks the signature', () async {
      final String link = routes.sign('/reset', expires: const Duration(hours: 1), once: true);
      await routes.verify(link);
      final String stripped = withParameter(link, DVSignedRoutes.nonceParameter, null);
      expect((await routes.verify(stripped)).isValid, isFalse);
    });

    test('two once links for the same route are spent separately', () async {
      final String a = routes.sign('/reset', expires: const Duration(hours: 1), once: true);
      final String b = routes.sign('/reset', expires: const Duration(hours: 1), once: true);
      expect((await routes.verify(a)).isValid, isTrue);
      expect((await routes.verify(b)).isValid, isTrue);
      expect((await routes.verify(a)).isValid, isFalse);
    });

    test('of many concurrent requests with one link, exactly one gets through', () async {
      final String link = routes.sign('/reset', expires: const Duration(hours: 1), once: true);
      final List<DVSignedRouteResult> results = await Future.wait(
          <Future<DVSignedRouteResult>>[for (int i = 0; i < 25; i++) routes.verify(link)]);
      expect(results.where((DVSignedRouteResult r) => r.isValid), hasLength(1));
    });

    test('the record holds a hash, never the nonce or the signature', () async {
      final String link = routes.sign('/reset', expires: const Duration(hours: 1), once: true);
      await routes.verify(link);
      final Uri uri = Uri.parse(link);
      for (final String key in store.recordKeys) {
        expect(key, isNot(contains(uri.queryParameters[DVSignedRoutes.nonceParameter]!)));
        expect(key, isNot(contains(uri.queryParameters[DVSignedRoutes.signatureParameter]!)));
      }
      expect(store.recordCount, 1);
    });

    test('the record is kept until the link would have expired, and swept after', () async {
      final String link = routes.sign('/reset', expires: const Duration(hours: 1), once: true);
      await routes.verify(link);
      now = now.add(const Duration(minutes: 59));
      expect(await store.purge(), 0);
      expect((await routes.verify(link)).failure, DVSignedRouteFailure.alreadyUsed);
      now = now.add(const Duration(minutes: 2));
      expect(await store.purge(), 1);
      expect((await routes.verify(link)).failure, DVSignedRouteFailure.expired,
          reason: 'after the sweep it is expired, so it still cannot be replayed');
    });
  });

  group('once, in a database shared by several processes', () {
    test('a second process sees what the first spent, and concurrent claims across both give one winner', () async {
      final MemoryDVDatabaseAdapter database = MemoryDVDatabaseAdapter();
      final DVSignedRoutes first = build(usedStore: DVDatabaseSignedRouteStore(database, clock: () => now));
      final DVSignedRoutes second = build(usedStore: DVDatabaseSignedRouteStore(database, clock: () => now));
      final String link = first.sign('/reset', expires: const Duration(hours: 1), once: true);
      final List<DVSignedRouteResult> results = await Future.wait(<Future<DVSignedRouteResult>>[
        for (int i = 0; i < 10; i++) (i.isEven ? first : second).verify(link),
      ]);
      expect(results.where((DVSignedRouteResult r) => r.isValid), hasLength(1));
      expect((await second.verify(link)).failure, DVSignedRouteFailure.alreadyUsed);
    });

    test('purge removes only what has expired', () async {
      final MemoryDVDatabaseAdapter database = MemoryDVDatabaseAdapter();
      final DVDatabaseSignedRouteStore databaseStore =
          DVDatabaseSignedRouteStore(database, clock: () => now);
      final DVSignedRoutes shared = build(usedStore: databaseStore);
      final String shortLink = shared.sign('/a', expires: const Duration(minutes: 1), once: true);
      final String longLink = shared.sign('/b', expires: const Duration(hours: 1), once: true);
      await shared.verify(shortLink);
      await shared.verify(longLink);
      now = now.add(const Duration(minutes: 5));
      expect(await databaseStore.purge(), 1);
      expect((await shared.verify(longLink)).failure, DVSignedRouteFailure.alreadyUsed);
    });

    test('the table the framework makes is one every server accepts', () async {
      final MemoryDVDatabaseAdapter database = MemoryDVDatabaseAdapter();
      final DVSignedRoutes shared =
          build(usedStore: DVDatabaseSignedRouteStore(database, clock: () => now));
      final String link = shared.sign('/a', expires: const Duration(hours: 1), once: true);
      await shared.verify(link);
      // dvEnsureFrameworkTable refuses TEXT in a key, untyped columns and
      // REAL on every adapter; reaching here means it accepted the table.
      expect(await database.query('SELECT COUNT(*) AS n FROM dv_signed_route_uses'), isNotEmpty);
    });
  });

  group('key rotation', () {
    test('a link signed before a rotation still verifies while its key is retired, and new links use the new key', () async {
      final String before = routes.sign('/p', expires: const Duration(hours: 1));
      final DVSignedRoutes rotated = build(
        keys: DVSigningKeys.single(_secret).rotate(
          DVSigningKey(id: 'k2', secret: _otherSecret),
        ),
      );
      expect((await rotated.verify(before)).isValid, isTrue);
      final String after = rotated.sign('/p', expires: const Duration(hours: 1));
      expect(Uri.parse(after).queryParameters[DVSignedRoutes.keyParameter], 'k2');
      expect((await rotated.verify(after)).isValid, isTrue);
      expect((await routes.verify(after)).failure, DVSignedRouteFailure.unknownKey,
          reason: 'a process that has not been given the new key cannot vouch for it');
    });

    test('once the old key is dropped its links stop verifying', () async {
      final String before = routes.sign('/p', expires: const Duration(hours: 1));
      final DVSignedRoutes dropped = build(
        keys: DVSigningKeys(
            current: DVSigningKey(id: 'k2', secret: _otherSecret)),
      );
      expect((await dropped.verify(before)).failure, DVSignedRouteFailure.unknownKey);
    });

    test('a link claiming a known key id but signed with another key is a bad signature', () async {
      final DVSignedRoutes forged = build(
          keys: DVSigningKeys.single(_otherSecret, id: 'k1'));
      final String link = forged.sign('/p', expires: const Duration(hours: 1));
      expect((await routes.verify(link)).failure, DVSignedRouteFailure.badSignature);
    });

    test('a once link spent under the old key stays spent after a rotation', () async {
      final String link = routes.sign('/reset', expires: const Duration(hours: 1), once: true);
      expect((await routes.verify(link)).isValid, isTrue);
      final DVSignedRoutes rotated = build(
        keys: DVSigningKeys.single(_secret)
            .rotate(DVSigningKey(id: 'k2', secret: _otherSecret)),
      );
      expect((await rotated.verify(link)).failure, DVSignedRouteFailure.alreadyUsed);
    });

    test('rotating to an id already in use is refused', () {
      expect(
        () => DVSigningKeys.single(_secret)
            .rotate(DVSigningKey(id: 'k1', secret: _otherSecret)),
        throwsArgumentError,
      );
    });
  });

  group('keys', () {
    test('a secret shorter than thirty-two characters is refused', () {
      expect(() => DVSigningKey(id: 'k1', secret: 'short'), throwsArgumentError);
      expect(() => DVSigningKeys.single('short'), throwsArgumentError);
    });

    test('an id that is not a short token is refused, so it is safe in a URL', () {
      expect(() => DVSigningKey(id: 'a b', secret: _secret), throwsArgumentError);
      expect(() => DVSigningKey(id: '', secret: _secret), throwsArgumentError);
      expect(() => DVSigningKey(id: 'x' * 40, secret: _secret), throwsArgumentError);
    });

    test('are read from the environment: the first is current, the rest only verify', () {
      final DVSigningKeys keys = DVSigningKeys.fromEnvironment(<String, String>{
        'DARTVEL_SIGNING_KEYS': '2026b:$_otherSecret,2026a:$_secret',
      })!;
      expect(keys.current.id, '2026b');
      expect(keys.find('2026a')?.secret, _secret);
      expect(keys.find('missing'), isNull);
    });

    test('a bare secret in the environment is the one current key', () {
      final DVSigningKeys keys = DVSigningKeys.fromEnvironment(
          <String, String>{'DARTVEL_SIGNING_KEYS': _secret})!;
      expect(keys.current.id, 'k1');
      expect(keys.current.secret, _secret);
    });

    test('nothing in the environment is no keys, and a weak one is a refusal that names the variable', () {
      expect(DVSigningKeys.fromEnvironment(<String, String>{}), isNull);
      expect(
        () => DVSigningKeys.fromEnvironment(
            <String, String>{'DARTVEL_SIGNING_KEYS': 'id:short'}),
        throwsA(isA<StateError>().having(
            (StateError e) => e.message, 'message', contains('DARTVEL_SIGNING_KEYS'))),
      );
    });

    test('keys never print their secret', () {
      expect(DVSigningKey(id: 'k1', secret: _secret).toString(), isNot(contains(_secret)));
      expect(DVSigningKeys.single(_secret).toString(), isNot(contains(_secret)));
    });

    test('a key kept in the database is made once, shared by every process, and survives a rotation', () async {
      final MemoryDVDatabaseAdapter database = MemoryDVDatabaseAdapter();
      final DVSigningKeys first = await DVDatabaseSigningKeys(database).load();
      final DVSigningKeys second = await DVDatabaseSigningKeys(database).load();
      expect(second.current.id, first.current.id);
      expect(second.current.secret, first.current.secret);
      final DVSigningKeys rotated = await DVDatabaseSigningKeys(database).rotate();
      expect(rotated.current.id, isNot(first.current.id));
      expect(rotated.find(first.current.id), isNotNull);
      final DVSigningKeys again = await DVDatabaseSigningKeys(database).load();
      expect(again.current.id, rotated.current.id);
    });

    test('a server with no keys refuses to sign, naming what to set', () {
      DVSignedRoutes.uninstall();
      expect(
        () => DVSignedRoutes.current,
        throwsA(isA<StateError>().having(
            (StateError e) => e.message, 'message', contains('DARTVEL_SIGNING_KEYS'))),
      );
    });

    test('installed routes are the ones the framework signs with', () {
      DVSignedRoutes.install(routes);
      addTearDown(DVSignedRoutes.uninstall);
      expect(DVSignedRoutes.current, same(routes));
    });
  });
}
