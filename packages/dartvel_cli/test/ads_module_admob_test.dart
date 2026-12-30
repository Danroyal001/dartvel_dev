// The AdMob app ID the Google Mobile Ads SDK reads at launch comes from
// `dartvel.ads.admob` or from the `dartvel_google_ads` module's mount. The
// silent failure: an app that mounts the module, declares its AdMob app ID
// there, builds, and ends on launch on Android and iOS because the build
// never wrote the ID into the manifest.
import 'package:dartvel_cli/src/build/ads_platform.dart';
import 'package:dartvel_core/dartvel.dart' show DVAdMobSettings;
import 'package:test/test.dart';

void main() {
  test('dartvel.ads.admob is read as before', () {
    final DVAdMobSettings? admob = dvAdMobFromDartvel(<Object?, Object?>{
      'ads': <Object?, Object?>{
        'consent': 'ads',
        'admob': <Object?, Object?>{'androidAppId': 'ca-app-pub-3940256099942544~3347511713'},
      },
    });
    expect(admob!.androidAppId, 'ca-app-pub-3940256099942544~3347511713');
  });

  test('the dartvel_google_ads mount\'s admob is read when there is no dartvel.ads', () {
    final DVAdMobSettings? admob = dvAdMobFromDartvel(<Object?, Object?>{
      'modules': <Object?, Object?>{
        'googleAds': <Object?, Object?>{
          'package': 'dartvel_google_ads',
          'config': <Object?, Object?>{
            'admob': <Object?, Object?>{'iosAppId': 'ca-app-pub-3940256099942544~1458002511'},
          },
        },
      },
    });
    expect(admob!.iosAppId, 'ca-app-pub-3940256099942544~1458002511');
  });

  test('the module in test mode with no IDs of its own gets Google\'s sample app IDs', () {
    final DVAdMobSettings? admob = dvAdMobFromDartvel(<Object?, Object?>{
      'modules': <Object?, Object?>{
        'ads': <Object?, Object?>{
          'package': 'dartvel_google_ads',
          'config': <Object?, Object?>{'testMode': true},
        },
      },
    });
    expect(admob!.androidAppId, 'ca-app-pub-3940256099942544~3347511713');
    expect(admob.iosAppId, 'ca-app-pub-3940256099942544~1458002511');
  });

  test('a mount of another package is not read', () {
    expect(dvAdMobFromDartvel(<Object?, Object?>{
      'modules': <Object?, Object?>{
        'googleAds': <Object?, Object?>{'package': 'somebody_else', 'config': <Object?, Object?>{'testMode': true}},
      },
    }), isNull);
  });

  test('the module mounted with no AdMob IDs still gets Google\'s sample app IDs: it links the SDK, which stops an app with none', () {
    for (final Object? config in <Object?>[null, <Object?, Object?>{'adsense': <Object?, Object?>{'publisherId': 'ca-pub-9803939692747098'}}]) {
      final DVAdMobSettings? admob = dvAdMobFromDartvel(<Object?, Object?>{
        'modules': <Object?, Object?>{
          'googleAds': <Object?, Object?>{'package': 'dartvel_google_ads', 'config': ?config},
        },
      });
      expect(admob?.androidAppId, 'ca-app-pub-3940256099942544~3347511713', reason: '');
      expect(admob?.iosAppId, 'ca-app-pub-3940256099942544~1458002511', reason: '');
    }
  });

  test('neither: null, and the manifest block comes out', () {
    expect(dvAdMobFromDartvel(<Object?, Object?>{}), isNull);
  });
}
