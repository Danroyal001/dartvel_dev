/// `DV`: the namespace server code is written against.
///
/// A backend function, a job, a policy and a cron handler run in a pure Dart
/// process -- a server build has no Flutter -- so they cannot use the `DV` the
/// Flutter layer declares. They used to get logging and the cache here and
/// nothing else, so every one of them named the machinery instead:
/// `DVObservability.log`, `const DVSecrets()`, `const DVHttp()`, a
/// `DVTransactionRunner()` built per call, `dvPrivacyOptOut`. This `DV`
/// carries what server code reaches for, spelled the way a page spells it.
library dartvel_core.dv;

import 'dart:async';

import '../dartvel.dart' show DVJobEnvelope, DVQueues;
import 'analytics/analytics_runtime.dart' show DVPrivacyRuntime;
import 'cache/dv_cache.dart';
import 'database/adapter.dart' show DVDatabase;
import 'http/outbound.dart' show DVHttp;
import 'observability/observability.dart';
import 'privacy/opt_out.dart' show dvPrivacyOptOut;
import 'privacy/privacy.dart'
    show
        DVErasureReceipt,
        DVErasureResult,
        DVExportArchive,
        DVPrivacyErasureRequest;
import 'secrets/secrets.dart' show DVSecrets;
import 'transaction/transaction.dart' show DVContext, DVTransactionRunner;

/// `DV.Privacy` on the server: the request's opt-out, and erasure and export
/// over the declared data models.
///
/// [optedOut] answers whether the person this request is for sent Global
/// Privacy Control, which every generated route reads before the handler
/// runs, and it answers with or without a signing key. Erasure and export
/// need `DARTVEL_PRIVACY_KEY` and throw naming it until it is set.
class DVServerPrivacy {
  const DVServerPrivacy();

  /// Whether the work in progress is for somebody who opted out of the sale
  /// or sharing of their personal information. False outside a request.
  bool get optedOut => dvPrivacyOptOut;

  /// Erases [subject]'s records across every declared data model and every
  /// store the framework keeps for them, and returns a signed receipt.
  Future<DVErasureResult> erase({
    required Object subject,
    required String reason,
    DateTime? requestedAt,
    String? requestedBy,
    String? runBy,
  }) async =>
      DVPrivacyRuntime.current.erase(
        subject: subject,
        reason: reason,
        requestedAt: requestedAt,
        requestedBy: requestedBy,
        runBy: runBy,
      );

  /// Queues [subject]'s erasure, so it survives a restart and runs before
  /// its deadline.
  Future<DVJobEnvelope<DVPrivacyErasureRequest>> requestErasure({
    required Object subject,
    required String reason,
    String? requestedBy,
    String queue = 'default',
  }) async =>
      DVPrivacyRuntime.current.requestErasure(
        subject: subject,
        reason: reason,
        requestedBy: requestedBy,
        queue: queue,
      );

  /// Everything kept about [subject], as an archive to hand them.
  Future<DVExportArchive> export({
    required Object subject,
    String? requestedBy,
    String? runBy,
  }) async =>
      DVPrivacyRuntime.current.export(
        subject: subject,
        requestedBy: requestedBy,
        runBy: runBy,
      );

  /// Whether [receipt] was signed by this deployment and is unaltered.
  bool verifyReceipt(DVErasureReceipt receipt) =>
      DVPrivacyRuntime.current.verifyReceipt(receipt);
}

/// Logs, events, errors, metrics, health and traces, as the specification
/// names them: `DV.ObservabilityAndLogging`.
class DVObservabilityAndLogging {
  const DVObservabilityAndLogging();

  /// One line, with whatever context belongs beside it.
  void log(
    String message, {
    DVLogLevel level = DVLogLevel.info,
    Map<String, Object?> context = const <String, Object?>{},
    String? code,
    Object? error,
    StackTrace? stackTrace,
  }) =>
      DVObservability.log(
        message,
        level: level,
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

  /// Back to the default sinks and an empty buffer. For tests.
  void resetLogging() => DVObservability.resetLogging();
}

/// The framework's namespace, on the server side of a Dartvel project.
///
/// The Flutter layer declares its own `DV` with everything a page reaches
/// for; this is what a backend function, a job, a policy or a cron handler
/// uses, spelled the same way. Server code imports it through the generated
/// `dartvel_client/dartvel_server.dart` barrel, beside the data models.
abstract final class DV {
  static final DVTransactionRunner _transactionRunner = DVTransactionRunner();

  /// Runs [body] as a reversible unit of work.
  ///
  /// `context.afterCommit(...)` holds an effect until the body has
  /// succeeded; `context.compensate(...)` registers the inverse of one that
  /// cannot wait, run in reverse order when the body fails. Data model
  /// writes inside it register their own inverses. Nested calls join the
  /// transaction in progress unless [isolated] is set.
  static Future<T> transaction<T>(
    FutureOr<T> Function(DVContext context) body, {
    bool isolated = false,
  }) =>
      _transactionRunner.call<T>(body, isolated: isolated);

  /// The database the data models are read and written through. Which one
  /// it is is configuration -- `DATABASE_URL`, or `dartvel.database` in
  /// pubspec.yaml -- and a model is how data reaches it.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVDatabase Database = DVDatabase();

  /// Secrets: the process environment, the supervisor's credentials, then
  /// `.env`.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVSecrets Secrets = DVSecrets();

  /// Outbound HTTP to the hosts `dartvel.http` declares, with their retries,
  /// timeouts and circuit breakers.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVHttp Http = DVHttp();

  /// Durable jobs. A generated job class dispatches itself with its declared
  /// queue and retries: `SendWelcomeEmail(userId: id).dispatch()`.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVQueues Jobs = DVQueues();

  /// The same queues as [Jobs].
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVQueues Queues = DVQueues();

  /// The request's privacy opt-out, and erasure and export.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVServerPrivacy Privacy = DVServerPrivacy();

  /// Logs, events, errors, metrics, health and traces.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVObservabilityAndLogging ObservabilityAndLogging =
      DVObservabilityAndLogging();

  /// The cache: `set`, `get`, `has`, `delete`, `clear`, and `remember`,
  /// tags and `lock` on top. The same cache a page's `DV.Cache` reaches, in
  /// the store `dartvel.cache` names.
  // ignore: non_constant_identifier_names -- the specification's spelling.
  static const DVCache Cache = DVCache();

  /// The short spelling of `DV.ObservabilityAndLogging.log`.
  static void log(
    String message, {
    DVLogLevel level = DVLogLevel.info,
    Map<String, Object?> context = const <String, Object?>{},
    String? code,
    Object? error,
    StackTrace? stackTrace,
  }) =>
      ObservabilityAndLogging.log(
        message,
        level: level,
        context: context,
        code: code,
        error: error,
        stackTrace: stackTrace,
      );
}
