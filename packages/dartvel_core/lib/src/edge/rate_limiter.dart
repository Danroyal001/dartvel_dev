/// The general rate limiter: how many times something may happen in a window,
/// counted by a key the application chooses.
///
/// ```dart
/// final DVRateAttempt<void> sent = await DV.RateLimiter.attempt<void>(
///   'invite:${user.id}',
///   DVRateLimit.perHour(10),
///   () => sendInvite(email),
/// );
/// if (!sent.allowed) throw DVRefusal('Try again in ${sent.retryAfter!.inMinutes} minutes.', status: 429);
/// ```
///
/// What the sign-in endpoints use to slow guessing is [DVVelocityLimiter],
/// which counts failures; this counts anything, and names its limits so a
/// route, a job and a form can share one.
///
/// The count is a sliding window over the times of the hits, kept by a
/// [DVVelocityStore]: in this process's memory by default, and in the
/// application's database ([DVDatabaseVelocityStore]) where there is one, so
/// the limit holds across every process that serves the application.
library dartvel_core.edge.rate_limiter;

import 'dart:async';

import '../cache/adapters.dart' show DVCountingCacheAdapter;
import '../database/adapter.dart' show DVDatabaseAdapter;
import '../database/framework_tables.dart';
import '../observability/logging.dart' show DVLogLevel;
import '../observability/observability.dart' show DVObservability;
import 'credentials.dart';

/// How many hits a key may have within [decay].
class DVRateLimit {
  const DVRateLimit(this.maxAttempts, this.decay)
      : assert(maxAttempts > 0, 'a limit of nothing refuses everyone');

  /// [maxAttempts] per minute.
  factory DVRateLimit.perMinute(int maxAttempts) =>
      DVRateLimit(maxAttempts, const Duration(minutes: 1));

  /// [maxAttempts] per hour.
  factory DVRateLimit.perHour(int maxAttempts) =>
      DVRateLimit(maxAttempts, const Duration(hours: 1));

  /// [maxAttempts] per day.
  factory DVRateLimit.perDay(int maxAttempts) =>
      DVRateLimit(maxAttempts, const Duration(days: 1));

  /// Reads `100/hour`, `5/minute`, `20/second` or `1000/day`: the spelling
  /// `@DVBackendFunction(rateLimit: ...)` is specified with. Throws
  /// [FormatException] for anything else.
  factory DVRateLimit.parse(String text) {
    final RegExpMatch? match = RegExp(r'^\s*([1-9][0-9]*)\s*/\s*(second|minute|hour|day)\s*$').firstMatch(text);
    if (match == null) {
      throw FormatException(
          'A rate limit is written like "100/hour": a whole number, a slash and second, minute, hour or day', text);
    }
    final int count = int.parse(match.group(1)!);
    return switch (match.group(2)!) {
      'second' => DVRateLimit(count, const Duration(seconds: 1)),
      'minute' => DVRateLimit(count, const Duration(minutes: 1)),
      'hour' => DVRateLimit(count, const Duration(hours: 1)),
      _ => DVRateLimit(count, const Duration(days: 1)),
    };
  }

  final int maxAttempts;
  final Duration decay;

  @override
  bool operator ==(Object other) =>
      other is DVRateLimit && other.maxAttempts == maxAttempts && other.decay == decay;

  @override
  int get hashCode => Object.hash(maxAttempts, decay);

  @override
  String toString() => 'DVRateLimit($maxAttempts per $decay)';
}

/// What [DVRateLimiter.attempt] did.
class DVRateAttempt<T> {
  const DVRateAttempt._allowed(this.value) : retryAfter = null;

  const DVRateAttempt._refused(Duration this.retryAfter) : value = null;

  /// Whether the callback ran.
  bool get allowed => retryAfter == null;

  /// What the callback returned, when it ran.
  final T? value;

  /// When to come back, for a refused attempt: the time until the oldest hit
  /// in the window leaves it.
  final Duration? retryAfter;

  @override
  String toString() => allowed ? 'DVRateAttempt(allowed)' : 'DVRateAttempt(retry in $retryAfter)';
}

/// Counts hits by key and says whether a key is over its limit.
class DVRateLimiter {
  /// Counts in [store] (this process's memory by default) as a sliding
  /// window, or, given [counter], in a cache every instance shares (Redis, say)
  /// as a fixed window: a counter per key per window, which a cache can add to
  /// atomically where it cannot keep a list of times. A fixed window lets a
  /// caller spend up to twice the limit across a window boundary; the price
  /// of a count every process agrees on without a database.
  ///
  /// A counter that does not answer allows the attempt and logs
  /// `DV-RATELIMIT-001`: refusing everything while the cache is down turns a
  /// cache outage into an outage.
  DVRateLimiter({
    DVVelocityStore? store,
    DVCountingCacheAdapter? counter,
    DateTime Function()? clock,
  })  : _store = store ?? DVMemoryVelocityStore(),
        _counter = counter,
        _clock = clock ?? DateTime.now;

  final DVCountingCacheAdapter? _counter;

  /// The limiter `DV.RateLimiter` hands out, which the generated server gives
  /// the application's database.
  static final DVRateLimiter shared = DVRateLimiter();

  DVVelocityStore _store;
  final DateTime Function() _clock;
  final Map<String, DVRateLimit> _named = <String, DVRateLimit>{};

  /// Where hits are kept from now on. Hits already counted stay where they
  /// were.
  void useStore(DVVelocityStore store) => _store = store;

  /// Names [limit], so a route, a job and a form can share one.
  void define(String name, DVRateLimit limit) => _named[name] = limit;

  /// The limit called [name]. Throws [StateError] naming it when none is.
  DVRateLimit named(String name) =>
      _named[name] ??
      (throw StateError('No rate limit is called "$name". Define it with '
          'DV.RateLimiter.define("$name", DVRateLimit.perMinute(60)).'));

  static final Map<String, Future<void>> _inFlight = <String, Future<void>>{};

  /// Runs [callback] if [key] has room under [limit], counting it, and says so;
  /// otherwise says when to come back and does not run it. A refused attempt
  /// is not counted, so somebody who keeps asking is let back in when the
  /// window slides rather than never.
  ///
  /// A callback that throws still counted: the attempt happened.
  ///
  /// Of any number of simultaneous attempts in this process on one key,
  /// exactly the limit gets through. Across processes the count is the shared
  /// store's, and an attempt that lands between another's check and its write
  /// may overshoot by the number of processes racing; a limit that must be
  /// exact belongs in a database transaction.
  Future<DVRateAttempt<T>> attempt<T>(
    String key,
    DVRateLimit limit,
    FutureOr<T> Function() callback,
  ) async {
    if (_counter case final DVCountingCacheAdapter counter) {
      _check(limit);
      final DateTime now = _clock();
      final ({String key, DateTime ends}) slot = _slot(key, limit, now);
      final int? count = await _count(counter, slot.key, limit, by: 1);
      if (count != null && count > limit.maxAttempts) {
        return DVRateAttempt<T>._refused(slot.ends.difference(now));
      }
      return DVRateAttempt<T>._allowed(await callback());
    }
    final Future<void> previous = _inFlight[key] ?? Future<void>.value();
    final Completer<void> mine = Completer<void>();
    _inFlight[key] = mine.future;
    try {
      await previous;
      final Duration wait = await availableIn(key, limit);
      if (wait > Duration.zero) return DVRateAttempt<T>._refused(wait);
      await hit(key, limit);
    } finally {
      mine.complete();
      if (identical(_inFlight[key], mine.future)) unawaited(_inFlight.remove(key));
    }
    return DVRateAttempt<T>._allowed(await callback());
  }

  /// Counts one hit on [key], and answers how many are in the window now.
  Future<int> hit(String key, DVRateLimit limit) async {
    _check(limit);
    final DateTime now = _clock();
    if (_counter case final DVCountingCacheAdapter counter) {
      return await _count(counter, _slot(key, limit, now).key, limit, by: 1) ?? 0;
    }
    await _store.record(key, now, keepFor: limit.decay);
    return attempts(key, limit);
  }

  /// How many hits [key] has in the window.
  Future<int> attempts(String key, DVRateLimit limit) async {
    if (_counter case final DVCountingCacheAdapter counter) {
      _check(limit);
      return await _count(counter, _slot(key, limit, _clock()).key, limit, by: 0) ?? 0;
    }
    return (await _store.since(key, _clock().subtract(limit.decay))).length;
  }

  /// Whether [key] is at its limit.
  Future<bool> tooManyAttempts(String key, DVRateLimit limit) async =>
      await attempts(key, limit) >= limit.maxAttempts;

  /// How many more hits [key] has room for.
  Future<int> remaining(String key, DVRateLimit limit) async {
    final int left = limit.maxAttempts - await attempts(key, limit);
    return left < 0 ? 0 : left;
  }

  /// How long until [key] has room again: zero while it does, otherwise the
  /// time until the hit that makes room leaves the window.
  Future<Duration> availableIn(String key, DVRateLimit limit) async {
    _check(limit);
    final DateTime now = _clock();
    if (_counter case final DVCountingCacheAdapter counter) {
      final ({String key, DateTime ends}) slot = _slot(key, limit, now);
      final int count = await _count(counter, slot.key, limit, by: 0) ?? 0;
      return count < limit.maxAttempts ? Duration.zero : slot.ends.difference(now);
    }
    final List<DateTime> hits = await _store.since(key, now.subtract(limit.decay));
    if (hits.length < limit.maxAttempts) return Duration.zero;
    final DateTime frees = hits[hits.length - limit.maxAttempts].add(limit.decay);
    final Duration wait = frees.difference(now);
    return wait < Duration.zero ? Duration.zero : wait;
  }

  /// The counter for [key] in the window [at] falls in, and when that window
  /// ends. The window is in the key, so the counter for a window that has
  /// passed is simply not the one read any more, and nothing depends on an
  /// expiry landing on time.
  static ({String key, DateTime ends}) _slot(String key, DVRateLimit limit, DateTime at) {
    final int span = limit.decay.inMilliseconds;
    final int slot = at.millisecondsSinceEpoch ~/ span;
    return (
      key: 'dv:ratelimit:$key:$slot',
      ends: DateTime.fromMillisecondsSinceEpoch((slot + 1) * span, isUtc: true),
    );
  }

  /// Adds [by] to the counter at [key], or null when the counter did not
  /// answer, which is logged and allows.
  static Future<int?> _count(
    DVCountingCacheAdapter counter,
    String key,
    DVRateLimit limit, {
    required int by,
  }) async {
    try {
      // Two windows, so a counter outlives the window it counts and still
      // cannot pile up.
      return await counter.increment(key, by: by, ttl: limit.decay * 2);
    } on Object catch (error) {
      DVObservability.log(
        'The shared rate limit store did not answer; the request was '
        'allowed.',
        level: DVLogLevel.error,
        code: 'DV-RATELIMIT-001',
        error: error,
      );
      return null;
    }
  }

  static void _check(DVRateLimit limit) {
    if (limit.decay <= Duration.zero) {
      throw ArgumentError.value(limit.decay, 'decay', 'a window has a length');
    }
  }

  /// Forgets every hit on [key].
  Future<void> clear(String key) => _store.clear(key);
}

/// Hits kept in the application's database, so a count is the same in every
/// process that serves the application.
class DVDatabaseVelocityStore implements DVVelocityStore {
  DVDatabaseVelocityStore(
    this.database, {
    this.table = 'dv_rate_hits',
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DVDatabaseAdapter database;
  final String table;
  final DateTime Function() _clock;

  Future<void>? _ready;

  Future<void> _ensure() => _ready ??= dvEnsureFrameworkTable(
        database,
        'CREATE TABLE IF NOT EXISTS $table ('
        'hit_key VARCHAR(255) NOT NULL, hit_at BIGINT NOT NULL, '
        'keep_until BIGINT NOT NULL)',
      );

  @override
  Future<void> record(String key, DateTime at, {required Duration keepFor}) async {
    await _ensure();
    final int ms = at.toUtc().millisecondsSinceEpoch;
    // This key's own expired hits, by the longest window anybody asked it
    // for: each hit says how long it must be kept.
    await database.execute(
      'DELETE FROM $table WHERE hit_key = ? AND keep_until <= ?',
      <Object?>[key, ms],
    );
    await database.execute(
      'INSERT INTO $table (hit_key, hit_at, keep_until) VALUES (?, ?, ?)',
      <Object?>[key, ms, ms + keepFor.inMilliseconds],
    );
  }

  @override
  Future<List<DateTime>> since(String key, DateTime from) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT hit_at FROM $table WHERE hit_key = ? AND hit_at > ? ORDER BY hit_at ASC',
      <Object?>[key, from.toUtc().millisecondsSinceEpoch],
    );
    return <DateTime>[
      for (final Map<String, Object?> row in rows)
        DateTime.fromMillisecondsSinceEpoch((row['hit_at']! as num).toInt(), isUtc: true),
    ];
  }

  @override
  Future<void> clear(String key) async {
    await _ensure();
    await database.execute('DELETE FROM $table WHERE hit_key = ?', <Object?>[key]);
  }

  /// Forgets every hit whose window has passed, in every key. Answers how many.
  Future<int> purge() async {
    await _ensure();
    return database.execute(
      'DELETE FROM $table WHERE keep_until <= ?',
      <Object?>[_clock().toUtc().millisecondsSinceEpoch],
    );
  }
}
