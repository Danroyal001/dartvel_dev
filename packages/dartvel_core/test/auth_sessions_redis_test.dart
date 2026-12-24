// The Redis session driver: what only a shared store can be asked.
//
// The shared contract (rotation, revocation, expiry) runs against Redis in
// auth_sessions_test.dart. This file asks what a second backend process
// sees, what Redis itself holds, and what a concurrent write can lose.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

import 'support/local_redis.dart';

Future<void> main() async {
  final LocalRedis? redis = await LocalRedis.start();
  if (redis == null) {
    test('redis session driver (skipped: no redis-server on this machine)',
        () {},
        skip: 'Install redis-server to run the Redis session tests.');
    return;
  }
  tearDownAll(redis.stop);

  late DVRedisClient inspector;
  setUp(() async {
    inspector = await DVRedisClient.connect(port: redis.port);
    await inspector.command(<String>['FLUSHDB']);
  });
  tearDown(() => inspector.close());

  Future<DVSessions> backend({String prefix = 'dartvel:session:', DateTime Function()? clock}) async =>
      DVSessions(
        store: DVRedisSessionStore(
          await DVRedisClient.connect(port: redis.port),
          keyPrefix: prefix,
        ),
        clock: clock,
      );

  test('a second backend process sees a sign-in made on the first', () async {
    final DVSessions first = await backend();
    final DVSessions second = await backend();

    final DVIssuedSession issued = await first.create('user-1', device: 'Pixel');

    final DVSession? seen = await second.authenticate(issued.token);
    expect(seen, isNotNull, reason: 'one session store, two processes');
    expect(seen!.userId, 'user-1');
    expect((await second.list('user-1')).single.device, 'Pixel');
  });

  test('a sign-out on one process is a refusal on the other, next request',
      () async {
    final DVSessions first = await backend();
    final DVSessions second = await backend();
    final DVIssuedSession issued = await first.create('user-1');
    expect(await second.authenticate(issued.token), isNotNull);

    await first.revoke(issued.session.id);

    final DVSessionCheck check = await second.check(issued.token);
    expect(check.failure, DVSessionFailure.revoked);
  });

  test('a rotation on one process ends the old token on the other', () async {
    final DVSessions first = await backend();
    final DVSessions second = await backend();
    final DVIssuedSession issued = await first.create('user-1');

    final DVIssuedSession rotated = await second.rotate(issued.token);

    expect(await first.authenticate(issued.token), isNull);
    expect(await first.authenticate(rotated.token), isNotNull);
    expect((await first.list('user-1')), hasLength(1),
        reason: 'the listing follows the new id, it does not keep the old one');
  });

  test('two prefixes are two applications on one Redis', () async {
    final DVSessions shop = await backend(prefix: 'shop:');
    final DVSessions blog = await backend(prefix: 'blog:');
    final DVIssuedSession issued = await shop.create('user-1');

    expect(await blog.authenticate(issued.token), isNull);
    expect(await shop.authenticate(issued.token), isNotNull);
  });

  test('Redis holds no bearer token, in a key or in a value', () async {
    final DVSessions sessions = await backend();
    final DVIssuedSession issued = await sessions.create('user-1');
    await sessions.rotate(issued.token);

    final List<Object?> keys = await inspector.command(
      <String>['KEYS', '*'],
    ) as List<Object?>;
    expect(keys, isNotEmpty);
    final StringBuffer everything = StringBuffer();
    for (final Object? key in keys) {
      everything.write(key);
      final Object? type = await inspector.command(<String>['TYPE', '$key']);
      if (type == 'hash') {
        everything.write(await inspector.command(<String>['HGETALL', '$key']));
      } else if (type == 'set') {
        everything.write(await inspector.command(<String>['SMEMBERS', '$key']));
      } else {
        everything.write(await inspector.command(<String>['GET', '$key']));
      }
    }
    expect(everything.toString(), isNot(contains(issued.token)));
  });

  test('every record expires on its own, so a sign-out of the world cleans up',
      () async {
    final DVSessions sessions = await backend();
    await sessions.create('user-1');

    final List<Object?> keys = await inspector.command(
      <String>['KEYS', 'dartvel:session:*'],
    ) as List<Object?>;
    expect(keys.length, greaterThanOrEqualTo(3),
        reason: 'the session, its id pointer and the person\'s list');
    for (final Object? key in keys) {
      final Object? ttl = await inspector.command(<String>['PTTL', '$key']);
      expect(ttl, isA<int>().having((int t) => t, 'ttl', greaterThan(0)),
          reason: '$key has no expiry, so it would live for ever');
    }
  });

  test('erasing a person leaves no key of theirs: session, id pointer or list',
      () async {
    final DVSessions sessions = await backend();
    await sessions.create('user-1', device: 'Pixel');
    final DVIssuedSession kept = await sessions.create('user-2');
    final List<Object?> before = await inspector.command(
      <String>['KEYS', 'dartvel:session:*'],
    ) as List<Object?>;

    await sessions.erase('user-1');

    final List<Object?> after = await inspector.command(
      <String>['KEYS', 'dartvel:session:*'],
    ) as List<Object?>;
    expect(after.length, before.length - 3,
        reason: 'the session hash, its id pointer and the person\'s list');
    expect(after, isNot(contains('dartvel:session:u:user-1')));
    expect(await sessions.authenticate(kept.token), isNotNull);
  });

  test('use keeps a session alive: touching it renews the expiry', () async {
    final DVSessions sessions = await backend();
    final DVIssuedSession issued = await sessions.create('user-1');
    final String hashKey = ((await inspector.command(
      <String>['KEYS', 'dartvel:session:h:*'],
    )) as List<Object?>).single! as String;
    await inspector.command(<String>['PEXPIRE', hashKey, '5000']);

    await sessions.authenticate(issued.token);

    final Object? ttl = await inspector.command(<String>['PTTL', hashKey]);
    expect(ttl as int, greaterThan(60 * 60 * 1000),
        reason: 'a used session must not expire after the 5 s it was left on');
  });

  test('a revocation is not lost to a use of the session at the same moment',
      () async {
    final DVSessions sessions = await backend();
    final DVSessions other = await backend();
    final DVIssuedSession issued = await sessions.create('user-1');

    // Many requests on one process while the person signs out on another.
    final List<Future<Object?>> uses = <Future<Object?>>[
      for (int i = 0; i < 40; i++) sessions.authenticate(issued.token),
    ];
    await other.revoke(issued.session.id);
    await Future.wait(uses);
    // A read-modify-write of the whole record would have put it back.
    final DVSessionCheck after = await sessions.check(issued.token);
    expect(after.failure, DVSessionFailure.revoked);
  });

  test('a rotation of a token that is gone writes nothing', () async {
    final DVRedisSessionStore store =
        DVRedisSessionStore(await DVRedisClient.connect(port: redis.port));
    final DVSessions sessions = DVSessions(store: store);
    final DVIssuedSession issued = await sessions.create('user-1');
    final int before = await inspector.command(<String>['DBSIZE']) as int;

    await store.replace(
      'no-such-hash',
      DVSessionRecord('new-hash', issued.session),
    );

    expect(await inspector.command(<String>['DBSIZE']), before);
  });
}
