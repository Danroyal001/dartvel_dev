/// The Google ads module's client-only start (`dartvel.module.ui`).
library;


import 'dartvel_client/dartvel_client.dart';
import 'dartvel_google_ads.dart';
import 'src/carrier.dart';

/// Hands the module's settings to the framework's `DV.Ads`, now and on
/// every later `DV.Modules.googleAds.configure(...)`. They survive the app
/// start's `DV.Ads.configure` from a project with no `dartvel.ads` block.
void contributeGoogleAds(DVModule module) {
  void hand(GoogleAdsConfig config) =>
      DVAds.configureFromModule(GoogleAdsRuntime.switchedOff || !config.isConfigured ? null : config.toAdsSettings());
  GoogleAdsRuntime.onConfigured = hand;
  hand(GoogleAdsRuntime.config);
  googleAdsInstallCarrier();
}
