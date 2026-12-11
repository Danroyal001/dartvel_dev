// `dartvel.sync` in pubspec.yaml: how changes reach the other instances.
//
// Read twice through one reader, by the build and by the server at startup.
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

import 'support/local_redis.dart';

TypeMatcher<DVSyncConfigException> _code(String code) =>
    isA<DVSyncConfigException>().having(
      (DVSyncConfigException e) => e.code,
      'code',
      code,
    );

Future<void> main() async {
  final LocalRedis? redis = await LocalRedis.start();
  tearDownAll(() async => redis?.stop());
  tearDown(() async {
    await DVModelSync.reset();
    await DVPresence.reset();
  });

  group('reading the block', () {
    test('no block: changes stay in this process', () {
      expect(DVSyncConfig.read(null), isNull);
    });

    test('names a driver and its keys', () {
      final DVSyncConfig config = DVSyncConfig.read(<String, Object?>{
        'driver': 'redis',
        'url': r'${REDIS_URL}',
        'prefix': 'shop:',
      })!;
      expect(config.driver, DVSyncDriver.redis);
      expect(config.urlVariable, 'REDIS_URL');
      expect(config.prefix, 'shop:');
    });

    test('an unknown driver lists the ones there are: DV-SYNC-002', () {
      expect(
        () => DVSyncConfig.read(<String, Object?>{'driver': 'nats'}),
        throwsA(
          _code('DV-SYNC-002').having(
            (DVSyncConfigException e) => e.message,
            'message',
            allOf(contains('redis'), contains('memory')),
          ),
        ),
      );
    });

    test('redis needs a url: DV-SYNC-002', () {
      expect(
        () => DVSyncConfig.read(<String, Object?>{'driver': 'redis'}),
        throwsA(_code('DV-SYNC-002')),
      );
    });

    test('a key the driver does not take is refused', () {
      expect(
        () => DVSyncConfig.read(<String, Object?>{
          'driver': 'memory',
          'url': 'redis://x',
        }),
        throwsA(_code('DV-SYNC-002')),
      );
    });

    test('a password in pubspec.yaml is refused, and not repeated: DV-SYNC-003',
        () {
      expect(
        () => DVSyncConfig.read(<String, Object?>{
          'driver': 'redis',
          'url': 'redis://:hunter2@cache.internal:6379',
        }),
        throwsA(
          _code('DV-SYNC-003').having(
            (DVSyncConfigException e) => e.message,
            'message',
            isNot(contains('hunter2')),
          ),
        ),
      );
    });

    test('rediss is refused rather than sent in the clear', () {
      expect(
        () => DVSyncConfig.read(<String, Object?>{
          'driver': 'redis',
          'url': 'rediss://cache.internal:6380',
        }),
        throwsA(_code('DV-SYNC-002')),
      );
    });

    test('it reads back as the map it was written as', () {
      final Map<String, Object?> block = <String, Object?>{
        'driver': 'redis',
        'url': r'${REDIS_URL}',
      };
      expect(DVSyncConfig.read(DVSyncConfig.read(block)!.toMap())!.toMap(),
          block);
    });
  });

  group('installing', () {
    test('memory installs nothing', () async {
      expect(
        await DVSyncConfig.read(<String, Object?>{'driver': 'memory'})!
            .install(read: (_) => null),
        isNull,
      );
    });

    test('an unset url variable stops the start: DV-SYNC-004', () async {
      await expectLater(
        DVSyncConfig.read(<String, Object?>{
          'driver': 'redis',
          'url': r'${REDIS_URL}',
        })!.install(read: (_) => null),
        throwsA(
          isA<DVProcessConfigurationError>().having(
            (DVProcessConfigurationError e) => e.message,
            'message',
            allOf(contains('DV-SYNC-004'), contains('REDIS_URL')),
          ),
        ),
      );
    });

    test('a Redis that cannot be reached stops the start, without the password',
        () async {
      await expectLater(
        DVSyncConfig.read(<String, Object?>{
          'driver': 'redis',
          'url': r'${REDIS_URL}',
        })!.install(
          read: (_) => 'redis://:s3cret@nowhere.invalid:6379',
          redisConnector: (String host, int port) async =>
              throw const SocketException('refused'),
        ),
        throwsA(
          isA<DVProcessConfigurationError>().having(
            (DVProcessConfigurationError e) => e.message,
            'message',
            allOf(contains('DV-SYNC-004'), isNot(contains('s3cret'))),
          ),
        ),
      );
    });

    test('redis: the carrier is connected to the hub and to presence', () async {
      if (redis == null) return;
      final DVRedisFanout? fanout = await DVSyncConfig.read(<String, Object?>{
        'driver': 'redis',
        'url': r'${REDIS_URL}',
        'prefix': 'cfg:',
      })!.install(read: (String key) => key == 'REDIS_URL' ? redis.url : null);
      expect(fanout, isNotNull);
      expect(fanout!.models.name, 'cfg:sync:models');

      // Something published on the channel by another instance reaches the
      // hub: proof the transport is the one installed.
      final DVRedisFanout elsewhere =
          await DVRedisFanout.connect(redis.url, prefix: 'cfg:');
      addTearDown(elsewhere.close);
      addTearDown(fanout.close);
      DVModelSync.registerCodec<_Note>(
        name: 'Note',
        encode: (_Note n) => <String, Object?>{'id': n.id},
        decode: (Map<String, Object?> json) => _Note(json['id']! as String),
      );
      final List<String> heard = <String>[];
      DVModelSync.changes<_Note>(allTenants: true)
          .listen((DVModelChange<_Note> c) => heard.add(c.model.id));

      await elsewhere.models.send(<String, Object?>{
        'type': 'Note',
        'kind': 'created',
        'tenant': 'acme',
        'model': <String, Object?>{'id': 'n1'},
      });

      final DateTime deadline = DateTime.now().add(const Duration(seconds: 10));
      while (heard.isEmpty && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(heard, <String>['n1']);
    }, skip: redis == null ? 'no redis-server on this machine' : null);
  });
}

class _Note {
  const _Note(this.id);

  final String id;
}
