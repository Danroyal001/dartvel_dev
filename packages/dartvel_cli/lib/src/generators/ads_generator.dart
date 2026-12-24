import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show DVAdsConfigurationError, DVAdsSettings, DVAnalyticsSettings;
import 'package:path/path.dart' as p;

/// `dartvel.ads` read at generation, and `ads.g.dart`, the settings the
/// generated runtime hands to `DV.Ads` as the app starts.
class AdsGenerator {
  const AdsGenerator._();

  /// Reads and checks `dartvel.ads` from [dv], or returns null when the
  /// project declares none. Throws [StateError] naming the key.
  ///
  /// `DV-ADS-001`: the consent category must be one [analytics] declares.
  /// A category nobody declares is never answered, so no ad would ever
  /// load and nothing would say why.
  static DVAdsSettings? read(
    Map<Object?, Object?> dv, {
    required DVAnalyticsSettings? analytics,
  }) {
    final Object? ads = dv['ads'];
    if (ads == null) return null;
    if (ads is! Map) {
      throw StateError('dartvel.ads must be a map, not "$ads"');
    }
    final DVAdsSettings settings;
    try {
      settings = DVAdsSettings.fromConfig(ads);
    } on DVAdsConfigurationError catch (error) {
      throw StateError(error.message);
    }
    final String name = settings.consentCategory.name;
    if (analytics?.consent.declaration(settings.consentCategory) == null) {
      throw StateError(
        'DV-ADS-001: dartvel.ads.consent names "$name", which '
        'dartvel.analytics.consent.categories does not declare. Declare it '
        '(for example `$name: { default: denied, tracking: true }`) so the '
        'consent banner asks for it; ads load only after it is answered.',
      );
    }
    return settings;
  }

  /// Writes `lib/dartvel_client/ads.g.dart`, whether or not ads are
  /// declared: the runtime calls it unconditionally.
  static void generate({required String root, required DVAdsSettings? settings}) {
    final Directory out = Directory(p.join(root, 'lib', 'dartvel_client'))
      ..createSync(recursive: true);
    final StringBuffer sb = StringBuffer()
      ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
      ..writeln()
      ..writeln("import 'package:dartvel_core/dartvel.dart';")
      ..writeln()
      ..writeln('/// `dartvel.ads` from pubspec.yaml, as read and checked when this')
      ..writeln('/// file was generated; null when the project declares none.');
    if (settings == null) {
      sb.writeln('const DVAdsSettings? dartvelAdsSettings = null;');
    } else {
      sb.writeln('const DVAdsSettings? dartvelAdsSettings = '
          '${settings.toSource()};');
    }
    File(p.join(out.path, 'ads.g.dart')).writeAsStringSync(sb.toString());
  }
}
