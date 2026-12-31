/// Google ads in a Dartvel application: AdSense on the web, AdMob on
/// Android and iOS, after the visitor's choice.
///
/// Mounted in `pubspec.yaml` and reached as `DV.Modules.googleAds`:
///
/// ```yaml
/// dartvel:
///   modules:
///     googleAds:
///       package: dartvel_google_ads
///       config:
///         adsense: { publisherId: ca-pub-1234567890123456 }
///         testMode: true
/// ```
///
/// A page places a slot (`package:dartvel_google_ads/widgets.dart`), with
/// another source where Google cannot show an ad:
///
/// ```dart
/// GoogleAdSlot(
///   adsenseSlot: '1234567890',
///   androidUnitId: 'ca-app-pub-1234567890123456/1111111111',
///   height: 90,
///   fallback: (context) => const AdbirtSlot(slot: 'home-banner', size: '728x90'),
/// )
/// ```
///
/// The server and the client both load this library, so it imports no
/// Flutter. See the package's README.
library;

import 'package:dartvel_core/dartvel.dart';

import 'src/config.dart';

export 'src/config.dart';

/// The module's state for this process.
final class GoogleAdsRuntime {
  GoogleAdsRuntime._();

  static GoogleAdsConfig config = const GoogleAdsConfig();

  /// `DARTVEL_OFF=module:googleAds`: no Google ad is asked for.
  static bool switchedOff = false;

  /// Called with the settings whenever they change; the client hands them
  /// to `DV.Ads` (`contributeGoogleAds`).
  static void Function(GoogleAdsConfig config)? onConfigured;

  static void apply(GoogleAdsConfig value) {
    config = value;
    onConfigured?.call(value);
  }
}

/// `dartvel.module.start`, in the client and the server: reads the mount's
/// `config:`, or the publisher ID and test mode saved in Studio. Settings
/// that cannot be read are reported and leave the module showing nothing.
void startGoogleAds(DVModule module) {
  GoogleAdsRuntime.switchedOff = DVOffSwitches.current.moduleOff(module.id);
  if (GoogleAdsRuntime.switchedOff) return;
  final Object? mounted = module.config['config'];
  try {
    if (mounted is Map) {
      GoogleAdsRuntime.apply(GoogleAdsConfig.fromModuleConfig(<String, Object?>{
        for (final MapEntry<Object?, Object?> entry in mounted.entries) '${entry.key}': entry.value,
      }));
    } else {
      final String publisher = module.settings.get<String>('publisherId') ?? '';
      GoogleAdsRuntime.apply(GoogleAdsConfig.fromModuleConfig(<String, Object?>{
        if (publisher.isNotEmpty) 'adsense': <String, Object?>{'publisherId': publisher},
        'testMode': module.settings.get<bool>('testMode') ?? false,
      }));
    }
  } on ArgumentError catch (error) {
    const DVLog().error('${error.message}', tag: 'googleAds');
  }
}

/// `DV.Modules.googleAds`.
final class GoogleAds {
  const GoogleAds();

  /// Whether any Google ad can show.
  bool get isConfigured => !GoogleAdsRuntime.switchedOff && GoogleAdsRuntime.config.isConfigured;

  /// The settings in use.
  GoogleAdsConfig get config => GoogleAdsRuntime.config;

  /// Sets the module up in code, such as a platform owner's screen where
  /// each customer gives their own publisher ID.
  void configure(GoogleAdsConfig config) => GoogleAdsRuntime.apply(config);

  /// Whether ads are off: the framework's one switch ([DVAdsOff]), the same
  /// value as `DV.Ads.adsOff` and `DV.Modules.adbirt.adsOff`. Turn it on
  /// for a paying member; it is kept on the device.
  bool get adsOff => DVAdsOff.value;

  set adsOff(bool off) => DVAdsOff.value = off;
}
