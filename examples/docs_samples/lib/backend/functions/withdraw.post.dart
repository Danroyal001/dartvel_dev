import 'package:dartvel_core/dv.dart';
import 'package:dartvel_core/dartvel.dart';

// docs:start auth-require-verified
@DVBackendFunction()
Future<void> _withdraw(int cents) async {
  await DV.Auth.requireVerifiedEmail(); // 401 signed out, 403 not confirmed
  await settle(cents);
}
// docs:end

// docs:start auth-signed-route
/// In a backend function: a link for an e-mail, good for a day and once.
String confirmationLink(String accountId) => DV.FileStorage.signedRoute(
      '/verify-email?uid=$accountId',
      expires: const Duration(hours: 24),
      once: true,
    );

/// On the backend that page posts to: look without spending, then spend.
Future<bool> openLink(String link) async {
  final DVSignedRouteResult shown =
      await DV.FileStorage.verifySignedRoute(link, consume: false);
  if (!shown.isValid) return false; // the same answer forged, expired or used
  return (await DV.FileStorage.verifySignedRoute(link)).isValid;
}
// docs:end

Future<void> settle(int cents) async {}
