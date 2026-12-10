// Model lifecycle observers: the runtime generated models call.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

class Post {
  const Post(this.title);
  final String title;
}

void main() {
  late List<String> log;

  setUp(() {
    DVModelObservers.clear();
    log = <String>[];
  });
  tearDown(DVModelObservers.clear);

  test('saving, then creating on a new model; created, then saved after', () async {
    DVModelObservers.add<Post>(
      saving: (Post p) { log.add('saving'); return null; },
      creating: (Post p) { log.add('creating'); return null; },
      updating: (Post p) { log.add('updating'); return null; },
      created: (Post p) => log.add('created'),
      updated: (Post p) => log.add('updated'),
      saved: (Post p) => log.add('saved'),
    );
    final Post post = await DVModelObservers.beforeSave<Post>(const Post('a'), isNew: true);
    await DVModelObservers.afterSave<Post>(post, isNew: true);
    expect(log, <String>['saving', 'creating', 'created', 'saved']);
  });

  test('an existing model runs updating and updated', () async {
    DVModelObservers.add<Post>(
      creating: (Post p) { log.add('creating'); return null; },
      updating: (Post p) { log.add('updating'); return null; },
      created: (Post p) => log.add('created'),
      updated: (Post p) => log.add('updated'),
    );
    await DVModelObservers.beforeSave<Post>(const Post('a'), isNew: false);
    await DVModelObservers.afterSave<Post>(const Post('a'), isNew: false);
    expect(log, <String>['updating', 'updated']);
  });

  test('a before hook can replace the model and later hooks see the replacement', () async {
    DVModelObservers.add<Post>(saving: (Post p) => Post(p.title.trim()));
    DVModelObservers.add<Post>(creating: (Post p) { log.add(p.title); return null; });
    final Post written =
        await DVModelObservers.beforeSave<Post>(const Post('  hi  '), isNew: true);
    expect(written.title, 'hi');
    expect(log, <String>['hi']);
  });

  test('a before hook can veto by throwing; it is a refusal', () async {
    DVModelObservers.add<Post>(
        saving: (Post p) => throw const DVModelVetoed('No empty titles.'));
    await expectLater(
      DVModelObservers.beforeSave<Post>(const Post(''), isNew: true),
      throwsA(isA<DVModelVetoed>()
          .having((DVModelVetoed e) => e.responseStatus, 'status', 422)
          .having((DVModelVetoed e) => e.message, 'message', 'No empty titles.')),
    );
    expect(const DVModelVetoed('x'), isA<DVRefusal>());
  });

  test('delete and restore hooks', () async {
    DVModelObservers.add<Post>(
      deleting: (Post p) => log.add('deleting'),
      deleted: (Post p) => log.add('deleted'),
      restoring: (Post p) => log.add('restoring'),
      restored: (Post p) => log.add('restored'),
    );
    await DVModelObservers.beforeDelete<Post>(const Post('a'));
    await DVModelObservers.afterDelete<Post>(const Post('a'));
    await DVModelObservers.beforeRestore<Post>(const Post('a'));
    await DVModelObservers.afterRestore<Post>(const Post('a'));
    expect(log, <String>['deleting', 'deleted', 'restoring', 'restored']);
  });

  test('a delete veto stops the delete', () async {
    DVModelObservers.add<Post>(
        deleting: (Post p) => throw const DVModelVetoed('Locked.', status: 409));
    await expectLater(DVModelObservers.beforeDelete<Post>(const Post('a')),
        throwsA(isA<DVModelVetoed>()));
  });

  test('observers of another model are not called', () async {
    DVModelObservers.add<String>(saving: (String s) { log.add('string'); return null; });
    await DVModelObservers.beforeSave<Post>(const Post('a'), isNew: true);
    expect(log, isEmpty);
  });

  test('cancelling an observation removes its hooks', () async {
    final DVModelObservation observation =
        DVModelObservers.add<Post>(saved: (Post p) => log.add('saved'));
    observation.cancel();
    observation.cancel();
    expect(observation.isActive, isFalse);
    await DVModelObservers.afterSave<Post>(const Post('a'), isNew: true);
    expect(log, isEmpty);
  });

  test('afterCommit: after hooks wait for the transaction and drop on rollback', () async {
    DVModelObservers.add<Post>(created: (Post p) => log.add('created'), afterCommit: true);
    await DVTransactionRunner().call<void>((DVContext context) async {
      await DVModelObservers.afterSave<Post>(const Post('a'), isNew: true);
      log.add('body');
    });
    expect(log, <String>['body', 'created']);

    log.clear();
    await expectLater(
      DVTransactionRunner().call<void>((DVContext context) async {
        await DVModelObservers.afterSave<Post>(const Post('a'), isNew: true);
        throw StateError('rollback');
      }),
      throwsA(isA<StateError>()),
    );
    expect(log, isEmpty);
  });

  test('without afterCommit the after hook runs inside the transaction', () async {
    DVModelObservers.add<Post>(created: (Post p) => log.add('created'));
    await DVTransactionRunner().call<void>((DVContext context) async {
      await DVModelObservers.afterSave<Post>(const Post('a'), isNew: true);
      log.add('body');
    });
    expect(log, <String>['created', 'body']);
  });

  test('with afterCommit and no transaction the hook runs at once', () async {
    DVModelObservers.add<Post>(created: (Post p) => log.add('created'), afterCommit: true);
    await DVModelObservers.afterSave<Post>(const Post('a'), isNew: true);
    expect(log, <String>['created']);
  });
}
