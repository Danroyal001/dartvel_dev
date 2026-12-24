// docs:start backend-raw-request
// lib/backend/functions/webhooks/paystack.post.dart, served at POST /webhooks/paystack.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';

import '../../../dartvel_client/dartvel_server.dart';

@DVBackendFunction(rawPath: '/webhooks/paystack')
Future<String> _paystackWebhook(DVContext context) async {
  // Checks x-paystack-signature, the HMAC-SHA512 of the exact body Paystack
  // sent, with PAYSTACK_SECRET_KEY. A forged or unsigned call is refused and
  // nothing changes.
  final DVBillingWebhookResult event;
  try {
    event = await DV.Billing.handleWebhook(
      context.request.text,
      context.request.headers.singleValueMap,
      provider: .paystack,
    );
  } on DVBillingError catch (error) {
    throw DVRefusal(error.message, status: 401);
  }
  final String? reference = event.reference;
  if (event.foreign || reference == null) return 'ok';

  // The event says which purchase. Whether it is paid is asked of Paystack.
  final DVBillingOrderStatus status =
      await DV.Billing.orderStatus(reference: reference);
  final Purchase? purchase = await Purchase.find(reference);
  if (purchase != null && status.paid && !purchase.paid) {
    await purchase.copyWith(paid: true).save();
  }
  return 'ok';
}
// docs:end
