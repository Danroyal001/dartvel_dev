/// The Google ads module's settings. Imports no Flutter.
library;

import 'package:dartvel_core/dartvel.dart';

/// The target an AdMob unit is for.
enum GoogleAdsPlatform { android, ios }

/// `dartvel.modules.googleAds.config`:
///
/// ```yaml
/// dartvel:
///   analytics:
///     consent:
///       version: "2026-12-30"
///       categories:
///         ads: { default: denied, tracking: true }
///   modules:
///     googleAds:
///       package: dartvel_google_ads
///       config:
///         consent: ads
///         adsense: { publisherId: ca-pub-1234567890123456 }
///         admob:
///           androidAppId: ca-app-pub-1234567890123456~1111111111
///           iosAppId: ca-app-pub-1234567890123456~2222222222
///         testMode: true
/// ```
///
/// The same settings `dartvel.ads` takes, so one becomes the other
/// ([toAdsSettings]). Compiled into the client; none of it is a secret.
final class GoogleAdsConfig {
  const GoogleAdsConfig({
    this.consent = 'ads',
    this.publisherId,
    this.autoAds = false,
    this.androidAppId,
    this.iosAppId,
    this.testMode = false,
  });

  /// The `dartvel.analytics.consent` category whose answer decides whether
  /// ads are personalised. Nothing loads until it is answered.
  final String consent;

  /// AdSense, `ca-pub-` and digits. No AdSense ads without it.
  final String? publisherId;

  /// Whether Google may place auto ads besides the slots.
  final bool autoAds;

  /// AdMob app IDs, `ca-app-pub-…~…`; the build writes them where each
  /// platform reads them.
  final String? androidAppId;
  final String? iosAppId;

  /// Test ads in release builds too. A debug or profile build always asks
  /// for test ads ([testAdsIn]): AdSense with `data-adtest="on"`, AdMob with
  /// Google's demo banner in every slot and Google's sample app IDs where
  /// none is given. Nothing is earned and no account is put at risk; a
  /// developer tapping their own app never clicks a real ad.
  final bool testMode;

  /// Whether this is a release build: Flutter's `kReleaseMode`, read the
  /// same way so this library needs no Flutter.
  static const bool releaseBuild = bool.fromEnvironment('dart.vm.product');

  /// Whether ads are test ads: always outside a release build, and in one
  /// when [testMode] says so.
  bool testAdsIn({required bool release}) => testMode || !release;

  /// Whether any Google ad can show.
  bool get isConfigured => publisherId != null || androidAppId != null || iosAppId != null || testMode;

  static const Set<String> _keys = <String>{'consent', 'adsense', 'admob', 'testMode'};

  /// Reads the mount's `config:`. Throws [ArgumentError] naming the key for
  /// anything it does not understand.
  factory GoogleAdsConfig.fromModuleConfig(Map<String, Object?> config) {
    for (final String key in config.keys) {
      if (!_keys.contains(key)) {
        throw ArgumentError('dartvel.modules.googleAds.config.$key is not a setting; '
            'it takes ${_keys.join(', ')}');
      }
    }
    final Object consent = config['consent'] ?? 'ads';
    if (consent is! String || consent.isEmpty) {
      throw ArgumentError('dartvel.modules.googleAds.config.consent must name a '
          'dartvel.analytics.consent category, such as "ads"');
    }
    final Map<Object?, Object?> adsense = _map(config['adsense'], 'adsense', const <String>{'publisherId', 'autoAds'});
    final Map<Object?, Object?> admob = _map(config['admob'], 'admob', const <String>{'androidAppId', 'iosAppId'});
    final Object? publisher = adsense['publisherId'];
    if (publisher != null && (publisher is! String || !dvAdSensePublisherIdValid(_caPub(publisher)))) {
      throw ArgumentError('dartvel.modules.googleAds.config.adsense.publisherId must '
          'look like ca-pub-1234567890123456, not "$publisher"');
    }
    String? appId(String key) {
      final Object? id = admob[key];
      if (id == null) return null;
      if (id is! String || !dvAdMobAppIdValid(id)) {
        throw ArgumentError('dartvel.modules.googleAds.config.admob.$key must be an '
            'AdMob app ID like ca-app-pub-1234567890123456~1234567890 (with a ~; an '
            'ID with a / is an ad unit, not the app), not "$id"');
      }
      return id;
    }

    return GoogleAdsConfig(
      consent: consent,
      publisherId: publisher == null ? null : _caPub(publisher as String),
      autoAds: _flag(adsense['autoAds'], 'adsense.autoAds'),
      androidAppId: appId('androidAppId'),
      iosAppId: appId('iosAppId'),
      testMode: _flag(config['testMode'], 'testMode'),
    );
  }

  /// AdSense shows the ID as `pub-` and digits; the ad tag needs `ca-pub-`.
  static String _caPub(String id) => id.startsWith('pub-') ? 'ca-$id' : id;

  static Map<Object?, Object?> _map(Object? value, String name, Set<String> keys) {
    if (value == null) return const <Object?, Object?>{};
    if (value is! Map) throw ArgumentError('dartvel.modules.googleAds.config.$name must be a map');
    for (final Object? key in value.keys) {
      if (!keys.contains(key)) {
        throw ArgumentError('dartvel.modules.googleAds.config.$name.$key is not a setting; '
            'it takes ${keys.join(' and ')}');
      }
    }
    return value;
  }

  static bool _flag(Object? value, String name) {
    if (value == null) return false;
    if (value is! bool) throw ArgumentError('dartvel.modules.googleAds.config.$name must be true or false');
    return value;
  }

  /// The same settings as the mount's `config:` holds them.
  Map<String, Object?> toModuleConfig() => <String, Object?>{
        if (consent != 'ads') 'consent': consent,
        if (publisherId != null || autoAds)
          'adsense': <String, Object?>{
            if (publisherId != null) 'publisherId': publisherId,
            if (autoAds) 'autoAds': true,
          },
        if (androidAppId != null || iosAppId != null)
          'admob': <String, Object?>{
            if (androidAppId != null) 'androidAppId': androidAppId,
            if (iosAppId != null) 'iosAppId': iosAppId,
          },
        if (testMode) 'testMode': true,
      };

  /// What the framework's `DV.Ads` reads, the same type `dartvel.ads` gives.
  /// [release] is this build's own unless a test says otherwise.
  DVAdsSettings toAdsSettings({bool release = releaseBuild}) {
    final bool test = testAdsIn(release: release);
    final String? android = androidAppId ?? (test ? DVGoogleAdsTestIds.androidAppId : null);
    final String? ios = iosAppId ?? (test ? DVGoogleAdsTestIds.iosAppId : null);
    return DVAdsSettings(
      consentCategory: DVConsentCategory(consent),
      adsense: publisherId == null ? null : DVAdSenseSettings(publisherId: publisherId!, autoAds: autoAds, testMode: test),
      admob: android == null && ios == null ? null : DVAdMobSettings(androidAppId: android, iosAppId: ios),
    );
  }

  /// The banner unit a slot asks for on [platform]: Google's demo banner in
  /// test mode, whatever the slot names (testing never asks for a real ad),
  /// otherwise the slot's own.
  String? bannerUnit({
    required String? android,
    required String? ios,
    required GoogleAdsPlatform platform,
    bool release = releaseBuild,
  }) {
    if (testAdsIn(release: release)) {
      return platform == GoogleAdsPlatform.android ? DVGoogleAdsTestIds.androidBanner : DVGoogleAdsTestIds.iosBanner;
    }
    return platform == GoogleAdsPlatform.android ? android : ios;
  }

  @override
  bool operator ==(Object other) =>
      other is GoogleAdsConfig &&
      other.consent == consent &&
      other.publisherId == publisherId &&
      other.autoAds == autoAds &&
      other.androidAppId == androidAppId &&
      other.iosAppId == iosAppId &&
      other.testMode == testMode;

  @override
  int get hashCode => Object.hash(consent, publisherId, autoAds, androidAppId, iosAppId, testMode);
}
