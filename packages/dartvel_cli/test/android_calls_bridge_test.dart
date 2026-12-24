// DV.Calls reaches an Android device through Java the build writes, one
// Gradle dependency and four manifest lines. Each is silent when wrong: a
// bridge left out looks like a target with no calls, a dependency added
// twice fails the second build with duplicate classes, a missing
// RECORD_AUDIO line makes the permission request fail with no dialog shown,
// and a release build without INTERNET gathers no routes and never
// connects. And one left behind after `dartvel.calls` is removed ships a
// microphone permission the store listing has to explain.
import 'package:dartvel_cli/src/build/android_calls_bridge.dart';
import 'package:dartvel_core/dartvel.dart' show dvAndroidCallsBridgeClass, dvAndroidWebrtcLibrary;
import 'package:test/test.dart';

const String groovy = '''
plugins {
    id "com.android.application"
    id "dev.flutter.flutter-gradle-plugin"
}

android {
    namespace "com.example.app"
}

flutter {
    source "../.."
}
''';

const String kotlin = '''
plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.app"
}

flutter {
    source = "../.."
}
''';

/// Flutter's release manifest: no INTERNET.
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

void main() {
  group('dartvel.calls', () {
    test('is declared by true or by a map of settings', () {
      expect(dvCallsDeclared(<String, Object?>{'calls': true}), isTrue);
      expect(dvCallsDeclared(<String, Object?>{'calls': <String, Object?>{}}), isTrue);
      expect(dvCallsDeclared(<String, Object?>{'calls': <String, Object?>{'enabled': false}}), isFalse);
      expect(dvCallsDeclared(<String, Object?>{'calls': false}), isFalse);
      expect(dvCallsDeclared(<String, Object?>{}), isFalse);
      expect(dvCallsDeclared(null), isFalse);
    });
  });

  group('the Gradle dependency', () {
    for (final (String name, String script, bool kts) in <(String, String, bool)>[
      ('Groovy', groovy, false),
      ('Kotlin script', kotlin, true),
    ]) {
      test('$name: added once, rewritten not appended, removed cleanly', () {
        final String once = dvAndroidGradleWithCalls(script, include: true, kotlinScript: kts);
        expect(once, contains(kts ? 'implementation("$dvAndroidWebrtcLibrary")' : 'implementation "$dvAndroidWebrtcLibrary"'));
        expect(count(once, dvAndroidWebrtcLibrary), 1);
        final String twice = dvAndroidGradleWithCalls(once, include: true, kotlinScript: kts);
        expect(twice, once);
        expect(dvAndroidGradleWithCalls(twice, include: false, kotlinScript: kts), script);
      });
    }

    test('leaves the billing block beside it alone', () {
      const String billing = '$groovy\n// dartvel.purchases: start\ndependencies {\n}\n// dartvel.purchases: end\n';
      final String both = dvAndroidGradleWithCalls(billing, include: true, kotlinScript: false);
      expect(both, contains('// dartvel.purchases: start'));
      expect(dvAndroidGradleWithCalls(both, include: false, kotlinScript: false), billing);
    });

    test('the library is the one on Maven Central, pinned', () {
      expect(dvAndroidWebrtcLibrary, 'io.getstream:stream-webrtc-android:1.3.10');
    });
  });

  group('the manifest', () {
    test('declares the microphone, audio settings and INTERNET, with the microphone optional', () {
      final String out = dvAndroidCallsManifest(manifest, include: true);
      for (final String permission in <String>[
        'android.permission.RECORD_AUDIO',
        'android.permission.MODIFY_AUDIO_SETTINGS',
        'android.permission.INTERNET',
      ]) {
        expect(count(out, '<uses-permission android:name="$permission"/>'), 1, reason: permission);
      }
      expect(out, contains('<uses-feature android:name="android.hardware.microphone" android:required="false"/>'));
      // Above <application>, where the merger reads them.
      expect(out.indexOf('RECORD_AUDIO'), lessThan(out.indexOf('<application')));
    });

    test('a second build changes nothing, and removing it gives the manifest back', () {
      final String once = dvAndroidCallsManifest(manifest, include: true);
      expect(dvAndroidCallsManifest(once, include: true), once);
      expect(dvAndroidCallsManifest(once, include: false), manifest);
      expect(dvAndroidCallsManifest(manifest, include: false), manifest);
    });

    test('does not declare a permission a second time when another block already does', () {
      final String withInternet = manifest.replaceFirst(
        '    <application',
        '    <uses-permission android:name="android.permission.INTERNET"/>\n'
            '    <uses-permission android:name="android.permission.RECORD_AUDIO"/>\n'
            '    <application',
      );
      final String out = dvAndroidCallsManifest(withInternet, include: true);
      expect(count(out, 'android.permission.INTERNET"'), 1);
      expect(count(out, 'android.permission.RECORD_AUDIO"'), 1);
      expect(count(out, 'android.permission.MODIFY_AUDIO_SETTINGS"'), 1);
      expect(dvAndroidCallsManifest(out, include: false), withInternet);
    });
  });

  group('the Java bridge', () {
    final String source = dvAndroidCallsBridgeSource();

    test('is the class the Dart backend looks up', () {
      expect(dvAndroidCallsBridgePath, 'android/app/src/main/java/$dvAndroidCallsBridgeClass.java');
      expect(source, contains('package dev.dartvel.jni;'));
      expect(source, contains('public final class DartvelCalls'));
    });

    test('has the three statics Dart calls, and no callbacks into Dart', () {
      expect(source, contains('public static String start(String request)'));
      expect(source, contains('public static String poll(String id)'));
      expect(source, contains('public static String drainStates()'));
    });

    test('answers every operation the Dart backend sends', () {
      for (final String op in <String>['available', 'open', 'offer', 'answer', 'accept', 'close']) {
        expect(source, contains('case "$op":'), reason: op);
      }
    });

    test('asks for the microphone through the permission activity every build has', () {
      expect(source, contains('DartvelActivityBridge.begin("permissions"'));
      // Inside a Java string literal, so its quotes are escaped.
      expect(source, contains(r'{\"permission\":\"microphone\"}'));
    });

    test('says plainly when there is no microphone', () {
      expect(source, contains('PackageManager.FEATURE_MICROPHONE'));
      expect(source, contains('This device has no microphone.'));
      expect(source, contains('Microphone permission was refused.'));
    });

    test('plays through the speaker in communication mode, and restores it', () {
      expect(source, contains('AudioManager.MODE_IN_COMMUNICATION'));
      expect(source, contains('setSpeakerphoneOn(true)'));
      expect(source, contains('setMode(savedMode)'));
    });

    test('uses the hardware echo canceller and noise suppressor where the device has them', () {
      expect(source, contains('JavaAudioDeviceModule.isBuiltInAcousticEchoCancelerSupported()'));
      expect(source, contains('JavaAudioDeviceModule.isBuiltInNoiseSuppressorSupported()'));
    });

    test('hands over a complete description: gathering waited for, three seconds at most', () {
      expect(source, contains('IceGatheringState.COMPLETE'));
      expect(source, contains('GATHER_LIMIT_MS = 3000'));
    });

    test('is balanced Java: every brace and parenthesis closes', () {
      // Not a compiler, but the mistake a string template makes most.
      final String code = source.replaceAll(RegExp(r'"(?:[^"\\]|\\.)*"'), '""').replaceAll(RegExp(r'//[^\n]*'), '');
      expect(count(code, '{'), count(code, '}'));
      expect(count(code, '('), count(code, ')'));
    });
  });
}
