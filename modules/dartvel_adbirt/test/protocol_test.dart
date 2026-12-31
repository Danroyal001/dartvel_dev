// The SigmaDev SSP contract, as the device speaks it (ssp-dv docs/PLAN.md,
// "API contract (v1)"), and Adbirt's direct-publisher serve answer
// (adbirt-dsp-backend: PublisherServeProtocol.buildServedAd).
//
// The silent failures: a click that skips the SSP (no count, no credit), a
// click or pixel the device sends somewhere it should not, a decision read
// wrong so an Adbirt fill is shown as a house ad, and a config typo that
// leaves a slot quietly empty for ever.
import 'package:dartvel_adbirt/dartvel_adbirt.dart';
import 'package:test/test.dart';

const AdbirtConfig _config = AdbirtConfig(app: 'wahala');

Map<String, Object?> _decision({bool withAdbirt = true, bool show = true}) => <String, Object?>{
      'show': show,
      'reason': show ? 'ok' : 'capped',
      'requestId': 'r_1',
      'size': <String, Object?>{'w': 300, 'h': 250},
      if (withAdbirt)
        'adbirt': <String, Object?>{
          'serveUrl': 'https://dsp.adbirt.com/api/serve?slot=slot_0123456789abcdef01234567&page=https%3A%2F%2Fwahala.sigmadev.digital%2F&w=300',
        },
      'house': <String, Object?>{
        'id': 'chopdesk',
        'title': 'ChopDesk',
        'description': 'Orders and daily sales for your restaurant.',
        'cta': 'See ChopDesk',
        'imageUrl': 'https://ssp.sigmadev.digital/house/chopdesk-300x250.png',
        'clickUrl': 'https://ssp.sigmadev.digital/v1/click?r=r_1&sig=x&src=house&to=house%3Achopdesk',
      },
      'events': <String, Object?>{
        'impression': 'https://ssp.sigmadev.digital/v1/event?k=imp&r=r_1&sig=s1',
        'nofill': 'https://ssp.sigmadev.digital/v1/event?k=nofill&r=r_1&sig=s2',
        'click': 'https://ssp.sigmadev.digital/v1/click?r=r_1&sig=s3',
      },
    };

Map<String, Object?> _served() => <String, Object?>{
      'fill': true,
      'ad': <String, Object?>{
        'id': 'bid-1',
        'format': 'banner',
        'width': 300,
        'height': 250,
        'title': 'Fresh bread daily',
        'description': 'Order before 9am.',
        'cta': 'Order now',
        'imageUrl': 'https://storage.googleapis.com/adbirt/banner.png',
        'videoUrl': null,
        'advertiserDomain': 'bakery.example',
        'clickUrl': 'https://dsp.adbirt.com/api/serve/click?d=abc&s=def',
        'impressionUrls': <Object?>[
          'https://dsp.adbirt.com/api/serve/impression?d=1&s=2',
          'https://dsp.adbirt.com/api/tracking/impression-tracking?x=1',
        ],
      },
    };

void main() {
  group('AdbirtConfig', () {
    test('reads the mount config and writes it back unchanged', () {
      final AdbirtConfig read = AdbirtConfig.fromModuleConfig(<String, Object?>{'app': 'wahala'});
      expect(read.app, 'wahala');
      expect(AdbirtConfig.fromModuleConfig(read.toModuleConfig()), read);
    });

    test('a key it does not know is an error that names it', () {
      expect(() => AdbirtConfig.fromModuleConfig(<String, Object?>{'app': 'wahala', 'appId': 'x'}),
          throwsA(isA<ArgumentError>().having((ArgumentError e) => '${e.message}', 'message', contains('appId'))));
    });

    test('the SSP is fixed: an endpoint setting is refused, so the build reads every host the module reaches', () {
      expect(() => AdbirtConfig.fromModuleConfig(<String, Object?>{'app': 'a', 'endpoint': 'https://ssp.example.com'}), throwsArgumentError);
    });

    test('an app id with capitals or spaces is refused', () {
      expect(() => AdbirtConfig.fromModuleConfig(<String, Object?>{'app': 'My App'}), throwsArgumentError);
    });

    test('no app id: not configured, nothing will be asked for', () {
      expect(const AdbirtConfig().isConfigured, isFalse);
    });
  });

  group('the decision request', () {
    test('carries app, slot, size, user and page', () {
      final Uri url = adbirtDecisionUrl(_config,
          slot: 'home-banner', size: const AdbirtSize(300, 250), uid: 'u_1', page: 'https://wahala.sigmadev.digital/levels');
      expect(url.toString(), startsWith('https://ssp.sigmadev.digital/v1/ad?'));
      expect(url.queryParameters, <String, String>{
        'app': 'wahala',
        'slot': 'home-banner',
        'size': '300x250',
        'uid': 'u_1',
        'page': 'https://wahala.sigmadev.digital/levels',
      });
    });

    test('leaves out what it does not have', () {
      final Uri url = adbirtDecisionUrl(_config, slot: 'home-banner');
      expect(url.queryParameters.keys, <String>['app', 'slot']);
    });

    test('a slot key is letters, digits and dashes', () {
      expect(adbirtSlotKeyIsValid('home-banner'), isTrue);
      expect(adbirtSlotKeyIsValid('Home Banner'), isFalse);
      expect(adbirtSlotKeyIsValid(''), isFalse);
    });

    test('sizes read as WxH', () {
      expect(AdbirtSize.tryParse('320x50'), const AdbirtSize(320, 50));
      expect(AdbirtSize.tryParse('320'), isNull);
      expect(const AdbirtSize(728, 90).toString(), '728x90');
    });
  });

  group('the decision', () {
    test('reads the Adbirt serve address, the house ad and the event links', () {
      final AdbirtDecision decision = AdbirtDecision.fromJson(_decision());
      expect(decision.show, isTrue);
      expect(decision.size, const AdbirtSize(300, 250));
      expect(decision.adbirtServeUrl!.host, 'dsp.adbirt.com');
      expect(decision.house!.source, AdbirtSource.house);
      expect(decision.house!.title, 'ChopDesk');
      expect(decision.impressionEvent.queryParameters['k'], 'imp');
      expect(decision.noFillEvent!.queryParameters['k'], 'nofill');
    });

    test('show false is no ad, with the reason', () {
      final AdbirtDecision decision = AdbirtDecision.fromJson(_decision(show: false));
      expect(decision.show, isFalse);
      expect(decision.reason, 'capped');
    });

    test('a serve address that is not Adbirt\'s serve endpoint is ignored', () {
      final Map<String, Object?> json = _decision();
      json['adbirt'] = <String, Object?>{'serveUrl': 'https://evil.example/api/serve?slot=x'};
      expect(AdbirtDecision.fromJson(json).adbirtServeUrl, isNull);
    });

    test('a malformed decision is no ad, never an exception on the page', () {
      expect(AdbirtDecision.tryParse('not json'), isNull);
      expect(AdbirtDecision.tryParse('{"show": true}'), isNull);
    });
  });

  group('Adbirt\'s answer', () {
    test('a fill is the ad\'s plain fields and every impression link', () {
      final AdbirtCreative ad = adbirtServedCreative(_served())!;
      expect(ad.source, AdbirtSource.adbirt);
      expect(ad.title, 'Fresh bread daily');
      expect(ad.cta, 'Order now');
      expect(ad.imageUrl.toString(), 'https://storage.googleapis.com/adbirt/banner.png');
      expect(ad.impressionUrls, hasLength(2));
      expect(ad.advertiserDomain, 'bakery.example');
    });

    test('no fill is null', () {
      expect(adbirtServedCreative(<String, Object?>{'fill': false}), isNull);
    });

    test('an image or pixel that is not https is dropped', () {
      final Map<String, Object?> served = _served();
      (served['ad']! as Map<String, Object?>)['imageUrl'] = 'http://insecure.example/a.png';
      expect(adbirtServedCreative(served), isNull);
      final Map<String, Object?> pixels = _served();
      (pixels['ad']! as Map<String, Object?>)['impressionUrls'] = <Object?>['javascript:alert(1)', 'https://dsp.adbirt.com/api/serve/impression?d=1&s=2'];
      expect(adbirtServedCreative(pixels)!.impressionUrls, hasLength(1));
    });
  });

  group('the click', () {
    test('goes through the SSP, naming the source and where it lands', () {
      final AdbirtDecision decision = AdbirtDecision.fromJson(_decision());
      final AdbirtCreative ad = adbirtServedCreative(_served())!;
      final Uri click = adbirtClickUrl(decision, ad);
      expect(click.host, 'ssp.sigmadev.digital');
      expect(click.path, '/v1/click');
      expect(click.queryParameters['r'], 'r_1');
      expect(click.queryParameters['sig'], 's3');
      expect(click.queryParameters['src'], 'adbirt');
      expect(click.queryParameters['to'], 'https://dsp.adbirt.com/api/serve/click?d=abc&s=def');
    });

    test('a house ad\'s click is its own SSP link', () {
      final AdbirtDecision decision = AdbirtDecision.fromJson(_decision());
      expect(adbirtClickUrl(decision, decision.house!).queryParameters['src'], 'house');
    });
  });
}
