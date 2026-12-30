// The module links the Google Mobile Ads SDK itself: on Android and iOS
// it installs the AdMob banner carrier, so an app adds the module and edits
// no native folder and writes no banner code.
//
// The silent failures: a phone build whose slots stay empty because nobody
// installed a carrier, an app's own carrier replaced behind its back, and a
// slot height that asks Google for a size it does not serve.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_google_ads/dartvel_google_ads.dart';
import 'package:dartvel_google_ads/src/carrier.dart';
import 'package:dartvel_google_ads/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() {
    DVAds.resetForTest();
    GoogleAdsRuntime.switchedOff = false;
    GoogleAdsRuntime.config = const GoogleAdsConfig(testMode: true);
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  for (final TargetPlatform platform in <TargetPlatform>[TargetPlatform.android, TargetPlatform.iOS]) {
    test('on ${platform.name} the module installs the AdMob carrier itself', () {
      debugDefaultTargetPlatformOverride = platform;
      contributeGoogleAds(DVModule(id: 'googleAds', mountPath: '/'));
      expect(const DVAds().adMobBanner, isNotNull);
    });
  }

  test('an app\'s own carrier is kept', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    Widget own(BuildContext context, DVAdMobBannerRequest request) => const SizedBox();
    const DVAds().useAdMobBanner(own);
    contributeGoogleAds(DVModule(id: 'googleAds', mountPath: '/'));
    expect(const DVAds().adMobBanner, same(own));
  });

  test('no carrier where Google has no SDK (desktop): the slot draws its fallback there', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    contributeGoogleAds(DVModule(id: 'googleAds', mountPath: '/'));
    expect(const DVAds().adMobBanner, isNull);
  });

  test('a slot height becomes a size AdMob serves, never taller than the slot', () {
    expect(googleAdsBannerSize(50), (width: 320, height: 50));
    expect(googleAdsBannerSize(90), (width: 320, height: 50));
    expect(googleAdsBannerSize(100), (width: 320, height: 100));
    expect(googleAdsBannerSize(250), (width: 300, height: 250));
    expect(googleAdsBannerSize(280), (width: 300, height: 250));
    expect(googleAdsBannerSize(40), isNull, reason: 'no AdMob banner is shorter than 50');
  });
}
