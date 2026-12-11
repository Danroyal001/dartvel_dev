// The general rate limiter: `attempt`, `hit`, `availableIn`, `remaining`,
// named limits, over a store that can be shared by every process.
//
// The silent failures worth a test:
//  * a limit that lets more through than it says -- from simultaneous calls,
//    or because the window never slides;
//  * a limit that never lets anybody back in, because a refused call keeps
//    extending the window;
//  * `availableIn` that says zero while the limit is still closed, or a time
//    past the one the oldest hit leaves the window;
//  * keys that share a count, or a named limit that is not the one asked for;
//  * a database-backed count that a second process does not see, or a table
//    every server will not accept.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:test/test.dart';

void main() {
  late DateTime now;
  late DVRateLimiter limiter;
  const DVRateLimit three = DVRateLimit(3, Duration(minutes: 1));

  setUp(() {
    now = DateTime.utc(2026, 12, 11, 12);
    limiter = DVRateLimiter(clock: () => now);
  });

  group('attempt', () {
    test('runs the callback up to the limit, then refuses without running it', () async {
      int ran = 0;
      final List<bool> allowed = <bool>[];
      for (int i = 0; i < 5; i++) {
        final DVRateAttempt<int> result = await limiter.attempt<int>('k', three, () async => ++ran);
        allowed.add(result.allowed);
      }
      expect(allowed, <bool>[true, true, true, false, false]);
      expect(ran, 3, reason: 'a refused attempt never runs the callback');
    });

    test('hands back the callback\'s value, and says when to come back when refused', () async {
      final DVRateAttempt<String> first = await limiter.attempt<String>('k', three, () => 'hello');
      expect(first.value, 'hello');
      expect(first.retryAfter, isNull);
      await limiter.attempt<String>('k', three, () => 'x');
      await limiter.attempt<String>('k', three, () => 'x');
      now = now.add(const Duration(seconds: 20));
      final DVRateAttempt<String> refused = await limiter.attempt<String>('k', three, () => 'x');
      expect(refused.allowed, isFalse);
      expect(refused.value, isNull);
      expect(refused.retryAfter, const Duration(seconds: 40));
    });

    test('a callback that returns null is still an allowed attempt', () async {
      final DVRateAttempt<Object?> result = await limiter.attempt<Object?>('k', three, () => null);
      expect(result.allowed, isTrue);
    });

    test('a callback that throws still counts, and the error reaches the caller', () async {
      await expectLater(limiter.attempt<int>('k', three, () => throw StateError('boom')), throwsStateError);
      expect(await limiter.attempts('k', three), 1);
    });

    test('of many simultaneous attempts, exactly the limit gets through', () async {
      final List<DVRateAttempt<int>> results = await Future.wait(<Future<DVRateAttempt<int>>>[
        for (int i = 0; i < 30; i++) limiter.attempt<int>('k', three, () => i),
      ]);
      expect(results.where((DVRateAttempt<int> r) => r.allowed), hasLength(3));
    });
  });

  group('the window', () {
    test('slides: a hit leaves it when its time is up, and not before', () async {
      for (int i = 0; i < 3; i++) {
        await limiter.hit('k', three);
        now = now.add(const Duration(seconds: 10));
      }
      expect(await limiter.tooManyAttempts('k', three), isTrue);
      now = now.add(const Duration(seconds: 29));
      expect(await limiter.tooManyAttempts('k', three), isTrue, reason: '59 seconds after the first hit');
      now = now.add(const Duration(seconds: 2));
      expect(await limiter.tooManyAttempts('k', three), isFalse, reason: 'the first hit has left');
      expect(await limiter.attempts('k', three), 2);
    });

    test('a hit leaves the window at exactly its time, not a moment later', () async {
      for (int i = 0; i < 3; i++) {
        await limiter.hit('k', three);
        now = now.add(const Duration(seconds: 10));
      }
      now = DateTime.utc(2026, 12, 11, 12, 1);
      expect(await limiter.attempts('k', three), 2, reason: 'the hit at 12:00:00 left at 12:01:00 exactly');
    });

    test('with more hits than the limit, availableIn waits for the hit that makes room, not the oldest', () async {
      for (int i = 0; i < 5; i++) {
        await limiter.hit('k', three);
        now = now.add(const Duration(seconds: 10));
      }
      // Hits at :00 :10 :20 :30 :40, now :50. Room appears when only two are
      // left, which is when the one at :20 leaves, at 1:20.
      expect(await limiter.availableIn('k', three), const Duration(seconds: 30));
    });

    test('a refused attempt does not extend the window, so somebody who keeps trying gets back in', () async {
      for (int i = 0; i < 3; i++) {
        await limiter.hit('k', three);
      }
      for (int i = 0; i < 60; i++) {
        expect((await limiter.attempt<int>('k', three, () => 1)).allowed, isFalse);
        now = now.add(const Duration(seconds: 1));
      }
      expect((await limiter.attempt<int>('k', three, () => 1)).allowed, isTrue,
          reason: 'sixty seconds after the three hits, however often they asked in between');
    });

    test('availableIn counts down to the moment the oldest hit leaves, and is zero while there is room', () async {
      expect(await limiter.availableIn('k', three), Duration.zero);
      await limiter.hit('k', three);
      await limiter.hit('k', three);
      expect(await limiter.availableIn('k', three), Duration.zero, reason: 'two of three used');
      now = now.add(const Duration(seconds: 15));
      await limiter.hit('k', three);
      expect(await limiter.availableIn('k', three), const Duration(seconds: 45));
      now = now.add(const Duration(seconds: 30));
      expect(await limiter.availableIn('k', three), const Duration(seconds: 15));
      now = now.add(const Duration(seconds: 15));
      expect(await limiter.availableIn('k', three), Duration.zero);
    });

    test('remaining is what is left, never negative', () async {
      expect(await limiter.remaining('k', three), 3);
      await limiter.hit('k', three);
      expect(await limiter.remaining('k', three), 2);
      for (int i = 0; i < 5; i++) {
        await limiter.hit('k', three);
      }
      expect(await limiter.remaining('k', three), 0);
    });

    test('clear forgets a key and only that key', () async {
      await limiter.hit('a', three);
      await limiter.hit('b', three);
      await limiter.clear('a');
      expect(await limiter.attempts('a', three), 0);
      expect(await limiter.attempts('b', three), 1);
    });
  });

  group('keys and limits', () {
    test('keys do not share a count', () async {
      for (int i = 0; i < 3; i++) {
        await limiter.hit('login:1.2.3.4', three);
      }
      expect(await limiter.tooManyAttempts('login:1.2.3.4', three), isTrue);
      expect(await limiter.tooManyAttempts('login:5.6.7.8', three), isFalse);
    });

    test('a named limit is the one that was defined, and an undefined name is an error naming it', () async {
      limiter.define('api', const DVRateLimit(60, Duration(minutes: 1)));
      limiter.define('login', DVRateLimit.perMinute(5));
      expect(limiter.named('api').maxAttempts, 60);
      expect(limiter.named('login'), const DVRateLimit(5, Duration(minutes: 1)));
      expect(() => limiter.named('missing'),
          throwsA(isA<StateError>().having((StateError e) => e.message, 'message', contains('missing'))));
    });

    test('shorthands read as they say', () {
      expect(DVRateLimit.perMinute(10).decay, const Duration(minutes: 1));
      expect(DVRateLimit.perHour(10).decay, const Duration(hours: 1));
      expect(DVRateLimit.perDay(10).decay, const Duration(days: 1));
      expect(DVRateLimit.parse('100/hour'), DVRateLimit.perHour(100));
      expect(DVRateLimit.parse('5/minute'), DVRateLimit.perMinute(5));
      expect(DVRateLimit.parse('20/second'), const DVRateLimit(20, Duration(seconds: 1)));
    });

    test('a limit of nothing, or a spelling that is not one, is refused', () async {
      // A const constructor can only assert; a limit of nothing is refused in
      // every checked run, and in a release build it blocks rather than allows.
      expect(() => DVRateLimit(0, const Duration(minutes: 1)), throwsA(isA<AssertionError>()));
      await expectLater(limiter.hit('k', const DVRateLimit(3, Duration.zero)), throwsArgumentError);
      for (final String bad in <String>['', '100', '100/fortnight', 'many/hour', '-5/hour', '5/']) {
        expect(() => DVRateLimit.parse(bad), throwsFormatException, reason: bad);
      }
    });
  });

  group('over a database, shared by processes', () {
    test('a second limiter over the same database sees the first one\'s hits', () async {
      final MemoryDVDatabaseAdapter database = MemoryDVDatabaseAdapter();
      final DVRateLimiter first =
          DVRateLimiter(store: DVDatabaseVelocityStore(database, clock: () => now), clock: () => now);
      final DVRateLimiter second =
          DVRateLimiter(store: DVDatabaseVelocityStore(database, clock: () => now), clock: () => now);
      for (int i = 0; i < 3; i++) {
        await first.hit('k', three);
      }
      expect(await second.tooManyAttempts('k', three), isTrue);
      expect(await second.availableIn('k', three), const Duration(minutes: 1));
      await second.clear('k');
      expect(await first.tooManyAttempts('k', three), isFalse);
    });

    test('hits that have left the window are swept, and the rest are kept', () async {
      final SqliteDVDatabaseAdapter database = SqliteDVDatabaseAdapter.memory();
      addTearDown(database.close);
      final DVDatabaseVelocityStore store = DVDatabaseVelocityStore(database, clock: () => now);
      final DVRateLimiter db = DVRateLimiter(store: store, clock: () => now);
      await db.hit('short', const DVRateLimit(3, Duration(seconds: 30)));
      await db.hit('long', const DVRateLimit(3, Duration(hours: 1)));
      now = now.add(const Duration(minutes: 5));
      expect(await store.purge(), 1);
      expect(await db.attempts('long', const DVRateLimit(3, Duration(hours: 1))), 1);
    });
  });

  test('the shared limiter is the one DV.RateLimiter hands out, and its store can be replaced', () async {
    expect(DVRateLimiter.shared, same(DVRateLimiter.shared));
    final DVMemoryVelocityStore replacement = DVMemoryVelocityStore();
    DVRateLimiter.shared.useStore(replacement);
    addTearDown(() => DVRateLimiter.shared.useStore(DVMemoryVelocityStore()));
    await DVRateLimiter.shared.hit('shared-key', three);
    expect((await replacement.since('shared-key', DateTime.now().subtract(const Duration(minutes: 1)))).length, 1);
  });
}
