import 'package:dartvel_core/dartvel.dart' hide DV;
import 'package:dartvel_core/dv.dart';
import 'package:test/test.dart';

const String _secret = 'k1-secret-that-is-at-least-thirty-two-chars-long';

void main() {
  tearDown(DVSignedRoutes.uninstall);

  test('DV.FileStorage.signedRoute signs with the installed keys and the link verifies', () async {
    DVSignedRoutes.install(DVSignedRoutes(keys: DVSigningKeys.single(_secret)));
    final String link = DV.FileStorage.signedRoute(
      '/verify-email?token=abc',
      expires: const Duration(hours: 24),
      once: true,
    );
    final DVSignedRouteResult first = await DV.FileStorage.verifySignedRoute(link);
    expect(first.isValid, isTrue);
    expect(first.parameters['token'], 'abc');
    expect((await DV.FileStorage.verifySignedRoute(link)).failure,
        DVSignedRouteFailure.alreadyUsed);
  });

  test('without keys it refuses, and says which variable to set', () {
    expect(
      () => DV.FileStorage.signedRoute('/x', expires: const Duration(hours: 1)),
      throwsA(isA<StateError>().having(
          (StateError e) => e.message, 'message', contains('DARTVEL_SIGNING_KEYS'))),
    );
  });
}
