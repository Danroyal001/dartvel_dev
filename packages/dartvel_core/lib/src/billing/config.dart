/// `dartvel.billing` in pubspec.yaml and [DVBillingConfig] in code: one
/// declaration of which provider bills, what each plan costs there and what
/// it grants.
///
/// An application may take several providers -- Paystack and Flutterwave
/// side by side, the customer choosing -- by naming a default `provider` and
/// the others under `providers`, each with its own plan ids and the names of
/// its own secrets:
///
/// ```yaml
/// dartvel:
///   billing:
///     provider: paystack
///     prices: {pro: PLN_xxxx}
///     entitlements: {pro: [courses]}
///     successUrl: https://lms.example/payments/return
///     cancelUrl: https://lms.example/pricing
///     providers:
///       flutterwave:
///         prices: {pro: "41234"}
///         apiKey: LMS_FLW_SECRET_KEY
///         webhookSecret: LMS_FLW_WEBHOOK_HASH
/// ```
///
/// Neither form holds a key. `apiKey` and `webhookSecret` name the secrets
/// that do, and [DVBillingConfig.createProvider] resolves them through
/// [DVSecrets] -- the process environment, then `.env` -- when the provider
/// is built, so a pubspec committed to a public repository carries nothing
/// worth stealing.
library dartvel.billing.config;

import '../../dartvel.dart' show Entitlement, DVBillingProvider;
import '../secrets/secrets.dart';
import 'bachs.dart';
import 'flutterwave.dart';
import 'one_time.dart' show dvBillingReferencePrefixPattern;
import 'paddle.dart';
import 'paystack.dart';
import 'stripe.dart';
import 'webhooks.dart';

/// The official billing adapters.
enum DVBillingProviderName {
  stripe,
  paddle,
  bachs,
  paystack,
  flutterwave;

  /// Whether a buyer coming back from the provider's page may confirm the
  /// payment, by asking the provider's API (`orderStatus`).
  ///
  /// The address a buyer returns to proves nothing on its own -- anyone can
  /// type it -- so a confirmation there is always a question to the provider,
  /// never a reading of the query string. Bachs answers no: its signed
  /// webhook is the only source of truth it documents for fulfilment, so the
  /// return only shows what the webhook recorded. Paystack and Flutterwave
  /// document their verify endpoints for exactly this, and Stripe and Paddle
  /// are asked the same way.
  bool get confirmsOnReturn => this != DVBillingProviderName.bachs;

  /// The name of [provider], one of the official adapters, or null for any
  /// other (a local provider, a test double, an application's own).
  static DVBillingProviderName? of(DVBillingProvider provider) =>
      switch (provider) {
        DVStripeBillingProvider() => DVBillingProviderName.stripe,
        DVPaddleBillingProvider() => DVBillingProviderName.paddle,
        DVBachsBillingProvider() => DVBillingProviderName.bachs,
        DVPaystackBillingProvider() => DVBillingProviderName.paystack,
        DVFlutterwaveBillingProvider() => DVBillingProviderName.flutterwave,
        _ => null,
      };
}

/// Thrown for a `dartvel.billing` block the reader does not understand.
class DVBillingConfigException implements Exception {
  const DVBillingConfigException(this.message);
  final String message;
  String get code => 'DV-BILLING-001';

  @override
  String toString() => '$code: $message';
}

/// One more provider an application takes besides its default, as
/// `dartvel.billing.providers.<name>` declares it.
///
/// What belongs to the provider is here: its own ids for the plans and the
/// names of the secrets holding its keys. What belongs to the application --
/// the entitlements a plan grants, the return addresses, the reference
/// prefix -- is declared once on [DVBillingConfig] and shared.
class DVBillingProviderSettings {
  const DVBillingProviderSettings({this.prices, this.apiKey, this.webhookSecret});

  /// Plan id to this provider's id for it; null takes the default
  /// provider's `prices`.
  final Map<String, String>? prices;

  /// The secret holding this provider's API key; null is the provider's
  /// default variable (`FLUTTERWAVE_SECRET_KEY`), never the default
  /// provider's.
  final String? apiKey;

  /// The secret holding this provider's webhook secret; null is the
  /// provider's default variable.
  final String? webhookSecret;
}

class DVBillingConfig {
  const DVBillingConfig({
    required this.provider,
    this.prices = const <String, String>{},
    this.entitlements = const <String, List<String>>{},
    String? apiKey,
    String? webhookSecret,
    this.successUrl,
    this.cancelUrl,
    this.referencePrefix = '',
    this.providers = const <DVBillingProviderName, DVBillingProviderSettings>{},
  })  : _apiKey = apiKey,
        _webhookSecret = webhookSecret;

  /// The default provider: the one a checkout goes to when nothing chooses
  /// another. [prices], `apiKey` and `webhookSecret` are its.
  final DVBillingProviderName provider;

  /// The other providers the application takes, such as Flutterwave beside
  /// a default of Paystack, so a customer can choose. An entry for
  /// [provider] itself is not read here; [read] folds one into the
  /// top-level settings.
  final Map<DVBillingProviderName, DVBillingProviderSettings> providers;

  /// Every provider the application takes, the default first, then the
  /// others in the order they were declared.
  List<DVBillingProviderName> get declaredProviders =>
      List<DVBillingProviderName>.unmodifiable(<DVBillingProviderName>[
        provider,
        for (final DVBillingProviderName name in providers.keys)
          if (name != provider) name,
      ]);

  /// The single-provider configuration for [name]: the default as declared,
  /// a declared provider with its own plan ids and secret names, or -- for a
  /// provider not declared at all, which DARTVEL_BILLING_PROVIDER can name --
  /// the default's plan ids with that provider's default secret names,
  /// because a secret named for one provider is never another's.
  DVBillingConfig forProvider(DVBillingProviderName name) {
    if (name == provider) {
      return DVBillingConfig(
        provider: provider,
        prices: prices,
        entitlements: entitlements,
        apiKey: _apiKey,
        webhookSecret: _webhookSecret,
        successUrl: successUrl,
        cancelUrl: cancelUrl,
        referencePrefix: referencePrefix,
      );
    }
    final DVBillingProviderSettings? declared = providers[name];
    return DVBillingConfig(
      provider: name,
      prices: declared?.prices ?? prices,
      entitlements: entitlements,
      apiKey: declared?.apiKey,
      webhookSecret: declared?.webhookSecret,
      successUrl: successUrl,
      cancelUrl: cancelUrl,
      referencePrefix: referencePrefix,
    );
  }

  /// Plan id to the provider's identifier for it: a Stripe `price_`, a
  /// Paddle `pri_`, a Bachs `prod_`.
  final Map<String, String> prices;

  /// Plan id to the entitlement ids a subscription to it grants.
  final Map<String, List<String>> entitlements;

  final String? _apiKey;
  final String? _webhookSecret;

  /// Where a provider that takes return URLs sends the customer after paying
  /// (Stripe, Bachs). Paddle's checkout settings live in its dashboard.
  final String? successUrl;
  final String? cancelUrl;

  /// What every order reference this application creates starts with, for
  /// a merchant account several applications share (Paystack, Flutterwave):
  /// orders under another prefix are refused, and signed events for them are
  /// acknowledged without being acted on. Empty takes every reference.
  final String referencePrefix;

  /// The secret holding the API key, defaulting per provider.
  String get apiKeySecret => _apiKey ?? _defaultApiKey[provider]!;

  /// The secret holding the webhook signing secret, defaulting per provider.
  String get webhookSecretName =>
      _webhookSecret ?? _defaultWebhookSecret[provider]!;

  static const Map<DVBillingProviderName, String> _defaultApiKey =
      <DVBillingProviderName, String>{
    DVBillingProviderName.stripe: 'STRIPE_SECRET_KEY',
    DVBillingProviderName.paddle: 'PADDLE_API_KEY',
    DVBillingProviderName.bachs: 'BACHS_SECRET_KEY',
    DVBillingProviderName.paystack: 'PAYSTACK_SECRET_KEY',
    DVBillingProviderName.flutterwave: 'FLUTTERWAVE_SECRET_KEY',
  };

  static const Map<DVBillingProviderName, String> _defaultWebhookSecret =
      <DVBillingProviderName, String>{
    DVBillingProviderName.stripe: 'STRIPE_WEBHOOK_SECRET',
    DVBillingProviderName.paddle: 'PADDLE_WEBHOOK_SECRET',
    DVBillingProviderName.bachs: 'BACHS_WEBHOOK_SECRET',
    // Paystack signs webhooks with the secret key itself.
    DVBillingProviderName.paystack: 'PAYSTACK_SECRET_KEY',
    // The secret hash saved with the webhook on Flutterwave's dashboard.
    DVBillingProviderName.flutterwave: 'FLUTTERWAVE_WEBHOOK_HASH',
  };

  static const Set<String> _keys = <String>{
    'provider',
    'prices',
    'entitlements',
    'apiKey',
    'webhookSecret',
    'successUrl',
    'cancelUrl',
    'referencePrefix',
    'providers',
  };

  /// What `dartvel.billing.providers.<name>` takes: only what is the
  /// provider's own.
  static const Set<String> _providerKeys = <String>{
    'prices',
    'apiKey',
    'webhookSecret',
  };

  /// What a credential looks like when someone pastes the value where the
  /// name of a secret belongs.
  static final RegExp _credential = RegExp(
      r'^(sk_|rk_|pk_|whsec_|pdl_|apikey_|ntfset_|flwseck)', caseSensitive: false);

  /// Reads [block], the value of `dartvel.billing`.
  ///
  /// Throws [DVBillingConfigException] naming the key for anything it does
  /// not understand, so a build that reads the block fails before it
  /// generates a server that would bill against the wrong thing.
  static DVBillingConfig read(Object? block) {
    if (block is! Map) {
      throw const DVBillingConfigException(
          'dartvel.billing must be a map with at least a provider.');
    }
    for (final Object? key in block.keys) {
      if (!_keys.contains('$key')) {
        throw DVBillingConfigException(
            'dartvel.billing.$key is not a setting. dartvel.billing takes '
            '${(_keys.toList()..sort()).join(', ')}.');
      }
    }
    final DVBillingProviderName provider =
        _providerNamed(block['provider'], 'dartvel.billing.provider');

    // Plan ids, read wherever they are declared: the top level or a
    // provider's own entry.
    Map<String, String>? planIds(Map<Object?, Object?> from, String path) {
      final Object? value = from['prices'];
      if (value == null) return null;
      if (value is! Map ||
          value.values.any((Object? v) => v is! String || v.isEmpty)) {
        throw DVBillingConfigException(
            '$path.prices maps each plan id to the provider\'s id for it, as '
            'text.');
      }
      return <String, String>{
        for (final MapEntry<Object?, Object?> e in value.entries)
          '${e.key}': e.value! as String,
      };
    }

    String? secretName(Map<Object?, Object?> from, String path, String key,
        DVBillingProviderName owner) {
      final Object? value = from[key];
      if (value == null) return null;
      if (value is! String || value.isEmpty) {
        throw DVBillingConfigException(
            '$path.$key names the secret that holds it.');
      }
      if (_credential.hasMatch(value)) {
        throw DVBillingConfigException(
            '$path.$key names an environment variable, such as '
            '${key == 'apiKey' ? _defaultApiKey[owner] : _defaultWebhookSecret[owner]}, '
            'not the key itself. A key in pubspec.yaml is a key in version '
            'control; remove it, rotate it, and set the variable instead.');
      }
      return value;
    }

    Map<String, String>? topPrices = planIds(block, 'dartvel.billing');
    String? topApiKey = secretName(block, 'dartvel.billing', 'apiKey', provider);
    String? topWebhookSecret =
        secretName(block, 'dartvel.billing', 'webhookSecret', provider);

    // dartvel.billing.providers: the other providers the application takes,
    // as a list of names (each with its defaults) or a map of name to its
    // own plan ids and secret names.
    final Map<DVBillingProviderName, DVBillingProviderSettings> others =
        <DVBillingProviderName, DVBillingProviderSettings>{};
    final Object? listed = block['providers'];
    final Map<Object?, Object?> entries;
    if (listed == null) {
      entries = const <Object?, Object?>{};
    } else if (listed is List) {
      entries = <Object?, Object?>{for (final Object? name in listed) name: null};
    } else if (listed is Map) {
      entries = listed;
    } else {
      throw const DVBillingConfigException(
          'dartvel.billing.providers is a list of provider names, or a map of '
          'each provider to its own prices, apiKey and webhookSecret.');
    }
    for (final MapEntry<Object?, Object?> entry in entries.entries) {
      final DVBillingProviderName name =
          _providerNamed(entry.key, 'dartvel.billing.providers');
      final String path = 'dartvel.billing.providers.${name.name}';
      final Object? settings = entry.value;
      if (settings != null && settings is! Map) {
        throw DVBillingConfigException(
            '$path is a map of prices, apiKey and webhookSecret, or nothing.');
      }
      final Map<Object?, Object?> own =
          settings is Map ? settings : const <Object?, Object?>{};
      for (final Object? key in own.keys) {
        if (!_providerKeys.contains('$key')) {
          throw DVBillingConfigException(
              '$path.$key is not a setting of a provider. A provider takes '
              '${(_providerKeys.toList()..sort()).join(', ')}; the return '
              'addresses, entitlements and reference prefix are the '
              'application\'s and are declared once on dartvel.billing.');
        }
      }
      final Map<String, String>? prices = planIds(own, path);
      final String? apiKey = secretName(own, path, 'apiKey', name);
      final String? webhookSecret = secretName(own, path, 'webhookSecret', name);
      if (name == provider) {
        // The default's own entry is the same as its top-level settings;
        // saying one of them in both places is two answers to one question.
        String? bothSay(String key, Object? top, Object? here) =>
            top != null && here != null ? key : null;
        final String? twice = bothSay('prices', topPrices, prices) ??
            bothSay('apiKey', topApiKey, apiKey) ??
            bothSay('webhookSecret', topWebhookSecret, webhookSecret);
        if (twice != null) {
          throw DVBillingConfigException(
              'dartvel.billing.$twice and $path.$twice both configure '
              '${name.name}, the default provider; keep one.');
        }
        topPrices ??= prices;
        topApiKey ??= apiKey;
        topWebhookSecret ??= webhookSecret;
        continue;
      }
      others[name] = DVBillingProviderSettings(
          prices: prices, apiKey: apiKey, webhookSecret: webhookSecret);
    }

    final Map<String, String> prices = topPrices ?? const <String, String>{};
    // A plan is purchasable when any provider the application takes prices it.
    final Set<String> priced = <String>{
      ...prices.keys,
      for (final DVBillingProviderSettings other in others.values)
        ...?other.prices?.keys,
    };
    final Object? grants = block['entitlements'];
    final Map<String, List<String>> entitlements = <String, List<String>>{};
    if (grants != null) {
      if (grants is! Map) {
        throw const DVBillingConfigException(
            'dartvel.billing.entitlements maps each plan id to a list of '
            'entitlement ids.');
      }
      for (final MapEntry<Object?, Object?> e in grants.entries) {
        final Object? ids = e.value;
        if (ids is! List || ids.any((Object? id) => id is! String)) {
          throw DVBillingConfigException(
              'dartvel.billing.entitlements.${e.key} is a list of entitlement '
              'ids.');
        }
        if (!priced.contains('${e.key}')) {
          throw DVBillingConfigException(
              'dartvel.billing.entitlements.${e.key} grants for a plan with no '
              'entry in dartvel.billing.prices or any provider\'s prices, so '
              'nothing could ever be bought to unlock it.');
        }
        entitlements['${e.key}'] = List<String>.unmodifiable(ids.cast<String>());
      }
    }

    String? url(String key) {
      final Object? value = block[key];
      if (value == null) return null;
      final Uri? parsed = value is String ? Uri.tryParse(value) : null;
      if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
        throw DVBillingConfigException(
            'dartvel.billing.$key is an absolute URL; "$value" is not.');
      }
      return value as String;
    }

    final String? success = url('successUrl');
    final String? cancel = url('cancelUrl');
    // Paddle keeps its checkout settings in its dashboard; every other
    // provider the application takes sends the customer back.
    for (final DVBillingProviderName name in <DVBillingProviderName>[
      provider,
      ...others.keys,
    ]) {
      if (name != DVBillingProviderName.paddle &&
          (success == null || cancel == null)) {
        throw DVBillingConfigException(
            '${name.name} sends the customer back after checkout, so '
            'dartvel.billing needs successUrl and cancelUrl.');
      }
    }

    final Object? prefix = block['referencePrefix'] ?? '';
    if (prefix is! String || !dvBillingReferencePrefixPattern.hasMatch(prefix)) {
      throw DVBillingConfigException(
          'dartvel.billing.referencePrefix is letters, digits, - and _ only, '
          'such as "SD-"; "$prefix" could not start a transaction reference.');
    }

    return DVBillingConfig(
      provider: provider,
      prices: prices,
      entitlements: entitlements,
      apiKey: topApiKey,
      webhookSecret: topWebhookSecret,
      successUrl: success,
      cancelUrl: cancel,
      referencePrefix: prefix,
      providers: Map<DVBillingProviderName, DVBillingProviderSettings>.unmodifiable(others),
    );
  }

  /// The official provider [written] names; [path] is where it was written.
  static DVBillingProviderName _providerNamed(Object? written, String path) {
    for (final DVBillingProviderName name in DVBillingProviderName.values) {
      if (name.name == '$written') return name;
    }
    throw DVBillingConfigException(
        '$path is one of '
        '${DVBillingProviderName.values.map((DVBillingProviderName n) => n.name).join(', ')}; '
        '"$written" is not.');
  }

  /// The block this was read from, for the build to carry into the
  /// generated server and read again there. `providers` is written only when
  /// other providers are declared, so a single-provider block comes back as
  /// it always did.
  Map<String, Object?> toMap() => <String, Object?>{
        'provider': provider.name,
        'prices': prices,
        'entitlements': entitlements,
        'apiKey': apiKeySecret,
        'webhookSecret': webhookSecretName,
        if (successUrl != null) 'successUrl': successUrl,
        if (cancelUrl != null) 'cancelUrl': cancelUrl,
        if (referencePrefix.isNotEmpty) 'referencePrefix': referencePrefix,
        if (declaredProviders.length > 1)
          'providers': <String, Object?>{
            for (final DVBillingProviderName name in declaredProviders.skip(1))
              name.name: <String, Object?>{
                if (providers[name]!.prices != null) 'prices': providers[name]!.prices,
                'apiKey': forProvider(name).apiKeySecret,
                'webhookSecret': forProvider(name).webhookSecretName,
              },
          },
      };

  /// Builds the configured provider, resolving its secrets now.
  ///
  /// Throws [DVSecretNotFoundException] naming a secret that is not set.
  /// [fetch] is the HTTP transport; tests inject one, and an application
  /// passes its own until the providers are built on DV.Http.
  DVBillingProvider createProvider({DVBillingFetch? fetch}) {
    const DVSecrets secrets = DVSecrets();
    final String key = secrets.get(apiKeySecret);
    final String webhook = secrets.get(webhookSecretName);
    // Entitlements are declared per plan and kept by providers per provider
    // id, because that is what a webhook names. A plan this provider does
    // not price is not sold through it, so grants nothing here.
    final Map<String, Set<Entitlement>> byProviderId =
        <String, Set<Entitlement>>{
      for (final MapEntry<String, List<String>> e in entitlements.entries)
        if (prices[e.key] != null)
        prices[e.key]!: <Entitlement>{
          for (final String id in e.value) Entitlement(id),
        },
    };
    switch (provider) {
      case DVBillingProviderName.stripe:
        return DVStripeBillingProvider(
          secretKey: key,
          webhookSecret: webhook,
          prices: prices,
          entitlements: byProviderId,
          successUrl: Uri.parse(successUrl!),
          cancelUrl: Uri.parse(cancelUrl!),
          fetch: fetch,
        );
      case DVBillingProviderName.paddle:
        return DVPaddleBillingProvider(
          apiKey: key,
          webhookSecret: webhook,
          prices: prices,
          entitlements: byProviderId,
          fetch: fetch,
        );
      case DVBillingProviderName.bachs:
        return DVBachsBillingProvider(
          secretKey: key,
          webhookSecret: webhook,
          products: prices,
          entitlements: byProviderId,
          successUrl: Uri.parse(successUrl!),
          cancelUrl: Uri.parse(cancelUrl!),
          fetch: fetch,
        );
      case DVBillingProviderName.paystack:
        return DVPaystackBillingProvider(
          secretKey: key,
          plans: prices,
          entitlements: byProviderId,
          callbackUrl: Uri.parse(successUrl!),
          referencePrefix: referencePrefix,
          fetch: fetch,
        );
      case DVBillingProviderName.flutterwave:
        return DVFlutterwaveBillingProvider(
          secretKey: key,
          webhookHash: webhook,
          plans: prices,
          entitlements: byProviderId,
          redirectUrl: Uri.parse(successUrl!),
          referencePrefix: referencePrefix,
          fetch: fetch,
        );
    }
  }
}
