// What a queue does about time and repeats: delayed jobs, a backoff schedule
// between attempts, a deadline for retrying, a key that makes dispatching
// idempotent, and a queue that can be paused. In-memory and database queues
// carry them; an adapter that does not says so instead of ignoring them.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

class Send {
  const Send(this.id);
  final String id;
}

final DVJobPayloadCodec<Send> sendCodec = DVJobPayloadCodec<Send>(
  name: 'send',
  encode: (Send job) => <String, Object?>{'id': job.id},
  decode: (Map<String, Object?> json) => Send(json['id']! as String),
);

/// A clock a test moves by hand.
class Clock {
  DateTime now = DateTime.utc(2026, 12, 11, 12);
  DateTime call() => now;
  void advance(Duration by) => now = now.add(by);
}

void main() {
  setUp(() {
    const DVJobPayloadCodecs().clear();
    const DVJobPayloadCodecs().register(sendCodec);
  });
  tearDown(() {
    const DVJobPayloadCodecs().clear();
    const DVTestHarness().unconfigureQueues();
  });

  void contract(String name, DVScheduledQueueAdapter Function(Clock clock) create) {
    group('$name (scheduling)', () {
      late Clock clock;
      late DVScheduledQueueAdapter queue;
      setUp(() {
        clock = Clock();
        queue = create(clock);
      });

      group('delayed jobs', () {
        test('are not handed out before their time, and are after it', () async {
          final DVJobEnvelope<Send> job =
              await queue.enqueueScheduled('mail', const Send('a'), delay: const Duration(minutes: 5));
          expect(job.availableAt, clock.now.add(const Duration(minutes: 5)));

          expect(await queue.reserve('mail'), isNull);
          clock.advance(const Duration(minutes: 4, seconds: 59));
          expect(await queue.reserve('mail'), isNull);
          clock.advance(const Duration(seconds: 1));
          final DVJobEnvelope<DVJobPayload>? due = await queue.reserve('mail');
          expect(due?.id, job.id);
        });

        test('do not hold back a job that is ready, whatever order they came in', () async {
          await queue.enqueueScheduled('mail', const Send('later'), delay: const Duration(hours: 1));
          final DVJobEnvelope<Send> ready = await queue.enqueueScheduled('mail', const Send('now'));
          expect((await queue.reserve('mail'))?.id, ready.id);
        });

        test('runAt is an instant, and a past one is ready now', () async {
          final DateTime at = clock.now.add(const Duration(hours: 2));
          final DVJobEnvelope<Send> job = await queue.enqueueScheduled('mail', const Send('a'), runAt: at);
          expect(job.availableAt, at);
          final DVJobEnvelope<Send> past =
              await queue.enqueueScheduled('mail', const Send('b'), runAt: clock.now.subtract(const Duration(days: 1)));
          expect((await queue.reserve('mail'))?.id, past.id);
        });

        test('a delay and a runAt together are refused, and a negative delay too', () async {
          await expectLater(
            queue.enqueueScheduled('mail', const Send('a'), delay: const Duration(seconds: 1), runAt: clock.now),
            throwsArgumentError,
          );
          await expectLater(
            queue.enqueueScheduled('mail', const Send('a'), delay: const Duration(seconds: -1)),
            throwsArgumentError,
          );
        });

        test('wait in pending, and the list says when each is due', () async {
          await queue.enqueueScheduled('mail', const Send('a'), delay: const Duration(minutes: 1));
          final List<DVJobEnvelope<DVJobPayload>> waiting = await queue.pending('mail');
          expect(waiting, hasLength(1));
          expect(waiting.single.availableAt, clock.now.add(const Duration(minutes: 1)));
        });
      });

      group('the backoff between attempts', () {
        Future<DVJobEnvelope<DVJobPayload>> failOnce(String queueName) async {
          final DVJobEnvelope<DVJobPayload> job = (await queue.reserve(queueName))!;
          await queue.fail(job.id, 'boom', StackTrace.current);
          return job;
        }

        test('doubles with each failure, from the job\'s own backoff', () async {
          await queue.enqueueScheduled('mail', const Send('a'),
              maxAttempts: 6, backoff: const Duration(seconds: 10));
          await failOnce('mail');
          expect(await queue.reserve('mail'), isNull, reason: 'a retry waits');
          clock.advance(const Duration(seconds: 10));

          await failOnce('mail');
          clock.advance(const Duration(seconds: 19));
          expect(await queue.reserve('mail'), isNull, reason: 'the second wait is 20 s, not 10');
          clock.advance(const Duration(seconds: 1));

          await failOnce('mail');
          clock.advance(const Duration(seconds: 39));
          expect(await queue.reserve('mail'), isNull, reason: 'the third is 40 s');
          clock.advance(const Duration(seconds: 1));
          expect(await queue.reserve('mail'), isNotNull);
        });

        test('is capped at an hour', () async {
          await queue.enqueueScheduled('mail', const Send('a'),
              maxAttempts: 20, backoff: const Duration(minutes: 30));
          for (int attempt = 0; attempt < 6; attempt++) {
            await failOnce('mail');
            clock.advance(const Duration(hours: 1));
          }
          await failOnce('mail');
          clock.advance(const Duration(minutes: 59));
          expect(await queue.reserve('mail'), isNull);
          clock.advance(const Duration(minutes: 1));
          expect(await queue.reserve('mail'), isNotNull);
        });

        test('a zero backoff retries at once', () async {
          await queue.enqueueScheduled('mail', const Send('a'), backoff: Duration.zero);
          await failOnce('mail');
          expect(await queue.reserve('mail'), isNotNull);
        });

        test('the last attempt is dead-lettered with its error, not delayed', () async {
          await queue.enqueueScheduled('mail', const Send('a'), maxAttempts: 2, backoff: const Duration(seconds: 1));
          await failOnce('mail');
          clock.advance(const Duration(seconds: 1));
          await failOnce('mail');
          expect(await queue.pending('mail'), isEmpty);
          final List<DVJobEnvelope<DVJobPayload>> dead = await queue.deadLetters('mail');
          expect(dead.single.attempts, 2);
          expect(dead.single.lastError, 'boom');
        });
      });

      group('retry until', () {
        test('a failure after the deadline is dead-lettered with attempts to spare', () async {
          await queue.enqueueScheduled(
            'mail',
            const Send('a'),
            maxAttempts: 10,
            backoff: Duration.zero,
            retryUntil: clock.now.add(const Duration(minutes: 10)),
          );
          final DVJobEnvelope<DVJobPayload> first = (await queue.reserve('mail'))!;
          expect(first.retryUntil, clock.now.add(const Duration(minutes: 10)));
          await queue.fail(first.id, 'early', StackTrace.current);
          expect(await queue.deadLetters('mail'), isEmpty, reason: 'still inside the window');

          clock.advance(const Duration(minutes: 11));
          final DVJobEnvelope<DVJobPayload> second = (await queue.reserve('mail'))!;
          await queue.fail(second.id, 'late', StackTrace.current);
          expect(await queue.pending('mail'), isEmpty);
          expect((await queue.deadLetters('mail')).single.lastError, 'late');
        });

        test('a retry that would wait past the deadline is not waited for', () async {
          await queue.enqueueScheduled(
            'mail',
            const Send('a'),
            maxAttempts: 10,
            backoff: const Duration(minutes: 30),
            retryUntil: clock.now.add(const Duration(minutes: 10)),
          );
          final DVJobEnvelope<DVJobPayload> job = (await queue.reserve('mail'))!;
          await queue.fail(job.id, 'x', StackTrace.current);
          expect(await queue.deadLetters('mail'), hasLength(1), reason: 'the next try would start after the deadline');
        });
      });

      group('a unique key', () {
        test('makes a second dispatch the same job, while the first is waiting or running', () async {
          final DVJobEnvelope<Send> first = await queue.enqueueScheduled('mail', const Send('a'), uniqueKey: 'welcome:42');
          final DVJobEnvelope<Send> again = await queue.enqueueScheduled('mail', const Send('b'), uniqueKey: 'welcome:42');
          expect(again.id, first.id);
          expect(await queue.pending('mail'), hasLength(1));

          final DVJobEnvelope<DVJobPayload> running = (await queue.reserve('mail'))!;
          final DVJobEnvelope<Send> whileRunning = await queue.enqueueScheduled('mail', const Send('c'), uniqueKey: 'welcome:42');
          expect(whileRunning.id, running.id);
          expect(await queue.pending('mail'), isEmpty);
        });

        test('is free again once the job completed', () async {
          final DVJobEnvelope<Send> first = await queue.enqueueScheduled('mail', const Send('a'), uniqueKey: 'k');
          await queue.complete((await queue.reserve('mail'))!.id);
          final DVJobEnvelope<Send> next = await queue.enqueueScheduled('mail', const Send('a'), uniqueKey: 'k');
          expect(next.id, isNot(first.id));
          expect(await queue.pending('mail'), hasLength(1));
        });

        test('is free again once the job was dead-lettered', () async {
          await queue.enqueueScheduled('mail', const Send('a'), uniqueKey: 'k', maxAttempts: 1);
          final DVJobEnvelope<DVJobPayload> job = (await queue.reserve('mail'))!;
          await queue.fail(job.id, 'x', StackTrace.current);
          final DVJobEnvelope<Send> next = await queue.enqueueScheduled('mail', const Send('a'), uniqueKey: 'k');
          expect(next.id, isNot(job.id));
        });

        test('belongs to its queue and its key, nothing wider', () async {
          final DVJobEnvelope<Send> a = await queue.enqueueScheduled('mail', const Send('a'), uniqueKey: 'k');
          final DVJobEnvelope<Send> otherQueue = await queue.enqueueScheduled('sms', const Send('a'), uniqueKey: 'k');
          final DVJobEnvelope<Send> otherKey = await queue.enqueueScheduled('mail', const Send('a'), uniqueKey: 'j');
          final DVJobEnvelope<Send> none = await queue.enqueueScheduled('mail', const Send('a'));
          expect(<String>{a.id, otherQueue.id, otherKey.id, none.id}, hasLength(4));
        });

        test('survives a retry of the same job', () async {
          await queue.enqueueScheduled('mail', const Send('a'), uniqueKey: 'k', maxAttempts: 3, backoff: Duration.zero);
          final DVJobEnvelope<DVJobPayload> job = (await queue.reserve('mail'))!;
          await queue.fail(job.id, 'x', StackTrace.current);
          final DVJobEnvelope<Send> again = await queue.enqueueScheduled('mail', const Send('a'), uniqueKey: 'k');
          expect(again.id, job.id, reason: 'it is still waiting for its retry');
        });
      });

      group('pausing a queue', () {
        test('holds back its jobs and lets them go when it resumes', () async {
          await queue.enqueueScheduled('mail', const Send('a'));
          await queue.pause('mail');
          expect(await queue.isPaused('mail'), isTrue);
          expect(await queue.reserve('mail'), isNull);
          expect(await queue.pending('mail'), hasLength(1), reason: 'nothing is lost');
          await queue.resume('mail');
          expect(await queue.isPaused('mail'), isFalse);
          expect(await queue.reserve('mail'), isNotNull);
        });

        test('takes new jobs while paused, and touches no other queue', () async {
          await queue.pause('mail');
          await queue.enqueueScheduled('mail', const Send('a'));
          await queue.enqueueScheduled('sms', const Send('b'));
          expect(await queue.reserve('mail'), isNull);
          expect(await queue.reserve('sms'), isNotNull);
          expect(await queue.isPaused('sms'), isFalse);
        });

        test('pausing twice, or resuming a queue never paused, is fine', () async {
          await queue.pause('mail');
          await queue.pause('mail');
          await queue.resume('mail');
          await queue.resume('mail');
          expect(await queue.isPaused('mail'), isFalse);
        });
      });
    });
  }

  contract('DVInMemoryQueueAdapter', (Clock clock) => DVInMemoryQueueAdapter(clock: clock.call));
  contract('DVDatabaseQueueAdapter', (Clock clock) => DVDatabaseQueueAdapter(SqliteDVDatabaseAdapter.memory(), clock: clock.call));

  group('the database queue keeps all of it across processes', () {
    test('a paused queue stays paused and a delayed job stays delayed for another adapter on the same database', () async {
      final Clock clock = Clock();
      final SqliteDVDatabaseAdapter database = SqliteDVDatabaseAdapter.memory();
      final DVDatabaseQueueAdapter first = DVDatabaseQueueAdapter(database, clock: clock.call);
      await first.pause('mail');
      await first.enqueueScheduled('mail', const Send('a'), delay: const Duration(minutes: 3), uniqueKey: 'k');

      final DVDatabaseQueueAdapter second = DVDatabaseQueueAdapter(database, clock: clock.call);
      expect(await second.isPaused('mail'), isTrue);
      await second.resume('mail');
      expect(await second.reserve('mail'), isNull, reason: 'not due yet');
      clock.advance(const Duration(minutes: 3));
      final DVJobEnvelope<DVJobPayload>? job = await second.reserve('mail');
      expect(job?.uniqueKey, 'k');
      expect(job?.availableAt, DateTime.utc(2026, 12, 11, 12, 3));
    });
  });

  group('DVQueues', () {
    late Clock clock;
    setUp(() {
      clock = Clock();
      const DVQueues().useAdapter(DVInMemoryQueueAdapter(clock: clock.call));
    });

    test('dispatch with a delay is worked once it is due, not before', () async {
      final List<String> ran = <String>[];
      const DVQueues().register<Send>((Send job) async => ran.add(job.id));
      await const DVQueues().dispatch(const Send('a'), delay: const Duration(minutes: 1));
      expect(await const DVQueues().work(), 0);
      clock.advance(const Duration(minutes: 1));
      expect(await const DVQueues().work(), 1);
      expect(ran, <String>['a']);
    });

    test('a failing job is retried after its backoff, then dead-lettered', () async {
      int attempts = 0;
      const DVQueues().register<Send>((Send job) async {
        attempts++;
        throw StateError('no');
      });
      await const DVQueues().dispatch(const Send('a'), maxAttempts: 3, backoff: const Duration(seconds: 30));
      await const DVQueues().work();
      expect(attempts, 1);
      await const DVQueues().work();
      expect(attempts, 1, reason: 'it waits 30 s');
      clock.advance(const Duration(seconds: 30));
      await const DVQueues().work();
      expect(attempts, 2);
      clock.advance(const Duration(seconds: 59));
      await const DVQueues().work();
      expect(attempts, 2, reason: 'then 60 s');
      clock.advance(const Duration(seconds: 1));
      await const DVQueues().work();
      expect(attempts, 3);
      expect(await const DVQueues().deadLetters(), hasLength(1));
    });

    test('a unique key makes dispatching idempotent', () async {
      const DVQueues().register<Send>((Send job) async {});
      final DVJobEnvelope<Send> first = await const DVQueues().dispatch(const Send('a'), uniqueKey: 'welcome:1');
      final DVJobEnvelope<Send> second = await const DVQueues().dispatch(const Send('a'), uniqueKey: 'welcome:1');
      expect(second.id, first.id);
      expect(await const DVQueues().work(maxJobs: 10), 1);
    });

    test('pause and resume hold a queue back and let it go', () async {
      final List<String> ran = <String>[];
      const DVQueues().register<Send>((Send job) async => ran.add(job.id));
      await const DVQueues().dispatch(const Send('a'));
      await const DVQueues().pause();
      expect(await const DVQueues().isPaused(), isTrue);
      expect(await const DVQueues().work(), 0);
      await const DVQueues().resume();
      expect(await const DVQueues().work(), 1);
      expect(ran, <String>['a']);
    });
  });

  group('an adapter without scheduling', () {
    test('refuses what it cannot keep instead of dropping it, and takes a plain job', () async {
      final _Plain adapter = _Plain();
      const DVQueues().useAdapter(adapter);
      await const DVQueues().dispatch(const Send('a'));
      expect(adapter.enqueued, 1);
      for (final Future<Object?> Function() attempt in <Future<Object?> Function()>[
        () => const DVQueues().dispatch(const Send('a'), delay: const Duration(seconds: 1)),
        () => const DVQueues().dispatch(const Send('a'), runAt: DateTime.utc(2030)),
        () => const DVQueues().dispatch(const Send('a'), retryUntil: DateTime.utc(2030)),
        () => const DVQueues().dispatch(const Send('a'), uniqueKey: 'k'),
        () => const DVQueues().pause(),
      ]) {
        await expectLater(attempt(), throwsA(isA<UnsupportedError>()));
      }
      expect(adapter.enqueued, 1, reason: 'nothing was queued by a refused dispatch');
    });
  });
}

class _Plain implements DVQueueAdapter {
  int enqueued = 0;

  @override
  Future<DVJobEnvelope<TPayload>> enqueue<TPayload>(
    String queue,
    TPayload payload, {
    int priority = 0,
    int maxAttempts = 3,
    Duration backoff = const Duration(seconds: 30),
    String? tenant,
  }) async {
    enqueued++;
    return DVJobEnvelope<TPayload>(
      id: 'p$enqueued',
      queue: queue,
      payloadType: TPayload,
      payload: payload,
      priority: priority,
      maxAttempts: maxAttempts,
      backoff: backoff,
      createdAt: DateTime.now(),
      attempts: 0,
      state: DVJobState.queued,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}
