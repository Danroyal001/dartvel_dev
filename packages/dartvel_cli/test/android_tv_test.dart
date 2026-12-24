// `dartvel.android.tv: true` lists an app on the Android TV / Google TV
// home row without making it the home app. Each mistake is silent: no
// LEANBACK_LAUNCHER filter and the TV never shows the app; no banner and
// the row shows an empty tile; a required touchscreen and the store hides
// it from every TV; a HOME filter and the app hijacks the home button; and
// with dartvel.android.launcher on as well, two copies of the same filter.
import 'package:dartvel_cli/src/build/android_home_launcher.dart';
import 'package:dartvel_cli/src/build/android_tv.dart';
import 'package:dartvel_cli/src/build/pwa_icons.dart';
import 'package:test/test.dart';

const String manifest = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:label="app"
        android:name="\${applicationName}"
        android:icon="@mipmap/ic_launcher">
        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
    </application>
</manifest>
''';

int count(String haystack, String needle) => needle.allMatches(haystack).length;

/// The two writers in the order the build runs them.
String build(String manifest, {required bool launcher, required bool tv, String banner = dvAndroidTvIconBanner}) =>
    dvAndroidTvManifest(
      dvAndroidHomeLauncherManifest(manifest, enabled: launcher),
      enabled: tv,
      launcher: launcher,
      banner: banner,
    );

void main() {
  group('dartvel.android.tv', () {
    test('is read from dartvel.android, and only true turns it on', () {
      expect(dvAndroidTvEnabled(<String, Object?>{
        'android': <String, Object?>{'tv': true},
      }), isTrue);
      expect(dvAndroidTvEnabled(<String, Object?>{
        'android': <String, Object?>{'tv': false},
      }), isFalse);
      expect(dvAndroidTvEnabled(<String, Object?>{}), isFalse);
    });
  });

  group('the manifest', () {
    test('lists the app on the TV home row and keeps the phone launcher', () {
      final String out = dvAndroidTvManifest(manifest, enabled: true, launcher: false);
      expect(count(out, 'android.intent.category.LEANBACK_LAUNCHER'), 1);
      expect(count(out, 'android.intent.category.LAUNCHER"'), 1);
      // Inside the launcher activity.
      expect(out.indexOf('LEANBACK_LAUNCHER'), greaterThan(out.indexOf('<activity')));
      expect(out.indexOf('LEANBACK_LAUNCHER'), lessThan(out.indexOf('</activity>')));
      expect(out, contains('<application android:banner="@mipmap/ic_launcher"'));
      expect(out, contains('<uses-feature android:name="android.software.leanback" android:required="false"/>'));
      expect(out, contains('<uses-feature android:name="android.hardware.touchscreen" android:required="false"/>'));
      expect(out.indexOf('android.software.leanback'), lessThan(out.indexOf('<application')));
    });

    test('never makes the app a home app', () {
      final String out = dvAndroidTvManifest(manifest, enabled: true, launcher: false);
      expect(out, isNot(contains('android.intent.category.HOME')));
      expect(out, isNot(contains('<queries>')));
    });

    test('uses the generated banner when there is one', () {
      final String out = dvAndroidTvManifest(manifest, enabled: true, launcher: false, banner: dvAndroidTvGeneratedBanner);
      expect(out, contains('android:banner="@drawable/dartvel_tv_banner"'));
      expect(count(out, 'android:banner='), 1);
    });

    test('keeps a banner the application named itself', () {
      final String own = manifest.replaceFirst('<application', '<application android:banner="@drawable/my_banner"');
      final String out = dvAndroidTvManifest(own, enabled: true, launcher: false, banner: dvAndroidTvGeneratedBanner);
      expect(count(out, 'android:banner='), 1);
      expect(out, contains('@drawable/my_banner'));
      expect(dvAndroidTvManifest(out, enabled: false, launcher: false), own);
    });

    test('a second build changes nothing, and turning it off gives the manifest back', () {
      for (final String banner in <String>[dvAndroidTvIconBanner, dvAndroidTvGeneratedBanner]) {
        final String once = dvAndroidTvManifest(manifest, enabled: true, launcher: false, banner: banner);
        expect(dvAndroidTvManifest(once, enabled: true, launcher: false, banner: banner), once);
        expect(dvAndroidTvManifest(once, enabled: false, launcher: false), manifest);
      }
      expect(dvAndroidTvManifest(manifest, enabled: false, launcher: false), manifest);
    });
  });

  group('with dartvel.android.launcher as well', () {
    test('no line twice: one LEANBACK filter, one banner, one of each feature', () {
      final String out = build(manifest, launcher: true, tv: true);
      expect(count(out, 'android.intent.category.LEANBACK_LAUNCHER'), 1);
      expect(count(out, 'android:banner='), 1);
      expect(count(out, 'android.software.leanback'), 1);
      expect(count(out, 'android.hardware.touchscreen'), 1);
    });

    test('the generated banner replaces the icon the launcher put there, once', () {
      final String out = build(manifest, launcher: true, tv: true, banner: dvAndroidTvGeneratedBanner);
      expect(count(out, 'android:banner='), 1);
      expect(out, contains('android:banner="@drawable/dartvel_tv_banner"'));
      // Built again: still one banner, still ours.
      final String again = build(out, launcher: true, tv: true, banner: dvAndroidTvGeneratedBanner);
      expect(again, out);
    });

    test('every combination, built after any other, settles on the same manifest', () {
      final List<(bool, bool)> settings = <(bool, bool)>[(false, false), (true, false), (false, true), (true, true)];
      for (final (bool launcher, bool tv) from in settings) {
        for (final (bool launcher, bool tv) to in settings) {
          final String fresh = build(manifest, launcher: to.$1, tv: to.$2, banner: dvAndroidTvGeneratedBanner);
          final String after = build(
            build(manifest, launcher: from.$1, tv: from.$2, banner: dvAndroidTvGeneratedBanner),
            launcher: to.$1,
            tv: to.$2,
            banner: dvAndroidTvGeneratedBanner,
          );
          expect(after, fresh, reason: 'from $from to $to');
        }
      }
    });
  });

  group('the banner image', () {
    test('is 320 by 180, opaque, with the icon centred on the background', () {
      final DVRgbaImage icon = DVRgbaImage(64, 64);
      for (int y = 0; y < 64; y++) {
        for (int x = 0; x < 64; x++) {
          icon.set(x, y, r: 255, g: 0, b: 0, a: 255);
        }
      }
      final DVRgbaImage banner = dvAndroidTvBannerImage(icon, background: 0xFF102030);
      expect(banner.width, 320);
      expect(banner.height, 180);
      expect(banner.get(5, 5), <int>[0x10, 0x20, 0x30, 255]);
      expect(banner.get(160, 90), <int>[255, 0, 0, 255]);
      final DVRgbaImage decoded = dvPngDecode(dvPngEncode(banner));
      expect(decoded.width, 320);
      expect(decoded.height, 180);
    });
  });
}
