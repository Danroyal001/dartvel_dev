// The Google ads module's settings: the mount's `config:` read, checked and
// handed to the framework's DV.Ads as the same DVAdsSettings `dartvel.ads`
// gives.
//
// The silent failures: a publisher ID with a typo (a box that earns
// nothing), an AdMob app ID in the wrong shape (the app ends on launch), a
// test mode that leaves real IDs asking for real ads during testing (an
// invalid-traffic strike on the owner's AdSense account), and settings that
// do not survive the round trip through pubspec.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_google_ads/dartvel_google_ads.dart';
import 'package:test/test.dart';

void main() {
  test('reads AdSense, AdMob and the consent category, and writes them back unchanged', () {
    final GoogleAdsConfig config = GoogleAdsConfig.fromModuleConfig(<String, Object?>{
      'consent': 'ads',
      'adsense': <String, Object?>{'publisherId': 'ca-pub-1234567890123456', 'autoAds': true},
      'admob': <String, Object?>{
        'androidAppId': 'ca-app-pub-1234567890123456~1111111111',
        'iosAppId': 'ca-app-pub-1234567890123456~2222222222',
      },
    });
    expect(config.publisherId, 'ca-pub-1234567890123456');
    expect(config.autoAds, isTrue);
    expect(config.androidAppId, 'ca-app-pub-1234567890123456~1111111111');
    expect(GoogleAdsConfig.fromModuleConfig(config.toModuleConfig()), config);
  });

  test('becomes the framework\'s DVAdsSettings', () {
    final DVAdsSettings settings = const GoogleAdsConfig(
      consent: 'ads',
      publisherId: 'ca-pub-1234567890123456',
      testMode: true,
    ).toAdsSettings();
    expect(settings.consentCategory.name, 'ads');
    expect(settings.adsense!.publisherId, 'ca-pub-1234567890123456');
    expect(settings.adsense!.testMode, isTrue);
  });

  test('test mode with no AdMob IDs uses Google\'s samples, which never earn', () {
    final DVAdsSettings settings = const GoogleAdsConfig(testMode: true).toAdsSettings();
    expect(settings.admob!.androidAppId, DVGoogleAdsTestIds.androidAppId);
    expect(settings.admob!.iosAppId, DVGoogleAdsTestIds.iosAppId);
    expect(const GoogleAdsConfig(testMode: true).bannerUnit(android: null, ios: null, platform: GoogleAdsPlatform.android),
        DVGoogleAdsTestIds.androidBanner);
    expect(const GoogleAdsConfig(testMode: true).bannerUnit(android: null, ios: null, platform: GoogleAdsPlatform.ios),
        DVGoogleAdsTestIds.iosBanner);
  });

  test('test mode replaces even a real unit, so testing never asks for a real ad', () {
    expect(
        const GoogleAdsConfig(testMode: true).bannerUnit(
            android: 'ca-app-pub-1234567890123456/1111111111', ios: null, platform: GoogleAdsPlatform.android),
        DVGoogleAdsTestIds.androidBanner);
    expect(
        const GoogleAdsConfig().bannerUnit(
            android: 'ca-app-pub-1234567890123456/1111111111', ios: null, platform: GoogleAdsPlatform.android, release: true),
        'ca-app-pub-1234567890123456/1111111111');
  });

  test('a debug build always asks for test ads; a release build for the configured ones', () {
    const GoogleAdsConfig real = GoogleAdsConfig(
      publisherId: 'ca-pub-1234567890123456',
      androidAppId: 'ca-app-pub-1234567890123456~1111111111',
    );
    // Debug: Google's demo banner whatever the slot names, AdSense test ads,
    // so a developer tapping their own app never clicks a real ad.
    expect(real.testAdsIn(release: false), isTrue);
    expect(real.bannerUnit(android: 'ca-app-pub-1234567890123456/1111111111', ios: null, platform: GoogleAdsPlatform.android, release: false),
        DVGoogleAdsTestIds.androidBanner);
    expect(real.toAdsSettings(release: false).adsense!.testMode, isTrue);
    // Release: the configured IDs, real ads.
    expect(real.testAdsIn(release: true), isFalse);
    expect(real.toAdsSettings(release: true).adsense!.testMode, isFalse);
    expect(real.toAdsSettings(release: true).admob!.androidAppId, 'ca-app-pub-1234567890123456~1111111111');
    // testMode keeps test ads in a release build too.
    expect(const GoogleAdsConfig(testMode: true).testAdsIn(release: true), isTrue);
  });

  test('the publisher ID as AdSense shows it (pub-...) is read as the ca-pub-... the ad tag needs', () {
    final GoogleAdsConfig config = GoogleAdsConfig.fromModuleConfig(<String, Object?>{
      'adsense': <String, Object?>{'publisherId': 'pub-9803939692747098'},
    });
    expect(config.publisherId, 'ca-pub-9803939692747098');
  });

  test('a publisher ID with a typo is an error that names it', () {
    expect(
        () => GoogleAdsConfig.fromModuleConfig(<String, Object?>{
              'adsense': <String, Object?>{'publisherId': 'ca-pub-12345'},
            }),
        throwsA(isA<ArgumentError>().having((ArgumentError e) => '${e.message}', 'message', contains('publisherId'))));
  });

  test('an AdMob unit ID given as the app ID is refused', () {
    expect(
        () => GoogleAdsConfig.fromModuleConfig(<String, Object?>{
              'admob': <String, Object?>{'androidAppId': 'ca-app-pub-1234567890123456/1111111111'},
            }),
        throwsArgumentError);
  });

  test('a key it does not know is an error that names it', () {
    expect(() => GoogleAdsConfig.fromModuleConfig(<String, Object?>{'adsence': <String, Object?>{}}),
        throwsA(isA<ArgumentError>().having((ArgumentError e) => '${e.message}', 'message', contains('adsence'))));
  });

  test('nothing configured: not configured, no settings for DV.Ads', () {
    expect(const GoogleAdsConfig().isConfigured, isFalse);
    expect(const GoogleAdsConfig(publisherId: 'ca-pub-1234567890123456').isConfigured, isTrue);
  });
}
