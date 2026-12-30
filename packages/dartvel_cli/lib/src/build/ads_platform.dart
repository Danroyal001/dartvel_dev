/// `dartvel.ads.admob`, written into each platform's own files at build
/// time: the `com.google.android.gms.ads.APPLICATION_ID` meta-data Android
/// reads and the `GADApplicationIdentifier` key iOS reads. The Google Mobile
/// Ads SDK ends the app on launch without them.
///
/// Nothing here asks a developer to edit `android/` or `ios/`. What goes
/// into a file Dartvel does not own is a marked block that a later build
/// replaces and takes out when the declaration goes; an ID the developer
/// already wrote outside the block is theirs and is left alone.
library dartvel_cli.build.ads_platform;

import 'package:dartvel_core/dartvel.dart'
    show DVAdMobSettings, DVAdsSettings, DVGoogleAdsTestIds, dvAdMobAppIdValid;
import '../utils/helpers.dart' show escXml;

const String _androidName = 'com.google.android.gms.ads.APPLICATION_ID';
const String _androidStart = '        <!-- dartvel.ads: begin -->';
const String _androidEnd = '        <!-- dartvel.ads: end -->';
const String _plistStart = '\t<!-- dartvel.ads: begin -->';
const String _plistEnd = '\t<!-- dartvel.ads: end -->';

String _strip(String text, String start, String end) => text.replaceAll(
    RegExp('${RegExp.escape(start)}.*?${RegExp.escape(end)}\n', dotAll: true),
    '');

/// [manifest] with the AdMob Android app ID of [admob] in a marked block
/// inside `<application>`, or with the block removed when there is none.
String dvAndroidManifestWithAdMob(String manifest, DVAdMobSettings? admob) {
  final String stripped = _strip(manifest, _androidStart, _androidEnd);
  final String? id = admob?.androidAppId;
  if (id == null) return stripped;
  if (stripped.contains('android:name="$_androidName"')) return stripped;
  final Match? open = RegExp(r'<application\b[^>]*>\n?').firstMatch(stripped);
  if (open == null) return stripped;
  final String block = '$_androidStart\n'
      '        <meta-data android:name="$_androidName" '
      'android:value="${escXml(id)}"/>\n'
      '$_androidEnd\n';
  return '${stripped.substring(0, open.end)}$block'
      '${stripped.substring(open.end)}';
}

/// [plist] with `GADApplicationIdentifier` from [admob] in a marked block
/// in its top dictionary, or with the block removed when there is none.
String dvInfoPlistWithAdMob(String plist, DVAdMobSettings? admob) {
  final String stripped = _strip(plist, _plistStart, _plistEnd);
  final String? id = admob?.iosAppId;
  if (id == null) return stripped;
  if (stripped.contains('<key>GADApplicationIdentifier</key>')) return stripped;
  final int close = stripped.lastIndexOf('</dict>');
  if (close < 0) return stripped;
  final String block = '$_plistStart\n'
      '\t<key>GADApplicationIdentifier</key>\n'
      '\t<string>${escXml(id)}</string>\n'
      '$_plistEnd\n';
  return '${stripped.substring(0, close)}$block${stripped.substring(close)}';
}

/// The AdMob app IDs the build writes, from `dartvel.ads.admob`, or else
/// from the mount of the `dartvel_google_ads` module
/// (`dartvel.modules.<id>.config.admob`), with Google's sample app IDs for
/// any it leaves out: the module links the SDK, which needs one. Null when
/// neither is there.
DVAdMobSettings? dvAdMobFromDartvel(Map<Object?, Object?> dartvel) {
  final Object? ads = dartvel['ads'];
  if (ads is Map) {
    final DVAdMobSettings? declared = DVAdsSettings.fromConfig(ads).admob;
    if (declared != null) return declared;
  }
  final Object? modules = dartvel['modules'];
  if (modules is! Map) return null;
  for (final Object? mount in modules.values) {
    if (mount is! Map || mount['package'] != 'dartvel_google_ads') continue;
    // The module links the Google Mobile Ads SDK, which stops an app whose
    // manifest or Info.plist has no app ID: Google's sample IDs when none is
    // set (they serve only test ads).
    final Object? mounted = mount['config'];
    final Map<Object?, Object?> config = mounted is Map ? mounted : const <Object?, Object?>{};
    final Object? admob = config['admob'];
    String? id(String key) {
      final Object? value = admob is Map ? admob[key] : null;
      if (value == null) return null;
      if (value is! String || !dvAdMobAppIdValid(value)) {
        throw StateError('dartvel_google_ads: config.admob.$key must be an AdMob '
            'app ID like ca-app-pub-1234567890123456~1234567890, not "$value"');
      }
      return value;
    }

    return DVAdMobSettings(
      androidAppId: id('androidAppId') ?? DVGoogleAdsTestIds.androidAppId,
      iosAppId: id('iosAppId') ?? DVGoogleAdsTestIds.iosAppId,
    );
  }
  return null;
}
