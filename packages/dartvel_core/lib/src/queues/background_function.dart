/// What a `@DVBackendFunction(background: true)` compiles onto.
///
/// A background function is not a new primitive. The generated route turns the
/// call into one [DVBackgroundCall] on the queue the jobs already use, answers
/// 202 with the job's id, and a worker runs the function from that call; the
/// retries, the dead letters and the CLI are the queue's own.
library;

import 'dart:async';
import 'dart:convert';

import '../../dartvel.dart';

/// One call to a background function, as the queue stores it: the function's
/// name and its arguments as the request carried them.
final class DVBackgroundCall {
  /// A call of [function] with [arguments], which have to be JSON.
  const DVBackgroundCall(this.function, this.arguments);

  /// Reads a stored call.
  factory DVBackgroundCall.fromJson(Map<String, Object?> json) => DVBackgroundCall(
        json['function']! as String,
        Map<String, Object?>.from(json['arguments']! as Map),
      );

  /// The name the function is registered under.
  final String function;

  /// The arguments, by parameter name.
  final Map<String, Object?> arguments;

  /// What the queue stores.
  Map<String, Object?> toJson() => <String, Object?>{'function': function, 'arguments': arguments};
}

/// The queue cannot take a background call, and says why. A generated route
/// answers it as a 503: the request was fine and nothing was accepted.
final class DVBackgroundUnavailable implements Exception {
  /// An unavailable queue, for [reason].
  const DVBackgroundUnavailable(this.reason);

  /// What to change.
  final String reason;

  @override
  String toString() => 'DVBackgroundUnavailable: $reason';
}

/// The registry of background functions: `dispatch` from the route, `run` from
/// the worker.
final class DVBackgroundFunctions {
  const DVBackgroundFunctions._();

  static final Map<String, _Registered> _registered = <String, _Registered>{};
  static bool _installed = false;

  /// Registers [run] as the body of background function [name].
  ///
  /// [timeout] ends a run that takes longer, which is a failed attempt like any
  /// other. Registering also puts the call's codec and handler on the queue
  /// (once), so a worker that registered any function can work its calls.
  static void register(
    String name,
    Future<void> Function(Map<String, Object?> arguments) run, {
    Duration? timeout,
  }) {
    _registered[name] = _Registered(run, timeout);
    _install();
  }

  /// Forgets every registered function. For tests.
  static void reset() {
    _registered.clear();
    _installed = false;
  }

  /// Whether a function is registered under [name].
  static bool isRegistered(String name) => _registered.containsKey(name);

  static void _install() {
    // Installed again when something cleared the codecs (a test), since a
    // codec the registry no longer holds cannot be written to a durable queue.
    const DVJobPayloadCodecs codecs = DVJobPayloadCodecs();
    if (!_installed || !codecs.supports(DVBackgroundCall)) {
      codecs.register<DVBackgroundCall>(
        DVJobPayloadCodec<DVBackgroundCall>(
          name: 'DVBackgroundCall',
          encode: (DVBackgroundCall call) => call.toJson(),
          decode: DVBackgroundCall.fromJson,
        ),
      );
    }
    const DVQueues().register<DVBackgroundCall>(_handle);
    _installed = true;
  }

  static Future<void> _handle(DVBackgroundCall call) async {
    final _Registered? registered = _registered[call.function];
    if (registered == null) {
      throw StateError(
        'No background function "${call.function}" is registered in this '
        'process, so the call cannot run. A worker built from an older '
        'release than the one that took the call has not heard of it.',
      );
    }
    final Future<void> running = registered.run(call.arguments);
    final Duration? limit = registered.timeout;
    if (limit == null) return running;
    await running.timeout(
      limit,
      onTimeout: () => throw TimeoutException(
        'background function "${call.function}" ran longer than $limit',
        limit,
      ),
    );
  }

  /// Puts a call of [name] with [arguments] on [queue] and returns the job.
  ///
  /// [retries] is how many more attempts follow a failed one. A [durable] call
  /// is refused, with [DVBackgroundUnavailable], while the queue lives in this
  /// process alone: accepting it would promise a restart-proof run the queue
  /// cannot keep.
  static Future<DVJobEnvelope<DVBackgroundCall>> dispatch(
    String name,
    Map<String, Object?> arguments, {
    String queue = 'default',
    int retries = 2,
    Duration backoff = const Duration(seconds: 30),
    bool durable = false,
  }) async {
    if (!_registered.containsKey(name)) {
      throw StateError('No background function "$name" is registered.');
    }
    if (durable && !const DVQueues().isDurable) {
      throw const DVBackgroundUnavailable(
        'this function is durable, and the queue it would go on lives in this '
        'process and is lost when it stops. Set DATABASE_URL, or configure a '
        'queue adapter that persists (DVQueues().useAdapter), so the call '
        'survives a restart.',
      );
    }
    try {
      jsonEncode(arguments);
    } on JsonUnsupportedObjectError catch (error) {
      throw DVBackgroundUnavailable(
        'the arguments of "$name" cannot be written to a queue: ${error.cause}',
      );
    }
    return const DVQueues().dispatch<DVBackgroundCall>(
      DVBackgroundCall(name, arguments),
      queue: queue,
      maxAttempts: retries + 1,
      backoff: backoff,
    );
  }
}

final class _Registered {
  const _Registered(this.run, this.timeout);

  final Future<void> Function(Map<String, Object?> arguments) run;
  final Duration? timeout;
}
