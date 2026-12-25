// docs:start offline-function
// lib/backend/functions/tickets.post.dart
import 'package:dartvel_core/dartvel.dart';

// Priced, checked and numbered on the server, so it is a function call and
// not a row. offline: true keeps it working with no network: the call is
// kept on the device and sent when the server can be reached, and a resend
// of the same call is answered once.
@DVBackendFunction(offline: true)
Future<String> _placeTicket(String dish, int quantity) async {
  if (quantity < 1) throw const DVRefusal('Order at least one.');
  return 'T-$dish-$quantity';
}
// docs:end
