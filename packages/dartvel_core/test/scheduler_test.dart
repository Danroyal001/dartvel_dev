// The scheduler that runs what the cron annotations declare.
//
// @DVBackendCron and @DVClientCron generated a list of entries and nothing
// ran one. A schedule that is parsed but never fired is documentation.
//
// The behaviours under test are the ones that matter when a process is not
// running continuously -- which is always true of a client, and true of a
// backend during a deploy.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart' show DVCronEntry, DVCronTarget;
import 'package:dartvel_core/src/scheduling/scheduler.dart';
import 'package:test/test.dart';

DateTime at(int y, int mo, int d, int h, int mi) => DateTime(y, mo, d, h, mi);

void main() {
  late DVScheduler scheduler;
  late List<String> ran;
  late DateTime now;

  setUp(() {
    ran = <String>[];
    now = at(2026, 4, 1, 0, 0);
    scheduler = DVScheduler(clock: () => now);
  });

  test('a due task runs', () async {
    scheduler.register('nightly', '30 2 * * *', () async => ran.add('nightly'));

    now = at(2026, 4, 1, 2, 30);
    await scheduler.tick();

    expect(ran, <String>['nightly']);
  });

  test('a task that is not due does not run', () async {
    scheduler.register('nightly', '30 2 * * *', () async => ran.add('nightly'));

    now = at(2026, 4, 1, 2, 29);
    await scheduler.tick();

    expect(ran, isEmpty);
  });

  test('it does not run twice in the same minute', () async {
    // A scheduler ticking every few seconds sees the same minute repeatedly.
    // Firing on each is how a nightly email goes out twelve times.
    scheduler.register('nightly', '30 2 * * *', () async => ran.add('nightly'));

    now = at(2026, 4, 1, 2, 30);
    await scheduler.tick();
    await scheduler.tick();
    await scheduler.tick();

    expect(ran, <String>['nightly']);
  });

  test('it runs again the next day', () async {
    scheduler.register('nightly', '30 2 * * *', () async => ran.add('nightly'));

    now = at(2026, 4, 1, 2, 30);
    await scheduler.tick();
    now = at(2026, 4, 2, 2, 30);
    await scheduler.tick();

    expect(ran, <String>['nightly', 'nightly']);
  });

  test('a missed occurrence runs once when the process comes back', () async {
    // The case a client makes unavoidable: the app was closed at 02:30 and
    // opens at 09:00. Running nothing loses the work; running once per missed
    // occurrence sends four days of digests at once.
    scheduler.register('nightly', '30 2 * * *', () async => ran.add('nightly'));
    await scheduler.tick();

    now = at(2026, 4, 5, 9, 0);
    await scheduler.tick();

    expect(ran, <String>['nightly'],
        reason: 'four missed days should not send four digests');
  });

  test('catch-up can be asked for where it is wanted', () async {
    // Some work does want every occurrence -- an hourly rollup that writes a
    // row per hour. Opt in rather than default, because the default should
    // not surprise anyone with a burst.
    scheduler.register(
      'rollup',
      '0 * * * *',
      () async => ran.add('rollup'),
      catchUp: true,
    );
    await scheduler.tick();

    now = at(2026, 4, 1, 4, 0);
    await scheduler.tick();

    expect(ran.length, 4, reason: 'the four hours that were missed');
  });

  test('catch-up is bounded, so a long absence is not a stampede', () async {
    scheduler.register(
      'rollup',
      '* * * * *',
      () async => ran.add('rollup'),
      catchUp: true,
      maxCatchUp: 10,
    );
    await scheduler.tick();

    now = at(2026, 4, 3, 0, 0);
    await scheduler.tick();

    expect(ran.length, 10);
  });

  test('a task that throws does not stop the others', () async {
    // One bad job must not silence every schedule in the process.
    scheduler
      ..register('bad', '* * * * *', () async => throw StateError('boom'))
      ..register('good', '* * * * *', () async => ran.add('good'));

    now = at(2026, 4, 1, 0, 1);
    await scheduler.tick();

    expect(ran, <String>['good']);
    expect(scheduler.failures, hasLength(1));
    expect(scheduler.failures.single.name, 'bad');
  });

  test('a task that throws still runs next time', () async {
    // A failure must not disable the schedule; the next occurrence is a fresh
    // attempt.
    int attempts = 0;
    scheduler.register('flaky', '* * * * *', () async {
      attempts += 1;
      if (attempts == 1) throw StateError('boom');
      ran.add('flaky');
    });

    now = at(2026, 4, 1, 0, 1);
    await scheduler.tick();
    now = at(2026, 4, 1, 0, 2);
    await scheduler.tick();

    expect(ran, <String>['flaky']);
  });

  test('an overrunning task does not overlap itself', () async {
    // A five-minute job on a one-minute schedule. Without this the process
    // accumulates copies until it falls over.
    int running = 0;
    int maxConcurrent = 0;
    scheduler.register('slow', '* * * * *', () async {
      running += 1;
      maxConcurrent = running > maxConcurrent ? running : maxConcurrent;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      running -= 1;
    });

    now = at(2026, 4, 1, 0, 1);
    final Future<void> first = scheduler.tick();
    now = at(2026, 4, 1, 0, 2);
    final Future<void> second = scheduler.tick();
    await Future.wait(<Future<void>>[first, second]);

    expect(maxConcurrent, 1);
  });

  test('an invalid expression is refused at registration', () async {
    // Not at the first tick, hours later, in a log nobody reads.
    expect(
      () => scheduler.register('bad', 'not a cron', () async {}),
      throwsFormatException,
    );
  });

  test('a duplicate name is refused', () async {
    // Two tasks under one name means one of them silently never runs.
    scheduler.register('nightly', '@daily', () async {});
    expect(
      () => scheduler.register('nightly', '@hourly', () async {}),
      throwsArgumentError,
    );
  });

  test('the next run is reportable', () {
    scheduler.register('nightly', '30 2 * * *', () async {});
    expect(scheduler.nextRunOf('nightly'), at(2026, 4, 1, 2, 30));
  });

  test('entries can be built from the generated list', () {
    // The generated metadata is the point of the whole thing: a schedule
    // declared with @DVClientCron has to reach the scheduler without the
    // application copying the expression out by hand.
    final DVScheduler built = DVScheduler(clock: () => now)
      ..registerAll(
        const <DVCronEntry>[
          DVCronEntry(
            name: 'sync',
            cron: '*/5 * * * *',
            target: DVCronTarget.client,
            importUri: 'package:app/jobs.dart',
            filePath: 'lib/jobs.dart',
          ),
        ],
        handlers: <String, Future<void> Function()>{
          'sync': () async => ran.add('sync'),
        },
      );

    expect(built.names, <String>['sync']);
  });

  test('an entry with no handler is refused rather than skipped', () async {
    // Silently skipping is how a job appears scheduled and never runs.
    expect(
      () => DVScheduler(clock: () => now).registerAll(
        const <DVCronEntry>[
          DVCronEntry(
            name: 'sync',
            cron: '@daily',
            target: DVCronTarget.client,
            importUri: 'package:app/jobs.dart',
            filePath: 'lib/jobs.dart',
          ),
        ],
        handlers: const <String, Future<void> Function()>{},
      ),
      throwsArgumentError,
    );
  });

  group('what a schedule says about catch-up outranks the blanket setting', () {
    // The blanket argument is the application deciding for the schedules that
    // said nothing. A schedule that wrote it down has already decided about
    // itself, and the two disagree in both directions: a nightly digest must
    // not fire four times the morning a server comes back, and a rollup that
    // writes a row per period must not leave holes.
    DVCronEntry entry(String name, {bool? catchUp}) => DVCronEntry(
          name: name,
          cron: '30 2 * * *',
          target: DVCronTarget.backend,
          importUri: 'package:app/jobs.dart',
          filePath: 'lib/jobs.dart',
          catchUp: catchUp,
        );

    Future<List<String>> runFrom(
      DVCronEntry declared, {
      required bool blanket,
    }) async {
      final List<String> fired = <String>[];
      final DVScheduler built = DVScheduler(clock: () => now)
        ..registerAll(
          <DVCronEntry>[declared],
          handlers: <String, Future<void> Function()>{
            declared.name: () async => fired.add(declared.name),
          },
          catchUp: blanket,
        );

      // By the third night three occurrences have come round: the scheduler
      // was built at midnight on the first, and 02:30 has passed on the
      // first, the second and the third.
      now = at(2026, 4, 3, 2, 30);
      await built.tick();
      return fired;
    }

    test('a schedule that refused it does not catch up under a blanket yes',
        () async {
      final List<String> fired =
          await runFrom(entry('digest', catchUp: false), blanket: true);

      expect(fired, <String>['digest']);
    });

    test('a schedule that asked for it catches up under a blanket no',
        () async {
      final List<String> fired =
          await runFrom(entry('rollup', catchUp: true), blanket: false);

      expect(fired, <String>['rollup', 'rollup', 'rollup']);
    });

    test('a schedule that said nothing follows the blanket setting', () async {
      expect(
        await runFrom(entry('sync'), blanket: true),
        <String>['sync', 'sync', 'sync'],
      );
      now = at(2026, 4, 1, 0, 0);
      expect(await runFrom(entry('sync'), blanket: false), <String>['sync']);
    });
  });

  group('a task registered after the scheduler started', () {
    test('counts from when it was registered, not from the start', () async {
      // A schedule changed in Studio at 10:00 to "every day at 09:00" must
      // not run at once for the 09:00 that passed before it existed.
      DateTime now = DateTime(2026, 12, 28, 8, 0);
      final DVScheduler scheduler = DVScheduler(clock: () => now);
      final List<String> ran = <String>[];
      now = DateTime(2026, 12, 28, 10, 0);
      scheduler.register('daily', '0 9 * * *', () async => ran.add('daily'),
          after: now);
      await scheduler.tick();
      expect(ran, isEmpty);
      now = DateTime(2026, 12, 29, 9, 0, 5);
      await scheduler.tick();
      expect(ran, <String>['daily']);
    });
  });

  group('tickEvery', () {
    test('runs what is due on every tick, after the step before it', () async {
      DateTime now = DateTime(2026, 12, 28, 8, 59, 59);
      final DVScheduler scheduler = DVScheduler(clock: () => now);
      final List<String> ran = <String>[];
      final Timer timer = scheduler.tickEvery(
        const Duration(milliseconds: 10),
        before: () async {
          ran.add('before');
          if (!scheduler.names.contains('hourly')) {
            scheduler.register('hourly', '0 * * * *', () async => ran.add('hourly'));
          }
        },
      );
      addTearDown(timer.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      now = DateTime(2026, 12, 28, 9, 0, 1);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      timer.cancel();
      expect(ran.first, 'before');
      expect(ran.where((String r) => r == 'hourly'), hasLength(1));
    });
  });
}
