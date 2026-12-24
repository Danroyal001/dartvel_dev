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

import 'package:dartvel_core/dartvel.dart' show DVAdMobSettings;

const String _androidName = 'com.google.android.gms.ads.APPLICATION_ID';
const String _androidStart = '        <!-- dartvel.ads: begin -->';
const String _androidEnd = '        <!-- dartvel.ads: end -->';
const String _plistStart = '\t<!-- dartvel.ads: begin -->';
const String _plistEnd = '\t<!-- dartvel.ads: end -->';

String _xml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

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
      'android:value="${_xml(id)}"/>\n'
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
      '\t<string>${_xml(id)}</string>\n'
      '$_plistEnd\n';
  return '${stripped.substring(0, close)}$block${stripped.substring(close)}';
}
