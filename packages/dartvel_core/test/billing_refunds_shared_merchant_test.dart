// Refunds, US dollars, and one merchant account shared by several apps,
// for the two Nigerian providers (Paystack and Flutterwave). Recorded shapes
// from their API references; nothing here reaches the network (the sandbox
// suite is billing_flutterwave_sandbox_test.dart, tagged `live`).
//
// Why a shared merchant needs its own rules: a Flutterwave account has ONE
// webhook URL. When a second app bills through the same account, every
// event for its orders arrives at the first app. The first app must
// acknowledge those without acting on them, and each app must take only
// orders under its own reference prefix, so two apps can never create the
// same tx_ref.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

class SentRequest {
  SentRequest(this.method, this.url, this.body);
  final String method;
  final Uri url;
  final String? body;
  Map<String, Object?> get json => jsonDecode(body!) as Map<String, Object?>;
}

class FakeNetwork {
  final List<SentRequest> sent = <SentRequest>[];
  final Map<String, (int, String)> answers = <String, (int, String)>{};

  void answer(String method, String path, int status, Object body) =>
      answers['$method $path'] = (status, jsonEncode(body));

  Future<(int, String)> call(
      String method, Uri url, Map<String, String> headers, String? body) async {
    sent.add(SentRequest(method, url, body));
    return answers['$method ${url.path}'] ??
        (404, jsonEncode(<String, Object?>{'message': 'not found'}));
  }
}

DVBillingOrder orderFor(String reference, {String currency = 'NGN', int minor = 1500000}) =>
    DVBillingOrder(
      reference: reference,
      currency: currency,
      lines: <DVBillingOrderLine>[DVBillingOrderLine(name: 'SigmaOne, 1 month', unitMinorUnits: minor)],
      customerEmail: 'ada@example.com',
      successUrl: Uri.parse('https://app.example.com/payments/return'),
      cancelUrl: Uri.parse('https://app.example.com/billing'),
    );

void main() {
  group('Flutterwave', () {
    const String key = 'FLWSECK_TEST-0123456789-X';
    const String hash = 'our-webhook-hash';
    late FakeNetwork network;

    DVFlutterwaveBillingProvider provider({String prefix = ''}) => DVFlutterwaveBillingProvider(
          secretKey: key,
          webhookHash: hash,
          plans: const <String, String>{},
          entitlements: const <String, Set<Entitlement>>{},
          redirectUrl: Uri.parse('https://app.example.com/thanks'),
          referencePrefix: prefix,
          fetch: network.call,
        );

    setUp(() {
      network = FakeNetwork();
      network.answer('POST', '/v3/payments', 200, <String, Object?>{
        'status': 'success',
        'data': <String, Object?>{'link': 'https://checkout.flutterwave.com/v3/hosted/pay/abc'},
      });
    });

    test('a dollar order is charged in dollars with its cents, and verified back to cents', () async {
      final DVFlutterwaveBillingProvider flutterwave = provider();
      final DVBillingOrder dollars = orderFor('s1-usd-1', currency: 'USD', minor: 1050);
      await flutterwave.checkoutOrder(dollars);
      expect(network.sent.single.json['amount'], 10.5);
      expect(network.sent.single.json['currency'], 'USD');
      network.answer('GET', '/v3/transactions/verify_by_reference', 200, <String, Object?>{
        'status': 'success',
        'data': <String, Object?>{'id': 7, 'tx_ref': 's1-usd-1', 'status': 'successful', 'amount': 10.5, 'currency': 'USD'},
      });
      expect((await flutterwave.orderStatus(reference: 's1-usd-1')).paidInFull(dollars), isTrue);
    });

    test('an order under another app\'s prefix is refused before anything is sent', () async {
      final DVFlutterwaveBillingProvider flutterwave = provider(prefix: 's1-');
      await expectLater(flutterwave.checkoutOrder(orderFor('dvc-123')), throwsA(isA<DVBillingError>()));
      expect(network.sent, isEmpty);
      await flutterwave.checkoutOrder(orderFor('s1-123'));
      expect(network.sent.single.json['tx_ref'], 's1-123');
    });

    test('a plan checkout takes the prefix too', () async {
      final DVFlutterwaveBillingProvider flutterwave = DVFlutterwaveBillingProvider(
        secretKey: key,
        webhookHash: hash,
        plans: const <String, String>{'pro': '3807'},
        entitlements: const <String, Set<Entitlement>>{},
        redirectUrl: Uri.parse('https://app.example.com/thanks'),
        referencePrefix: 'dva-',
        fetch: network.call,
      );
      final DVBillingCheckoutSession session = await flutterwave.checkout(
        plan: const BillingPlan(id: 'pro', displayName: 'Pro', priceMinorUnits: 300000, currency: 'NGN'),
        customer: 'ada@example.com',
      );
      expect(session.id, startsWith('dva-'));
      expect(network.sent.single.json['tx_ref'], startsWith('dva-'));
    });

    test('a signed event for another app on the same merchant is acknowledged, not acted on', () async {
      final DVFlutterwaveBillingProvider flutterwave = provider(prefix: 'SD-');
      final String theirs = jsonEncode(<String, Object?>{
        'event': 'charge.completed',
        'data': <String, Object?>{'id': 9, 'tx_ref': 'dvc-77', 'status': 'successful', 'amount': 45, 'currency': 'USD'},
      });
      final DVBillingWebhookResult result = await flutterwave.handleWebhook(theirs, hash);
      expect(result.handled, isFalse);
      expect(result.reference, isNull);
      expect(result.foreign, isTrue);
      final String ours = jsonEncode(<String, Object?>{
        'event': 'charge.completed',
        'data': <String, Object?>{'id': 10, 'tx_ref': 'SD-20261205-1', 'status': 'successful', 'amount': 30000, 'currency': 'NGN'},
      });
      final DVBillingWebhookResult mine = await flutterwave.handleWebhook(ours, hash);
      expect(mine.handled, isTrue);
      expect(mine.foreign, isFalse);
      expect(mine.reference, 'SD-20261205-1');
    });

    test('a forged event is still refused, whatever its prefix', () async {
      final DVFlutterwaveBillingProvider flutterwave = provider(prefix: 'SD-');
      final String theirs = jsonEncode(<String, Object?>{'event': 'charge.completed', 'data': <String, Object?>{'tx_ref': 'dvc-77'}});
      await expectLater(flutterwave.handleWebhook(theirs, 'guess'), throwsA(isA<DVBillingError>()));
    });

    test('refundOrder refunds a charge by its transaction id, in the currency\'s major unit', () async {
      final DVFlutterwaveBillingProvider flutterwave = provider();
      network.answer('POST', '/v3/transactions/288200108/refund', 200, <String, Object?>{
        'status': 'success',
        'message': 'Transaction refund initiated',
        'data': <String, Object?>{
          'id': 75923,
          'tx_id': 288200108,
          'flw_ref': 'URF_1577867664541_3572735',
          'amount_refunded': 5000,
          'status': 'completed',
          'destination': 'payment_source',
        },
      });
      final DVBillingRefund refund = await flutterwave.refundOrder(
          transactionId: '288200108', amount: DVMoney(amount: 500000, currency: 'NGN'));
      expect(network.sent.single.json['amount'], 5000);
      expect(refund.id, '75923');
      expect(refund.transactionId, '288200108');
      expect(refund.status, DVBillingRefundStatus.completed);
      expect(refund.amount, DVMoney(amount: 500000, currency: 'NGN'));
    });

    test('a full refund sends no amount', () async {
      final DVFlutterwaveBillingProvider flutterwave = provider();
      network.answer('POST', '/v3/transactions/5/refund', 200, <String, Object?>{
        'status': 'success',
        'data': <String, Object?>{'id': 1, 'tx_id': 5, 'status': 'pending'},
      });
      final DVBillingRefund refund = await flutterwave.refundOrder(transactionId: '5');
      expect(network.sent.single.json.containsKey('amount'), isFalse);
      expect(refund.status, DVBillingRefundStatus.pending);
    });

    test('a refused refund says so without the key', () async {
      final DVFlutterwaveBillingProvider flutterwave = provider();
      network.answer('POST', '/v3/transactions/5/refund', 400, <String, Object?>{'status': 'error', 'message': 'Bad key $key'});
      await expectLater(
        flutterwave.refundOrder(transactionId: '5'),
        throwsA(isA<DVBillingError>().having((DVBillingError e) => e.message, 'message', isNot(contains(key)))),
      );
    });
  });

  group('Paystack', () {
    const String key = 'sk_test_paystack_0123456789';
    late FakeNetwork network;

    DVPaystackBillingProvider provider({String prefix = ''}) => DVPaystackBillingProvider(
          secretKey: key,
          plans: const <String, String>{},
          entitlements: const <String, Set<Entitlement>>{},
          callbackUrl: Uri.parse('https://app.example.com/thanks'),
          referencePrefix: prefix,
          fetch: network.call,
        );

    setUp(() {
      network = FakeNetwork();
      network.answer('POST', '/transaction/initialize', 200, <String, Object?>{
        'status': true,
        'data': <String, Object?>{'authorization_url': 'https://checkout.paystack.com/x', 'reference': 'r'},
      });
    });

    String sign(String payload) => Hmac(sha512, utf8.encode(key)).convert(utf8.encode(payload)).toString();

    test('a dollar order is initialised in cents', () async {
      await provider().checkoutOrder(orderFor('chop-1', currency: 'USD', minor: 1050));
      expect(network.sent.single.json['amount'], 1050);
      expect(network.sent.single.json['currency'], 'USD');
    });

    test('the prefix is enforced and foreign events are acknowledged, not acted on', () async {
      final DVPaystackBillingProvider paystack = provider(prefix: 'chop-');
      await expectLater(paystack.checkoutOrder(orderFor('SD-1')), throwsA(isA<DVBillingError>()));
      expect(network.sent, isEmpty);
      final String theirs = jsonEncode(<String, Object?>{
        'event': 'charge.success',
        'data': <String, Object?>{'reference': 'SD-1', 'status': 'success'},
      });
      final DVBillingWebhookResult result = await paystack.handleWebhook(theirs, sign(theirs));
      expect(result.handled, isFalse);
      expect(result.foreign, isTrue);
      expect(result.reference, isNull);
    });

    test('refundOrder queues a refund of the transaction in minor units', () async {
      network.answer('POST', '/refund', 200, <String, Object?>{
        'status': true,
        'message': 'Refund has been queued for processing',
        'data': <String, Object?>{
          'transaction': <String, Object?>{'id': 4099260516, 'reference': 'chop-1'},
          'id': 1234567,
          'amount': 10000,
          'currency': 'NGN',
          'status': 'pending',
        },
      });
      final DVBillingRefund refund = await provider().refundOrder(
          transactionId: '4099260516', amount: DVMoney(amount: 10000, currency: 'NGN'));
      expect(network.sent.single.json['transaction'], '4099260516');
      expect(network.sent.single.json['amount'], 10000);
      expect(refund.id, '1234567');
      expect(refund.status, DVBillingRefundStatus.pending);
      expect(refund.amount, DVMoney(amount: 10000, currency: 'NGN'));
    });

    test('a processed refund reads as completed', () async {
      network.answer('POST', '/refund', 200, <String, Object?>{
        'status': true,
        'data': <String, Object?>{'transaction': <String, Object?>{'id': 1}, 'id': 2, 'amount': 500, 'currency': 'NGN', 'status': 'processed'},
      });
      expect((await provider().refundOrder(transactionId: '1')).status, DVBillingRefundStatus.completed);
    });
  });

  group('return address', () {
    test('the reference is read from what each provider appends', () {
      expect(dvBillingReturnReference(<String, String>{'status': 'successful', 'tx_ref': 'SD-1', 'transaction_id': '9'}), 'SD-1');
      expect(dvBillingReturnReference(<String, String>{'trxref': 'chop-2', 'reference': 'chop-2'}), 'chop-2');
      expect(dvBillingReturnReference(<String, String>{'reference': 'dva-3'}), 'dva-3');
      expect(dvBillingReturnReference(const <String, String>{}), isNull);
      expect(dvBillingReturnReference(<String, String>{'tx_ref': '  '}), isNull);
    });

    test('only references under the app\'s prefix are taken', () {
      expect(dvBillingReturnReference(<String, String>{'tx_ref': 'dvc-1'}, prefix: 'SD-'), isNull);
      expect(dvBillingReturnReference(<String, String>{'tx_ref': 'SD-1'}, prefix: 'SD-'), 'SD-1');
    });
  });

  group('configuration', () {
    test('referencePrefix is read, carried and given to the provider', () {
      final DVBillingConfig config = DVBillingConfig.read(<String, Object?>{
        'provider': 'flutterwave',
        'successUrl': 'https://app.example.com/thanks',
        'cancelUrl': 'https://app.example.com/billing',
        'referencePrefix': 's1-',
      });
      expect(config.referencePrefix, 's1-');
      expect(DVBillingConfig.read(config.toMap()).referencePrefix, 's1-');
    });

    test('a prefix that could not appear in a reference is refused', () {
      expect(
        () => DVBillingConfig.read(<String, Object?>{
          'provider': 'flutterwave',
          'successUrl': 'https://app.example.com/thanks',
          'cancelUrl': 'https://app.example.com/billing',
          'referencePrefix': 'has space',
        }),
        throwsA(isA<DVBillingConfigException>()),
      );
    });
  });

  group('DV.Billing', () {
    tearDown(() {
      DVBilling.reset();
      DVSecrets.reset();
    });

    test('carries the prefix, reads the return, and refunds through the configured provider', () async {
      DVSecrets.configure(<String, String>{
        'FLUTTERWAVE_SECRET_KEY': 'FLWSECK_TEST-0000000000000000-X',
        'FLUTTERWAVE_WEBHOOK_HASH': 'a-hash',
      });
      final FakeNetwork network = FakeNetwork()
        ..answer('POST', '/v3/transactions/42/refund', 200, <String, Object?>{
          'status': 'success',
          'data': <String, Object?>{'id': 3, 'tx_id': 42, 'status': 'completed', 'amount_refunded': 150},
        });
      const DVBilling billing = DVBilling();
      billing.configure(
        DVBillingConfig.read(<String, Object?>{
          'provider': 'flutterwave',
          'successUrl': 'https://app.example.com/payments/return',
          'cancelUrl': 'https://app.example.com/billing',
          'referencePrefix': 'chop-',
        }),
        fetch: network.call,
        environment: const <String, String>{},
      );
      expect(billing.referencePrefix, 'chop-');
      expect((billing.provider! as DVFlutterwaveBillingProvider).referencePrefix, 'chop-');
      expect(billing.returnReference(<String, String>{'tx_ref': 'SD-1'}), isNull);
      expect(billing.returnReference(<String, String>{'tx_ref': 'chop-9', 'transaction_id': '42'}), 'chop-9');
      final DVBillingRefund refund = await billing.refundOrder(
          transactionId: '42', amount: DVMoney(amount: 15000, currency: 'NGN'));
      expect(refund.status, DVBillingRefundStatus.completed);
      expect(refund.amount, DVMoney(amount: 15000, currency: 'NGN'));
    });

    test('a provider that cannot refund says so rather than pretending', () async {
      const DVBilling billing = DVBilling();
      billing.useProvider(DVLocalBillingProvider());
      await expectLater(billing.refundOrder(transactionId: '1'), throwsA(isA<DVBillingError>()));
    });
  });
}
