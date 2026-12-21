/// `dartvel.android.tv: true`: the app is listed on the Android TV and
/// Google TV home row.
///
/// A TV lists only apps whose launcher activity answers MAIN with the
/// LEANBACK_LAUNCHER category, shows each as a 320x180 banner, and the Play
/// Store offers an app to TVs only when nothing it requires is missing from
/// one -- and a TV has no touchscreen. So the setting adds the filter (beside
/// the phone's LAUNCHER one, which stays), a banner on `<application>`, and
/// declares leanback and the touchscreen optional.
///
/// It does not make the app the home screen; that is
/// `dartvel.android.launcher`, which already lists the app on a TV as part
/// of being one. With both on, nothing is declared twice.
///
/// Each edit is a marked block or an attribute the next build writes again,
/// so turning the setting off gives the manifest back as it was.
library dartvel_cli.build.android_tv;

import 'pwa_icons.dart';

const String _filterStart = '            <!-- dartvel.android.tv: begin -->';
const String _filterEnd = '            <!-- dartvel.android.tv: end -->';
const String _featuresStart = '    <!-- dartvel.android.tv features: begin -->';
const String _featuresEnd = '    <!-- dartvel.android.tv features: end -->';

/// The banner when the project has no icon to make one from: the launcher
/// icon, which is what `dartvel.android.launcher` uses too.
const String dvAndroidTvIconBanner = '@mipmap/ic_launcher';

/// The banner the build draws from the app's icon.
const String dvAndroidTvGeneratedBanner = '@drawable/dartvel_tv_banner';

/// Where the drawn banner is written, relative to the project root. TV
/// launchers read banners at xhdpi.
const String dvAndroidTvBannerPath = 'android/app/src/main/res/drawable-xhdpi/dartvel_tv_banner.png';

/// Whether `dartvel.android.tv` is true in [dartvel] (the `dartvel:` map
/// from pubspec.yaml).
bool dvAndroidTvEnabled(Map<Object?, Object?> dartvel) {
  final Object? android = dartvel['android'];
  return android is Map && android['tv'] == true;
}

String _strip(String manifest, String start, String end) =>
    manifest.replaceAll(RegExp('\n${RegExp.escape(start)}.*?${RegExp.escape(end)}', dotAll: true), '');

String _bannerAttribute(String banner) => ' android:banner="$banner"';

/// The `<application ...>` start tag's text, or '' when there is none.
String _applicationTag(String manifest) {
  final int app = manifest.indexOf('<application');
  if (app < 0) return '';
  final int close = manifest.indexOf('>', app);
  return close < 0 ? '' : manifest.substring(app, close);
}

/// [manifest] listed on the TV home row when [enabled], and without what an
/// earlier build added for it otherwise.
///
/// Runs after the home-launcher writer; [launcher] says whether that one is
/// on, because then the filter and the features are already there and only
/// the banner may be improved on: [banner] is [dvAndroidTvGeneratedBanner]
/// when the build drew one, else [dvAndroidTvIconBanner].
String dvAndroidTvManifest(String manifest, {required bool enabled, required bool launcher, String banner = dvAndroidTvIconBanner}) {
  String out = _strip(_strip(manifest, _filterStart, _filterEnd), _featuresStart, _featuresEnd);
  out = out.replaceFirst(_bannerAttribute(dvAndroidTvGeneratedBanner), '');
  final String iconBanner = _bannerAttribute(dvAndroidTvIconBanner);
  if (!launcher) out = out.replaceFirst(iconBanner, '');
  // The launcher writer leaves the icon banner off when it finds the one
  // this writer put there; with that one gone, put the launcher's back.
  if (launcher && !_applicationTag(out).contains('android:banner=') && out.contains('<application')) {
    out = out.replaceFirst('<application', '<application$iconBanner');
  }
  if (!enabled) return out;

  // The banner: the application's own if it names one, else ours.
  final String tag = _applicationTag(out);
  if (tag.contains(iconBanner) && banner != dvAndroidTvIconBanner) {
    out = out.replaceFirst(iconBanner, _bannerAttribute(banner));
  } else if (tag.isNotEmpty && !tag.contains('android:banner=')) {
    out = out.replaceFirst('<application', '<application${_bannerAttribute(banner)}');
  }

  // The filter, inside the activity that already answers LAUNCHER.
  if (!out.contains('android.intent.category.LEANBACK_LAUNCHER')) {
    final int launcherAt = out.indexOf('android.intent.category.LAUNCHER');
    final int close = launcherAt < 0 ? -1 : out.indexOf('</activity>', launcherAt);
    if (close >= 0) {
      final int closeLine = out.lastIndexOf('\n', close) + 1;
      const String filter = '$_filterStart\n'
          '            <intent-filter>\n'
          '                <action android:name="android.intent.action.MAIN"/>\n'
          '                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>\n'
          '            </intent-filter>\n'
          '$_filterEnd\n';
      out = '${out.substring(0, closeLine)}$filter${out.substring(closeLine)}';
    }
  }

  // Optional features, so the store offers the app to a TV.
  final List<String> features = <String>[
    if (!out.contains('"android.software.leanback"'))
      '    <uses-feature android:name="android.software.leanback" android:required="false"/>\n',
    if (!out.contains('"android.hardware.touchscreen"'))
      '    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>\n',
  ];
  final int application = out.indexOf('<application');
  if (features.isNotEmpty && application >= 0) {
    final int applicationLine = out.lastIndexOf('\n', application) + 1;
    final String block = '$_featuresStart\n${features.join()}$_featuresEnd\n';
    out = '${out.substring(0, applicationLine)}$block${out.substring(applicationLine)}';
  }
  return out;
}

/// The TV banner: [icon] centred on [background] (0xAARRGGBB), 320 by 180
/// and opaque, as the TV home row shows it.
DVRgbaImage dvAndroidTvBannerImage(DVRgbaImage icon, {required int background}) {
  const int width = 320;
  const int height = 180;
  const int side = 140;
  final DVRgbaImage banner = DVRgbaImage(width, height);
  final int red = (background >> 16) & 0xFF;
  final int green = (background >> 8) & 0xFF;
  final int blue = background & 0xFF;
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      banner.set(x, y, r: red, g: green, b: blue);
    }
  }
  final DVRgbaImage scaled = dvResizeRgba(icon, side, side);
  const int left = (width - side) ~/ 2;
  const int top = (height - side) ~/ 2;
  for (int y = 0; y < side; y++) {
    for (int x = 0; x < side; x++) {
      final List<int> pixel = scaled.get(x, y);
      final double alpha = pixel[3] / 255;
      banner.set(
        left + x,
        top + y,
        r: (pixel[0] * alpha + red * (1 - alpha)).round(),
        g: (pixel[1] * alpha + green * (1 - alpha)).round(),
        b: (pixel[2] * alpha + blue * (1 - alpha)).round(),
      );
    }
  }
  return banner;
}
