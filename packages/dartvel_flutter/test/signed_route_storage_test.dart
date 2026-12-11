// DV.FileStorage.signedRoute on the Flutter layer: a typed route in, a signed
// link out, verified by the same keys. The signing itself is
// dartvel_core's signed_routes_test; this proves the spec's spelling
// `DV.FileStorage.signedRoute(DVRoutes.verifyEmail(token: id), ...)` reaches it.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

const String _secret = 'k1-secret-that-is-at-least-thirty-two-chars-long';

void main() {
  tearDown(DVSignedRoutes.uninstall);

  test('a typed route, with its query, becomes a signed link that verifies once', () async {
    DVSignedRoutes.install(DVSignedRoutes(keys: DVSigningKeys.single(_secret)));
    const DVRouteTarget verifyEmail = DVRouteTarget('/verify-email');
    final String link = DV.FileStorage.signedRoute(
      verifyEmail.withQuery(<String, String>{'token': 'abc'}),
      expires: const Duration(hours: 24),
      once: true,
    );
    expect(Uri.parse(link).path, '/verify-email');
    final DVSignedRouteResult first = await DV.FileStorage.verifySignedRoute(link);
    expect(first.isValid, isTrue);
    expect(first.parameters, <String, String>{'token': 'abc'});
    final DVSignedRouteResult second = await DV.FileStorage.verifySignedRoute(link);
    expect(second.failure, DVSignedRouteFailure.alreadyUsed);
  });

  test('a device holding no signing key says signing happens on the server', () {
    expect(
      () => DV.FileStorage.signedRoute(const DVRouteTarget('/x'),
          expires: const Duration(hours: 1)),
      throwsA(isA<StateError>()),
    );
  });
}
