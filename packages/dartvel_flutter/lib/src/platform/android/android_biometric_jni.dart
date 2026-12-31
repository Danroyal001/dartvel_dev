/// The fingerprint or face prompt on Android, over JNI.
///
/// The work is the generated `DartvelBiometrics` Java class, which `dartvel
/// build android` writes for an app whose code uses biometrics: it shows the
/// platform BiometricPrompt over the Activity in front and keeps its answer
/// for Dart to poll -- the SMS code, billing and capture bridges' shape, for
/// their reason: BiometricPrompt answers to an abstract callback class that
/// jnigen cannot subclass, on a thread Dart does not own.
library dartvel_flutter.platform.android.biometric_jni;

import 'package:dartvel_core/dartvel.dart'
    show DVBiometricException, DVBiometricFailure, dvAndroidBiometricBridgeClass, dvBiometricPromptRun;
import 'package:jni/jni.dart';

/// `biometrics.authenticate` on Android.
abstract final class DVAndroidBiometricPrompt {
  static JClass? _bridge;
  static bool _looked = false;

  static JClass? _class() {
    if (!_looked) {
      _looked = true;
      try {
        _bridge = JClass.forName(dvAndroidBiometricBridgeClass);
      } on Object {
        // An APK from plain `flutter build`, or from a build that did not
        // see the code use biometrics.
        _bridge = null;
      }
    }
    return _bridge;
  }

  /// Shows the prompt with [reason] as its title; true on a pass, otherwise
  /// throws [DVBiometricException] saying why it ended.
  static Future<bool> authenticate(Object? arguments) async {
    final JClass? bridge = _class();
    if (bridge == null) {
      throw const DVBiometricException(DVBiometricFailure.unsupported,
          detail: 'this APK has no DartvelBiometrics class; build it with dartvel build android');
    }
    final Object? reason = arguments is Map ? arguments['reason'] : null;
    final String title = reason is String && reason.isNotEmpty ? reason : "Confirm it's you";
    return dvBiometricPromptRun(
      start: () {
        final List<JString> texts = <JString>[title.toJString(), 'Use your fingerprint or face'.toJString(), 'Cancel'.toJString()];
        try {
          return bridge
              .staticMethodId('start', '(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;')
              .call(bridge, JString.type, <dynamic>[...texts])
              .toDartString(releaseOriginal: true);
        } finally {
          for (final JString text in texts) {
            text.release();
          }
        }
      },
      poll: (String id) {
        final JString key = id.toJString();
        try {
          return bridge
              .staticMethodId('poll', '(Ljava/lang/String;)Ljava/lang/String;')
              .callNullable(bridge, JString.type, <dynamic>[key])
              ?.toDartString(releaseOriginal: true);
        } finally {
          key.release();
        }
      },
      cancel: (String id) {
        final JString key = id.toJString();
        try {
          bridge.staticMethodId('cancel', '(Ljava/lang/String;)V').call(bridge, jvoid.type, <dynamic>[key]);
        } on Object {
          // Already closed.
        } finally {
          key.release();
        }
      },
    );
  }
}
