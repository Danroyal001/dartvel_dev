/// `DV.Ads`: the ad settings every [DVAdSlot] reads, and the visitor's
/// choice about ads.
///
/// Nothing loads before the visitor has chosen. Where the application
/// declares `dartvel.ads.consent`, the choice is that `dartvel.analytics`
/// consent category, asked by the framework's consent banner and kept with
/// the rest of the consent record. Where it does not -- an application that
/// asks with a banner of its own -- [DVAds.choose] keeps the answer on the
/// device for twelve months. A certified consent tool (Google requires one
/// for personalised ads in the EEA, the UK and Switzerland) plugs in with
/// [DVAds.useConsent].
library dartvel_flutter.ads;

import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../dartvel_flutter.dart' show DVText;
import '../analytics/consent_ui.dart';
import '../platform/storage/preference_store.dart';
import 'adsense_stub.dart' if (dart.library.js_interop) 'adsense_web.dart'
    as adsense;

/// What a native AdMob banner is asked to show.
@immutable
final class DVAdMobBannerRequest {
  const DVAdMobBannerRequest({
    required this.unitId,
    required this.personalised,
    required this.height,
    this.onNoFill,
  });

  /// `ca-app-pub-…/…`, for the platform the app is running on.
  final String unitId;

  /// Whether the visitor allowed personalised ads.
  final bool personalised;

  /// The height the slot reserves.
  final double height;

  /// Called by the carrier when Google has no ad for this view, so the slot
  /// can draw its fallback (another source) in the same space.
  final VoidCallback? onNoFill;
}

/// Draws a native AdMob banner on Android or iOS.
typedef DVAdMobBannerBuilder = Widget Function(
    BuildContext context, DVAdMobBannerRequest request);

/// `DV.Ads`. See the library documentation.
final class DVAds {
  const DVAds();

  /// The key the device keeps the choice under when no consent category
  /// decides it.
  static const String preferenceKey = 'dv-ads-consent';

  /// How long a choice kept on the device lasts before the visitor is asked
  /// again.
  static const Duration choiceLasts = Duration(days: 365);

  static DVAdsSettings? _settings;
  static DVAdsSettings? _fromModule;
  static final ValueNotifier<DVAdsConsent> _choice =
      ValueNotifier<DVAdsConsent>(DVAdsConsent.undecided);
  static ValueListenable<DVAdsConsent>? _outside;
  static DVAdMobBannerBuilder? _banner;
  static DVConsent? _consent;
  static int _generation = 0;
  static bool _readKept = false;
  static DateTime Function() _clock = DateTime.now;

  /// Sets the settings from `dartvel.ads`. The generated runtime calls it
  /// as the app starts; an application whose IDs are its own settings (a
  /// platform owner's screen) may call it again with them.
  ///
  /// Null keeps what a module gave with [configureFromModule]: the app
  /// starts with `configure(dartvelAdsSettings)`, which is null when the
  /// project has no `dartvel.ads` block and mounts `dartvel_google_ads`.
  static void configure(DVAdsSettings? settings) {
    _keepAdsOff(force: true);
    _settings = settings ?? _fromModule;
    _consent = null;
    final int generation = ++_generation;
    _readKept = true;
    _choice.value = _kept();
    final DVConsentCategory? category = settings?.consentCategory;
    if (category != null && DVAnalyticsRuntime.isConfigured) {
      unawaited(_follow(category, generation));
    }
    _loadAutoAds();
  }

  static Future<void> _follow(DVConsentCategory category, int generation) async {
    final DVConsent consent;
    try {
      consent = await DVAnalyticsRuntime.current.consent;
    } on Object {
      return;
    }
    if (generation != _generation) return;
    if (consent.policy.declaration(category) == null) return;
    _consent = consent;
    void update() {
      if (generation != _generation) return;
      _choice.value = dvAdsConsentFrom(
          answered: !consent.needsPrompt, granted: consent.isGranted(category));
      _loadAutoAds();
    }

    update();
    consent.addAnswerListener(update);
    consent.addListener((DVConsentChange _) => update());
  }

  static DVAdsConsent _kept() {
    final String? kept = DVPreferenceStore.instance.read(preferenceKey);
    if (kept == null) return DVAdsConsent.undecided;
    final List<String> parts = kept.split('|');
    final DateTime? at = parts.length == 2 ? DateTime.tryParse(parts[1]) : null;
    if (at == null || _clock().difference(at) > choiceLasts) {
      return DVAdsConsent.undecided;
    }
    return switch (parts[0]) {
      'all' => DVAdsConsent.personalised,
      'necessary' => DVAdsConsent.nonPersonalised,
      _ => DVAdsConsent.undecided,
    };
  }

  static void _loadAutoAds() {
    final DVAdSenseSettings? sense = _settings?.adsense;
    if (sense == null || !sense.autoAds) return;
    final DVAdsConsent now = const DVAds().consent.value;
    if (now == DVAdsConsent.undecided) return;
    adsense.dvLoadAdSense(sense.publisherId,
        nonPersonalised: now == DVAdsConsent.nonPersonalised);
  }

  /// The settings a module mounts (`dartvel_google_ads`), applied now and
  /// kept when the app start configures with no `dartvel.ads` block.
  static void configureFromModule(DVAdsSettings? settings) {
    _fromModule = settings;
    configure(settings);
  }

  /// Forgets everything, for tests.
  @visibleForTesting
  static void resetForTest({DateTime Function()? clock}) {
    _settings = null;
    _outside = null;
    _fromModule = null;
    _banner = null;
    _consent = null;
    _generation++;
    _clock = clock ?? DateTime.now;
    _readKept = false;
    _keepingAdsOff = false;
    _choice.value = DVAdsConsent.undecided;
  }

  /// The settings [configure] was given, or null.
  DVAdsSettings? get settings => _settings;

  /// The visitor's choice now. A slot shows nothing while it is
  /// [DVAdsConsent.undecided].
  ValueListenable<DVAdsConsent> get consent {
    // A choice kept on the device counts from the first read, even in an
    // app whose runtime has not called [configure].
    if (!_readKept) {
      _readKept = true;
      _choice.value = _kept();
    }
    return _outside ?? _choice;
  }

  /// Records the visitor's choice: [personalised] true is "Allow", false is
  /// "Only necessary" (non-personalised ads). Returns whether it was kept.
  Future<bool> choose({required bool personalised}) async {
    final DVConsent? consent = _consent;
    final DVConsentCategory? category = _settings?.consentCategory;
    if (consent != null && category != null) {
      return dvRecordConsentChoice(
          consent, <DVConsentCategory, bool>{category: personalised},
          prompt: DVConsentPrompt.banner);
    }
    DVPreferenceStore.instance.write(preferenceKey,
        '${personalised ? 'all' : 'necessary'}|${_clock().toUtc().toIso8601String()}');
    _choice.value =
        personalised ? DVAdsConsent.personalised : DVAdsConsent.nonPersonalised;
    _loadAutoAds();
    return true;
  }

  /// "Ad choices": lets the visitor change their answer. With a consent
  /// category it opens the consent settings screen; otherwise the kept
  /// choice is forgotten, so the application's own banner asks again.
  void openChoices(BuildContext context) {
    if (_consent != null && DVAnalyticsRuntime.isConfigured) {
      final DVAnalyticsRuntime runtime = DVAnalyticsRuntime.current;
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (BuildContext _) => Scaffold(
          appBar: AppBar(title: const DVText('Ad choices')),
          body: DVConsentSettingsPage(analytics: runtime),
        ),
      )));
      return;
    }
    DVPreferenceStore.instance.remove(preferenceKey);
    _choice.value = DVAdsConsent.undecided;
  }

  /// Takes the choice from [source] instead, such as a Google-certified
  /// consent tool's answer. Null goes back to the framework's own.
  void useConsent(ValueListenable<DVAdsConsent>? source) => _outside = source;

  /// Draws AdMob banners on Android and iOS with [builder]. Until one is
  /// installed a slot there keeps its space empty.
  void useAdMobBanner(DVAdMobBannerBuilder? builder) => _banner = builder;

  /// The installed AdMob banner builder, or null.
  DVAdMobBannerBuilder? get adMobBanner => _banner;

  /// The key the device keeps "ads off" under.
  static const String adsOffKey = 'dv-ads-off';

  static bool _keepingAdsOff = false;

  static void _keepAdsOff({bool force = false}) {
    if (_keepingAdsOff && !force) return;
    _keepingAdsOff = true;
    DVAdsOff.keepWith(
      read: () => DVPreferenceStore.instance.read(adsOffKey),
      write: (String? value) => value == null
          ? DVPreferenceStore.instance.remove(adsOffKey)
          : DVPreferenceStore.instance.write(adsOffKey, value),
    );
  }

  /// Whether ads are off: the one switch every ad source honours (this
  /// slot, `dartvel_google_ads`, `dartvel_adbirt`). Turn it on for a paying
  /// member; it is kept on the device. See [DVAdsOff].
  bool get adsOff {
    _keepAdsOff();
    return DVAdsOff.value;
  }

  set adsOff(bool off) {
    _keepAdsOff();
    DVAdsOff.value = off;
  }
}
