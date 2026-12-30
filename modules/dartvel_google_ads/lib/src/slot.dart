/// [GoogleAdSlot]: one place on a page for a Google ad, with a fallback.
library;

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';
import '../dartvel_google_ads.dart';

final Set<String> _refused = <String>{};

/// Says [refusal] in the log, once per process.
void googleAdsReportRefusal(String refusal) {
  if (_refused.add(refusal)) const DVLog().warn(refusal, tag: 'googleAds');
}

/// Where Google can show an ad on this target, or the reason it cannot.
/// Null when it can.
String? googleAdsCarrierRefusal({required bool web, required TargetPlatform platform, required bool hasAdMobBanner}) {
  if (web) return null;
  if (platform == TargetPlatform.android || platform == TargetPlatform.iOS) {
    return hasAdMobBanner
        ? null
        : 'GoogleAdSlot: no AdMob banner carrier is installed on ${platform.name}. The module installs '
            'the Google Mobile Ads SDK\'s banner when it starts; it has not started here, or the app took it '
            'out with DV.Ads.useAdMobBanner(null). Give the slot a fallback such as AdbirtSlot.';
  }
  return 'GoogleAdSlot: Google serves no ads on ${platform.name} (AdSense is for the web, AdMob for '
      'Android and iOS). Give the slot a fallback, such as AdbirtSlot from dartvel_adbirt, to show an '
      'ad here.';
}

/// One place on a page for a Google ad: an AdSense unit on the web (and on
/// a web-server build, where the server-rendered document holds its
/// labelled, empty box of the same height, so nothing jumps), an AdMob
/// banner on Android and iOS. After the visitor's choice only; with ads off
/// (`DV.Modules.googleAds.adsOff`, the framework's one switch) it takes no
/// space.
///
/// Where Google cannot show an ad -- desktop, embedded, a view Google has
/// no ad for -- [fallback] fills the same space, so a page chains Google
/// then another source:
///
/// ```dart
/// GoogleAdSlot(
///   adsenseSlot: '1234567890',
///   height: 90,
///   fallback: (context) => const AdbirtSlot(slot: 'home-banner', size: '728x90'),
/// )
/// ```
///
/// Without a fallback such a target keeps the space empty and says why
/// once in the log.
@DVFunctionalWidget()
Widget _googleAdSlot(
  BuildContext context, {
  String? adsenseSlot,
  String? androidUnitId,
  String? iosUnitId,
  double height = 280,
  String label = 'Advertisement',
  WidgetBuilder? fallback,
}) {
  final GoogleAdsConfig config = GoogleAdsRuntime.config;
  final bool on = !GoogleAdsRuntime.switchedOff;
  final String? refusal = googleAdsCarrierRefusal(
      web: kIsWeb, platform: defaultTargetPlatform, hasAdMobBanner: const DVAds().adMobBanner != null);
  if (refusal != null && fallback == null) googleAdsReportRefusal(refusal);
  return DVAdSlot(
    adsenseSlot: on ? adsenseSlot : null,
    androidUnitId: on ? config.bannerUnit(android: androidUnitId, ios: iosUnitId, platform: GoogleAdsPlatform.android) : null,
    iosUnitId: on ? config.bannerUnit(android: androidUnitId, ios: iosUnitId, platform: GoogleAdsPlatform.ios) : null,
    height: height,
    label: label,
    fallback: fallback,
  );
}
