import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

/// A siteverify endpoint that records what it was sent and answers [reply].
class FakeSiteverify {
  FakeSiteverify(this.reply, {this.status = 200});

  Map<String, Object?> reply;
  int status;
  final List<DVHttpRequest> requests = <DVHttpRequest>[];

  Future<DVHttpResponse> send(DVHttpRequest request) async {
    requests.add(request);
    return DVHttpResponse(statusCode: status, body: jsonEncode(reply));
  }

  Map<String, String> get lastForm =>
      Uri.splitQueryString(utf8.decode(requests.last.body));
}

void main() {
  group('Cloudflare Turnstile', () {
    test('posts the secret, the token and the client address to Turnstile siteverify', () async {
      final FakeSiteverify fake = FakeSiteverify(<String, Object?>{'success': true});
      final DVTurnstileProtection turnstile =
          DVTurnstileProtection(secret: 'sec', siteKey: 'site', send: fake.send);
      final DVBotVerdict verdict =
          await turnstile.verify('tok', source: '203.0.113.9');
      expect(verdict.human, isTrue);
      expect(fake.requests.single.url.toString(),
          'https://challenges.cloudflare.com/turnstile/v0/siteverify');
      expect(fake.requests.single.method, 'POST');
      expect(fake.requests.single.headers['content-type'],
          'application/x-www-form-urlencoded');
      expect(fake.lastForm, <String, String>{
        'secret': 'sec',
        'response': 'tok',
        'remoteip': '203.0.113.9',
      });
      expect(turnstile.provider, 'turnstile');
    });

    test('a token Turnstile rejects is a bot, with its error codes', () async {
      final FakeSiteverify fake = FakeSiteverify(<String, Object?>{
        'success': false,
        'error-codes': <String>['invalid-input-response'],
      });
      final DVBotVerdict verdict = await DVTurnstileProtection(
              secret: 's', siteKey: 'k', send: fake.send)
          .verify('tok');
      expect(verdict.human, isFalse);
      expect(verdict.reason, contains('invalid-input-response'));
    });

    test('no token is a bot without asking anyone', () async {
      final FakeSiteverify fake = FakeSiteverify(<String, Object?>{'success': true});
      final DVBotVerdict verdict = await DVTurnstileProtection(
              secret: 's', siteKey: 'k', send: fake.send)
          .verify('');
      expect(verdict.human, isFalse);
      expect(fake.requests, isEmpty);
    });

    test('a token solved for another action is a bot', () async {
      final FakeSiteverify fake = FakeSiteverify(
          <String, Object?>{'success': true, 'action': 'sign-in'});
      final DVBotVerdict verdict = await DVTurnstileProtection(
              secret: 's', siteKey: 'k', send: fake.send)
          .verify('tok', action: 'sign-up');
      expect(verdict.human, isFalse);
    });

    test('a provider that answers an error status throws, so the challenge fails closed', () async {
      final FakeSiteverify fake =
          FakeSiteverify(<String, Object?>{'success': true}, status: 500);
      final DVTurnstileProtection turnstile =
          DVTurnstileProtection(secret: 's', siteKey: 'k', send: fake.send);
      await expectLater(turnstile.verify('tok'), throwsA(isA<StateError>()));
      final DVBotVerdict verdict =
          await DVBotChallenge(turnstile).check('tok');
      expect(verdict.human, isFalse);
    });
  });

  group('hCaptcha', () {
    test('posts to hCaptcha siteverify with the site key', () async {
      final FakeSiteverify fake = FakeSiteverify(<String, Object?>{'success': true});
      final DVBotVerdict verdict = await DVHCaptchaProtection(
              secret: 'sec', siteKey: 'site', send: fake.send)
          .verify('tok', source: '198.51.100.2');
      expect(verdict.human, isTrue);
      expect(fake.requests.single.url.toString(),
          'https://api.hcaptcha.com/siteverify');
      expect(fake.lastForm, <String, String>{
        'secret': 'sec',
        'response': 'tok',
        'sitekey': 'site',
        'remoteip': '198.51.100.2',
      });
    });

    test('a rejected token is a bot', () async {
      final FakeSiteverify fake = FakeSiteverify(<String, Object?>{
        'success': false,
        'error-codes': <String>['invalid-or-already-seen-response'],
      });
      final DVBotVerdict verdict = await DVHCaptchaProtection(
              secret: 's', siteKey: 'k', send: fake.send)
          .verify('tok');
      expect(verdict.human, isFalse);
      expect(verdict.reason, contains('invalid-or-already-seen-response'));
    });
  });

  group('Google reCAPTCHA', () {
    test('v2: posts to reCAPTCHA siteverify; success is a person', () async {
      final FakeSiteverify fake = FakeSiteverify(<String, Object?>{'success': true});
      final DVBotVerdict verdict = await DVRecaptchaProtection(
              secret: 'sec', siteKey: 'site', send: fake.send)
          .verify('tok');
      expect(verdict.human, isTrue);
      expect(fake.requests.single.url.toString(),
          'https://www.google.com/recaptcha/api/siteverify');
      expect(fake.lastForm['secret'], 'sec');
      expect(fake.lastForm['response'], 'tok');
    });

    test('v3: a score under the threshold is a bot, at or over it a person', () async {
      final FakeSiteverify fake = FakeSiteverify(
          <String, Object?>{'success': true, 'score': 0.3, 'action': 'sign-up'});
      final DVRecaptchaProtection v3 = DVRecaptchaProtection(
          secret: 's', siteKey: 'k', version: 3, minimumScore: 0.5, send: fake.send);
      final DVBotVerdict low = await v3.verify('tok', action: 'sign-up');
      expect(low.human, isFalse);
      expect(low.reason, contains('0.3'));
      fake.reply = <String, Object?>{'success': true, 'score': 0.5, 'action': 'sign-up'};
      expect((await v3.verify('tok', action: 'sign-up')).human, isTrue);
    });

    test('v3: an answer with no score is a bot', () async {
      final FakeSiteverify fake =
          FakeSiteverify(<String, Object?>{'success': true});
      final DVBotVerdict verdict = await DVRecaptchaProtection(
              secret: 's', siteKey: 'k', version: 3, send: fake.send)
          .verify('tok');
      expect(verdict.human, isFalse);
    });

    test('v3: a token from another action is a bot', () async {
      final FakeSiteverify fake = FakeSiteverify(
          <String, Object?>{'success': true, 'score': 0.9, 'action': 'checkout'});
      final DVBotVerdict verdict = await DVRecaptchaProtection(
              secret: 's', siteKey: 'k', version: 3, send: fake.send)
          .verify('tok', action: 'sign-up');
      expect(verdict.human, isFalse);
    });

    test('a threshold outside 0 to 1 and a version other than 2 or 3 are refused', () {
      expect(() => DVRecaptchaProtection(secret: 's', siteKey: 'k', version: 3, minimumScore: 1.5),
          throwsArgumentError);
      expect(() => DVRecaptchaProtection(secret: 's', siteKey: 'k', version: 4),
          throwsArgumentError);
    });
  });
}
