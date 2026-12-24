// `dartvel.ads` at generation and at build.
//
// Generation: the ads settings reach the running app through `ads.g.dart`,
// and a consent category the analytics policy does not declare stops the
// build (DV-ADS-001) -- otherwise the category is never answered and no ad
// ever loads, with nothing to say why.
//
// Build: the Google Mobile Ads SDK reads the AdMob app ID from the Android
// manifest and the iOS Info.plist and ends the app on launch without it.
// The build writes it into a marked block, so `android/` and `ios/` are
// never edited by hand, and takes it out again when the declaration goes.
import 'dart:io';

import 'package:dartvel_cli/src/build/ads_platform.dart';
import 'package:dartvel_cli/src/generators/routes_generator.dart' as routes;
import 'package:dartvel_core/dartvel.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _analytics = '''
  analytics:
    consent:
      version: "2026-12-01"
      categories:
        ads: { default: denied, tracking: true }
''';

const String _ads = '''
  ads:
    consent: ads
    adsense:
      publisherId: ca-pub-1234567890123456
    admob:
      androidAppId: ca-app-pub-1234567890123456~1111111111
''';

Directory _project(String dartvel) {
  final Directory dir = Directory.systemTemp.createTempSync('dv_ads_gen_');
  File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('''
name: ads_probe
publish_to: none
environment:
  sdk: ^3.9.0
dartvel:
  prodBackendHost: https://example.com
$dartvel''');
  File(p.join(dir.path, 'lib', 'pages', 'index.page.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''
import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'Home')
Widget _indexPage(BuildContext context) => const DVText('Home');
''');
  return dir;
}

const String _manifest = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:label="probe">
        <activity android:name=".MainActivity"/>
    </application>
</manifest>
''';

const String _plist = '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
\t<key>CFBundleName</key>
\t<string>probe</string>
</dict>
</plist>
''';

void main() {
  final List<Directory> made = <Directory>[];
  tearDownAll(() {
    for (final Directory d in made) {
      if (d.existsSync()) d.deleteSync(recursive: true);
    }
  });
  Directory project(String dartvel) {
    final Directory d = _project(dartvel);
    made.add(d);
    return d;
  }

  String generated(Directory dir, String name) =>
      File(p.join(dir.path, 'lib', 'dartvel_client', name)).readAsStringSync();

  group('generation', () {
    test('ads.g.dart carries the declared settings and the barrel exports it',
        () async {
      final Directory dir = project('$_analytics$_ads');
      await routes.generate(root_: dir.path);
      final String ads = generated(dir, 'ads.g.dart');
      expect(ads, contains("publisherId: 'ca-pub-1234567890123456'"));
      expect(ads, contains("consentCategory: DVConsentCategory('ads')"));
      expect(generated(dir, 'dartvel_client.dart'),
          contains("export 'ads.g.dart';"));
      // The runtime hands them to DV.Ads as the app starts.
      expect(generated(dir, 'dartvel_runtime.dart'),
          contains('DVAds.configure(dartvelAdsSettings)'));
    });

    test('an application with no ads gets null settings, not an error',
        () async {
      final Directory dir = project('');
      await routes.generate(root_: dir.path);
      expect(generated(dir, 'ads.g.dart'),
          contains('const DVAdsSettings? dartvelAdsSettings = null;'));
    });

    test('DV-ADS-001: a consent category analytics does not declare stops '
        'the build before anything is written', () async {
      final Directory dir = project(_ads);
      await expectLater(
        routes.generate(root_: dir.path),
        throwsA(isA<StateError>().having(
            (StateError e) => e.message,
            'message',
            allOf(contains('DV-ADS-001'), contains('dartvel.ads.consent'),
                contains('ads')))),
      );
      expect(Directory(p.join(dir.path, 'lib', 'dartvel_client')).existsSync(),
          isFalse);
    });

    test('a malformed publisher ID stops the build, by key', () async {
      final Directory dir = project('$_analytics${_ads.replaceFirst(
          'ca-pub-1234567890123456', 'pub-12')}');
      await expectLater(
        routes.generate(root_: dir.path),
        throwsA(isA<StateError>().having((StateError e) => e.message,
            'message', contains('dartvel.ads.adsense.publisherId'))),
      );
    });
  });

  group('Android manifest', () {
    const DVAdMobSettings admob = DVAdMobSettings(
        androidAppId: 'ca-app-pub-1234567890123456~1111111111');

    test('the app ID goes inside <application>, in a marked block', () {
      final String out = dvAndroidManifestWithAdMob(_manifest, admob);
      final int application = out.indexOf('<application');
      final int meta = out.indexOf(
          'android:name="com.google.android.gms.ads.APPLICATION_ID"');
      expect(meta, greaterThan(application));
      expect(meta, lessThan(out.indexOf('</application>')));
      expect(out,
          contains('android:value="ca-app-pub-1234567890123456~1111111111"'));
    });

    test('a second build replaces the block instead of adding another', () {
      final String once = dvAndroidManifestWithAdMob(_manifest, admob);
      final String twice = dvAndroidManifestWithAdMob(once, admob);
      expect(twice, once);
    });

    test('no Android app ID takes the block back out', () {
      final String once = dvAndroidManifestWithAdMob(_manifest, admob);
      expect(dvAndroidManifestWithAdMob(once, null), _manifest);
      expect(dvAndroidManifestWithAdMob(once, const DVAdMobSettings()),
          _manifest);
    });

    test('an ID the developer wrote outside the block is theirs', () {
      final String own = _manifest.replaceFirst(
          '<activity',
          '<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" '
              'android:value="ca-app-pub-9~9"/>\n        <activity');
      expect(dvAndroidManifestWithAdMob(own, admob), own);
    });
  });

  group('iOS Info.plist', () {
    const DVAdMobSettings admob =
        DVAdMobSettings(iosAppId: 'ca-app-pub-1234567890123456~2222222222');

    test('GADApplicationIdentifier is written in the top dictionary', () {
      final String out = dvInfoPlistWithAdMob(_plist, admob);
      expect(
          out,
          contains('<key>GADApplicationIdentifier</key>\n'
              '\t<string>ca-app-pub-1234567890123456~2222222222</string>'));
      expect(out.indexOf('GADApplicationIdentifier'),
          lessThan(out.lastIndexOf('</dict>')));
    });

    test('is idempotent and comes back out', () {
      final String once = dvInfoPlistWithAdMob(_plist, admob);
      expect(dvInfoPlistWithAdMob(once, admob), once);
      expect(dvInfoPlistWithAdMob(once, null), _plist);
    });
  });
}
