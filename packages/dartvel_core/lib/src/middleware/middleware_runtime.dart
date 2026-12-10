/// Turning a declared middleware key into a decision.
///
/// `@DVUseMiddleware([DVMiddlewares.rateLimit])` had one reader in the whole
/// repository: a validator in the backend generator that threw when the name
/// was not on a whitelist. It checked the spelling and dropped the list.
/// Nothing was stored, nothing was emitted into the generated router, and no
/// request was ever handled differently for having declared any of the
/// nineteen keys.
///
/// The implementations were not missing. `CommonMiddleware.rateLimit`,
/// `.securityHeaders`, `.locale`, `.maintenance`, `.tenant`, `.idempotency`
/// and `.featureFlags` are written and unit-tested -- through a chain each
/// test builds by hand. Nothing else ever built one.
///
/// So a key now falls into one of three sets, and every one of them means
/// something:
///
///   * built -- there is a middleware and it runs.
///   * already on -- the route enforces it for every request whether or not
///     the key is declared, so declaring it is redundant rather than wrong.
///   * unbuilt -- nothing implements it. The generator refuses the build and
///     says what to use instead. That is the point of this file: nineteen
///     keys that quietly did nothing is worse than nine that say so.
library;

import 'dart:async';

import '../cache/adapters.dart';
import '../http/refusal.dart' show DVRefusal;
import 'app_middleware.dart';
import 'middleware.dart';

/// Configuration the built middleware need, with defaults that are safe when
/// an application sets nothing.
///
/// Deliberately static and small. A middleware key names a behaviour, not a
/// configuration, so the alternative was inventing a per-route argument
/// syntax for an annotation that has never had one.
class DVMiddlewareSettings {
  /// Whether the application is down. Default: it is not.
  static FutureOr<bool> Function() maintenanceIsDown = _notDown;

  /// Paths that stay reachable while it is down.
  static List<String> maintenanceAllows = const <String>['/health'];

  /// The header value that lets an operator through a maintenance window.
  static String? maintenanceBypassSecret;

  /// Flags resolved per request for `DVMiddlewares.featureFlags`.
  static Map<String, FutureOr<bool> Function(Object? request)> featureFlags =
      <String, FutureOr<bool> Function(Object? request)>{};

  /// Locales `DVMiddlewares.locale` negotiates against.
  static List<String> locales = const <String>['en'];

  /// Requests allowed per [rateLimitWindow] per caller.
  static int rateLimitMaxRequests = 100;

  /// The window the limit counts over.
  static Duration rateLimitWindow = const Duration(minutes: 1);

  /// Where the limit counts, when one process is not the whole deployment.
  ///
  /// Null counts in this process, which is right for one server and gives a
  /// caller one budget per instance on any more than that. Set it to the
  /// cache every instance shares — it has to be able to count, which
  /// `DVRedisCacheAdapter` can and a plain adapter cannot.
  static DVCacheAdapter? rateLimitStore;

  /// Whether a request that names no tenant is refused rather than served
  /// the default tenant's data.
  static bool requireTenant = false;

  /// Whether a state-changing request must carry an Idempotency-Key.
  static bool requireIdempotencyKey = false;

  /// The Content-Security-Policy a route declaring `csp` sends.
  ///
  /// No default, and deliberately none. A policy is a statement about one
  /// application's own scripts, styles and origins, and a framework that
  /// guessed would either be so permissive it protects nothing or break the
  /// first page it was applied to. The generated backend sets this from
  /// dartvel.security.csp, and a route declaring the key with nothing
  /// configured fails the build rather than sending no header.
  static String? contentSecurityPolicy;

  /// Who this request is, for `DVMiddlewares.auth`.
  ///
  /// Null means nobody taught the application how to answer, and the key
  /// then refuses every request rather than admitting them all. Default deny
  /// is the same answer `DVBackendPolicy` gives to a policy nobody
  /// registered, and for the same reason: a route that declared
  /// authentication and got none is not a public route.
  static Future<String?> Function(Object? request)? authUserId;

  static bool _notDown() => false;
}

/// Keys with an implementation behind them.
const Set<String> dvMiddlewareKeysBuilt = <String>{
  'auth',
  'tenant',
  'rateLimit',
  'requestLogging',
  'securityHeaders',
  'locale',
  'idempotency',
  'featureFlags',
  'maintenance',
  'csp',
};

/// Keys the generated request prelude enforces, not the chain.
///
/// A body limit cannot be a middleware in the ordinary sense. The chain runs
/// around the handler, and by the time it has anything to say the body has
/// been read -- a limit that arrives after the read is not a limit. So the
/// generator emits the check where the reading happens, and these are
/// declared here so the chain skips them rather than refusing the build.
const Set<String> dvMiddlewareKeysAtRequest = <String>{
  'bodyLimit',
  'uploadLimit',
};

/// Keys that wrap the handler rather than joining the chain.
///
/// dvTraced takes a handler and returns a response, so it is not a
/// middleware in this chain's sense -- and it has to be outside the chain
/// anyway. A request refused by a rate limit is still a request, and a trace
/// that covers only the ones that got through is a latency graph with the
/// slow half missing.
const Set<String> dvMiddlewareKeysWrapping = <String>{'tracing'};

/// Keys the route already enforces for every request.
///
/// CSRF is validated in the generated request prelude on every method that
/// changes state, before the handler and before this chain. Declaring the
/// key is redundant, not wrong, so the build accepts it and emits nothing --
/// and this set is why, rather than a silent gap that looks identical.
const Set<String> dvMiddlewareKeysAlwaysOn = <String>{'csrf'};

/// Keys nothing implements, and what to reach for instead.
///
/// The generator refuses a build that declares one of these. A developer who
/// wrote `bodyLimit` has decided large bodies are rejected; serving them is
/// not a smaller failure for having been quiet about it.
const Map<String, String> dvMiddlewareKeysUnbuiltReason = <String, String>{
  'policy': 'Nothing carries the policy name, so this key cannot say which '
      'policy applies. Declare it on the function instead: '
      '@DVBackendFunction(policy: DVPolicies.yourPolicy), which is enforced '
      'per route.',
  'cors': 'CORS is answered for the whole server, not per route: the '
      'headers go on every response including the preflight, which never '
      'reaches a route. Configure it under dartvel.server.cors, naming '
      'the origins you answer.',
  'compression': 'Compression is decided when the server starts, so a '
      'per-route declaration would change nothing. Configure it under '
      'dartvel.server.compression, where false turns it off.',
  'rateLimitCheckout': 'Nothing implements this. It is not a preset of '
      'rateLimit; there is no code behind the name at all. Use '
      'DVMiddlewares.rateLimit.',
  'cacheTags': 'Nothing implements this. Cache invalidation lives on '
      'DV.Cache: set(key, value, tags: ...) and delete(DVCacheTag(...)).',
};

/// Keys nothing implements.
Set<String> get dvMiddlewareKeysUnbuilt =>
    dvMiddlewareKeysUnbuiltReason.keys.toSet();

/// Every key, and the promise that each is in exactly one set.
///
/// A key can be built, enforced by the prelude, wrapping, already on, or
/// implemented nowhere. Being in none of them is not a fifth answer: the
/// generator builds its supported list from these sets, so a key missing
/// from all of them is refused as unsupported -- which is what happened to
/// csp when the edit that added it to the built set silently did not apply.
///
/// Listed here rather than derived from DVMiddlewares, whose keys are static
/// constants with no runtime list. A test in the CLI holds this against the
/// annotation, so the two cannot drift.
Set<String> get dvMiddlewareKeysAll => <String>{
      ...dvMiddlewareKeysBuilt,
      ...dvMiddlewareKeysAtRequest,
      ...dvMiddlewareKeysWrapping,
      ...dvMiddlewareKeysAlwaysOn,
      ...dvMiddlewareKeysUnbuilt,
    };

/// What a middleware puts in `context.data` when it refuses, and the status
/// that refusal is.
const Map<String, int> _refusalStatus = <String, int>{
  'authError': 401,
  'csrfError': 403,
  'tenantError': 400,
  'idempotencyError': 400,
  'idempotentReplay': 409,
  'rateLimitError': 429,
  'maintenanceError': 503,
};

/// What the client is told for each refusal.
///
/// Fixed text. The middleware's own message is not used, because two of them
/// quote the request -- the tenant one names the configured source -- and
/// these strings reach whoever sent the request.
const Map<String, String> _refusalMessage = <String, String>{
  'authError': 'Not authenticated',
  'csrfError': 'CSRF token missing or invalid',
  'tenantError': 'No tenant',
  'idempotencyError': 'An Idempotency-Key header is required',
  'idempotentReplay': 'This request was already handled',
  'rateLimitError': 'Too many requests',
  'maintenanceError': 'Down for maintenance',
};

/// The outcome of running a route's declared middleware.
class DVMiddlewareResult {
  const DVMiddlewareResult({
    required this.allowed,
    required this.status,
    required this.message,
    required this.headers,
    required this.data,
    this.afterHooks = const <FutureOr<void> Function(DVMiddlewareResponse)>[],
  });

  /// Whether the handler should run.
  final bool allowed;

  /// The status to answer with when it should not.
  final int status;

  /// What to say when it should not. Never contains anything from the
  /// request.
  final String message;

  /// Headers to add to the handler's response.
  final Map<String, String> headers;

  /// What the chain resolved, for the handler to read: the locale, the
  /// tenant, the enabled flags.
  final Map<String, Object?> data;

  /// What application middleware asked to run on the response, in the order
  /// they registered. [runAfter] runs them in reverse.
  final List<FutureOr<void> Function(DVMiddlewareResponse)> afterHooks;

  /// Runs the response-stage hooks on [response], last registered first, so
  /// the first middleware to run sees the response last, as it saw the
  /// request first.
  Future<void> runAfter(DVMiddlewareResponse response) async {
    for (final FutureOr<void> Function(DVMiddlewareResponse) hook
        in afterHooks.reversed) {
      await hook(response);
    }
  }
}

/// What an application middleware's refusal leaves in `context.data`.
const String _appRefusalKey = '_appMiddlewareRefusal';

/// Built middleware, kept between requests.
///
/// The rate limiter and the idempotency store keep their state in the
/// closure the factory returns, so building one per request would throw the
/// counter away every time and the limit would never be reached. That is a
/// bug that passes every test written against a single request.
final Map<String, Middleware> _built = <String, Middleware>{};

/// The middleware a key builds, or null when nothing implements it.
Middleware? dvMiddlewareFor(String key) {
  if (!dvMiddlewareKeysBuilt.contains(key)) return null;
  return _built.putIfAbsent(key, () => _build(key));
}

Middleware _build(String key) {
  switch (key) {
    case 'auth':
      return CommonMiddleware.auth(getUserId: _resolveUser);
    case 'tenant':
      return CommonMiddleware.tenant(
        require: DVMiddlewareSettings.requireTenant,
      );
    case 'rateLimit':
      return CommonMiddleware.rateLimit(
        maxRequests: DVMiddlewareSettings.rateLimitMaxRequests,
        window: DVMiddlewareSettings.rateLimitWindow,
        store: DVMiddlewareSettings.rateLimitStore,
      );
    case 'requestLogging':
      return CommonMiddleware.logger();
    case 'securityHeaders':
      return CommonMiddleware.securityHeaders();
    case 'locale':
      return CommonMiddleware.locale(
        supported: DVMiddlewareSettings.locales,
      );
    case 'idempotency':
      return CommonMiddleware.idempotency(
        require: DVMiddlewareSettings.requireIdempotencyKey,
      );
    case 'featureFlags':
      return CommonMiddleware.featureFlags(
        flags: DVMiddlewareSettings.featureFlags,
      );
    case 'csp':
      return (Object? request, MiddlewareContext context) {
        final String? policy = DVMiddlewareSettings.contentSecurityPolicy;
        if (policy == null || policy.trim().isEmpty) return;
        context.data['cspHeader'] = policy.trim();
      };
    case 'maintenance':
      return CommonMiddleware.maintenance(
        isDown: () => DVMiddlewareSettings.maintenanceIsDown(),
        allowedPaths: DVMiddlewareSettings.maintenanceAllows,
        bypassSecret: DVMiddlewareSettings.maintenanceBypassSecret,
      );
  }
  // Unreachable while the switch covers dvMiddlewareKeysBuilt, and the test
  // that walks that set is what keeps it so.
  throw ArgumentError.value(key, 'key', 'is listed as built and is not.');
}

Future<String?> _resolveUser(Object? request) async {
  final Future<String?> Function(Object? request)? resolve =
      DVMiddlewareSettings.authUserId;
  if (resolve == null) return null;
  return resolve(request);
}

/// Runs a route's declared middleware in the order it declared them.
///
/// Throws when a key nothing implements reaches this: the generator refuses
/// such a build, and a request arriving with one anyway means a generated
/// file is older than the framework running it. Serving it as though the
/// middleware applied is the failure this whole file exists to end.
Future<DVMiddlewareResult> dvRunMiddlewares(
  List<String> keys,
  Object? request,
) async {
  final MiddlewareChain chain = MiddlewareChain();
  final List<FutureOr<void> Function(DVMiddlewareResponse)> afterHooks =
      <FutureOr<void> Function(DVMiddlewareResponse)>[];
  for (final String key in keys) {
    // A name nothing built-in answers to is an application's own, possibly
    // with arguments: `role:admin`.
    final DVMiddlewareToken token = DVMiddlewareToken.parse(key);
    if (token.arguments.isNotEmpty ||
        (!dvMiddlewareKeysAll.contains(token.name) &&
            DVMiddlewareRegistry.isDefined(token.name))) {
      chain.use(_applicationMiddleware(token, afterHooks));
      continue;
    }
    if (dvMiddlewareKeysAlwaysOn.contains(key)) continue;
    // Enforced by the generated prelude, before this chain is reached.
    if (dvMiddlewareKeysAtRequest.contains(key)) continue;
    // Wrapped around the handler and this chain both.
    if (dvMiddlewareKeysWrapping.contains(key)) continue;
    final Middleware? middleware = dvMiddlewareFor(key);
    if (middleware == null) {
      throw ArgumentError.value(
        key,
        'middleware',
        dvMiddlewareKeysUnbuiltReason[key] ??
            'is not a middleware this version of Dartvel implements.',
      );
    }
    chain.use(middleware);
  }

  final MiddlewareContext context = await chain.execute(request);

  final Object? applicationRefusal = context.data[_appRefusalKey];
  if (applicationRefusal is _ApplicationRefusal) {
    return DVMiddlewareResult(
      allowed: false,
      status: applicationRefusal.status,
      message: applicationRefusal.message,
      headers: const <String, String>{},
      data: const <String, Object?>{},
    );
  }

  for (final MapEntry<String, int> refusal in _refusalStatus.entries) {
    if (!context.data.containsKey(refusal.key)) continue;
    return DVMiddlewareResult(
      allowed: false,
      status: refusal.value,
      message: _refusalMessage[refusal.key]!,
      // Nothing from a refused chain decorates a response that is not being
      // sent, except when to come back after a rate limit (RFC 9110 10.2.3).
      headers: <String, String>{
        if (refusal.key == 'rateLimitError' && context.data['retryAfter'] is int)
          'Retry-After': '${context.data['retryAfter']}',
      },
      data: const <String, Object?>{},
    );
  }

  final Map<String, String> headers = <String, String>{};
  final Object? csp = context.data['cspHeader'];
  if (csp is String) headers['Content-Security-Policy'] = csp;
  final Object? security = context.data['securityHeaders'];
  if (security is Map) {
    for (final MapEntry<Object?, Object?> entry in security.entries) {
      final Object? name = entry.key;
      final Object? value = entry.value;
      if (name is String && value is String) headers[name] = value;
    }
  }

  return DVMiddlewareResult(
    allowed: context.shouldContinue,
    status: 200,
    message: '',
    headers: headers,
    data: Map<String, Object?>.unmodifiable(context.data),
    afterHooks: List<FutureOr<void> Function(DVMiddlewareResponse)>.unmodifiable(
      afterHooks,
    ),
  );
}

class _ApplicationRefusal {
  const _ApplicationRefusal(this.status, this.message);

  final int status;
  final String message;
}

/// The chain entry for an application-defined middleware.
///
/// A middleware that is not defined throws, as a built-in nothing implements
/// does: the generated router verifies every name at start, so reaching this
/// means a generated file is older than the framework running it, and serving
/// the route as though the middleware applied is the silence this file exists
/// to end.
Middleware _applicationMiddleware(
  DVMiddlewareToken token,
  List<FutureOr<void> Function(DVMiddlewareResponse)> afterHooks,
) {
  final DVMiddlewareHandler? handler = DVMiddlewareRegistry.handlerFor(token.name);
  if (handler == null) {
    throw ArgumentError.value(
      token.name,
      'middleware',
      'is named by a route and defined by nothing. Define it with '
          '@DVMiddleware.define(...) in lib/backend/middleware/.',
    );
  }
  return (Object? request, MiddlewareContext context) async {
    void refuse(int status, String message) {
      if (status < 400 || status > 599) {
        throw ArgumentError.value(
          status,
          'status',
          'a middleware refuses with an error status, 400 to 599.',
        );
      }
      context.data[_appRefusalKey] = _ApplicationRefusal(status, message);
      context.abort();
    }

    final DVMiddlewareCall call = DVMiddlewareCall(
      request: request,
      arguments: token.arguments,
      data: context.data,
      onRefuse: refuse,
      onAfter: afterHooks.add,
    );
    try {
      await handler(call);
    } on DVRefusal catch (refusal) {
      // A middleware may refuse the way a function does.
      refuse(refusal.responseStatus, refusal.message);
    }
  };
}

/// Forgets every built middleware and restores the default settings.
///
/// The rate limiter and the idempotency store are deliberately long-lived,
/// which makes them shared state between tests. This is how a test gets a
/// fresh one.
void dvResetMiddlewareRuntime() {
  _built.clear();
  DVMiddlewareRegistry.reset();
  DVMiddlewareSettings.maintenanceIsDown = DVMiddlewareSettings._notDown;
  DVMiddlewareSettings.maintenanceAllows = const <String>['/health'];
  DVMiddlewareSettings.maintenanceBypassSecret = null;
  DVMiddlewareSettings.featureFlags =
      <String, FutureOr<bool> Function(Object? request)>{};
  DVMiddlewareSettings.locales = const <String>['en'];
  DVMiddlewareSettings.rateLimitMaxRequests = 100;
  DVMiddlewareSettings.rateLimitWindow = const Duration(minutes: 1);
  DVMiddlewareSettings.rateLimitStore = null;
  DVMiddlewareSettings.requireTenant = false;
  DVMiddlewareSettings.requireIdempotencyKey = false;
  DVMiddlewareSettings.authUserId = null;
  DVMiddlewareSettings.contentSecurityPolicy = null;
}
