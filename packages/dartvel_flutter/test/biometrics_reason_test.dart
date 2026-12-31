// DV.Platform.biometrics.authenticate(reason:) hands the reason to the
// platform prompt (Android's title, iOS's localizedReason), and a refusal
// arrives as the DVBiometricException the binding threw, not a bare false.
import 'package:dartvel_core/dartvel.dart' show DVBiometricException, DVBiometricFailure;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => DVNativeBridge.unregister('biometrics.authenticate'));

  test('the reason reaches the binding', () async {
    Object? seen;
    DVNativeBridge.register('biometrics.authenticate', (Object? arguments) {
      seen = arguments;
      return true;
    });
    expect(await DV.Platform.biometrics.authenticate(reason: 'Unlock your vault'), isTrue);
    expect(seen, <String, Object?>{'reason': 'Unlock your vault'});
  });

  test('no reason sends none, and the platform uses its own', () async {
    Object? seen = 'unset';
    DVNativeBridge.register('biometrics.authenticate', (Object? arguments) {
      seen = arguments;
      return true;
    });
    await DV.Platform.biometrics.authenticate();
    expect(seen, const <String, Object?>{});
  });

  test('a refusal is the exception the binding threw', () async {
    DVNativeBridge.register('biometrics.authenticate',
        (Object? _) => throw const DVBiometricException(DVBiometricFailure.notEnrolled, code: 11));
    await expectLater(
      DV.Platform.biometrics.authenticate(),
      throwsA(isA<DVBiometricException>()
          .having((DVBiometricException e) => e.failure, 'failure', DVBiometricFailure.notEnrolled)),
    );
  });
}
