// The answers a fingerprint or face prompt can end with, and the words a
// person is shown for each.
//
// Before this, Android had no prompt at all: `biometrics.authenticate` was
// not registered, the call threw "Native binding is not registered", and an
// application that caught it (Dartvel Authenticator) could only say "the
// fingerprint or face check did not pass" on a phone whose fingerprint and
// face both worked (owner's Samsung, 31 Dec 2026). The prompt now reports
// why it ended, and these tests hold each reason to its own message.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  group('Android BiometricPrompt error codes', () {
    test('each code means what Android documents it to mean', () {
      const Map<int, DVBiometricFailure> expected = <int, DVBiometricFailure>{
        1: DVBiometricFailure.unavailable, // HW_UNAVAILABLE
        2: DVBiometricFailure.failed, // UNABLE_TO_PROCESS
        3: DVBiometricFailure.timedOut, // TIMEOUT
        4: DVBiometricFailure.unavailable, // NO_SPACE
        5: DVBiometricFailure.cancelled, // CANCELED (by the system)
        7: DVBiometricFailure.lockedOut, // LOCKOUT
        8: DVBiometricFailure.failed, // VENDOR
        9: DVBiometricFailure.lockedOutPermanently, // LOCKOUT_PERMANENT
        10: DVBiometricFailure.cancelled, // USER_CANCELED
        11: DVBiometricFailure.notEnrolled, // NO_BIOMETRICS
        12: DVBiometricFailure.unsupported, // HW_NOT_PRESENT
        13: DVBiometricFailure.cancelled, // NEGATIVE_BUTTON
        14: DVBiometricFailure.notEnrolled, // NO_DEVICE_CREDENTIAL
        15: DVBiometricFailure.unavailable, // SECURITY_UPDATE_REQUIRED
        -2: DVBiometricFailure.unsupported, // UNSUPPORTED (below API 28)
      };
      expected.forEach((int code, DVBiometricFailure failure) {
        expect(dvAndroidBiometricPromptFailure(code), failure, reason: 'code $code');
      });
    });

    test('a code Android adds later is a failure, never a pass', () {
      expect(dvAndroidBiometricPromptFailure(99), DVBiometricFailure.failed);
    });

    test('the bridge\'s own codes say what went wrong on this side', () {
      expect(dvAndroidBiometricPromptFailure(dvAndroidBiometricNoActivity), DVBiometricFailure.unavailable);
      expect(dvAndroidBiometricPromptFailure(dvAndroidBiometricPromptThrew), DVBiometricFailure.failed);
    });
  });

  group('the answer the bridge polls back', () {
    test('ok is a pass', () {
      expect(dvBiometricPromptAnswer('{"ok":true}'), isTrue);
    });

    test('an error code is thrown as its failure, with the code kept', () {
      expect(
        () => dvBiometricPromptAnswer('{"error":10,"detail":"Cancelled"}'),
        throwsA(isA<DVBiometricException>()
            .having((DVBiometricException e) => e.failure, 'failure', DVBiometricFailure.cancelled)
            .having((DVBiometricException e) => e.code, 'code', 10)
            .having((DVBiometricException e) => e.detail, 'detail', 'Cancelled')),
      );
      expect(
        () => dvBiometricPromptAnswer('{"error":11}'),
        throwsA(isA<DVBiometricException>()
            .having((DVBiometricException e) => e.failure, 'failure', DVBiometricFailure.notEnrolled)),
      );
      expect(
        () => dvBiometricPromptAnswer('{"error":7}'),
        throwsA(isA<DVBiometricException>()
            .having((DVBiometricException e) => e.failure, 'failure', DVBiometricFailure.lockedOut)),
      );
    });

    test('anything unreadable is a failure, never a pass', () {
      for (final String answer in <String>['', '{}', 'null', '[]', '{"ok":false}', 'not json']) {
        expect(() => dvBiometricPromptAnswer(answer), throwsA(isA<DVBiometricException>()), reason: answer);
      }
    });
  });

  group('messages', () {
    test('every failure has its own plain message', () {
      final Set<String> seen = <String>{};
      for (final DVBiometricFailure failure in DVBiometricFailure.values) {
        final String message = failure.message;
        expect(message, isNotEmpty);
        expect(message.endsWith('.'), isTrue, reason: message);
        expect(seen.add(message), isTrue, reason: 'two failures share "$message"');
        // The old catch-all, which told a person with a working sensor that
        // their finger was wrong.
        expect(message, isNot(contains('did not pass')));
      }
    });

    test('the messages say what to do', () {
      expect(DVBiometricFailure.cancelled.message, contains('cancelled'));
      expect(DVBiometricFailure.notEnrolled.message, contains('settings'));
      expect(DVBiometricFailure.lockedOut.message, contains('Too many tries'));
      expect(DVBiometricFailure.lockedOutPermanently.message, contains('PIN'));
      expect(DVBiometricFailure.unsupported.message, contains('cannot'));
    });

    test('the exception reads as its message', () {
      const DVBiometricException error = DVBiometricException(DVBiometricFailure.lockedOut, code: 7);
      expect(error.message, DVBiometricFailure.lockedOut.message);
      expect(error.toString(), DVBiometricFailure.lockedOut.message);
    });
  });

  group('waiting for the prompt', () {
    test('polls until the answer comes, then reads it', () async {
      int polls = 0;
      final bool passed = await dvBiometricPromptRun(
        start: () => '7',
        poll: (String id) {
          expect(id, '7');
          polls += 1;
          return polls < 3 ? null : '{"ok":true}';
        },
        cancel: (String _) => fail('a pass is not cancelled'),
        interval: Duration.zero,
      );
      expect(passed, isTrue);
      expect(polls, 3);
    });

    test('an error answer throws its failure', () async {
      await expectLater(
        dvBiometricPromptRun(
          start: () => '1',
          poll: (String _) => '{"error":11}',
          cancel: (String _) {},
          interval: Duration.zero,
        ),
        throwsA(isA<DVBiometricException>()
            .having((DVBiometricException e) => e.failure, 'failure', DVBiometricFailure.notEnrolled)),
      );
    });

    test('nobody answering in time cancels the prompt and says it timed out', () async {
      final List<String> cancelled = <String>[];
      await expectLater(
        dvBiometricPromptRun(
          start: () => '9',
          poll: (String _) => null,
          cancel: cancelled.add,
          interval: Duration.zero,
          patience: const Duration(milliseconds: 20),
        ),
        throwsA(isA<DVBiometricException>()
            .having((DVBiometricException e) => e.failure, 'failure', DVBiometricFailure.timedOut)),
      );
      expect(cancelled, <String>['9']);
    });
  });

  test('the bridge class is where the build writes it', () {
    expect(dvAndroidBiometricBridgeClass, 'dev/dartvel/jni/DartvelBiometrics');
  });
}
