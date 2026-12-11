// What a background backend function runs on: one stored call on the job queue,
// run by a worker, retried and dead-lettered like any other job.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  const DVQueues queues = DVQueues();

  setUp(() {
    DVBackgroundFunctions.reset();
    const DVJobPayloadCodecs().clear();
    const DVTestHarness().unconfigureQueues();
    queues.useAdapter(DVInMemoryQueueAdapter());
  });
  tearDown(() {
    DVBackgroundFunctions.reset();
    const DVTestHarness().unconfigureQueues();
  });

  test('a dispatched call is run by a worker with the arguments it was sent', () async {
    final List<Map<String, Object?>> seen = <Map<String, Object?>>[];
    DVBackgroundFunctions.register('report', (Map<String, Object?> arguments) async => seen.add(arguments));

    final DVJobEnvelope<DVBackgroundCall> job =
        await DVBackgroundFunctions.dispatch('report', <String, Object?>{'reportId': 'r1', 'pages': 3});
    expect(job.queue, 'default');
    expect(seen, isEmpty, reason: 'dispatching does not run it');

    expect(await queues.work(), 1);
    expect(seen, <Map<String, Object?>>[
      <String, Object?>{'reportId': 'r1', 'pages': 3},
    ]);
  });

  test('retries are attempts after the first, and the call is dead-lettered after them', () async {
    int attempts = 0;
    DVBackgroundFunctions.register('flaky', (Map<String, Object?> arguments) async {
      attempts++;
      throw StateError('no');
    });
    final DVJobEnvelope<DVBackgroundCall> job =
        await DVBackgroundFunctions.dispatch('flaky', const <String, Object?>{}, retries: 2, backoff: Duration.zero);
    expect(job.maxAttempts, 3);

    for (int pass = 0; pass < 6; pass++) {
      await queues.work();
    }
    expect(attempts, 3, reason: 'one attempt and two retries, not more');
    expect((await queues.deadLetters()).map((DVJobEnvelope<DVJobPayload> j) => j.id), <String>[job.id]);
  });

  test('a call that succeeds on a retry is not dead-lettered', () async {
    int attempts = 0;
    DVBackgroundFunctions.register('eventually', (Map<String, Object?> arguments) async {
      if (++attempts < 3) throw StateError('not yet');
    });
    await DVBackgroundFunctions.dispatch('eventually', const <String, Object?>{}, retries: 5, backoff: Duration.zero);
    for (int pass = 0; pass < 6; pass++) {
      await queues.work();
    }
    expect(attempts, 3);
    expect(await queues.deadLetters(), isEmpty);
    expect(await queues.pending(), isEmpty);
  });

  test('a run that takes longer than its timeout is a failed attempt', () async {
    DVBackgroundFunctions.register(
      'slow',
      (Map<String, Object?> arguments) => Completer<void>().future,
      timeout: const Duration(milliseconds: 50),
    );
    await DVBackgroundFunctions.dispatch('slow', const <String, Object?>{}, retries: 0);
    expect(await queues.work(), 0);
    final List<DVJobEnvelope<DVJobPayload>> dead = await queues.deadLetters();
    expect(dead, hasLength(1));
    expect(dead.single.lastError, contains('ran longer than'));
  });

  test('the queue and backoff the function declared are the job\'s', () async {
    DVBackgroundFunctions.register('mailer', (Map<String, Object?> arguments) async {});
    final DVJobEnvelope<DVBackgroundCall> job = await DVBackgroundFunctions.dispatch(
      'mailer',
      const <String, Object?>{},
      queue: 'mail',
      backoff: const Duration(minutes: 2),
    );
    expect(job.queue, 'mail');
    expect(job.backoff, const Duration(minutes: 2));
    expect(await queues.pending('mail'), hasLength(1));
    expect(await queues.pending(), isEmpty);
  });

  test('a function nobody registered cannot be dispatched, and a call whose function is gone fails loudly', () async {
    expect(
      () => DVBackgroundFunctions.dispatch('ghost', const <String, Object?>{}),
      throwsA(isA<StateError>().having((StateError e) => e.message, 'message', contains('ghost'))),
    );
    DVBackgroundFunctions.register('here', (Map<String, Object?> arguments) async {});
    await DVBackgroundFunctions.dispatch('here', const <String, Object?>{}, retries: 0);
    // The deploy that took the call had a function this worker does not.
    DVBackgroundFunctions.reset();
    DVBackgroundFunctions.register('other', (Map<String, Object?> arguments) async {});
    expect(await queues.work(), 0);
    expect((await queues.deadLetters()).single.lastError, contains('No background function "here"'));
  });

  test('arguments that are not JSON are refused before anything is queued', () async {
    DVBackgroundFunctions.register('fn', (Map<String, Object?> arguments) async {});
    await expectLater(
      DVBackgroundFunctions.dispatch('fn', <String, Object?>{'when': Object()}),
      throwsA(isA<DVBackgroundUnavailable>()),
    );
    expect(await queues.pending(), isEmpty);
  });

  group('durable', () {
    test('is refused while the queue lives in this process', () async {
      DVBackgroundFunctions.register('pay', (Map<String, Object?> arguments) async {});
      await expectLater(
        DVBackgroundFunctions.dispatch('pay', const <String, Object?>{}, durable: true),
        throwsA(isA<DVBackgroundUnavailable>().having((DVBackgroundUnavailable e) => e.reason, 'reason', contains('DATABASE_URL'))),
      );
      expect(await queues.pending(), isEmpty, reason: 'nothing was accepted');
    });

    test('is accepted on a queue that persists, and survives the process that took it', () async {
      final SqliteDVDatabaseAdapter database = SqliteDVDatabaseAdapter.memory();
      queues.useAdapter(DVDatabaseQueueAdapter(database));
      final List<Map<String, Object?>> seen = <Map<String, Object?>>[];
      DVBackgroundFunctions.register('pay', (Map<String, Object?> arguments) async => seen.add(arguments));
      await DVBackgroundFunctions.dispatch('pay', <String, Object?>{'orderId': 'o9'}, durable: true);

      // A new process: nothing in memory but the database and the code.
      DVBackgroundFunctions.reset();
      const DVJobPayloadCodecs().clear();
      const DVTestHarness().unconfigureQueues();
      queues.useAdapter(DVDatabaseQueueAdapter(database));
      DVBackgroundFunctions.register('pay', (Map<String, Object?> arguments) async => seen.add(arguments));
      expect(await queues.work(), 1);
      expect(seen, <Map<String, Object?>>[
        <String, Object?>{'orderId': 'o9'},
      ]);
    });
  });
}
