// A backend function, a job, a policy and a cron handler write DV.Secrets,
// DV.Http, DV.transaction, DV.Jobs, DV.Privacy, DV.Database, DV.Cache and
// DV.log -- the same spelling a page uses.
//
// The server's DV used to carry only logging and the cache, so server code
// named the machinery instead: `const DVSecrets()`, `const DVHttp()`, a
// `DVTransactionRunner()` it constructed itself and `dvPrivacyOptOut`. That
// is what every server sample in the docs showed, and a transaction runner
// constructed per call cannot join the transaction already in progress.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';
import 'package:test/test.dart';

void main() {
  tearDown(DVSecrets.reset);

  group('DV.transaction', () {
    test('runs the compensations in reverse and rethrows when the body fails',
        () async {
      final List<String> undone = <String>[];
      final List<String> committed = <String>[];

      await expectLater(
        DV.transaction((DVContext context) async {
          context.compensate(() => undone.add('refund'));
          context.compensate(() => undone.add('release stock'));
          context.afterCommit(() => committed.add('receipt'));
          throw StateError('card declined');
        }),
        throwsA(isA<StateError>()),
      );

      expect(undone, <String>['release stock', 'refund']);
      expect(committed, isEmpty, reason: 'nothing commits after a failure');
    });

    test('runs after-commit work only once the body succeeds', () async {
      final List<String> committed = <String>[];
      final int total = await DV.transaction((DVContext context) async {
        context.afterCommit(() => committed.add('receipt'));
        expect(committed, isEmpty, reason: 'not before the commit');
        return 42;
      });

      expect(total, 42);
      expect(committed, <String>['receipt']);
    });

    test('a nested DV.transaction joins the one in progress', () async {
      final List<String> undone = <String>[];
      await expectLater(
        DV.transaction((DVContext outer) async {
          await DV.transaction((DVContext inner) async {
            inner.compensate(() => undone.add('inner'));
          });
          throw StateError('later step failed');
        }),
        throwsA(isA<StateError>()),
      );

      expect(undone, <String>['inner'],
          reason: 'a joined transaction is undone with the outer one');
    });
  });

  test('DV.Secrets reads what the process was given', () {
    DVSecrets.configure(<String, String>{'STRIPE_KEY': 'sk_test_1'});

    expect(DV.Secrets.get('STRIPE_KEY'), 'sk_test_1');
    expect(DV.Secrets.maybeGet('NOT_SET_ANYWHERE_42'), isNull);
  });

  test('DV.Http is the declared-host client', () {
    addTearDown(DVHttp.reset);
    expect(() => DV.Http.host('payments'),
        throwsA(isA<DVHttpUndeclaredHostException>()));

    DV.Http.declareFromConfig(<String, Object?>{
      'hosts': <String, Object?>{
        'payments': <String, Object?>{'baseUrl': 'https://pay.example.com'},
      },
    });

    expect(DV.Http.host('payments').name, 'payments');
  });

  test('DV.Jobs dispatches onto the queue a worker drains', () async {
    final List<String> ran = <String>[];
    DV.Jobs.register<_Ping>((_Ping job) async => ran.add(job.to));

    await DV.Jobs.dispatch(const _Ping('ada'), queue: 'server-dv-test');
    expect(ran, isEmpty, reason: 'dispatching is not running');

    await DV.Queues.work(queue: 'server-dv-test');
    expect(ran, <String>['ada'],
        reason: 'DV.Jobs and DV.Queues are one queue');
  });

  group('DV.Privacy', () {
    test('optedOut is the request\'s Global Privacy Control signal', () {
      expect(DV.Privacy.optedOut, isFalse,
          reason: 'nobody said, which is not an opt-out');
      expect(dvWithPrivacyOptOut(true, () => DV.Privacy.optedOut), isTrue);
      expect(dvWithPrivacyOptOut(false, () => DV.Privacy.optedOut), isFalse);
    });

    test('an erasure without a configured key names the key', () async {
      await expectLater(
        DV.Privacy.erase(subject: 'user-1', reason: 'asked'),
        throwsA(isA<StateError>().having(
            (StateError e) => e.message, 'message',
            contains('DARTVEL_PRIVACY_KEY'))),
      );
    });
  });

  test('DV.Database is the database the models are written through', () {
    expect(DV.Database, isA<DVDatabase>());
    expect(DV.Database.acrossTenants(() => 'report'), 'report');
  });
}

final class _Ping {
  const _Ping(this.to);
  final String to;
}
