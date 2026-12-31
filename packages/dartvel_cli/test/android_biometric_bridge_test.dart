// The Android half of DV.Platform.biometrics.authenticate(): the Java class
// the build writes, which shows the platform BiometricPrompt and keeps its
// answer for Dart to poll.
//
// Until this, Android bound only canAuthenticate. The prompt reports to an
// abstract callback class that jnigen cannot subclass, so authenticate() was
// never registered: every call threw "not registered", and Dartvel
// Authenticator showed "The fingerprint or face check did not pass." the
// moment its button was pressed, on a Samsung whose fingerprint and face
// both work (owner, 31 Dec 2026). The Dart looks the methods up by name over
// JNI, which no compiler checks, so the names are checked here.
import 'dart:io';

import 'package:dartvel_cli/src/build/android_biometric_bridge.dart';
import 'package:dartvel_core/dartvel.dart'
    show dvAndroidBiometricBridgeClass, dvAndroidBiometricNoActivity, dvAndroidBiometricPromptThrew;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  final String java = dvAndroidBiometricBridgeSource();

  group('when it is written', () {
    test('for code that uses biometrics, in either spelling', () {
      expect(dvAndroidBiometricBridgeWanted(sources: <String>['await DV.Platform.biometrics.authenticate();'], declared: const <String>[]), isTrue);
      expect(dvAndroidBiometricBridgeWanted(sources: <String>['await DV.Biometrics.authenticate();'], declared: const <String>[]), isTrue);
    });

    test('or when pubspec declares the biometrics permission', () {
      expect(dvAndroidBiometricBridgeWanted(sources: <String>['DVText("hi")'], declared: const <String>['biometrics']), isTrue);
    });

    test('and not for an app that never asks', () {
      expect(dvAndroidBiometricBridgeWanted(sources: <String>['DVText("hi")'], declared: const <String>['camera']), isFalse);
    });
  });

  group('the Java', () {
    test('uses the platform prompt, so no FragmentActivity or AndroidX is needed', () {
      expect(java, contains('import android.hardware.biometrics.BiometricPrompt;'));
      expect(java, isNot(contains('androidx.biometric')));
      expect(java, isNot(contains('FragmentActivity')));
      expect(java, contains('new BiometricPrompt.AuthenticationCallback()'));
    });

    test('accepts a weak biometric, so a Samsung face counts as well as a fingerprint', () {
      // Samsung's face unlock is Class 2 (weak). Asking for BIOMETRIC_STRONG
      // leaves a person who enrolled only their face with "no biometrics".
      // Nothing is bound to a key here (no CryptoObject), so weak is enough
      // and matches what canAuthenticate() answers.
      expect(java, contains('setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_WEAK)'));
      expect(java, isNot(contains('BIOMETRIC_STRONG')));
      expect(java, isNot(contains('CryptoObject')));
    });

    test('shows the prompt over the Activity in front, on its main thread', () {
      expect(java, contains('DartvelContext.activity()'));
      expect(java, contains('runOnUiThread'));
      expect(java, contains('new BiometricPrompt.Builder(activity)'));
      expect(java, contains('setNegativeButton('));
    });

    test('reports every way the prompt can end, with the platform code', () {
      expect(java, contains('public void onAuthenticationSucceeded('));
      expect(java, contains('public void onAuthenticationError(int code, CharSequence detail)'));
      // One missed finger is not the end: the prompt stays up for another try.
      expect(java, contains('public void onAuthenticationFailed()'));
      // The platform prompt has no NEGATIVE_BUTTON code (that is AndroidX's);
      // its Cancel button is reported as the person cancelling.
      expect(java, contains('BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED'));
      expect(java, contains('Build.VERSION.SDK_INT < 28'));
      expect(java, contains('$dvAndroidBiometricNoActivity'));
      expect(java, contains('$dvAndroidBiometricPromptThrew'));
    });

    test('declares every method the Dart looks up, with its JNI signature', () {
      final String dart = File(p.join('..', 'dartvel_flutter', 'lib', 'src', 'platform', 'android', 'android_biometric_jni.dart'))
          .readAsStringSync();
      final Iterable<RegExpMatch> lookups =
          RegExp(r"staticMethodId\(\s*'([A-Za-z]+)'\s*,\s*'([^']+)'").allMatches(dart);
      expect(lookups.map((RegExpMatch m) => m.group(1)).toSet(), <String>{'start', 'poll', 'cancel'});
      const Map<String, String> declared = <String, String>{
        'start': 'public static String start(String title, String subtitle, String cancelLabel)',
        'poll': 'public static String poll(String id)',
        'cancel': 'public static void cancel(String id)',
      };
      const Map<String, String> signatures = <String, String>{
        'start': '(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;',
        'poll': '(Ljava/lang/String;)Ljava/lang/String;',
        'cancel': '(Ljava/lang/String;)V',
      };
      for (final RegExpMatch lookup in lookups) {
        final String name = lookup.group(1)!;
        expect(lookup.group(2), signatures[name], reason: name);
        expect(java, contains(declared[name]), reason: name);
      }
    });

    test('is written where the class name says', () {
      expect(dvAndroidBiometricBridgePath, 'android/app/src/main/java/$dvAndroidBiometricBridgeClass.java');
      expect(java, contains('package dev.dartvel.jni;'));
      expect(java, contains('public final class DartvelBiometrics'));
    });
  });
}
