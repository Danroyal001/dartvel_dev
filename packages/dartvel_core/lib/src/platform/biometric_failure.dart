/// Why a fingerprint or face prompt ended without a pass, and the words a
/// person is shown for it.
///
/// `DV.Platform.biometrics.authenticate()` answers true on a pass and throws
/// [DVBiometricException] otherwise, carrying one of these. Before, Android
/// had no prompt at all and every caller could only say "did not pass",
/// which told a person whose sensor works that their finger was wrong.
library;

import 'dart:convert';

/// The ways a fingerprint or face check ends without a pass.
enum DVBiometricFailure {
  /// The person closed the prompt, pressed its Cancel button, or the system
  /// closed it (another app came to the front, the screen went off).
  cancelled('The fingerprint or face check was cancelled.'),

  /// The device has a sensor but nobody has added a fingerprint or face.
  notEnrolled('No fingerprint or face is set up on this device. Add one in the device settings, then try again.'),

  /// The sensor is there but busy, out of space, or waiting for an update.
  unavailable('The fingerprint or face sensor is not available right now. Try again in a moment.'),

  /// Too many wrong tries; the sensor is locked for about 30 seconds.
  lockedOut('Too many tries. Wait 30 seconds, then try again.'),

  /// Too many lockouts; only the device's PIN, pattern or password unlocks
  /// the sensor again.
  lockedOutPermanently('Too many tries. Unlock the device with its PIN, pattern or password, then try again.'),

  /// The sensor could not read or match what it was shown.
  failed('The fingerprint or face was not recognised. Try again.'),

  /// Nobody answered the prompt in time.
  timedOut('The fingerprint or face check timed out. Try again.'),

  /// This device, or this build of the app, has no fingerprint or face check.
  unsupported('This device cannot check a fingerprint or face.');

  const DVBiometricFailure(this.message);

  /// A plain sentence for the person holding the device.
  final String message;
}

/// A fingerprint or face check that ended without a pass.
class DVBiometricException implements Exception {
  const DVBiometricException(this.failure, {this.code, this.detail});

  final DVBiometricFailure failure;

  /// The platform's own error code, when it gave one (Android's
  /// `BiometricPrompt.BIOMETRIC_ERROR_*`).
  final int? code;

  /// The platform's own words, for logs. Not for the person: they vary by
  /// vendor and language and are sometimes empty.
  final String? detail;

  /// What to show the person.
  String get message => failure.message;

  @override
  String toString() => message;
}

/// The generated Java class behind the Android prompt (`dartvel build
/// android` writes it into every Android project), as JNI names it.
const String dvAndroidBiometricBridgeClass = 'dev/dartvel/jni/DartvelBiometrics';

/// The bridge's own code: no Activity was in front to show the prompt over.
const int dvAndroidBiometricNoActivity = -100;

/// The bridge's own code: building or showing the prompt threw.
const int dvAndroidBiometricPromptThrew = -101;

/// What an Android `BiometricPrompt` error [code] means.
///
/// Codes are `BiometricPrompt.BIOMETRIC_ERROR_*`, plus `-2` (the bridge on
/// an Android older than 9, which has no prompt) and the bridge's own
/// [dvAndroidBiometricNoActivity] and [dvAndroidBiometricPromptThrew]. A
/// code this does not know is [DVBiometricFailure.failed], never a pass.
DVBiometricFailure dvAndroidBiometricPromptFailure(int code) => switch (code) {
      1 => .unavailable, // HW_UNAVAILABLE
      2 => .failed, // UNABLE_TO_PROCESS
      3 => .timedOut, // TIMEOUT
      4 => .unavailable, // NO_SPACE
      5 => .cancelled, // CANCELED, by the system
      7 => .lockedOut, // LOCKOUT
      8 => .failed, // VENDOR
      9 => .lockedOutPermanently, // LOCKOUT_PERMANENT
      10 => .cancelled, // USER_CANCELED
      11 => .notEnrolled, // NO_BIOMETRICS
      12 => .unsupported, // HW_NOT_PRESENT
      13 => .cancelled, // NEGATIVE_BUTTON
      14 => .notEnrolled, // NO_DEVICE_CREDENTIAL
      15 => .unavailable, // SECURITY_UPDATE_REQUIRED
      -2 => .unsupported, // the bridge, below API 28
      dvAndroidBiometricNoActivity => .unavailable,
      _ => .failed,
    };

/// The Android bridge's polled [answer]: true for `{"ok":true}`, otherwise
/// throws [DVBiometricException] for `{"error": code, "detail": "..."}` and
/// for anything it cannot read.
bool dvBiometricPromptAnswer(String answer) {
  Object? decoded;
  try {
    decoded = jsonDecode(answer);
  } on FormatException {
    decoded = null;
  }
  if (decoded is Map) {
    if (decoded['ok'] == true) return true;
    final Object? code = decoded['error'];
    final Object? detail = decoded['detail'];
    if (code is int) {
      throw DVBiometricException(
        dvAndroidBiometricPromptFailure(code),
        code: code,
        detail: detail is String && detail.isNotEmpty ? detail : null,
      );
    }
  }
  throw DVBiometricException(.failed, detail: 'unreadable answer: $answer');
}

/// Shows a prompt through a polled bridge and waits for its answer.
///
/// [start] shows it and answers an id, [poll] answers the bridge's JSON for
/// that id or null while the prompt is still up, and [cancel] closes it.
/// Answers true on a pass and throws [DVBiometricException] otherwise,
/// including [DVBiometricFailure.timedOut] (after closing the prompt) when
/// nothing came within [patience].
Future<bool> dvBiometricPromptRun({
  required String Function() start,
  required String? Function(String id) poll,
  required void Function(String id) cancel,
  Duration interval = const Duration(milliseconds: 100),
  Duration patience = const Duration(minutes: 5),
}) async {
  final String id = start();
  final DateTime deadline = DateTime.now().add(patience);
  while (true) {
    final String? answer = poll(id);
    if (answer != null) return dvBiometricPromptAnswer(answer);
    if (!DateTime.now().isBefore(deadline)) {
      cancel(id);
      throw const DVBiometricException(.timedOut, detail: 'no answer from the prompt');
    }
    await Future<void>.delayed(interval);
  }
}
