// The Android half of a texted code's field: the SMS User Consent bridge the
// build writes, the Play services library it needs and the Activity that
// shows Android's "allow this app to read this message" sheet.
//
// Only an app whose code asks for a texted code gets any of it: a library and
// an Activity nobody uses are weight on every install, and the consent API is
// Google Play services, which not every app wants to depend on. Nothing here
// declares an SMS permission -- the consent API needs none, and Play reviews
// any app that asks for READ_SMS. The Dart looks the bridge's methods up by
// name over JNI, which no compiler checks, so the names are checked here.
import 'dart:io';

import 'package:dartvel_cli/src/build/android_sms_code_bridge.dart';
import 'package:dartvel_core/dartvel.dart' show dvAndroidSmsConsentLibrary;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _groovy = 'android {\n}\n';
const String _kts = 'android {\n}\n';
const String _manifest = '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <application android:label="app">\n'
    '        <activity android:name=".MainActivity"/>\n'
    '    </application>\n'
    '</manifest>\n';

void main() {
  group('whether the app asks for a texted code', () {
    test('a field of the texted kind does', () {
      expect(dvSmsCodeAndroidWanted(null, <String>["DVModifier().input(kind: DVInputKind.smsCode)"]), isTrue);
      expect(dvSmsCodeAndroidWanted(null, <String>['input(label: "Code", kind: .smsCode)']), isTrue);
    });

    test('asking for a code sent by text does', () {
      expect(dvSmsCodeAndroidWanted(null, <String>['DV.Auth.askForCode(context, sentBy: .sms)']), isTrue);
      expect(dvSmsCodeAndroidWanted(null, <String>['sentBy: DVNotificationChannel.sms']), isTrue);
    });

    test('an authenticator or mailed code does not', () {
      expect(dvSmsCodeAndroidWanted(null, <String>['input(kind: .oneTimeCode)', 'askForCode(context)']), isFalse);
      // In a comment it is not code.
      expect(dvSmsCodeAndroidWanted(null, <String>['// kind: .smsCode one day']), isFalse);
    });

    test('dartvel.smsCode.androidConsent: false turns it off', () {
      expect(
          dvSmsCodeAndroidWanted(<String, Object?>{
            'smsCode': <String, Object?>{'androidConsent': false},
          }, <String>['kind: .smsCode']),
          isFalse);
    });
  });

  group('the Play services library', () {
    test('is added in a block of its own, once, in either script', () {
      final String groovy = dvAndroidGradleWithSmsConsent(_groovy, include: true, kotlinScript: false);
      expect(groovy, contains('implementation "$dvAndroidSmsConsentLibrary"'));
      expect(dvAndroidGradleWithSmsConsent(groovy, include: true, kotlinScript: false), groovy);
      final String kts = dvAndroidGradleWithSmsConsent(_kts, include: true, kotlinScript: true);
      expect(kts, contains('implementation("$dvAndroidSmsConsentLibrary")'));
    });

    test('comes back out when nothing asks for it', () {
      final String added = dvAndroidGradleWithSmsConsent(_groovy, include: true, kotlinScript: false);
      expect(dvAndroidGradleWithSmsConsent(added, include: false, kotlinScript: false), _groovy);
    });
  });

  group('the manifest', () {
    test('gets the consent Activity once, inside the application', () {
      final String added = dvAndroidSmsCodeManifest(_manifest, include: true);
      expect(added, contains('android:name="dev.dartvel.jni.DartvelSmsCode\$ConsentActivity"'));
      expect(added.indexOf('ConsentActivity'), lessThan(added.indexOf('</application>')));
      expect(added, contains('android:exported="false"'));
      expect(dvAndroidSmsCodeManifest(added, include: true), added);
      expect(dvAndroidSmsCodeManifest(added, include: false), _manifest);
    });

    test('declares no SMS permission', () {
      final String added = dvAndroidSmsCodeManifest(_manifest, include: true);
      expect(added, isNot(contains('uses-permission')));
      expect(dvAndroidSmsCodeBridgeSource(), isNot(contains('READ_SMS')));
      expect(dvAndroidSmsCodeBridgeSource(), isNot(contains('RECEIVE_SMS')));
    });
  });

  group('the bridge', () {
    final String java = dvAndroidSmsCodeBridgeSource();

    test('uses the consent API and launches only Play services own sheet', () {
      expect(java, contains('SmsRetriever.getClient'));
      expect(java, contains('startSmsUserConsent'));
      expect(java, contains('SmsRetriever.SEND_PERMISSION'));
      expect(java, contains('EXTRA_CONSENT_INTENT'));
      expect(java, contains('EXTRA_SMS_MESSAGE'));
      // The intent arrives in a broadcast; launching it unchecked is the
      // intent-redirection hole Play's review flags.
      expect(java, contains('"com.google.android.gms"'));
      expect(java, contains('RECEIVER_EXPORTED'));
    });

    test('declares every method the Dart looks up, with its JNI signature', () {
      final String dart = File(p.join('..', 'dartvel_flutter', 'lib', 'src', 'auth', 'sms_code_android_jni.dart'))
          .readAsStringSync();
      final Iterable<RegExpMatch> lookups =
          RegExp(r"staticMethodId\(\s*'([A-Za-z]+)'\s*,\s*'([^']+)'").allMatches(dart);
      expect(lookups, isNotEmpty);
      for (final RegExpMatch lookup in lookups) {
        final String name = lookup.group(1)!;
        final String signature = lookup.group(2)!;
        final String returns = signature.endsWith(')V') ? 'void' : 'String';
        final String parameters = signature.startsWith('()') ? '' : 'String id';
        expect(java, contains('public static $returns $name($parameters)'), reason: '$name$signature');
      }
    });

    test('is written where the class name says', () {
      expect(dvAndroidSmsCodeBridgePath, 'android/app/src/main/java/dev/dartvel/jni/DartvelSmsCode.java');
      expect(java, contains('package dev.dartvel.jni;'));
      expect(java, contains('public final class DartvelSmsCode'));
    });
  });
}
