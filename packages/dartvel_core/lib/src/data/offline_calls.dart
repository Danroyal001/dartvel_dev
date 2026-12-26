/// Backend function calls kept on the device until the server can take them.
///
/// A backend function declared `@DVBackendFunction(offline: true)` is called
/// like any other. When the server cannot be reached -- no network, a dropped
/// connection, no answer in time, a gateway saying the server is down -- the
/// generated call keeps `{function, method, address, arguments, idempotency
/// key}` in the device's own database and throws [DVCallQueued], so the caller
/// knows the call is waiting rather than being handed a made-up result. The
/// queue is sent oldest first as soon as `DV.Platform.network` says the
/// server can be reached, and again on a backoff; a call made while others
/// wait goes behind them. Each send carries the same idempotency key, and the
/// generated route answers a key it has already answered with the first
/// answer, so a call whose answer was lost is never run twice. A call the
/// server refuses (a 4xx) is set aside with the server's reason and the rest
/// still go; [DVQueuedCalls.refused] lists them for the app to show, send
/// again or drop.
///
/// The machinery is the framework's: the generated client and runtime name
/// [DVOfflineCalls]. An application reads `DV.Platform.network.queue`, and
/// catches [DVCallQueued].
library dartvel_core.data.offline_calls;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../database/adapter.dart';
import '../database/framework_tables.dart' show dvEnsureFrameworkTable;
import '../http/refusal.dart' show DVBackendFunctionException;
import '../http/transport.dart';
import '../observability/logging.dart' show DVLogLevel;
import '../observability/observability.dart' show DVObservability;

/// Thrown by a call to an `offline: true` backend function that could not
/// reach the server: the call is kept on this device and will be sent.
///
/// ```dart
/// try {
///   final placed = await takeOrder(ticket);
///   showSlip(placed.number);
/// } on DVCallQueued {
///   showSlip(ticket.slip, waiting: true);
/// }
/// ```
class DVCallQueued implements Exception {
  const DVCallQueued({
    required this.function,
    required this.idempotencyKey,
    required this.queuedAt,
    this.byBrowser = false,
  });

  /// The backend function, as the client names it.
  final String function;

  /// The key every send of this call carries; the server answers it once.
  final String idempotencyKey;

  /// When it was kept.
  final DateTime queuedAt;

  /// True when the browser's service-worker outbox took the call rather than
  /// this queue: a function not declared `offline: true`, sent with no
  /// network from an installed web app. It is replayed by the worker and is
  /// not counted in `DV.Platform.network.queue`.
  final bool byBrowser;

  @override
  String toString() => 'DVCallQueued($function, kept $queuedAt)';
}

/// A queued call the server turned down when it was sent.
class DVRefusedCall {
  const DVRefusedCall({
    required this.function,
    required this.idempotencyKey,
    required this.queuedAt,
    required this.statusCode,
    required this.reason,
    this.refusedAt,
  });

  final String function;
  final String idempotencyKey;
  final DateTime queuedAt;

  /// The status the server answered with.
  final int statusCode;

  /// The server's own reason, ready to show.
  final String reason;
  final DateTime? refusedAt;

  @override
  bool operator ==(Object other) =>
      other is DVRefusedCall && other.idempotencyKey == idempotencyKey;

  @override
  int get hashCode => idempotencyKey.hashCode;

  @override
  String toString() => 'DVRefusedCall($function, $statusCode: $reason)';
}

/// The device's queue of backend function calls, as it stands.
class DVQueuedCalls {
  const DVQueuedCalls({
    this.waiting = 0,
    this.oldest,
    this.refused = const <DVRefusedCall>[],
  });

  /// Calls waiting to be sent.
  final int waiting;

  /// When the oldest waiting call was made, or null when none waits.
  final DateTime? oldest;

  /// Calls the server refused, oldest first.
  final List<DVRefusedCall> refused;

  /// Nothing waiting and nothing refused.
  bool get isEmpty => waiting == 0 && refused.isEmpty;

  @override
  String toString() =>
      'DVQueuedCalls(waiting: $waiting, refused: ${refused.length})';
}

/// How the generated client sends one call: `_dvRequest`, with the session
/// and CSRF headers it adds on every send.
typedef DVQueuedCallSend = Future<DVHttpResponse> Function(
  String method,
  Uri uri, {
  Object? data,
  Map<String, String>? headers,
});

/// Runs the device's queue of `offline: true` backend function calls.
class DVOfflineCalls {
  DVOfflineCalls._();

  /// The header a call's idempotency key travels in. The service worker's
  /// outbox leaves a request carrying it alone: this queue owns it.
  static const String keyHeader = 'x-dartvel-idempotency-key';

  /// The device table the queue is kept in.
  static const String table = 'dv_queued_calls';

  static Future<DVDatabaseAdapter> Function()? _openDatabase;
  static Future<DVDatabaseAdapter>? _database;
  static Future<void>? _loaded;
  static DVQueuedCallSend? _send;
  static bool Function() _canReach = () => true;
  static StreamSubscription<bool>? _reachability;
  static Duration _timeout = const Duration(seconds: 15);
  static Duration _firstRetry = const Duration(seconds: 2);
  static Duration _maxRetry = const Duration(minutes: 5);
  static Duration? _nextRetry;
  static Timer? _retry;
  static Future<void>? _running;
  static bool _again = false;
  static int _sequence = 0;
  static DVQueuedCalls _current = const DVQueuedCalls();
  static final StreamController<DVQueuedCalls> _changes =
      StreamController<DVQueuedCalls>.broadcast();
  static final math.Random _random = math.Random.secure();

  /// The queue as it stands.
  static DVQueuedCalls get current => _current;

  /// Each change to [current].
  static Stream<DVQueuedCalls> get changes => _changes.stream;

  /// Wires the runtime to this device, once, as the application starts.
  ///
  /// [database] opens the device's own database (the one local data models
  /// use, which signing out does not clear); [send] is the generated
  /// client's request; [reachability] and [canReachTheServer] are
  /// `DV.Platform.network`. Calls a previous session left are read at once
  /// and sent if the server can be reached.
  static void install({
    Future<DVDatabaseAdapter> Function()? database,
    DVQueuedCallSend? send,
    Stream<bool>? reachability,
    bool Function()? canReachTheServer,
    Duration timeout = const Duration(seconds: 15),
    Duration firstRetry = const Duration(seconds: 2),
    Duration maxRetry = const Duration(minutes: 5),
  }) {
    if (database != null) {
      _openDatabase = database;
      _database = null;
      _loaded = null;
    }
    if (send != null) _send = send;
    _canReach = canReachTheServer ?? () => true;
    _timeout = timeout;
    _firstRetry = firstRetry;
    _maxRetry = maxRetry;
    unawaited(_reachability?.cancel());
    _reachability = reachability?.listen((bool reachable) {
      if (reachable) _kick();
    });
    // Read what the last session left, so the count is right before the
    // first call, and send it if that is possible now.
    _running = _load().then((_) {}, onError: (Object error) {
      DVObservability.log('Queued calls could not be read: $error',
          level: DVLogLevel.warn);
    }).whenComplete(() {
      _running = null;
      _kick();
    });
  }

  /// Sends [function]'s call, or keeps it and throws [DVCallQueued].
  ///
  /// [send] is the generated client's request. A call is kept when the
  /// server cannot be reached, when it does not answer within the timeout,
  /// when a gateway answers 502, 503 or 504, and when other calls are already
  /// waiting, so that it cannot overtake them.
  static Future<DVHttpResponse> call(
    String function,
    String method,
    Uri uri, {
    Object? data,
    Map<String, String>? headers,
    DVQueuedCallSend? send,
  }) async {
    final DVQueuedCallSend? sender = send ?? _send;
    if (sender == null) {
      throw StateError('DVOfflineCalls has no way to send $function');
    }
    _send ??= sender;
    final String key = _newKey();
    final Map<String, String> sent = <String, String>{
      ...?headers,
      keyHeader: key,
    };
    await _load();
    if (_current.waiting > 0 || !_canReach()) {
      throw await _keep(function, method, uri, data, headers, key);
    }
    final DVHttpResponse response;
    try {
      response = await sender(method, uri, data: data, headers: sent)
          .timeout(_timeout);
    } on DVBackendFunctionException {
      rethrow;
    } on Exception {
      // Not reached, or no answer in time. The server may have run it; the
      // key makes the resend harmless.
      throw await _keep(function, method, uri, data, headers, key);
    }
    if (_serverDown(response.statusCode)) {
      throw await _keep(function, method, uri, data, headers, key);
    }
    return response;
  }

  /// Puts a refused call back in the queue, at the end, and sends it.
  static Future<void> retry(DVRefusedCall call) async {
    final DVDatabaseAdapter database = await _open();
    await _load();
    await database.execute(
      'UPDATE $table SET state = ?, seq = ?, status = ?, reason = ? '
      'WHERE call_key = ?',
      <Object?>['pending', ++_sequence, null, null, call.idempotencyKey],
    );
    await _refresh();
    _nextRetry = null;
    _kick();
  }

  /// Forgets a refused call.
  static Future<void> drop(DVRefusedCall call) async {
    final DVDatabaseAdapter database = await _open();
    await database.execute(
      'DELETE FROM $table WHERE call_key = ?',
      <Object?>[call.idempotencyKey],
    );
    await _refresh();
  }

  /// Sends what is waiting, now, if the server can be reached.
  static void replay() => _kick();

  /// Completes when no replay is running.
  static Future<void> get idle async {
    while (_running != null) {
      await _running;
    }
  }

  /// Forgets everything held in memory, for a test. The device database is
  /// left as it is, as a reload leaves it.
  static Future<void> resetForTesting() async {
    _retry?.cancel();
    _retry = null;
    await _reachability?.cancel();
    _reachability = null;
    await idle;
    _openDatabase = null;
    _database = null;
    _loaded = null;
    _send = null;
    _canReach = () => true;
    _timeout = const Duration(seconds: 15);
    _nextRetry = null;
    _again = false;
    _sequence = 0;
    _current = const DVQueuedCalls();
  }

  // --- internals -------------------------------------------------------------

  static bool _serverDown(int status) =>
      status == 502 || status == 503 || status == 504;

  /// Worth sending again later: the server is down or busy, or the session
  /// has to be renewed first. Everything else in 4xx is an answer about the
  /// call itself.
  static bool _transient(int status) =>
      status >= 500 ||
      status == 401 ||
      status == 408 ||
      status == 425 ||
      status == 429;

  static String _newKey() {
    final StringBuffer key = StringBuffer();
    for (int i = 0; i < 16; i++) {
      key.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return key.toString();
  }

  static Future<DVDatabaseAdapter> _open() => _database ??= () async {
        final Future<DVDatabaseAdapter> Function()? open = _openDatabase;
        if (open != null) return open();
        return const DVDatabase().configuredAdapter ??
            MemoryDVDatabaseAdapter();
      }();

  static Future<void> _load() => _loaded ??= () async {
        final DVDatabaseAdapter database = await _open();
        await dvEnsureFrameworkTable(
          database,
          'CREATE TABLE IF NOT EXISTS $table (seq BIGINT, '
          'call_key VARCHAR(64), function_name VARCHAR(255), '
          'method VARCHAR(16), url TEXT, payload TEXT, headers TEXT, '
          'queued_at BIGINT, state VARCHAR(16), status BIGINT, reason TEXT, '
          'refused_at BIGINT)',
        );
        final List<Map<String, Object?>> last = await database
            .query('SELECT seq FROM $table ORDER BY seq DESC LIMIT 1');
        _sequence = last.isEmpty ? 0 : (last.first['seq']! as num).toInt();
        await _refresh();
      }();

  static Future<DVCallQueued> _keep(
    String function,
    String method,
    Uri uri,
    Object? data,
    Map<String, String>? headers,
    String key,
  ) async {
    final DVDatabaseAdapter database = await _open();
    final DateTime now = DateTime.now().toUtc();
    await database.execute(
      'INSERT INTO $table (seq, call_key, function_name, method, url, '
      'payload, headers, queued_at, state, status, reason, refused_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        ++_sequence,
        key,
        function,
        method,
        uri.toString(),
        jsonEncode(data),
        jsonEncode(headers ?? const <String, String>{}),
        now.microsecondsSinceEpoch,
        'pending',
        null,
        null,
        null,
      ],
    );
    await _refresh();
    if (_canReach()) _scheduleRetry();
    return DVCallQueued(function: function, idempotencyKey: key, queuedAt: now);
  }

  static Future<List<Map<String, Object?>>> _rows(String state) async =>
      (await _open()).query(
        'SELECT * FROM $table WHERE state = ? ORDER BY seq',
        <Object?>[state],
      );

  static DateTime _at(Object? micros) => DateTime.fromMicrosecondsSinceEpoch(
      (micros! as num).toInt(),
      isUtc: true);

  static Future<void> _refresh() async {
    final List<Map<String, Object?>> pending = await _rows('pending');
    final List<Map<String, Object?>> refused = await _rows('refused');
    _current = DVQueuedCalls(
      waiting: pending.length,
      oldest: pending.isEmpty ? null : _at(pending.first['queued_at']),
      refused: List<DVRefusedCall>.unmodifiable(<DVRefusedCall>[
        for (final Map<String, Object?> row in refused)
          DVRefusedCall(
            function: '${row['function_name']}',
            idempotencyKey: '${row['call_key']}',
            queuedAt: _at(row['queued_at']),
            statusCode: (row['status'] as num?)?.toInt() ?? 0,
            reason: '${row['reason'] ?? ''}',
            refusedAt: row['refused_at'] == null ? null : _at(row['refused_at']),
          ),
      ]),
    );
    _changes.add(_current);
  }

  static void _kick() {
    if (_send == null) return;
    if (_running != null) {
      _again = true;
      return;
    }
    _running = _replayAll().whenComplete(() {
      _running = null;
      if (_again) {
        _again = false;
        _kick();
      }
    });
  }

  static Future<void> _replayAll() async {
    final DVQueuedCallSend? send = _send;
    if (send == null || !_canReach()) return;
    bool stopped = false;
    try {
      await _load();
      final DVDatabaseAdapter database = await _open();
      for (final Map<String, Object?> row in await _rows('pending')) {
        final String key = '${row['call_key']}';
        final Map<String, String> headers = <String, String>{
          for (final MapEntry<String, Object?> header
              in (jsonDecode('${row['headers']}') as Map<String, Object?>)
                  .entries)
            header.key: '${header.value}',
          keyHeader: key,
        };
        DVHttpResponse response;
        try {
          response = await send(
            '${row['method']}',
            Uri.parse('${row['url']}'),
            data: jsonDecode('${row['payload']}'),
            headers: headers,
          ).timeout(_timeout);
        } on Exception {
          stopped = true;
          break;
        }
        final int status = response.statusCode;
        if (response.isSuccess) {
          await database.execute(
              'DELETE FROM $table WHERE call_key = ?', <Object?>[key]);
        } else if (_transient(status)) {
          // Not an answer about this call. It stays first, and the ones
          // after it stay behind it.
          stopped = true;
          break;
        } else {
          await database.execute(
            'UPDATE $table SET state = ?, status = ?, reason = ?, '
            'refused_at = ? WHERE call_key = ?',
            <Object?>[
              'refused',
              status,
              DVBackendFunctionException.messageOf(response),
              DateTime.now().toUtc().microsecondsSinceEpoch,
              key,
            ],
          );
        }
        await _refresh();
      }
    } catch (error) {
      stopped = true;
      DVObservability.log('Queued calls could not be sent: $error',
          level: DVLogLevel.warn);
    }
    if (stopped) {
      _scheduleRetry();
    } else {
      _nextRetry = null;
    }
  }

  static void _scheduleRetry() {
    if (_retry?.isActive ?? false) return;
    final Duration wait = _nextRetry ?? _firstRetry;
    final Duration doubled = wait * 2;
    _nextRetry = doubled > _maxRetry ? _maxRetry : doubled;
    _retry = Timer(wait, () {
      _retry = null;
      _kick();
    });
  }
}
