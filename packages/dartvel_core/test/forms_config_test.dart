import 'package:dartvel_core/config.dart';
import 'package:dartvel_core/dartvel.dart'
    show
        DVFormsConfig,
        DVFormsConfigException,
        DVCaptchaProviderName,
        DVTurnstileProtection,
        DVRecaptchaProtection,
        DVHCaptchaProtection;
import 'package:test/test.dart';

class const _ShopConfig() extends DartvelConfig {
  @override
  DVFormsConfig get forms => const DVFormsConfig(
        minimumTime: Duration(seconds: 3),
        challenge: DVFormsChallengeConfig(
          provider: DVCaptchaProviderName.recaptcha,
          siteKey: 'site',
          secret: r'${RECAPTCHA_SECRET}',
          version: 3,
          minimumScore: 0.7,
        ),
      );
}

void main() {
  group('dartvel.forms', () {
    test('with no block, spam protection is on with a two-second minimum and no challenge', () {
      final DVFormsConfig config = DVFormsConfig.read(null);
      expect(config.spamProtection, isTrue);
      expect(config.minimumTime, const Duration(seconds: 2));
      expect(config.maximumAge, const Duration(hours: 24));
      expect(config.challenge, isNull);
    });

    test('a project can opt out', () {
      expect(DVFormsConfig.read(<String, Object?>{'spamProtection': false}).spamProtection,
          isFalse);
    });

    test('reads the timing and a Turnstile challenge whose secret is an environment variable', () {
      final DVFormsConfig config = DVFormsConfig.read(<String, Object?>{
        'minimumSeconds': 4,
        'maximumAgeMinutes': 30,
        'challenge': <String, Object?>{
          'provider': 'turnstile',
          'siteKey': '0x4AAA',
          'secret': r'${TURNSTILE_SECRET}',
        },
      });
      expect(config.minimumTime, const Duration(seconds: 4));
      expect(config.maximumAge, const Duration(minutes: 30));
      expect(config.challenge!.provider, DVCaptchaProviderName.turnstile);
      expect(config.challenge!.secretVariable, 'TURNSTILE_SECRET');
    });

    test('a secret written out in pubspec.yaml is refused', () {
      expect(
        () => DVFormsConfig.read(<String, Object?>{
          'challenge': <String, Object?>{
            'provider': 'hcaptcha',
            'siteKey': 'k',
            'secret': '0x123456789abcdef',
          },
        }),
        throwsA(isA<DVFormsConfigException>()
            .having((DVFormsConfigException e) => e.code, 'code', 'DV-FORMS-002')),
      );
    });

    test('an unknown provider, an unknown key and a bad threshold are refused', () {
      for (final Map<String, Object?> block in <Map<String, Object?>>[
        <String, Object?>{
          'challenge': <String, Object?>{'provider': 'friendlycaptcha', 'siteKey': 'k', 'secret': r'${S}'},
        },
        <String, Object?>{'spamProtecton': false},
        <String, Object?>{
          'challenge': <String, Object?>{
            'provider': 'recaptcha', 'siteKey': 'k', 'secret': r'${S}', 'version': 3, 'minimumScore': 2,
          },
        },
        <String, Object?>{'minimumSeconds': -1},
      ]) {
        expect(() => DVFormsConfig.read(block), throwsA(isA<DVFormsConfigException>()),
            reason: '$block');
      }
    });

    test('the provider is built with the secret from the environment', () {
      DVFormsConfig config(String provider) => DVFormsConfig.read(<String, Object?>{
            'challenge': <String, Object?>{
              'provider': provider,
              'siteKey': 'k',
              'secret': r'${CAPTCHA_SECRET}',
            },
          });
      const Map<String, String> env = <String, String>{'CAPTCHA_SECRET': 'shh'};
      expect(config('turnstile').challenge!.build(env), isA<DVTurnstileProtection>());
      expect(config('hcaptcha').challenge!.build(env), isA<DVHCaptchaProtection>());
      expect(config('recaptcha').challenge!.build(env), isA<DVRecaptchaProtection>());
      expect(() => config('turnstile').challenge!.build(const <String, String>{}),
          throwsA(isA<StateError>().having((StateError e) => e.message, 'message', contains('CAPTCHA_SECRET'))));
    });

    test('the Dart config class and the YAML are one configuration', () {
      const _ShopConfig written = _ShopConfig();
      final Map<String, Object?> yaml = written.toPubspec();
      final DartvelPubspecConfig read = DartvelPubspecConfig.fromPubspec(yaml);
      expect(read.problems, isEmpty);
      expect(read.forms, written.forms);
      expect(DVFormsConfig.read(yaml['forms']), written.forms);
      // Defaults leave the section out.
      expect(const _Plain().toPubspec().containsKey('forms'), isFalse);
      expect(DartvelPubspecConfig.fromPubspec(<String, Object?>{}).forms, const DVFormsConfig());
    });
  });
}

class const _Plain() extends DartvelConfig;
