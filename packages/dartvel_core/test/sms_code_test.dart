// A texted one-time code ends with the lines that let the phone and the
// browser fill it in by themselves.
//
// The WebOTP API (Chrome on Android) and iOS's "From Messages" both read the
// origin-bound line `@<host> #<code>` -- the last line of the text -- and
// offer the code only on that host. Android's SMS Retriever reads an
// 11-character app hash anywhere in the text. Getting the line wrong is
// silent: the text still arrives, the person still reads the code, and the
// field is simply never filled. Binding it to a host a request named would
// be worse than silent: a Host header an attacker sent would bind a real
// person's code to the attacker's site. So the host is the site's own
// configured address, per tenant, and nothing a request says.
import 'dart:convert';

import 'package:dartvel_core/config.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  group('DartvelConfig.smsCode', _configParity);
  tearDown(() {
    DVSmsCode.configure(const DVSmsCodeConfig());
    DVSiteAddress.configure(null);
    DVTenants.reset();
  });

  group('DVSmsCode.text', () {
    test('ends with the origin-bound line on its own last line', () {
      final String text = DVSmsCode.text('123456',
          message: 'Your Acme code is 123456.', host: 'acme.example.com');
      expect(text, 'Your Acme code is 123456.\n\n@acme.example.com #123456');
      expect(text.split('\n').last, '@acme.example.com #123456');
    });

    test('says what the code is when the application wrote nothing', () {
      expect(DVSmsCode.text('0042', host: 'example.com'),
          'Your code is 0042.\n\n@example.com #0042');
    });

    test('has no origin line without a host to bind it to', () {
      expect(DVSmsCode.text('123456', message: 'Code: 123456'), 'Code: 123456');
    });

    test('is not bound when the project opted out', () {
      expect(
          DVSmsCode.text('123456',
              message: 'Code: 123456',
              host: 'example.com',
              config: const DVSmsCodeConfig(bindToSite: false)),
          'Code: 123456');
    });

    test('carries the Android app hash before the origin line', () {
      final String text = DVSmsCode.text('123456',
          message: 'Code: 123456',
          host: 'example.com',
          config: const DVSmsCodeConfig(androidAppHash: 'FA+9qCX9VSu'));
      expect(text, 'Code: 123456\n\nFA+9qCX9VSu\n@example.com #123456');
    });

    test('carries the app hash alone when nothing binds it to a site', () {
      expect(
          DVSmsCode.text('123456',
              message: 'Code: 123456',
              config: const DVSmsCodeConfig(androidAppHash: 'FA+9qCX9VSu')),
          'Code: 123456\n\nFA+9qCX9VSu');
    });

    test('writes the host alone: no scheme, port, path or capitals', () {
      expect(DVSmsCode.text('1234', message: 'x', host: 'Acme.Example.com'),
          endsWith('@acme.example.com #1234'));
      // A host that is not one is left out rather than written as garbage
      // the browser will never match.
      expect(DVSmsCode.text('1234', message: 'x', host: 'https://a.com/x'), 'x');
      expect(DVSmsCode.text('1234', message: 'x', host: 'a.com:8443'), 'x');
      expect(DVSmsCode.text('1234', message: 'x', host: 'a b.com'), 'x');
    });

    test('refuses a code the formats cannot carry', () {
      expect(() => DVSmsCode.text('12 34', host: 'a.com'), throwsArgumentError);
      expect(() => DVSmsCode.text('12#34', host: 'a.com'), throwsArgumentError);
      expect(() => DVSmsCode.text('', host: 'a.com'), throwsArgumentError);
    });

    test('drops trailing blank lines the message had, so the line is last', () {
      expect(DVSmsCode.text('1234', message: 'Code 1234\n\n', host: 'a.com'),
          'Code 1234\n\n@a.com #1234');
    });

    test('reads the configured project settings by default', () {
      DVSmsCode.configure(const DVSmsCodeConfig(bindToSite: false));
      expect(DVSmsCode.text('1234', message: 'x', host: 'a.com'), 'x');
    });
  });

  group('DVSmsCode.siteHost', () {
    test('is the site address host', () {
      DVSiteAddress.configure('https://www.example.com/app');
      expect(DVSmsCode.siteHost, 'www.example.com');
    });

    test('is the tenant own host while a tenant request runs', () {
      DVSiteAddress.configure('https://example.com');
      const DVTenants().configure(siteUrl: 'https://{tenant}.example.com');
      expect(const DVTenants().withTenant('acme', () => DVSmsCode.siteHost),
          'acme.example.com');
      expect(DVSmsCode.siteHost, 'example.com');
    });

    test('is null with no address configured: a request Host never decides', () {
      expect(DVSmsCode.siteHost, isNull);
    });
  });

  group('DVSmsCodeConfig', () {
    test('defaults: bound to the site, Android consent on, no hash', () {
      final DVSmsCodeConfig config = DVSmsCodeConfig.read(null);
      expect(config.bindToSite, isTrue);
      expect(config.androidConsent, isTrue);
      expect(config.androidAppHash, isNull);
      expect(config.isDefault, isTrue);
      expect(config.toPubspec(), isEmpty);
    });

    test('round-trips through the pubspec form', () {
      const DVSmsCodeConfig config = DVSmsCodeConfig(
          bindToSite: false, androidAppHash: 'FA+9qCX9VSu', androidConsent: false);
      final Object? yaml = jsonDecode(jsonEncode(config.toPubspec()));
      expect(DVSmsCodeConfig.read(yaml), config);
      expect(config.toPubspec(), <String, Object?>{
        'bindToSite': false,
        'androidAppHash': 'FA+9qCX9VSu',
        'androidConsent': false,
      });
    });

    test('refuses an app hash Android would never match', () {
      expect(() => DVSmsCodeConfig.read(<String, Object?>{'androidAppHash': 'short'}),
          throwsArgumentError);
      expect(() => DVSmsCodeConfig.read(<String, Object?>{'bindToSite': 'yes'}),
          throwsArgumentError);
      expect(() => DVSmsCodeConfig.read(<String, Object?>{'bindToSte': false}),
          throwsArgumentError);
      expect(() => DVSmsCodeConfig.read('on'), throwsArgumentError);
    });
  });

  group('a message that carries a code', () {
    test('Twilio ends the text with the tenant own origin line', () async {
      DVSiteAddress.configure('https://example.com');
      const DVTenants().configure(siteUrl: 'https://{tenant}.example.com');
      final List<DVHttpRequest> sent = <DVHttpRequest>[];
      final TwilioSmsProvider twilio = TwilioSmsProvider(
        accountSid: 'AC1',
        authToken: 't',
        fromNumber: '+15550000000',
        transport: (DVHttpRequest request) async {
          sent.add(request);
          return const DVHttpResponse(statusCode: 201, body: '{}');
        },
      );
      await const DVTenants().withTenant(
          'acme',
          () => twilio.send(
              '+15551234567',
              const DVNotificationMessage(
                title: '',
                body: 'Your Acme code is 482913.',
                oneTimeCode: '482913',
                channels: <DVNotificationChannel>[DVNotificationChannel.sms],
              )));
      final String body = Uri.splitQueryString(utf8.decode(sent.single.body!))['Body']!;
      expect(body, 'Your Acme code is 482913.\n\n@acme.example.com #482913');
    });

    test('a message without a code is sent as it was written', () {
      expect(
          TwilioSmsProvider.smsBody(
              const DVNotificationMessage(title: 'Hi', body: 'There')),
          'Hi\nThere');
    });
  });
}

class _SmsConfig extends DartvelConfig {
  const _SmsConfig();

  @override
  DVSmsCodeConfig get smsCode => const DVSmsCodeConfig(androidAppHash: 'FA+9qCX9VSu', bindToSite: false);
}

void _configParity() {
  test('the config class and the pubspec are one configuration', () {
    final Map<String, Object?> written = const _SmsConfig().toPubspec();
    expect(written['smsCode'], <String, Object?>{'bindToSite': false, 'androidAppHash': 'FA+9qCX9VSu'});
    final DartvelPubspecConfig read = DartvelPubspecConfig.fromPubspec(written);
    expect(read.problems, isEmpty);
    expect(read.smsCode, const _SmsConfig().smsCode);
    expect(const _SmsConfig().toPubspec(), read.toPubspec());
    // At its defaults the section is left out.
    expect(DartvelPubspecConfig.fromPubspec(<String, Object?>{}).toPubspec().containsKey('smsCode'), isFalse);
  });

  test('a setting the pubspec cannot honour is a problem, in its own words', () {
    final DartvelPubspecConfig read = DartvelPubspecConfig.fromPubspec(<String, Object?>{
      'smsCode': <String, Object?>{'androidAppHash': 'nope'},
    });
    expect(read.problems.single, contains('androidAppHash'));
  });
}
