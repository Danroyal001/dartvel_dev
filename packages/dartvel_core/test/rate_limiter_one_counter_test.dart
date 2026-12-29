// One rate limiter, not two.
//
// `CommonMiddleware.rateLimit` kept its own sliding window in a map (and a
// fixed window in a counting cache), the API keys' rate plans built one of
// those per plan, and `DVRateLimiter` (DV.RateLimiter) kept a third, with a
// database store that holds across every process. A route limited by the
// middleware and a form limited by DV.RateLimiter could not share a budget,
// and only one of them could survive a restart.
//
// The middleware and the plans now count in a DVRateLimiter. What is held
// here: a limiter handed to the middleware is the one counting (so two
// routes, or two processes on the database store, share one budget); the
// shared-counter window moved into DVRateLimiter unchanged; and the memory
// store forgets callers that went quiet, which the middleware's own map used
// to do and the store did not.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Map<String, Object?> request({String peer = '198.51.100.7:4000'}) =>
    <String, Object?>{
      'peerAddress': peer,
      'method': 'GET',
      'path': '/orders',
      'headers': const <String, String>{},
      'url': 'https://shop.example.test/orders',
    };

Future<bool> allowed(Middleware limit, Map<String, Object?> req) async {
  final MiddlewareChain chain = MiddlewareChain()..use(limit);
  final MiddlewareContext context = await chain.execute(req);
  return !context.data.containsKey('rateLimitError');
}

class _Counter implements DVCacheAdapter, DVCountingCacheAdapter {
  final Map<String, Object?> values = <String, Object?>{};
  bool down = false;

  @override
  Future<int> increment(String key, {int by = 1, Duration? ttl}) async {
    if (down) throw StateError('connection refused');
    final int next = ((values[key] as int?) ?? 0) + by;
    values[key] = next;
    return next;
  }

  @override
  Future<Object?> read(String key) async => values[key];
  @override
  Future<void> write(String key, Object? value, Duration? ttl) async =>
      values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
  @override
  Future<void> clear() async => values.clear();
  @override
  Future<int> purgeExpired() async => 0;
}

void main() {
  test('the middleware counts in the DVRateLimiter it is handed', () async {
    final DVRateLimiter limiter = DVRateLimiter();
    // Two routes, or two processes on one database store.
    final Middleware first = CommonMiddleware.rateLimit(
      maxRequests: 2,
      limiter: limiter,
      name: 'orders',
    );
    final Middleware second = CommonMiddleware.rateLimit(
      maxRequests: 2,
      limiter: limiter,
      name: 'orders',
    );
    expect(await allowed(first, request()), isTrue);
    expect(await allowed(second, request()), isTrue);
    expect(await allowed(first, request()), isFalse);
    expect(await allowed(second, request()), isFalse);
    // A differently named limit is a different budget.
    final Middleware other = CommonMiddleware.rateLimit(
      maxRequests: 2,
      limiter: limiter,
      name: 'search',
    );
    expect(await allowed(other, request()), isTrue);
  });

  group('DVRateLimiter over a counting cache', () {
    test('counts a fixed window every process shares, and rolls', () async {
      final _Counter cache = _Counter();
      DateTime now = DateTime.utc(2026, 1, 1, 12, 0, 10);
      final DVRateLimiter a = DVRateLimiter(counter: cache, clock: () => now);
      final DVRateLimiter b = DVRateLimiter(counter: cache, clock: () => now);
      final DVRateLimit limit = DVRateLimit.perMinute(2);

      expect((await a.attempt<void>('caller', limit, () {})).allowed, isTrue);
      expect((await b.attempt<void>('caller', limit, () {})).allowed, isTrue);
      final DVRateAttempt<void> refused = await a.attempt<void>('caller', limit, () {});
      expect(refused.allowed, isFalse);
      // The window is the minute, so it opens at 12:01:00.
      expect(refused.retryAfter, const Duration(seconds: 50));

      now = DateTime.utc(2026, 1, 1, 12, 1, 0);
      expect((await b.attempt<void>('caller', limit, () {})).allowed, isTrue);
    });

    test('allows while the cache is down rather than refusing everyone', () async {
      final _Counter cache = _Counter()..down = true;
      final DVRateLimiter limiter = DVRateLimiter(counter: cache);
      final DVRateLimit limit = DVRateLimit.perMinute(1);
      expect((await limiter.attempt<void>('caller', limit, () {})).allowed, isTrue);
      expect((await limiter.attempt<void>('caller', limit, () {})).allowed, isTrue);
    });
  });

  test('the memory store forgets a caller whose window has passed', () async {
    final DVMemoryVelocityStore store = DVMemoryVelocityStore();
    final DateTime start = DateTime.utc(2026, 1, 1, 12);
    for (int i = 0; i < 100; i++) {
      await store.record('caller-$i', start, keepFor: const Duration(minutes: 1));
    }
    // A longer window is not cut short by a shorter one's sweep.
    await store.record('slow', start, keepFor: const Duration(hours: 1));
    expect(store.trackedKeys, 101);

    await store.record(
      'late',
      start.add(const Duration(minutes: 5)),
      keepFor: const Duration(minutes: 1),
    );
    expect(store.trackedKeys, 2, reason: 'slow and late are still in their windows');
    expect(
      await store.since('slow', start.subtract(const Duration(seconds: 1))),
      hasLength(1),
    );
  });
}
