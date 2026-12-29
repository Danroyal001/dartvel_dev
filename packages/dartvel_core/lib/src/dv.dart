/// `DV`: the namespace a server's code logs through.
///
/// The specification names two spellings for application logging, `DV.log`
/// and `DV.ObservabilityAndLogging`. Only the Flutter layer had them, and a
/// backend function does not import that layer -- a server build is pure
/// Dart -- so every backend function, and every file of the framework, wrote
/// `DVObservability.log`, which is neither.
library dartvel_core.dv;

import 'dart:async';

import '../dartvel.dart' show DVQueues;
import 'analytics/analytics_runtime.dart' show DVPrivacyRuntime;
import 'auth/auth_endpoints.dart' show DVAuthEndpoints;
import 'auth/signed_routes.dart';
import 'billing/dv_billing.dart';
import 'cache/dv_cache.dart';
import 'database/adapter.dart' show DVDatabase;
import 'edge/rate_limiter.dart';
import 'events/events.dart' show DVEvents;
import 'http/outbound.dart' show DVHttp;
import 'observability/observability.dart';
import 'privacy/privacy.dart' show DVPrivacy;
import 'run/command.dart' show dvRunCommandProgram;
import 'secrets/secrets.dart' show DVSecrets;
import 'session/session_data.dart';
import 'storage/adapters.dart';
import 'storage/transactional.dart';
import 'transaction/transaction.dart';
import 'validation/validator.dart';

/// Logs, events, errors, metrics, health and traces, as the specification
/// names them: `DV.ObservabilityAndLogging`.
class DVObservabilityAndLogging {
  const DVObservabilityAndLogging();

  /// One line, with whatever context belongs beside it.
  void log(
    String message, {
    DVLogLevel level = DVLogLevel.info,
    String? tag,
    Map<String, Object?> context = const <String, Object?>{},
    String? code,
    Object? error,
    StackTrace? stackTrace,
  }) =>
      DVObservability.log(
        message,
        level: level,
        tag: tag,
        context: context,
        code: code,
        error: error,
        stackTrace: stackTrace,
      );

  /// A record a query can select by name instead of by matching the wording
  /// of a sentence.
  void event(String name,
          {Map<String, Object?> fields = const <String, Object?>{}}) =>
      DVObservability.event(name, fields);

  /// One structured record and one increment of the error counter.
  void captureError(
    Object error,
    StackTrace? stackTrace, {
    String? message,
    Map<String, Object?> context = const <String, Object?>{},
    String? code,
  }) =>
      DVObservability.captureError(error, stackTrace,
          message: message, context: context, code: code);

  /// What this process has counted.
  DVMetrics get metrics => DVObservability.metrics;

  /// What this process reports about itself.
  DVHealth get health => DVObservability.health;

  /// The lines this process still holds, newest last.
  List<DVLogRecord> get recentLogs => DVObservability.recentLogs;

  /// The spans this process still holds.
  List<DVSpan> get recentSpans => DVObservability.recentSpans;

  /// The tracer a request's span is opened on.
  DVTracer get tracer => DVObservability.tracer;

  /// Where lines go: the sinks beside the buffer, and the level below which
  /// nothing is written.
  void useLogging({
    required List<DVLogSink> sinks,
    DVLogLevel? level,
    bool keepBuffer = true,
    int bufferCapacity = 500,
  }) =>
      DVObservability.useLogging(
        sinks: sinks,
        level: level,
        keepBuffer: keepBuffer,
        bufferCapacity: bufferCapacity,
      );

  /// Keeps records in [file] too, and makes it what `DV.log.export()` reads.
  void useLogFile(DVLogFile file) => DVObservability.useLogFile(file);

  /// Back to the default sinks and an empty buffer. For tests.
  void resetLogging() => DVObservability.resetLogging();

  /// Exports traces, metrics and logs over OTLP as [config] says, with the
  /// standard `OTEL_*` environment variables applied over it. A generated
  /// server already does this from `dartvel.openTelemetry`; call it to
  /// configure export in code instead. Returns the configuration in force.
  DVOpenTelemetryConfig useOpenTelemetry(DVOpenTelemetryConfig config) =>
      DVOpenTelemetry.install(config);

  /// Sends everything queued for the collector now.
  Future<void> flushTelemetry() => DVOpenTelemetry.forceFlush();

}

/// What `DV.FileStorage` offers on a server: put, get, delete, exists and list
/// on the configured store, and signed links to any route.
///
/// The calls are spelled as the Flutter layer's `DV.FileStorage` spells them.
/// Inside a `DV.transaction`, `put` and `delete` are taken back if the
/// transaction fails.
class DVServerFileStorage {
  const DVServerFileStorage();

  static DVFileStorageAdapter _adapter = DVMemoryFileStorageAdapter();

  /// Swaps the store behind `DV.FileStorage` on this server. A web-server
  /// binary and `dartvel dev` start on [DVLocalFileStorageAdapter] in their
  /// data folder (`DARTVEL_DATA_DIR/files`, else `dartvel_data/files` beside
  /// the binary or `.dartvel/files` in the project), which survives a
  /// restart; anywhere else the default is [DVMemoryFileStorageAdapter],
  /// lost when the process stops.
  /// Pass an [S3FileStorageAdapter] or another adapter for a bucket.
  void configure(DVFileStorageAdapter adapter) => _adapter = adapter;

  /// The store behind `DV.FileStorage`.
  DVFileStorageAdapter get adapter => _adapter;

  /// Writes [bytes] under [key]. Inside a `DV.transaction` the write is taken
  /// back if it fails: a file it created is deleted, one it replaced comes back
  /// as it was.
  Future<void> put(String key, List<int> bytes, {String? contentType}) =>
      dvTransactionalPut(_adapter, key, bytes, contentType: contentType);

  /// The bytes under [key].
  Future<List<int>> get(String key) => _adapter.get(key);

  /// Deletes [key]. Inside a `DV.transaction` a failure brings it back.
  Future<void> delete(String key) => dvTransactionalDelete(_adapter, key);

  /// Whether [key] holds an object.
  Future<bool> exists(String key) => _adapter.exists(key);

  /// The keys under [prefix].
  Future<List<String>> list({String prefix = ''}) => _adapter.list(prefix: prefix);

  /// A link to [route] -- `/verify-email?token=abc` -- that stops working
  /// after [expires], and after one use when [once] is set. Signed with the
  /// keys `DARTVEL_SIGNING_KEYS` names, or the ones the server keeps in its
  /// database. Throws [StateError] naming what to set when there are none.
  String signedRoute(
    String route, {
    required Duration expires,
    bool once = false,
    String method = 'GET',
  }) =>
      DVSignedRoutes.current.sign(route, expires: expires, once: once, method: method);

  /// Checks a signed link, spending it when it was single use and [consume]
  /// is true. Never throws for a link that is wrong; see
  /// [DVSignedRouteResult.failure].
  Future<DVSignedRouteResult> verifySignedRoute(
    Object link, {
    String method = 'GET',
    bool consume = true,
  }) =>
      DVSignedRoutes.current.verify(link, method: method, consume: consume);
}

/// What `DV.Auth` offers on a server: the guards a backend function asks.
class DVServerAuth {
  const DVServerAuth();

  /// Throws a `DVRefusal` -- 401 for nobody signed in, 403 for an account
  /// whose address is not confirmed -- so a function that must only run for
  /// a verified account says so in one line. A provider that does not track
  /// verification passes.
  Future<void> requireVerifiedEmail() => DVAuthEndpoints.requireVerifiedEmail();
}

/// The framework's namespace, on the server side of a Dartvel project.
///
/// The Flutter layer declares its own `DV` with everything an application
/// reaches for; this is what a backend function, a job or the server itself
/// can use, spelled the same way.
abstract final class DV {
  /// The whole of a program's `main`: `void main() => DV.run();`.
  ///
  /// In a project with no pages it runs the `@DVCommand` the process's
  /// arguments name, after the `@DVBoot` steps for a command entry, with
  /// generated `--help`, and exits with the command's status. The arguments
  /// reach it through the entry `dartvel routes` generates
  /// (`lib/dartvel_client/main.g.dart`). An application with pages has the
  /// Flutter layer's `DV.run()`, which starts the application.
  static Future<void> run() => dvRunCommandProgram();

  /// Logs, events, errors, metrics, health and traces.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVObservabilityAndLogging ObservabilityAndLogging =
      DVObservabilityAndLogging();

  /// The cache: `get`, `set`, `has` and `delete`, with read-through, tags
  /// and bulk deletes as options on them. The same cache a page's `DV.Cache`
  /// reaches, in the store `dartvel.cache` names; `withAdapter` switches
  /// store in code.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVCache Cache = DVCache();

  /// Validation: the rule set a data model field and a backend function
  /// parameter carry, for input that is neither. `validate`, `check`,
  /// `extend` and `addMessages`; see [DVRule].
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVValidation Validation = DVValidation();

  /// The request's session: `put`, `get`, `flash`, `old` and `errors`, for
  /// the post-then-redirect flow. See [DVRequestSession].
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVRequestSession Session = DVRequestSession();

  /// Billing: the provider `dartvel.billing` declares, built at first use
  /// with its keys from the environment. The same DV.Billing a page reaches.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVBilling Billing = DVBilling();

  /// Application events: `DV.Events.listen<OrderPlaced>(...)` and
  /// `DV.Events.dispatch(OrderPlaced(id))`, with queued listeners, delivery
  /// after commit, and `DV.Test.fakeEvents()` in tests. The same
  /// DV.Events a page reaches.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVEvents Events = DVEvents();

  /// The rate limiter: `DV.RateLimiter.attempt(key, limit, callback)`,
  /// `hit`, `availableIn`, `remaining`, `clear` and named limits. One for the
  /// process, over the application's database where it has one.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static DVRateLimiter get RateLimiter => DVRateLimiter.shared;

  /// Authentication's server half: `DV.Auth.requireVerifiedEmail()`.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVServerAuth Auth = DVServerAuth();

  /// File storage's server half: `DV.FileStorage.signedRoute(...)`.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVServerFileStorage FileStorage = DVServerFileStorage();

  /// The database the data models are read and written through. Which one it
  /// is is configuration -- `DATABASE_URL`, or `dartvel.database` in
  /// pubspec.yaml -- and a data model is how data reaches it. The same
  /// DV.Database a page reaches.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVDatabase Database = DVDatabase();

  /// Secrets: the process environment, the supervisor's credentials, then
  /// `.env`. The same DV.Secrets a page reaches.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVSecrets Secrets = DVSecrets();

  /// Outbound HTTP to the hosts `dartvel.http` declares, with their retries,
  /// timeouts and circuit breakers. The same DV.Http a page reaches.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVHttp Http = DVHttp();

  /// Durable jobs. A generated job class dispatches itself with its declared
  /// queue and retries: `SendWelcomeEmail(userId: id).dispatch()`.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVQueues Jobs = DVQueues();

  /// The same queues as [Jobs], by the specification's other name.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVQueues Queues = DVQueues();

  /// Erasure, export and retention over the declared data models: the
  /// configured privacy runtime, as on the Flutter layer. Throws naming
  /// `DARTVEL_PRIVACY_KEY` until the server is given one.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static DVPrivacy get Privacy => DVPrivacyRuntime.current;

  static final DVTransactionRunner _transactionRunner = DVTransactionRunner();

  /// Runs [body] as a reversible transaction, the same `DV.transaction` the
  /// Flutter layer has: `context.afterCommit(...)` for what must not happen
  /// unless it commits, `context.compensate(...)` for the inverse of an
  /// external effect, and the files and cache entries written inside it
  /// (`DV.FileStorage.put`, `DV.Cache.set`) taken back when it fails. On
  /// SQLite, PostgreSQL and MySQL the body's database writes are between a
  /// real BEGIN and COMMIT. Nested calls join unless [isolated].
  static Future<T> transaction<T>(
    FutureOr<T> Function(DVContext context) body, {
    bool isolated = false,
    int attempts = 1,
    bool Function(Object error)? retryIf,
  }) =>
      _transactionRunner.call<T>(
        body,
        isolated: isolated,
        attempts: attempts,
        retryIf: retryIf,
      );

  /// One structured log stream: `DV.log('message', tag: ..., context: ...)`,
  /// `DV.log.warn(...)` and the other levels, `DV.log.export()`.
  static const DVLog log = DVLog();
}
