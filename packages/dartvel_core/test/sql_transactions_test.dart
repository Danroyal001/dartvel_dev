// Real SQL transactions: BEGIN, COMMIT, ROLLBACK, savepoints and a retry when
// the database picks a deadlock victim.
//
// NEW_SPEC.md (Reversible Transactions): "Database-local -- one transactional
// database uses its native begin/execute/commit, rollback on failure." Until
// now `DV.transaction` was a compensation saga only, so two writes to one
// database were not atomic: a failure after the first left it written.
//
// Runs on SQLite, and on PostgreSQL and MySQL when a server is reachable
// through DARTVEL_TEST_POSTGRES_PORT and DARTVEL_TEST_MYSQL_PORT.
import 'dart:async';
import 'dart:io' as io;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

class _Boom implements Exception {
  const _Boom();
}

class _Engine {
  _Engine(this.name, this.open, this.close, {this.canDeadlock = false});

  final String name;
  final DVDatabaseAdapter Function() open;
  final Future<void> Function(DVDatabaseAdapter) close;
  final bool canDeadlock;
}

Future<bool> _reachable(int port) async {
  try {
    final io.Socket socket = await io.Socket.connect(
      '127.0.0.1',
      port,
      timeout: const Duration(seconds: 1),
    );
    await socket.close();
    return true;
  } on io.SocketException {
    return false;
  }
}

Future<void> main() async {
  final int? postgresPort = int.tryParse(
    io.Platform.environment['DARTVEL_TEST_POSTGRES_PORT'] ?? '',
  );
  final int? mysqlPort = int.tryParse(
    io.Platform.environment['DARTVEL_TEST_MYSQL_PORT'] ?? '',
  );

  final List<_Engine> engines = <_Engine>[
    _Engine(
      'sqlite',
      SqliteDVDatabaseAdapter.memory,
      (DVDatabaseAdapter db) async => (db as SqliteDVDatabaseAdapter).close(),
    ),
    if (postgresPort != null && await _reachable(postgresPort))
      _Engine(
        'postgres',
        () => DVPostgresDatabaseAdapter(
          port: postgresPort,
          database: 'dartvel_test',
          user: 'dartvel',
          sslMode: DVSslMode.disable,
        ),
        (DVDatabaseAdapter db) => (db as DVPostgresDatabaseAdapter).close(),
        canDeadlock: true,
      ),
    if (mysqlPort != null && await _reachable(mysqlPort))
      _Engine(
        'mysql',
        () => DVMySqlDatabaseAdapter(
          port: mysqlPort,
          database: 'dartvel_test',
          user: 'dartvel',
          password: 'dartvel',
          sslMode: DVSslMode.disable,
        ),
        (DVDatabaseAdapter db) => (db as DVMySqlDatabaseAdapter).close(),
        canDeadlock: true,
      ),
  ];

  if (postgresPort == null || mysqlPort == null) {
    test(
      'live PostgreSQL and MySQL (skipped: DARTVEL_TEST_POSTGRES_PORT or '
      'DARTVEL_TEST_MYSQL_PORT is not set)',
      () {},
      skip: 'Set both to disposable servers to run the live groups.',
    );
  }

  for (final _Engine engine in engines) {
    group('transactions on ${engine.name}', () {
      late DVDatabaseAdapter db;
      late DVTransactional tx;
      const String table = 'tx_accounts';

      Future<List<String>> names() async => <String>[
        for (final Map<String, Object?> row in await db.query(
          'SELECT name FROM $table ORDER BY name',
        ))
          '${row['name']}',
      ];

      Future<void> add(DVDatabaseAdapter on, String name, [int balance = 0]) =>
          on.execute(
            'INSERT INTO $table (name, balance) VALUES (?, ?)',
            <Object?>[name, balance],
          );

      setUp(() async {
        db = engine.open();
        tx = db as DVTransactional;
        await db.execute('DROP TABLE IF EXISTS $table');
        await db.execute(
          'CREATE TABLE $table (name VARCHAR(64) PRIMARY KEY, balance BIGINT)',
        );
      });

      tearDown(() async {
        await db.execute('DROP TABLE IF EXISTS $table');
        await engine.close(db);
      });

      test('a committed transaction keeps every write, and returns the body', () async {
        final int answer = await tx.transaction<int>(() async {
          await add(db, 'ada');
          await add(db, 'bob');
          return 42;
        });
        expect(answer, 42);
        expect(await names(), <String>['ada', 'bob']);
      });

      test('a failing transaction leaves none of its writes, and rethrows', () async {
        await add(db, 'before');
        await expectLater(
          tx.transaction<void>(() async {
            await add(db, 'ada');
            await db.execute('UPDATE $table SET balance = 5 WHERE name = ?', <Object?>['before']);
            throw const _Boom();
          }),
          throwsA(isA<_Boom>()),
        );
        expect(await names(), <String>['before']);
        expect(
          (await db.query('SELECT balance FROM $table WHERE name = ?', <Object?>['before'])).single['balance'],
          anyOf(0, '0'),
        );
      });

      test('a statement that fails inside rolls the whole transaction back', () async {
        await expectLater(
          tx.transaction<void>(() async {
            await add(db, 'ada');
            await add(db, 'ada'); // primary key violation
          }),
          throwsA(anything),
        );
        expect(await names(), isEmpty);
        // The connection is usable afterwards, not stuck in an aborted state.
        await add(db, 'after');
        expect(await names(), <String>['after']);
      });

      test('a nested transaction is a savepoint: its failure keeps the outer work', () async {
        await tx.transaction<void>(() async {
          await add(db, 'outer');
          try {
            await tx.transaction<void>(() async {
              await add(db, 'inner');
              throw const _Boom();
            });
          } on _Boom {
            // handled: only the inner unit is undone
          }
          await add(db, 'later');
        });
        expect(await names(), <String>['later', 'outer']);
      });

      test('a nested transaction that succeeds is part of the outer, which can still roll back', () async {
        await expectLater(
          tx.transaction<void>(() async {
            await tx.transaction<void>(() => add(db, 'inner'));
            throw const _Boom();
          }),
          throwsA(isA<_Boom>()),
        );
        expect(await names(), isEmpty);
      });

      test('a statement from outside waits for the transaction instead of joining it', () async {
        final Completer<void> release = Completer<void>();
        final Completer<void> inserted = Completer<void>();
        final Future<void> open = tx.transaction<void>(() async {
          await add(db, 'pending');
          inserted.complete();
          await release.future;
          throw const _Boom();
        }).then<void>((_) {}, onError: (Object _) {});
        await inserted.future;

        bool answered = false;
        final Future<List<String>> outside = names().whenComplete(() => answered = true);
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(answered, isFalse, reason: 'it must not run inside the open transaction');
        release.complete();
        await open;
        expect(await outside, isEmpty, reason: 'it ran after the rollback, so never saw the row');
      });

      test('two transactions run one after the other on one connection', () async {
        final List<String> log = <String>[];
        await Future.wait<void>(<Future<void>>[
          tx.transaction<void>(() async {
            log.add('a start');
            await add(db, 'a');
            await Future<void>.delayed(const Duration(milliseconds: 50));
            log.add('a end');
          }),
          tx.transaction<void>(() async {
            log.add('b start');
            await add(db, 'b');
            log.add('b end');
          }),
        ]);
        expect(log, <String>['a start', 'a end', 'b start', 'b end']);
        expect(await names(), <String>['a', 'b']);
      });

      test('attempts reruns the body when the failure is retryable, and no more', () async {
        int runs = 0;
        final int result = await tx.transaction<int>(
          () async {
            runs++;
            await add(db, 'try$runs');
            if (runs < 3) throw const _Boom();
            return runs;
          },
          attempts: 3,
          retryIf: (Object error) => error is _Boom,
        );
        expect(result, 3);
        expect(await names(), <String>['try3'], reason: 'the failed attempts left nothing');

        runs = 0;
        await expectLater(
          tx.transaction<void>(
            () async {
              runs++;
              throw const _Boom();
            },
            attempts: 2,
            retryIf: (Object error) => error is _Boom,
          ),
          throwsA(isA<_Boom>()),
        );
        expect(runs, 2);

        runs = 0;
        await expectLater(
          tx.transaction<void>(() async {
            runs++;
            throw const _Boom();
          }, attempts: 5),
          throwsA(isA<_Boom>()),
        );
        expect(runs, 1, reason: 'an error that is not a deadlock is not retried');
      });

      test('DV.transaction makes the database writes atomic', () async {
        DVDatabase().configure(db);
        addTearDown(DVDatabase().unconfigure);
        await expectLater(
          DVTransactionRunner()<void>((DVContext context) async {
            await DVDatabase().execute(
              'INSERT INTO $table (name, balance) VALUES (?, ?)',
              <Object?>['ada', 1],
            );
            await DVDatabase().execute(
              'INSERT INTO $table (name, balance) VALUES (?, ?)',
              <Object?>['bob', 2],
            );
            throw const _Boom();
          }),
          throwsA(isA<_Boom>()),
        );
        expect(await names(), isEmpty);

        await DVTransactionRunner()<void>((DVContext context) async {
          await DVDatabase().execute(
            'INSERT INTO $table (name, balance) VALUES (?, ?)',
            <Object?>['ada', 1],
          );
        });
        expect(await names(), <String>['ada']);
      });

      test('DV.transaction runs afterCommit once committed and compensations on failure', () async {
        DVDatabase().configure(db);
        addTearDown(DVDatabase().unconfigure);
        final List<String> events = <String>[];
        await DVTransactionRunner()<void>((DVContext context) async {
          await add(db, 'ada');
          context.afterCommit(() async => events.add('after: ${(await names()).join(',')}'));
        });
        expect(events, <String>['after: ada'], reason: 'the commit has happened by then');

        events.clear();
        await expectLater(
          DVTransactionRunner()<void>((DVContext context) async {
            await add(db, 'bob');
            context.compensate(() => events.add('compensated'));
            context.afterCommit(() => events.add('never'));
            throw const _Boom();
          }),
          throwsA(isA<_Boom>()),
        );
        expect(events, <String>['compensated']);
        expect(await names(), <String>['ada']);
      });

      test('DV.transaction attempts: a retryable failure reruns the body from a clean state', () async {
        DVDatabase().configure(db);
        addTearDown(DVDatabase().unconfigure);
        int runs = 0;
        final List<String> compensated = <String>[];
        await DVTransactionRunner()<void>(
          (DVContext context) async {
            runs++;
            await add(db, 'run$runs');
            context.compensate(() => compensated.add('run$runs'));
            if (runs == 1) throw const _Boom();
          },
          attempts: 2,
          retryIf: (Object error) => error is _Boom,
        );
        expect(runs, 2);
        expect(await names(), <String>['run2']);
        expect(compensated, <String>['run1']);
      });

      test('a model written through DVRecordTable inside DV.transaction rolls back with it', () async {
        DVDatabase().configure(db);
        addTearDown(DVDatabase().unconfigure);
        final DVRecordTable people = DVRecordTable(
          table: 'tx_people',
          key: 'id',
          columns: const <String>['id', 'name'],
          types: const <String, String>{'id': 'VARCHAR(64)', 'name': 'TEXT'},
        );
        await db.execute('DROP TABLE IF EXISTS tx_people');
        await people.ensureSchema();
        addTearDown(() => db.execute('DROP TABLE IF EXISTS tx_people'));
        await expectLater(
          DVTransactionRunner()<void>((DVContext context) async {
            await people.write(<String, Object?>{'id': 'p1', 'name': 'Ada'});
            await people.write(<String, Object?>{'id': 'p2', 'name': 'Bob'});
            throw const _Boom();
          }),
          throwsA(isA<_Boom>()),
        );
        expect(await people.all(), isEmpty);
      });

      if (engine.canDeadlock) {
        test('a deadlock victim is retried and both transactions finish', () async {
          final DVDatabaseAdapter other = engine.open();
          addTearDown(() => engine.close(other));
          await add(db, 'x', 1);
          await add(db, 'y', 1);
          final Completer<void> firstLocked = Completer<void>();
          final Completer<void> secondLocked = Completer<void>();
          int attemptsA = 0;
          int attemptsB = 0;

          final Future<void> a = (db as DVTransactional).transaction<void>(() async {
            attemptsA++;
            await db.execute('UPDATE $table SET balance = balance + 1 WHERE name = ?', <Object?>['x']);
            if (attemptsA == 1) {
              firstLocked.complete();
              await secondLocked.future;
            }
            await db.execute('UPDATE $table SET balance = balance + 1 WHERE name = ?', <Object?>['y']);
          }, attempts: 4);
          final Future<void> b = (other as DVTransactional).transaction<void>(() async {
            attemptsB++;
            if (attemptsB == 1) await firstLocked.future;
            await other.execute('UPDATE $table SET balance = balance + 10 WHERE name = ?', <Object?>['y']);
            if (attemptsB == 1) secondLocked.complete();
            await other.execute('UPDATE $table SET balance = balance + 10 WHERE name = ?', <Object?>['x']);
          }, attempts: 4);

          await Future.wait<void>(<Future<void>>[a, b]).timeout(const Duration(seconds: 40));
          expect(attemptsA + attemptsB, greaterThan(2), reason: 'one of them was the victim and ran again');
          final Map<String, Object?> rows = <String, Object?>{
            for (final Map<String, Object?> r in await db.query('SELECT name, balance FROM $table'))
              '${r['name']}': int.parse('${r['balance']}'),
          };
          expect(rows, <String, Object?>{'x': 12, 'y': 12});
        });
      }
    });
  }

  test('the in-memory development database has no transactions and says so', () async {
    expect(MemoryDVDatabaseAdapter() is DVTransactional, isFalse);
    // DV.transaction still runs on it, as a compensation unit only.
    DVDatabase().configure(MemoryDVDatabaseAdapter());
    addTearDown(DVDatabase().unconfigure);
    expect(await DVTransactionRunner()<int>((_) async => 7), 7);
  });
}
