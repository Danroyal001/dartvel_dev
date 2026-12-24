// A backend function, a job, a policy and a cron handler write DV.Secrets,
// DV.Http, DV.Jobs, DV.Queues, DV.Privacy and DV.Database -- the same
// spelling a page uses on the Flutter layer's DV.
//
// The server's DV did not carry them, so server code named the machinery
// instead: `const DVSecrets()`, `const DVHttp()`, `const DVQueues()` and
// `DVPrivacyRuntime.current`. A sample copied from a page into a backend
// function then failed to compile with "The getter 'Secrets' isn't defined
// for the type 'DV'".
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';
import 'package:test/test.dart';

void main() {
  tearDown(DVSecrets.reset);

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

  test('DV.Jobs dispatches onto the queue DV.Queues drains', () async {
    final List<String> ran = <String>[];
    DV.Jobs.register<_Ping>((_Ping job) async => ran.add(job.to));

    await DV.Jobs.dispatch(const _Ping('ada'), queue: 'server-dv-test');
    expect(ran, isEmpty, reason: 'dispatching is not running');

    await DV.Queues.work(queue: 'server-dv-test');
    expect(ran, <String>['ada'], reason: 'DV.Jobs and DV.Queues are one queue');
  });

  test('DV.Privacy is the configured privacy runtime, and names its key until set', () {
    expect(DVPrivacyRuntime.isConfigured, isFalse);
    expect(
      () => DV.Privacy,
      throwsA(isA<StateError>().having(
          (StateError error) => error.message, 'message',
          contains('DARTVEL_PRIVACY_KEY'))),
    );
  });

  test('DV.Database is the database the data models are written through', () {
    expect(DV.Database, isA<DVDatabase>());
    expect(DV.Database.acrossTenants(() => 'report'), 'report');
  });
}

final class const _Ping(final String to);
