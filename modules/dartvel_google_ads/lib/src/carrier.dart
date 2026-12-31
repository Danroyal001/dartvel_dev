/// The AdMob banner carrier the module installs on Android and iOS.
///
/// The module links the Google Mobile Ads SDK (`google_mobile_ads`) as a
/// dependency, so Flutter registers it when it generates the native
/// projects: an app adds the module, writes no banner code and edits no
/// native folder. The build writes the AdMob app ID the SDK needs into the
/// manifest and Info.plist (Google's sample app ID when none is set, since
/// the SDK stops an app that has none).
library;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/foundation.dart';

import 'carrier_none.dart' if (dart.library.io) 'carrier_admob.dart' as carrier;

/// The AdMob banner size for a slot [height] tall: the largest standard
/// size that fits, so the ad never spills out of the reserved box. Null
/// under 50, the shortest banner AdMob serves.
({int width, int height})? googleAdsBannerSize(double height) => switch (height) {
      >= 250 => (width: 300, height: 250),
      >= 100 => (width: 320, height: 100),
      >= 50 => (width: 320, height: 50),
      _ => null,
    };

/// Installs the AdMob carrier on Android and iOS, unless the app installed
/// its own with `DV.Ads.useAdMobBanner`. Nothing elsewhere: Google has no
/// SDK for desktop or embedded, and AdSense draws on the web.
void googleAdsInstallCarrier() {
  if (kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS) return;
  if (const DVAds().adMobBanner != null) return;
  const DVAds().useAdMobBanner(carrier.googleAdsAdMobBanner);
}
