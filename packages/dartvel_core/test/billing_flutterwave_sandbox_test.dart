@Tags(<String>['live'])
library;

// The Flutterwave adapter against Flutterwave's own test mode.
//
// The unit tests replay recorded answers; this proves the requests are ones
// Flutterwave accepts: a hosted payment link for an order in naira and in
// dollars, and verify_by_reference for an order nobody paid reading as unpaid.
// No money moves: it refuses to run with anything but a test key.
//
// Skipped unless FLUTTERWAVE_TEST_SECRET_KEY is set.
import 'dart:convert';
import 'dart:io' as io;

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Future<(int, String)> realNetwork(
    String method, Uri url, Map<String, String> headers, String? body) async {
  final io.HttpClient client = io.HttpClient();
  try {
    final io.HttpClientRequest request = await client.openUrl(method, url);
    headers.forEach(request.headers.set);
    if (body != null) request.add(utf8.encode(body));
    final io.HttpClientResponse response = await request.close();
    return (response.statusCode, await utf8.decoder.bind(response).join());
  } finally {
    client.close();
  }
}

void main() {
  final String key = io.Platform.environment['FLUTTERWAVE_TEST_SECRET_KEY'] ?? '';
  if (key.isEmpty) {
    test('skipped: FLUTTERWAVE_TEST_SECRET_KEY is not set', () {}, skip: true);
    return;
  }
  if (!key.contains('_TEST')) {
    test('refused: FLUTTERWAVE_TEST_SECRET_KEY is not a test key', () {
      fail('This suite runs only against Flutterwave test mode.');
    });
    return;
  }

  final DVFlutterwaveBillingProvider flutterwave = DVFlutterwaveBillingProvider(
    secretKey: key,
    webhookHash: 'unused-in-this-suite',
    plans: const <String, String>{},
    entitlements: const <String, Set<Entitlement>>{},
    redirectUrl: Uri.parse('https://example.com/thanks'),
    referencePrefix: 'dvtest-',
    fetch: realNetwork,
  );

  DVBillingOrder order(String currency, int minor) => DVBillingOrder(
        reference: 'dvtest-$currency-${DateTime.now().microsecondsSinceEpoch}',
        currency: currency,
        lines: <DVBillingOrderLine>[DVBillingOrderLine(name: 'Sandbox check', unitMinorUnits: minor)],
        customerEmail: 'sandbox@example.com',
        successUrl: Uri.parse('https://example.com/payments/return'),
        cancelUrl: Uri.parse('https://example.com/cart'),
      );

  for (final (String currency, int minor) in <(String, int)>[('NGN', 150000), ('USD', 1050)]) {
    test('a $currency order gets a hosted page, and unpaid it verifies as unpaid', () async {
      final DVBillingOrder unpaid = order(currency, minor);
      final DVBillingOrderCheckout checkout = await flutterwave.checkoutOrder(unpaid);
      expect(checkout.url.scheme, 'https');
      expect(checkout.url.host, contains('flutterwave'));
      final DVBillingOrderStatus status = await flutterwave.orderStatus(reference: unpaid.reference);
      expect(status.paid, isFalse);
      expect(status.paidInFull(unpaid), isFalse);
    }, timeout: const Timeout(Duration(seconds: 60)));
  }

  test('an order under another prefix never reaches Flutterwave', () async {
    await expectLater(
      flutterwave.checkoutOrder(DVBillingOrder(
        reference: 'SD-not-ours',
        currency: 'NGN',
        lines: const <DVBillingOrderLine>[DVBillingOrderLine(name: 'x', unitMinorUnits: 100)],
        customerEmail: 'sandbox@example.com',
        successUrl: Uri.parse('https://example.com/r'),
        cancelUrl: Uri.parse('https://example.com/c'),
      )),
      throwsA(isA<DVBillingError>()),
    );
  });
}
