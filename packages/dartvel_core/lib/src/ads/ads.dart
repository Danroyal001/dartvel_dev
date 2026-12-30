/// `dartvel.ads`: Google AdSense on the web and AdMob on Android and iOS,
/// as an application declares them, and the pure rules the ad slot, the
/// build and an application's own settings screen share.
///
/// Nothing here loads anything. It decides: whether an ID has the shape
/// Google gives it (a publisher ID with a typo still draws a box and earns
/// nothing; an AdMob app ID in the wrong shape ends the app on launch), when
/// the visitor has chosen (nothing loads before), and what a choice means
/// (a no is non-personalised ads, never personalised ones).
library dartvel_core.ads;

import '../analytics/consent.dart' show DVConsentCategory;

/// A `dartvel.ads` value the build cannot use, naming the key.
class DVAdsConfigurationError implements Exception {
  DVAdsConfigurationError(this.message);

  final String message;

  @override
  String toString() => 'DVAdsConfigurationError: $message';
}

final RegExp _publisherId = RegExp(r'^ca-pub-\d{10,20}$');
final RegExp _adMobAppId = RegExp(r'^ca-app-pub-\d{10,20}~\d{6,12}$');
final RegExp _adMobUnitId = RegExp(r'^ca-app-pub-\d{10,20}/\d{6,12}$');
final RegExp _slotId = RegExp(r'^\d{1,20}$');

/// Whether [value] has the shape of an AdSense publisher ID,
/// `ca-pub-` and digits.
bool dvAdSensePublisherIdValid(String value) => _publisherId.hasMatch(value);

/// Whether [value] has the shape of an AdSense ad unit (slot) ID: digits.
bool dvAdSenseSlotIdValid(String value) => _slotId.hasMatch(value);

/// Whether [value] has the shape of an AdMob app ID, `ca-app-pub-…~…`.
bool dvAdMobAppIdValid(String value) => _adMobAppId.hasMatch(value);

/// Whether [value] has the shape of an AdMob ad unit ID, `ca-app-pub-…/…`.
bool dvAdMobUnitIdValid(String value) => _adMobUnitId.hasMatch(value);

String _literal(String value) =>
    "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

/// `dartvel.ads.adsense`.
final class DVAdSenseSettings {
  const DVAdSenseSettings({
    required this.publisherId,
    this.autoAds = false,
    this.testMode = false,
  });

  /// `ca-pub-` and digits.
  final String publisherId;

  /// Whether Google may place auto ads besides the slots the pages place.
  final bool autoAds;

  /// Whether every unit asks for test ads (`data-adtest="on"`).
  final bool testMode;

  String toSource() => 'DVAdSenseSettings(${<String>[
        'publisherId: ${_literal(publisherId)}',
        if (autoAds) 'autoAds: true',
        if (testMode) 'testMode: true',
      ].join(', ')})';
}

/// `dartvel.ads.admob`: the app IDs the build writes into the Android
/// manifest and the iOS Info.plist.
final class DVAdMobSettings {
  const DVAdMobSettings({this.androidAppId, this.iosAppId});

  /// `ca-app-pub-…~…`, or null when the Android app shows no ads.
  final String? androidAppId;

  /// `ca-app-pub-…~…`, or null when the iOS app shows no ads.
  final String? iosAppId;

  String toSource() => 'DVAdMobSettings(${<String>[
        if (androidAppId != null) 'androidAppId: ${_literal(androidAppId!)}',
        if (iosAppId != null) 'iosAppId: ${_literal(iosAppId!)}',
      ].join(', ')})';
}

/// `dartvel.ads` from `pubspec.yaml`.
///
/// ```yaml
/// dartvel:
///   analytics:
///     consent:
///       version: "2026-12-01"
///       categories:
///         ads: { default: denied, tracking: true }
///   ads:
///     consent: ads
///     adsense: { publisherId: ca-pub-1234567890123456 }
///     admob:
///       androidAppId: ca-app-pub-1234567890123456~1111111111
///       iosAppId: ca-app-pub-1234567890123456~2222222222
/// ```
final class DVAdsSettings {
  const DVAdsSettings({
    required this.consentCategory,
    this.adsense,
    this.admob,
  });

  /// The `dartvel.analytics.consent` category whose answer decides whether
  /// ads are personalised. Nothing loads until the visitor has answered it.
  final DVConsentCategory consentCategory;

  final DVAdSenseSettings? adsense;
  final DVAdMobSettings? admob;

  static const Set<String> _keys = <String>{'consent', 'adsense', 'admob'};

  /// Reads `dartvel.ads`. Throws [DVAdsConfigurationError] naming the key
  /// for anything it does not understand: a value that was skipped instead
  /// would be an ad the application believes it placed.
  static DVAdsSettings fromConfig(Map<Object?, Object?> config) {
    for (final Object? key in config.keys) {
      if (!_keys.contains(key)) {
        throw DVAdsConfigurationError(
            'dartvel.ads.$key is not a setting; dartvel.ads takes '
            '${_keys.join(', ')}');
      }
    }
    final Object? consent = config['consent'];
    if (consent is! String || consent.isEmpty) {
      throw DVAdsConfigurationError(
          'dartvel.ads.consent must name the dartvel.analytics.consent '
          'category that decides whether ads are personalised (for example '
          '"ads"). Ads load only after the visitor has answered it, so ads '
          'without one could never load.');
    }
    return DVAdsSettings(
      consentCategory: DVConsentCategory(consent),
      adsense: _adsense(config['adsense']),
      admob: _admob(config['admob']),
    );
  }

  static DVAdSenseSettings? _adsense(Object? value) {
    if (value == null) return null;
    if (value is! Map) {
      throw DVAdsConfigurationError(
          'dartvel.ads.adsense must be a map with a publisherId');
    }
    for (final Object? key in value.keys) {
      if (key != 'publisherId' && key != 'autoAds' && key != 'testMode') {
        throw DVAdsConfigurationError('dartvel.ads.adsense.$key is not a '
            'setting; it takes publisherId, autoAds and testMode');
      }
    }
    final Object? id = value['publisherId'];
    if (id is! String || !dvAdSensePublisherIdValid(id)) {
      throw DVAdsConfigurationError(
          'dartvel.ads.adsense.publisherId must look like '
          'ca-pub-1234567890123456, not "$id"');
    }
    return DVAdSenseSettings(
      publisherId: id,
      autoAds: _flag(value, 'autoAds'),
      testMode: _flag(value, 'testMode'),
    );
  }

  static bool _flag(Map<Object?, Object?> map, String key) {
    final Object? value = map[key];
    if (value == null) return false;
    if (value is! bool) {
      throw DVAdsConfigurationError(
          'dartvel.ads.adsense.$key must be true or false, not "$value"');
    }
    return value;
  }

  static DVAdMobSettings? _admob(Object? value) {
    if (value == null) return null;
    if (value is! Map) {
      throw DVAdsConfigurationError(
          'dartvel.ads.admob must be a map with androidAppId and/or iosAppId');
    }
    String? appId(String key) {
      final Object? id = value[key];
      if (id == null) return null;
      if (id is! String || !dvAdMobAppIdValid(id)) {
        throw DVAdsConfigurationError(
            'dartvel.ads.admob.$key must be an AdMob app ID like '
            'ca-app-pub-1234567890123456~1234567890 (with a ~; an ID with a / '
            'is an ad unit, not the app), not "$id"');
      }
      return id;
    }

    for (final Object? key in value.keys) {
      if (key != 'androidAppId' && key != 'iosAppId') {
        throw DVAdsConfigurationError('dartvel.ads.admob.$key is not a '
            'setting; it takes androidAppId and iosAppId');
      }
    }
    return DVAdMobSettings(
        androidAppId: appId('androidAppId'), iosAppId: appId('iosAppId'));
  }

  /// The Dart that constructs these settings, as the generated client
  /// writes it.
  String toSource() => 'DVAdsSettings(${<String>[
        'consentCategory: DVConsentCategory(${_literal(consentCategory.name)})',
        if (adsense != null) 'adsense: ${adsense!.toSource()}',
        if (admob != null) 'admob: ${admob!.toSource()}',
      ].join(', ')})';
}

/// What the visitor's choice allows.
enum DVAdsConsent {
  /// Not chosen yet: no ad script loads and every slot keeps its space empty.
  undecided,

  /// Chosen yes: ads may be personalised.
  personalised,

  /// Chosen no: ads load, non-personalised (`requestNonPersonalizedAds`).
  nonPersonalised,
}

/// The ads choice from the consent category's state: [answered] is whether
/// the visitor answered under the current policy version, [granted] whether
/// the category is granted now.
///
/// A category granted by default is still not a choice the visitor made, so
/// it is [DVAdsConsent.undecided] until answered.
DVAdsConsent dvAdsConsentFrom({required bool answered, required bool granted}) {
  if (!answered) return DVAdsConsent.undecided;
  return granted ? DVAdsConsent.personalised : DVAdsConsent.nonPersonalised;
}

/// The AdSense script for [publisherId]. Loaded `async`, once per page, and
/// only after the visitor has chosen.
Uri dvAdSenseScriptUrl(String publisherId) => Uri.https(
      'pagead2.googlesyndication.com',
      '/pagead/js/adsbygoogle.js',
      <String, String>{'client': publisherId},
    );

/// The attributes of one AdSense unit (`<ins class="adsbygoogle">`).
Map<String, String> dvAdSenseUnitAttributes({
  required String publisherId,
  required String slot,
  bool testMode = false,
  String format = 'auto',
}) =>
    <String, String>{
      'class': 'adsbygoogle',
      'data-ad-client': publisherId,
      'data-ad-slot': slot,
      'data-ad-format': format,
      'data-full-width-responsive': 'true',
      if (testMode) 'data-adtest': 'on',
    };

/// The `ads.txt` line that authorises Google to sell ads for [publisherId].
String dvAdsTxtLine(String publisherId) =>
    'google.com, ${publisherId.replaceFirst('ca-', '')}, DIRECT, '
    'f08c47fec0942fa0';

/// Hears the "ads off" switch change.
typedef DVAdsOffListener = void Function(bool off);

/// The one "ads off" switch every ad source honours: `DVAdSlot` (AdSense
/// and AdMob), the `dartvel_google_ads` module and the `dartvel_adbirt`
/// module. An application turns it on for a paying member
/// (`DV.Ads.adsOff = true`, or `DV.Modules.adbirt.adsOff = true`; the same
/// switch) and no source asks for an ad again until it is turned off.
///
/// The value is kept where the device keeps small values once a store is
/// attached with [keepWith] (the Flutter runtime attaches the device's
/// preference store), and lives in memory until then.
final class DVAdsOff {
  const DVAdsOff._();

  static bool? _value;
  static String? Function()? _read;
  static void Function(String? value)? _write;
  static final List<DVAdsOffListener> _listeners = <DVAdsOffListener>[];

  /// Whether ads are off.
  static bool get value {
    final bool? known = _value;
    if (known != null) return known;
    final bool kept = _read?.call() == '1';
    if (_read != null) _value = kept;
    return kept;
  }

  /// Turns ads off (true) or back on (false), keeps the choice and tells
  /// every listener when it changed.
  static set value(bool off) {
    if (value == off) return;
    _value = off;
    _write?.call(off ? '1' : null);
    for (final DVAdsOffListener listener in List<DVAdsOffListener>.of(_listeners)) {
      listener(off);
    }
  }

  /// Keeps the switch through [read] and [write] (null forgets it).
  static void keepWith({
    required String? Function() read,
    required void Function(String? value) write,
  }) {
    _read = read;
    _write = write;
    final bool? chosen = _value;
    if (chosen == null) return;
    // Chosen before a store was attached (a module turned ads off as the app
    // started): kept now, never dropped.
    write(chosen ? '1' : null);
  }

  static void addListener(DVAdsOffListener listener) => _listeners.add(listener);

  static void removeListener(DVAdsOffListener listener) =>
      _listeners.remove(listener);

  /// Forgets the value, the store and the listeners. For tests.
  static void resetForTest() {
    _value = null;
    _read = null;
    _write = null;
    _listeners.clear();
  }
}

/// Google's own sample IDs for testing, which always serve test ads and
/// never earn. From Google's docs (checked 30 Dec 2026):
/// developers.google.com/admob/android/quick-start and /test-ads,
/// developers.google.com/admob/ios/quick-start and /test-ads. AdSense has
/// no sample publisher: a real `ca-pub-` ID with `data-adtest="on"`
/// (`testMode`) is how it is tested.
abstract final class DVGoogleAdsTestIds {
  /// Sample AdMob app ID, Android.
  static const String androidAppId = 'ca-app-pub-3940256099942544~3347511713';

  /// Sample AdMob app ID, iOS.
  static const String iosAppId = 'ca-app-pub-3940256099942544~1458002511';

  /// Demo fixed-size banner unit, Android.
  static const String androidBanner = 'ca-app-pub-3940256099942544/6300978111';

  /// Demo fixed-size banner unit, iOS.
  static const String iosBanner = 'ca-app-pub-3940256099942544/2934735716';
}
