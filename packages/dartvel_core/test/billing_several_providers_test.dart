// One application taking payment through several providers.
//
// In Nigeria a checkout commonly offers Paystack and Flutterwave side by side
// and the customer picks. `dartvel.billing` used to name one provider, so an
// application offering both had to build the second itself, with its own key
// handling and its own webhook check -- the provider layer DV.Billing exists
// so nobody writes.
//
// The block now names a default `provider` and, under `providers`, every
// other provider the application takes, each with its own plan ids and the
// names of its own secrets. The old single-provider block reads exactly as
// before.
//
// The silent failures guarded here: a checkout for one provider sent with
// another provider's key or plan id; a webhook verified with the wrong
// provider's secret (so a payload signed for one is believed by the other);
// a customer able to pick a provider the application never offered; and an
// entitlement bought through the second provider that the application cannot
// see because it only asks the first.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  tearDown(() {
    DVBilling.reset();
    DVSecrets.reset();
    DVHttp.reset();
  });

  // Paystack is the default; Flutterwave is offered too, with secrets under
  // names of the application's own choosing.
  final Map<String, Object?> lmsBlock = <String, Object?>{
    'provider': 'paystack',
    'prices': <String, Object?>{'pro': 'PLN_paystack_pro'},
    'entitlements': <String, Object?>{
      'pro': <Object?>['courses'],
    },
    'successUrl': 'https://lms.example/payments/return',
    'cancelUrl': 'https://lms.example/pricing',
    'referencePrefix': 'lms-',
    'providers': <String, Object?>{
      'flutterwave': <String, Object?>{
        'prices': <String, Object?>{'pro': '41234'},
        'apiKey': 'LMS_FLW_SECRET_KEY',
        'webhookSecret': 'LMS_FLW_WEBHOOK_HASH',
      },
    },
  };

  const String paystackKey = 'sk_test_paystack_lms_0000000000';
  const String flutterwaveKey = 'FLWSECK_TEST-lms-0000000000-X';
  const String flutterwaveHash = 'lms-flutterwave-hash';

  void bothKeys() => DVSecrets.configure(<String, String>{
        'PAYSTACK_SECRET_KEY': paystackKey,
        'LMS_FLW_SECRET_KEY': flutterwaveKey,
        'LMS_FLW_WEBHOOK_HASH': flutterwaveHash,
      });

  DVBillingOrder order(String reference) => DVBillingOrder(
        reference: reference,
        currency: 'NGN',
        lines: const <DVBillingOrderLine>[
          DVBillingOrderLine(name: 'Course', unitMinorUnits: 1500000),
        ],
        customerEmail: 'learner@example.com',
        successUrl: Uri.parse('https://lms.example/payments/return'),
        cancelUrl: Uri.parse('https://lms.example/pricing'),
      );

  /// A transport that records what it was asked and answers both providers'
  /// initialise calls with a page of their own.
  (DVBillingFetch, List<(Uri, Map<String, String>, String?)>) recording() {
    final List<(Uri, Map<String, String>, String?)> calls =
        <(Uri, Map<String, String>, String?)>[];
    Future<(int, String)> fetch(String method, Uri url,
        Map<String, String> headers, String? body) async {
      calls.add((url, headers, body));
      if (url.host == 'api.paystack.co') {
        return (200, jsonEncode(<String, Object?>{
          'status': true,
          'data': <String, Object?>{
            'authorization_url': 'https://checkout.paystack.com/ps-page',
          },
        }));
      }
      return (200, jsonEncode(<String, Object?>{
        'status': 'success',
        'data': <String, Object?>{'link': 'https://checkout.flutterwave.com/fw-page'},
      }));
    }

    return (fetch, calls);
  }

  group('the block', () {
    test('names a default and the other providers, each with its own plan ids '
        'and secret names', () {
      final DVBillingConfig config = DVBillingConfig.read(lmsBlock);
      expect(config.provider, DVBillingProviderName.paystack);
      expect(config.declaredProviders, <DVBillingProviderName>[
        DVBillingProviderName.paystack,
        DVBillingProviderName.flutterwave,
      ]);

      final DVBillingConfig paystack =
          config.forProvider(DVBillingProviderName.paystack);
      expect(paystack.provider, DVBillingProviderName.paystack);
      expect(paystack.prices, <String, String>{'pro': 'PLN_paystack_pro'});
      expect(paystack.apiKeySecret, 'PAYSTACK_SECRET_KEY');

      final DVBillingConfig flutterwave =
          config.forProvider(DVBillingProviderName.flutterwave);
      expect(flutterwave.provider, DVBillingProviderName.flutterwave);
      expect(flutterwave.prices, <String, String>{'pro': '41234'},
          reason: 'a Paystack plan code sent to Flutterwave bills nothing');
      expect(flutterwave.apiKeySecret, 'LMS_FLW_SECRET_KEY');
      expect(flutterwave.webhookSecretName, 'LMS_FLW_WEBHOOK_HASH');
      // What is the application's, not the provider's, is shared.
      expect(flutterwave.entitlements, <String, List<String>>{
        'pro': <String>['courses'],
      });
      expect(flutterwave.successUrl, 'https://lms.example/payments/return');
      expect(flutterwave.referencePrefix, 'lms-');
      expect(flutterwave.declaredProviders,
          <DVBillingProviderName>[DVBillingProviderName.flutterwave]);
    });

    test('goes back into the block it was read from, for the generated server',
        () {
      final DVBillingConfig config = DVBillingConfig.read(lmsBlock);
      final DVBillingConfig again =
          DVBillingConfig.read(jsonDecode(jsonEncode(config.toMap())));
      expect(again.toMap(), config.toMap());
      expect(again.declaredProviders, config.declaredProviders);
      expect(again.forProvider(DVBillingProviderName.flutterwave).apiKeySecret,
          'LMS_FLW_SECRET_KEY');
    });

    test('a single-provider block reads and writes exactly as before', () {
      final Map<String, Object?> single = <String, Object?>{...lmsBlock}
        ..remove('providers');
      final DVBillingConfig config = DVBillingConfig.read(single);
      expect(config.declaredProviders,
          <DVBillingProviderName>[DVBillingProviderName.paystack]);
      expect(config.toMap().containsKey('providers'), isFalse);
    });

    test('a provider listed by name alone takes its default secrets and the '
        'top-level plan ids', () {
      final DVBillingConfig config = DVBillingConfig.read(<String, Object?>{
        ...lmsBlock,
        'providers': <Object?>['flutterwave'],
      });
      final DVBillingConfig flutterwave =
          config.forProvider(DVBillingProviderName.flutterwave);
      expect(flutterwave.apiKeySecret, 'FLUTTERWAVE_SECRET_KEY');
      expect(flutterwave.webhookSecretName, 'FLUTTERWAVE_WEBHOOK_HASH');
      expect(flutterwave.prices, <String, String>{'pro': 'PLN_paystack_pro'});
    });

    test('the default may be configured under providers too', () {
      final DVBillingConfig config = DVBillingConfig.read(<String, Object?>{
        'provider': 'paystack',
        'successUrl': 'https://lms.example/r',
        'cancelUrl': 'https://lms.example/c',
        'entitlements': <String, Object?>{
          'pro': <Object?>['courses'],
        },
        'providers': <String, Object?>{
          'paystack': <String, Object?>{
            'prices': <String, Object?>{'pro': 'PLN_a'},
            'apiKey': 'LMS_PAYSTACK_KEY',
          },
          'flutterwave': <String, Object?>{
            'prices': <String, Object?>{'pro': '7'},
          },
        },
      });
      expect(config.declaredProviders, <DVBillingProviderName>[
        DVBillingProviderName.paystack,
        DVBillingProviderName.flutterwave,
      ]);
      expect(config.prices, <String, String>{'pro': 'PLN_a'});
      expect(config.apiKeySecret, 'LMS_PAYSTACK_KEY');
    });

    group('refuses', () {
      void refuses(Map<String, Object?> block, String mentions) {
        expect(
          () => DVBillingConfig.read(block),
          throwsA(isA<DVBillingConfigException>().having(
              (DVBillingConfigException e) => e.message, 'message',
              contains(mentions))),
          reason: '$block',
        );
      }

      test('a provider Dartvel does not have', () {
        refuses(<String, Object?>{
          ...lmsBlock,
          'providers': <String, Object?>{'paypal': null},
        }, 'paypal');
        refuses(<String, Object?>{
          ...lmsBlock,
          'providers': <Object?>['paypal'],
        }, 'paypal');
      });

      test('a setting a provider entry does not take', () {
        refuses(<String, Object?>{
          ...lmsBlock,
          'providers': <String, Object?>{
            'flutterwave': <String, Object?>{'successUrl': 'https://x.example/'},
          },
        }, 'dartvel.billing.providers.flutterwave.successUrl');
      });

      test('a key pasted into a provider entry', () {
        refuses(<String, Object?>{
          ...lmsBlock,
          'providers': <String, Object?>{
            'flutterwave': <String, Object?>{'apiKey': 'FLWSECK_TEST-real-key-X'},
          },
        }, 'FLUTTERWAVE_SECRET_KEY');
        refuses(<String, Object?>{
          ...lmsBlock,
          'providers': <String, Object?>{
            'stripe': <String, Object?>{'webhookSecret': 'whsec_real'},
          },
        }, 'STRIPE_WEBHOOK_SECRET');
      });

      test('the default\'s settings written twice', () {
        refuses(<String, Object?>{
          ...lmsBlock,
          'providers': <String, Object?>{
            'paystack': <String, Object?>{
              'prices': <String, Object?>{'pro': 'PLN_other'},
            },
          },
        }, 'prices');
      });

      test('an entitlement for a plan no provider prices', () {
        refuses(<String, Object?>{
          ...lmsBlock,
          'entitlements': <String, Object?>{
            'ghost': <Object?>['courses'],
          },
        }, 'ghost');
      });

      test('return addresses missing when only another provider needs them', () {
        refuses(<String, Object?>{
          'provider': 'paddle',
          'providers': <Object?>['paystack'],
        }, 'successUrl');
      });

      test('providers that is neither a list nor a map', () {
        refuses(<String, Object?>{...lmsBlock, 'providers': 'flutterwave'},
            'dartvel.billing.providers');
      });
    });
  });

  group('DV.Billing with several providers', () {
    test('lists the providers the application takes, and which are set up',
        () {
      DVSecrets.configure(<String, String>{'PAYSTACK_SECRET_KEY': paystackKey});
      const DVBilling billing = DVBilling();
      billing.configure(DVBillingConfig.read(lmsBlock));
      expect(billing.providers, <DVBillingProviderName>[
        DVBillingProviderName.paystack,
        DVBillingProviderName.flutterwave,
      ]);
      expect(billing.availableProviders,
          <DVBillingProviderName>[DVBillingProviderName.paystack]);
      bothKeys();
      DVBilling.reset();
      billing.configure(DVBillingConfig.read(lmsBlock));
      expect(billing.availableProviders, billing.providers);
    });

    test('a checkout goes to the provider chosen, with that provider\'s own key '
        'and plan id; with none chosen, to the default', () async {
      bothKeys();
      final (DVBillingFetch fetch, List<(Uri, Map<String, String>, String?)> calls) =
          recording();
      const DVBilling billing = DVBilling();
      billing.configure(DVBillingConfig.read(lmsBlock), fetch: fetch);

      final DVBillingOrderCheckout chosen = await billing.checkoutOrder(
          order('lms-1'),
          provider: DVBillingProviderName.flutterwave);
      expect(chosen.url, Uri.parse('https://checkout.flutterwave.com/fw-page'));
      expect(calls.single.$1.host, 'api.flutterwave.com');
      expect(calls.single.$2['Authorization'], 'Bearer $flutterwaveKey');

      final DVBillingOrderCheckout byDefault =
          await billing.checkoutOrder(order('lms-2'));
      expect(byDefault.url, Uri.parse('https://checkout.paystack.com/ps-page'));
      expect(calls.last.$1.host, 'api.paystack.co');
      expect(calls.last.$2['Authorization'], 'Bearer $paystackKey');

      const BillingPlan pro = BillingPlan(
          id: 'pro', displayName: 'Pro', priceMinorUnits: 1500000, currency: 'NGN');
      await billing.checkout(
          plan: pro,
          customer: 'learner@example.com',
          provider: DVBillingProviderName.flutterwave);
      final Map<String, Object?> sent =
          jsonDecode(calls.last.$3!) as Map<String, Object?>;
      expect(calls.last.$1.host, 'api.flutterwave.com');
      expect(sent['payment_plan'], '41234');
    });

    test('a provider the application does not take is refused, even with its '
        'keys in the environment', () async {
      bothKeys();
      DVSecrets.configure(<String, String>{
        'PAYSTACK_SECRET_KEY': paystackKey,
        'LMS_FLW_SECRET_KEY': flutterwaveKey,
        'LMS_FLW_WEBHOOK_HASH': flutterwaveHash,
        'STRIPE_SECRET_KEY': 'sk_test_stripe_000000',
        'STRIPE_WEBHOOK_SECRET': 'whsec_000000',
      });
      final (DVBillingFetch fetch, List<(Uri, Map<String, String>, String?)> calls) =
          recording();
      const DVBilling billing = DVBilling();
      billing.configure(DVBillingConfig.read(lmsBlock), fetch: fetch);
      await expectLater(
        billing.checkoutOrder(order('lms-3'), provider: DVBillingProviderName.stripe),
        throwsA(isA<DVBillingError>().having((DVBillingError e) => e.message,
            'message', allOf(contains('stripe'), contains('paystack'), contains('flutterwave')))),
      );
      expect(calls, isEmpty, reason: 'nothing may be sent to an unoffered provider');
    });

    test('a chosen provider whose keys are not set says which are missing',
        () async {
      DVSecrets.configure(<String, String>{'PAYSTACK_SECRET_KEY': paystackKey});
      const DVBilling billing = DVBilling();
      billing.configure(DVBillingConfig.read(lmsBlock));
      await expectLater(
        billing.checkoutOrder(order('lms-4'),
            provider: DVBillingProviderName.flutterwave),
        throwsA(isA<DVBillingError>().having((DVBillingError e) => e.message,
            'message', allOf(contains('not set up'), contains('LMS_FLW_SECRET_KEY')))),
      );
    });

    test('an order\'s status is asked of the provider that took it', () async {
      bothKeys();
      final List<Uri> asked = <Uri>[];
      const DVBilling billing = DVBilling();
      billing.configure(DVBillingConfig.read(lmsBlock), fetch: (String method,
          Uri url, Map<String, String> headers, String? body) async {
        asked.add(url);
        return (200, jsonEncode(<String, Object?>{
          'status': 'success',
          'data': <String, Object?>{
            'id': 5,
            'tx_ref': 'lms-5',
            'status': 'successful',
            'amount': 15000,
            'currency': 'NGN',
          },
        }));
      });
      final DVBillingOrderStatus status = await billing.orderStatus(
          reference: 'lms-5', provider: DVBillingProviderName.flutterwave);
      expect(status.paidInFull(order('lms-5')), isTrue);
      expect(asked.single.host, 'api.flutterwave.com');
    });

    test('DARTVEL_BILLING_PROVIDER switching to a declared provider uses that '
        'provider\'s own declaration', () {
      bothKeys();
      const DVBilling billing = DVBilling();
      billing.configure(DVBillingConfig.read(lmsBlock),
          environment: const <String, String>{'DARTVEL_BILLING_PROVIDER': 'flutterwave'});
      expect(billing.providerName, DVBillingProviderName.flutterwave);
      expect(billing.config!.apiKeySecret, 'LMS_FLW_SECRET_KEY');
      expect(billing.config!.prices, <String, String>{'pro': '41234'});
      expect(billing.providers.first, DVBillingProviderName.flutterwave);
      expect(billing.providers, contains(DVBillingProviderName.paystack));
    });
  });

  group('webhooks, each verified with its own provider\'s secret', () {
    // The request body exactly as it arrived, with a name outside ASCII:
    // what is signed is bytes, and a body decoded or re-encoded on the way
    // must still verify.
    final List<int> paystackBody = utf8.encode(jsonEncode(<String, Object?>{
      'event': 'charge.success',
      'data': <String, Object?>{
        'id': 11,
        'reference': 'lms-11',
        'customer': <String, Object?>{'email': 'adaeze@example.com', 'first_name': 'Ọlá'},
        'plan': <String, Object?>{'plan_code': 'PLN_paystack_pro'},
      },
    }));
    final List<int> flutterwaveBody = utf8.encode(jsonEncode(<String, Object?>{
      'event': 'charge.completed',
      'data': <String, Object?>{
        'id': 12,
        'tx_ref': 'lms-12',
        'status': 'successful',
        'payment_plan': 41234,
        'customer': <String, Object?>{'email': 'chidi@example.com', 'name': 'Chídí Ọ̀kọ̀'},
      },
    }));

    String paystackSignature(List<int> body, String key) =>
        Hmac(sha512, utf8.encode(key)).convert(body).toString();

    test('raw bytes and headers in, per provider', () async {
      bothKeys();
      const DVBilling billing = DVBilling();
      billing.configure(DVBillingConfig.read(lmsBlock));

      final DVBillingWebhookResult paid = await billing.handleWebhook(
        utf8.decode(paystackBody),
        <String, String>{'x-paystack-signature': paystackSignature(paystackBody, paystackKey)},
        provider: DVBillingProviderName.paystack,
      );
      expect(paid.reference, 'lms-11');
      expect(paid.granted.map((Entitlement e) => e.id), <String>['courses']);

      final DVBillingWebhookResult completed = await billing.handleWebhook(
        utf8.decode(flutterwaveBody),
        <String, String>{'Verif-Hash': flutterwaveHash},
        provider: DVBillingProviderName.flutterwave,
      );
      expect(completed.reference, 'lms-12');
      expect(completed.granted.map((Entitlement e) => e.id), <String>['courses'],
          reason: 'Flutterwave\'s plan id 41234 is what grants on Flutterwave');
    });

    test('a webhook signed for one provider is not believed by another',
        () async {
      bothKeys();
      const DVBilling billing = DVBilling();
      billing.configure(DVBillingConfig.read(lmsBlock));
      // The Paystack key presented as Flutterwave's hash, and Flutterwave's
      // hash presented as a Paystack signature: both are refused.
      await expectLater(
        billing.handleWebhook(utf8.decode(flutterwaveBody),
            <String, String>{'verif-hash': paystackKey},
            provider: DVBillingProviderName.flutterwave),
        throwsA(isA<DVBillingError>()),
      );
      await expectLater(
        billing.handleWebhook(utf8.decode(paystackBody),
            <String, String>{'x-paystack-signature': flutterwaveHash},
            provider: DVBillingProviderName.paystack),
        throwsA(isA<DVBillingError>()),
      );
      // The default secret name is not read for a provider that declared its
      // own: FLUTTERWAVE_WEBHOOK_HASH holds nothing this application trusts.
      DVBilling.reset();
      DVSecrets.reset();
      DVSecrets.configure(<String, String>{
        'PAYSTACK_SECRET_KEY': paystackKey,
        'FLUTTERWAVE_SECRET_KEY': flutterwaveKey,
        'FLUTTERWAVE_WEBHOOK_HASH': 'someone-elses-hash',
      });
      billing.configure(DVBillingConfig.read(lmsBlock));
      await expectLater(
        billing.handleWebhook(utf8.decode(flutterwaveBody),
            <String, String>{'verif-hash': 'someone-elses-hash'},
            provider: DVBillingProviderName.flutterwave),
        throwsA(isA<DVBillingError>().having(
            (DVBillingError e) => e.message, 'message', contains('not set up'))),
      );
    });

    test('an entitlement bought through any provider the application takes '
        'counts', () async {
      bothKeys();
      const DVBilling billing = DVBilling();
      billing.configure(DVBillingConfig.read(lmsBlock));
      expect(await billing.hasEntitlement('chidi@example.com', const Entitlement('courses')),
          isFalse);
      await billing.handleWebhook(
        utf8.decode(flutterwaveBody),
        <String, String>{'verif-hash': flutterwaveHash},
        provider: DVBillingProviderName.flutterwave,
      );
      expect(await billing.hasEntitlement('chidi@example.com', const Entitlement('courses')),
          isTrue,
          reason: 'paid through Flutterwave while Paystack is the default');
      expect(await billing.hasEntitlement('adaeze@example.com', const Entitlement('courses')),
          isFalse);
    });
  });
}
