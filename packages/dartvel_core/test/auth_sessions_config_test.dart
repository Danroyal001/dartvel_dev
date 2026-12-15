// `dartvel.sessions` in pubspec.yaml: where sessions are kept.
//
// Read twice through one reader, like `dartvel.cache`: by the build, which
// refuses a block it cannot honour (DV-SESSION-005, 006), and by the server at
// startup, which opens the store and refuses to start when it cannot
// (DV-SESSION-007), because a process on a session store of its own signs a
// person out whenever the load balancer sends them to another instance.
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

import 'support/local_redis.dart';

TypeMatcher<DVSessionsConfigException> _code(String code) =>
    isA<DVSessionsConfigException>().having(
      (DVSessionsConfigException e) => e.code,
      'code',
      code,
    );

Future<void> main() async {
  final LocalRedis? redis = await LocalRedis.start();
  tearDownAll(() async => redis?.stop());

  group('reading the block', () {
    test('no block: the default, database when there is one, else memory', () {
      expect(DVSessionsConfig.read(null), isNull);
    });

    test('names a driver and its keys', () {
      final DVSessionsConfig config = DVSessionsConfig.read(<String, Object?>{
        'driver': 'redis',
        'url': r'${REDIS_URL}',
        'prefix': 'shop:sessions:',
      })!;
      expect(config.driver, DVSessionDriver.redis);
      expect(config.urlVariable, 'REDIS_URL');
      expect(config.prefix, 'shop:sessions:');
    });

    test('an unknown driver lists the ones there are: DV-SESSION-005', () {
      expect(
        () => DVSessionsConfig.read(<String, Object?>{'driver': 'dynamo'}),
        throwsA(
          _code('DV-SESSION-005').having(
            (DVSessionsConfigException e) => e.message,
            'message',
            allOf(contains('redis'), contains('database'), contains('memory')),
          ),
        ),
      );
    });

    test('a key the driver does not take is refused: DV-SESSION-005', () {
      expect(
        () => DVSessionsConfig.read(<String, Object?>{
          'driver': 'memory',
          'url': 'redis://x',
        }),
        throwsA(_code('DV-SESSION-005')),
      );
    });

    test('redis needs a url: DV-SESSION-005', () {
      expect(
        () => DVSessionsConfig.read(<String, Object?>{'driver': 'redis'}),
        throwsA(_code('DV-SESSION-005')),
      );
    });

    test('a password in pubspec.yaml is refused: DV-SESSION-006', () {
      expect(
        () => DVSessionsConfig.read(<String, Object?>{
          'driver': 'redis',
          'url': 'redis://:hunter2@cache.internal:6379',
        }),
        throwsA(
          _code('DV-SESSION-006').having(
            (DVSessionsConfigException e) => e.message,
            'message',
            isNot(contains('hunter2')),
          ),
        ),
      );
    });

    test('rediss is refused rather than sent in the clear', () {
      expect(
        () => DVSessionsConfig.read(<String, Object?>{
          'driver': 'redis',
          'url': 'rediss://cache.internal:6380',
        }),
        throwsA(_code('DV-SESSION-005')),
      );
    });

    test('it reads back as the map it was written as', () {
      final Map<String, Object?> block = <String, Object?>{
        'driver': 'redis',
        'url': r'${REDIS_URL}',
      };
      expect(DVSessionsConfig.read(DVSessionsConfig.read(block)!.toMap())!.toMap(),
          block);
    });
  });

  group('opening the store', () {
    test('memory', () async {
      final DVSessionStore store = await DVSessionsConfig.read(
        <String, Object?>{'driver': 'memory'},
      )!.open(database: null, read: (_) => null);
      expect(store, isA<DVMemorySessionStore>());
    });

    test('database needs a database: DV-SESSION-007', () async {
      await expectLater(
        DVSessionsConfig.read(<String, Object?>{'driver': 'database'})!
            .open(database: null, read: (_) => null),
        throwsA(
          isA<DVProcessConfigurationError>().having(
            (DVProcessConfigurationError e) => e.message,
            'message',
            contains('DV-SESSION-007'),
          ),
        ),
      );
    });

    test('database', () async {
      final DVSessionStore store = await DVSessionsConfig.read(
        <String, Object?>{'driver': 'database'},
      )!.open(database: MemoryDVDatabaseAdapter(), read: (_) => null);
      expect(store, isA<DVDatabaseSessionStore>());
    });

    test('an unset url variable stops the start: DV-SESSION-007', () async {
      await expectLater(
        DVSessionsConfig.read(<String, Object?>{
          'driver': 'redis',
          'url': r'${REDIS_URL}',
        })!.open(database: null, read: (_) => null),
        throwsA(
          isA<DVProcessConfigurationError>().having(
            (DVProcessConfigurationError e) => e.message,
            'message',
            allOf(contains('DV-SESSION-007'), contains('REDIS_URL')),
          ),
        ),
      );
    });

    test('a Redis that cannot be reached stops the start, without the '
        'password', () async {
      await expectLater(
        DVSessionsConfig.read(<String, Object?>{
          'driver': 'redis',
          'url': r'${REDIS_URL}',
        })!.open(
          database: null,
          read: (_) => 'redis://:s3cret@nowhere.invalid:6379',
          redisConnector: (String host, int port) async =>
              throw const SocketException('refused'),
        ),
        throwsA(
          isA<DVProcessConfigurationError>().having(
            (DVProcessConfigurationError e) => e.message,
            'message',
            allOf(contains('DV-SESSION-007'), isNot(contains('s3cret'))),
          ),
        ),
      );
    });

    test('redis: a session signed in through the configured store is read '
        'back through another one', () async {
      if (redis == null) return;
      final DVSessionsConfig config = DVSessionsConfig.read(<String, Object?>{
        'driver': 'redis',
        'url': r'${REDIS_URL}',
        'prefix': 'cfgtest:',
      })!;
      String? read(String key) => key == 'REDIS_URL' ? redis.url : null;
      final DVSessions first = DVSessions(
        store: await config.open(database: null, read: read),
      );
      final DVSessions second = DVSessions(
        store: await config.open(database: null, read: read),
      );

      final DVIssuedSession issued = await first.create('user-1');

      expect(await second.authenticate(issued.token), isNotNull);
    }, skip: redis == null ? 'no redis-server on this machine' : null);
  });
}
