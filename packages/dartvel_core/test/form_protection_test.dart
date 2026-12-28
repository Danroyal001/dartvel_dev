import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart' show DVFormProof, dvFormProofHeaders, dvRunWithFormProof;
import 'package:test/test.dart';

/// A request as the generated server hands one to the form protection.
Request formRequest({
  Map<String, String> headers = const <String, String>{},
  bool browser = true,
}) =>
    Request(
      method: 'POST',
      url: Uri.parse('http://localhost:8080/api/auth/sign-up'),
      headers: Headers(<String, String>{
        'content-type': 'application/json',
        if (browser) 'sec-fetch-mode': 'cors',
        if (browser) 'origin': 'http://localhost:8080',
        ...headers,
      }),
      bodyStream: Stream<List<int>>.value(utf8.encode('{}')),
    );

Future<Map<String, Object?>> jsonOf(Response response) async =>
    jsonDecode(await utf8.decodeStream(response.body!.stream))
        as Map<String, Object?>;

void main() {
  final DVSigningKeys keys = DVSigningKeys.single('k' * 40);
  late DateTime now;
  late DVFormStamps stamps;

  setUp(() {
    now = DateTime.utc(2026, 12, 28, 12);
    stamps = DVFormStamps(keys: keys, clock: () => now);
  });

  group('DVFormStamps', () {
    test('a stamp submitted after the minimum time is accepted', () async {
      final String stamp = stamps.issue();
      now = now.add(const Duration(seconds: 3));
      final DVFormVerdict verdict = await stamps.verify(stamp);
      expect(verdict.accepted, isTrue);
    });

    test('a stamp submitted faster than a person could is refused, with a retry message', () async {
      final String stamp = stamps.issue();
      now = now.add(const Duration(milliseconds: 600));
      final DVFormVerdict verdict = await stamps.verify(stamp);
      expect(verdict.accepted, isFalse);
      expect(verdict.reason, contains('too fast'));
      expect(verdict.message, contains('try again'));
    });

    test('the minimum time is configurable', () async {
      final DVFormStamps slow = DVFormStamps(
          keys: keys, clock: () => now, minimumTime: const Duration(seconds: 10));
      final String stamp = slow.issue();
      now = now.add(const Duration(seconds: 5));
      expect((await slow.verify(stamp)).accepted, isFalse);
      now = now.add(const Duration(seconds: 6));
      expect((await slow.verify(slow.issue())).accepted, isFalse,
          reason: 'a fresh stamp is too fast again');
    });

    test('a tampered stamp is refused', () async {
      final String stamp = stamps.issue();
      now = now.add(const Duration(seconds: 3));
      final List<String> parts = stamp.split('.');
      // Move the issue time back an hour, keeping the signature.
      final int issued = int.parse(parts[2]);
      parts[2] = '${issued - 3600000}';
      final DVFormVerdict verdict = await stamps.verify(parts.join('.'));
      expect(verdict.accepted, isFalse);
      expect(verdict.reason, contains('signature'));
    });

    test('garbage, an empty stamp and no stamp are refused', () async {
      expect((await stamps.verify('')).accepted, isFalse);
      expect((await stamps.verify(null)).accepted, isFalse);
      expect((await stamps.verify('not.a.stamp')).accepted, isFalse);
    });

    test('an expired stamp is refused with a retry message', () async {
      final String stamp = stamps.issue();
      now = now.add(const Duration(hours: 25));
      final DVFormVerdict verdict = await stamps.verify(stamp);
      expect(verdict.accepted, isFalse);
      expect(verdict.reason, contains('expired'));
      expect(verdict.message, contains('try again'));
    });

    test('a stamp from the future is refused', () async {
      final DVFormStamps ahead = DVFormStamps(
          keys: keys, clock: () => now.add(const Duration(minutes: 10)));
      final String stamp = ahead.issue();
      expect((await stamps.verify(stamp)).accepted, isFalse);
    });

    test('a stamp signed with another key is refused; a retired key still verifies', () async {
      final DVFormStamps other = DVFormStamps(
          keys: DVSigningKeys.single('o' * 40), clock: () => now);
      final String foreign = other.issue();
      now = now.add(const Duration(seconds: 3));
      expect((await stamps.verify(foreign)).accepted, isFalse);

      final String old = stamps.issue();
      now = now.add(const Duration(seconds: 3));
      final DVFormStamps rotated = DVFormStamps(
          keys: keys.rotate(DVSigningKey(id: 'k2', secret: 'n' * 40)),
          clock: () => now);
      expect((await rotated.verify(old)).accepted, isTrue);
    });

    test('a stamp is spent by the first submission it passes', () async {
      final String stamp = stamps.issue();
      now = now.add(const Duration(seconds: 3));
      expect((await stamps.verify(stamp)).accepted, isTrue);
      final DVFormVerdict again = await stamps.verify(stamp);
      expect(again.accepted, isFalse);
      expect(again.reason, contains('already used'));
    });

    test('a stamp spent on one server is spent on every server sharing the store', () async {
      // Two processes behind one load balancer, one store between them (the
      // database store in production).
      final DVSignedRouteStore shared = DVMemorySignedRouteStore(clock: () => now);
      final DVFormStamps first = DVFormStamps(keys: keys, store: shared, clock: () => now);
      final DVFormStamps second = DVFormStamps(keys: keys, store: shared, clock: () => now);
      final String stamp = first.issue();
      now = now.add(const Duration(seconds: 3));
      expect((await first.verify(stamp)).accepted, isTrue);
      final DVFormVerdict again = await second.verify(stamp);
      expect(again.accepted, isFalse);
      expect(again.reason, contains('already used'));
    });

    test('configure spends stamps in the store the signed links use', () async {
      final DVMemorySignedRouteStore store = DVMemorySignedRouteStore();
      DVSignedRoutes.install(DVSignedRoutes(keys: keys, store: store));
      addTearDown(DVSignedRoutes.uninstall);
      addTearDown(DVFormProtection.uninstall);
      final DVFormProtection protection = DVFormProtection.configure(
          const DVFormsConfig(minimumTime: Duration.zero),
          environment: const <String, String>{});
      expect(identical(protection.stamps.store, store), isTrue);
    });

    test('the timing check can be left out while the signature is still checked', () async {
      final String stamp = stamps.issue();
      expect((await stamps.verify(stamp, timing: false)).accepted, isTrue);
      expect((await stamps.verify('${stamp}x', timing: false)).accepted, isFalse);
    });
  });

  group('DVFormProtection.check', () {
    late DVFormProtection protection;

    setUp(() {
      protection = DVFormProtection(stamps: stamps);
    });

    Map<String, String> proof(String stamp, {String trap = ''}) => <String, String>{
          DVFormProtection.stampHeader: stamp,
          DVFormProtection.trapHeader: trap,
        };

    test('a filled honeypot is refused quietly: the message says nothing of why', () async {
      final String stamp = stamps.issue();
      now = now.add(const Duration(seconds: 3));
      final DVFormVerdict verdict = await protection.check(
          formRequest(headers: proof(stamp, trap: 'http://spam.example')),
          required: true);
      expect(verdict.accepted, isFalse);
      expect(verdict.reason, contains('honeypot'));
      expect(verdict.message, isNot(contains('honeypot')));
      expect(verdict.quiet, isTrue);
    });

    test('a browser submission with no proof is refused where the form requires one', () async {
      final DVFormVerdict verdict =
          await protection.check(formRequest(), required: true);
      expect(verdict.accepted, isFalse);
      expect(verdict.reason, contains('no form stamp'));
    });

    test('a request that is not from a browser and carries no proof is not a form submission', () async {
      final DVFormVerdict verdict =
          await protection.check(formRequest(browser: false), required: true);
      expect(verdict.accepted, isTrue);
    });

    test('a function that requires proof refuses a script that sends none', () async {
      final DVFormVerdict verdict = await protection.check(formRequest(browser: false),
          required: true, anyCaller: true);
      expect(verdict.accepted, isFalse);
      expect(verdict.message, DVFormProtection.retryMessage);
    });

    test('proof that is present is checked even where none is required', () async {
      final String stamp = stamps.issue();
      final DVFormVerdict fast = await protection.check(
          formRequest(headers: proof(stamp)),
          required: false);
      expect(fast.accepted, isFalse);
      expect(await protection.check(formRequest(), required: false),
          isA<DVFormVerdict>().having((DVFormVerdict v) => v.accepted, 'accepted', isTrue));
    });

    test('a good stamp and an empty honeypot pass', () async {
      final String stamp = stamps.issue();
      now = now.add(const Duration(seconds: 3));
      final DVFormVerdict verdict = await protection.check(
          formRequest(headers: proof(stamp)),
          required: true);
      expect(verdict.accepted, isTrue);
    });

    test('a project that opted out accepts everything', () async {
      final DVFormProtection off = DVFormProtection(stamps: stamps, enabled: false);
      expect((await off.check(formRequest(), required: true)).accepted, isTrue);
      expect(
          (await off.check(formRequest(headers: proof('x', trap: 'spam')), required: true))
              .accepted,
          isTrue);
    });

    test('with a challenge provider, a required form needs a token the provider accepts', () async {
      final DVFormProtection challenged = DVFormProtection(
        stamps: stamps,
        challenge: DVTestBotProtection(acceptedTokens: <String>{'ok'}),
      );
      String fresh() {
        final String stamp = stamps.issue();
        now = now.add(const Duration(seconds: 3));
        return stamp;
      }

      final DVFormVerdict missing = await challenged.check(
          formRequest(headers: proof(fresh())),
          required: true);
      expect(missing.accepted, isFalse);
      expect(missing.reason, contains('challenge'));

      final DVFormVerdict wrong = await challenged.check(
          formRequest(headers: <String, String>{...proof(fresh()), DVFormProtection.challengeHeader: 'nope'}),
          required: true);
      expect(wrong.accepted, isFalse);

      final DVFormVerdict right = await challenged.check(
          formRequest(headers: <String, String>{...proof(fresh()), DVFormProtection.challengeHeader: 'ok'}),
          required: true);
      expect(right.accepted, isTrue);

      // Not from a browser either: the challenge is not optional for a script.
      final DVFormVerdict script = await challenged.check(
          formRequest(browser: false), required: true);
      expect(script.accepted, isFalse);
    });

    test('a provider that is down fails closed', () async {
      final DVFormProtection challenged = DVFormProtection(
        stamps: stamps,
        challenge: DVTestBotProtection(failWith: StateError('down')),
      );
      final String stamp = stamps.issue();
      now = now.add(const Duration(seconds: 3));
      final DVFormVerdict verdict = await challenged.check(
          formRequest(headers: <String, String>{...proof(stamp), DVFormProtection.challengeHeader: 'ok'}),
          required: true);
      expect(verdict.accepted, isFalse);
    });

    test('the refusal is a 422 with a plain message and no reason', () async {
      final DVFormVerdict verdict =
          await protection.check(formRequest(), required: true);
      final Response response = DVFormProtection.refusal(verdict);
      expect(response.status, 422);
      final Map<String, Object?> body = await jsonOf(response);
      expect(body['error'], 'form_refused');
      expect(body['message'], verdict.message);
      expect(jsonEncode(body), isNot(contains('stamp')));
    });
  });

  group('the stamp endpoint', () {
    test('answers a fresh stamp, the minimum time and the challenge to draw, never cached', () async {
      final DVFormProtection protection = DVFormProtection(
        stamps: stamps,
        challenge: DVTurnstileProtection(secret: 's', siteKey: '0x4AAA'),
      );
      final Response response = protection.stampResponse();
      expect(response.status, 200);
      expect(response.headers.get('cache-control'), 'no-store');
      final Map<String, Object?> body = await jsonOf(response);
      now = now.add(const Duration(seconds: 3));
      expect((await stamps.verify(body['stamp'] as String?)).accepted, isTrue);
      expect(body['minimumMs'], 2000);
      expect(body['challenge'], <String, Object?>{'provider': 'turnstile', 'siteKey': '0x4AAA'});
    });
  });

  group('form proof on outgoing requests', () {
    test('requests made while a form submits carry its proof, and others do not', () async {
      expect(dvFormProofHeaders(), isEmpty);
      final Map<String, String> inside = dvRunWithFormProof(
        const DVFormProof(stamp: 's1', trap: '', challenge: 'tok'),
        dvFormProofHeaders,
      );
      expect(inside, <String, String>{
        DVFormProtection.stampHeader: 's1',
        DVFormProtection.trapHeader: '',
        DVFormProtection.challengeHeader: 'tok',
      });
      expect(dvFormProofHeaders(), isEmpty);
    });
  });
}
