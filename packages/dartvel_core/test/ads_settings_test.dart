// `dartvel.ads`: what an application declares about advertising, read and
// checked before anything is generated, and the pure rules the ad slot and
// the build both use.
//
// The silent failures here are the expensive ones. A publisher ID with a
// typo still renders a box and earns nothing; an AdMob app ID in the wrong
// shape is accepted by the build and the Google Mobile Ads SDK ends the app
// on launch; a choice of "only necessary" that still asks for personalised
// ads is a consent breach that looks exactly like working ads.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  group('DVAdsSettings.fromConfig', () {
    test('reads AdSense, AdMob and the consent category', () {
      final DVAdsSettings settings = DVAdsSettings.fromConfig(<Object?, Object?>{
        'consent': 'ads',
        'adsense': <Object?, Object?>{
          'publisherId': 'ca-pub-1234567890123456',
          'autoAds': true,
          'testMode': true,
        },
        'admob': <Object?, Object?>{
          'androidAppId': 'ca-app-pub-1234567890123456~1111111111',
          'iosAppId': 'ca-app-pub-1234567890123456~2222222222',
        },
      });
      expect(settings.consentCategory, const DVConsentCategory('ads'));
      expect(settings.adsense!.publisherId, 'ca-pub-1234567890123456');
      expect(settings.adsense!.autoAds, isTrue);
      expect(settings.adsense!.testMode, isTrue);
      expect(settings.admob!.androidAppId,
          'ca-app-pub-1234567890123456~1111111111');
      expect(settings.admob!.iosAppId, 'ca-app-pub-1234567890123456~2222222222');
    });

    test('a publisher ID that is not ca-pub- and digits is refused, by name',
        () {
      expect(
        () => DVAdsSettings.fromConfig(<Object?, Object?>{
          'consent': 'ads',
          'adsense': <Object?, Object?>{'publisherId': 'pub-123'},
        }),
        throwsA(isA<DVAdsConfigurationError>().having(
            (DVAdsConfigurationError e) => e.message,
            'message',
            allOf(contains('dartvel.ads.adsense.publisherId'),
                contains('ca-pub-')))),
      );
    });

    test('an AdMob app ID with a slash (a unit ID) is refused', () {
      // The commonest mix-up: the banner's unit ID pasted where the app ID
      // goes. The SDK reads it from the manifest and ends the app.
      expect(
        () => DVAdsSettings.fromConfig(<Object?, Object?>{
          'consent': 'ads',
          'admob': <Object?, Object?>{
            'androidAppId': 'ca-app-pub-1234567890123456/1111111111',
          },
        }),
        throwsA(isA<DVAdsConfigurationError>().having(
            (DVAdsConfigurationError e) => e.message,
            'message',
            contains('dartvel.ads.admob.androidAppId'))),
      );
    });

    test('ads with no consent category are refused', () {
      // There is no consent-free way to load the AdSense script: without a
      // category nothing can say when the visitor has chosen.
      expect(
        () => DVAdsSettings.fromConfig(<Object?, Object?>{
          'adsense': <Object?, Object?>{
            'publisherId': 'ca-pub-1234567890123456',
          },
        }),
        throwsA(isA<DVAdsConfigurationError>().having(
            (DVAdsConfigurationError e) => e.message,
            'message',
            contains('dartvel.ads.consent'))),
      );
    });

    test('an unknown key is refused rather than skipped', () {
      expect(
        () => DVAdsSettings.fromConfig(<Object?, Object?>{
          'consent': 'ads',
          'adsence': <Object?, Object?>{},
        }),
        throwsA(isA<DVAdsConfigurationError>().having(
            (DVAdsConfigurationError e) => e.message, 'message',
            contains('adsence'))),
      );
    });

    test('toSource round-trips', () {
      final DVAdsSettings settings = DVAdsSettings.fromConfig(<Object?, Object?>{
        'consent': 'ads',
        'adsense': <Object?, Object?>{
          'publisherId': 'ca-pub-1234567890123456',
          'testMode': true,
        },
        'admob': <Object?, Object?>{
          'iosAppId': 'ca-app-pub-1234567890123456~2222222222',
        },
      });
      expect(
        settings.toSource(),
        "DVAdsSettings(consentCategory: DVConsentCategory('ads'), "
        "adsense: DVAdSenseSettings(publisherId: 'ca-pub-1234567890123456', "
        'testMode: true), '
        "admob: DVAdMobSettings(iosAppId: 'ca-app-pub-1234567890123456~2222222222'))",
      );
    });
  });

  group('ID shapes', () {
    test('AdSense slot IDs are digits only', () {
      expect(dvAdSenseSlotIdValid('1234567890'), isTrue);
      expect(dvAdSenseSlotIdValid('12345 67890'), isFalse);
      expect(dvAdSenseSlotIdValid(''), isFalse);
    });

    test('AdMob unit IDs have a slash, app IDs a tilde', () {
      expect(dvAdMobUnitIdValid('ca-app-pub-1234567890123456/1111111111'),
          isTrue);
      expect(dvAdMobUnitIdValid('ca-app-pub-1234567890123456~1111111111'),
          isFalse);
      expect(dvAdMobAppIdValid('ca-app-pub-1234567890123456~1111111111'),
          isTrue);
      expect(dvAdMobAppIdValid('ca-app-pub-1234567890123456/1111111111'),
          isFalse);
    });
  });

  group('consent', () {
    test('nothing loads until the visitor has chosen', () {
      expect(dvAdsConsentFrom(answered: false, granted: false),
          DVAdsConsent.undecided);
      // A category granted by default is still not a choice the visitor
      // made: the script waits for the banner's answer.
      expect(dvAdsConsentFrom(answered: false, granted: true),
          DVAdsConsent.undecided);
    });

    test('a yes is personalised, a no is non-personalised', () {
      expect(dvAdsConsentFrom(answered: true, granted: true),
          DVAdsConsent.personalised);
      expect(dvAdsConsentFrom(answered: true, granted: false),
          DVAdsConsent.nonPersonalised);
    });
  });

  group('AdSense unit', () {
    test('the script carries the publisher and loads asynchronously', () {
      expect(
        dvAdSenseScriptUrl('ca-pub-1234567890123456').toString(),
        'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js'
        '?client=ca-pub-1234567890123456',
      );
    });

    test('the unit attributes carry client, slot and a test flag', () {
      expect(
        dvAdSenseUnitAttributes(
          publisherId: 'ca-pub-1234567890123456',
          slot: '42',
          testMode: true,
        ),
        <String, String>{
          'class': 'adsbygoogle',
          'data-ad-client': 'ca-pub-1234567890123456',
          'data-ad-slot': '42',
          'data-ad-format': 'auto',
          'data-full-width-responsive': 'true',
          'data-adtest': 'on',
        },
      );
    });

    test('no test flag unless asked: a live site must not serve test ads',
        () {
      expect(
        dvAdSenseUnitAttributes(
                publisherId: 'ca-pub-1234567890123456', slot: '42')
            .containsKey('data-adtest'),
        isFalse,
      );
    });

    test('ads.txt names the publisher without the ca- prefix', () {
      expect(dvAdsTxtLine('ca-pub-1234567890123456'),
          'google.com, pub-1234567890123456, DIRECT, f08c47fec0942fa0');
    });
  });
}
