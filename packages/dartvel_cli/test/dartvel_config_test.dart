import 'dart:io';

import 'package:dartvel_cli/src/config/dartvel_config.dart';
import 'package:dartvel_core/dartvel.dart'
    show
        DVCacheConfig,
        DVCacheConfigException,
        DVCacheStore,
        DVSessionDriver,
        DVSessionsConfig,
        DVSessionsConfigException;
import 'package:dartvel_core/framework.dart'
    show DVCaptureConfigError, DVSyncConfig, DVSyncConfigException, DVSyncDriver;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('DartvelConfig', () {
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('dartvel_config_test');
    });

    tearDown(() {
      temp.deleteSync(recursive: true);
    });

    test('loads typed defaults and YAML overrides from pubspec', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: typed_app
dartvel:
  pagesDir: lib/app_pages
  modelsDir: lib/app_models
  backendDir: lib/server
  backendPort: "4040"
  apiBasePath: /rpc
  envFiles:
    - .env
    - .env.test
  seo:
    siteName: Typed App
    defaultTitle: Home
  transitions:
    default: slideLeft
    durationMs: 300
  plugins:
    - auth
  ota: true
''');

      final config = await DartvelConfig.load(temp);

      expect(config.packageName, 'typed_app');
      expect(config.pagesDir, 'lib/app_pages');
      expect(config.modelsDir, 'lib/app_models');
      expect(config.backendDir, 'lib/server');
      expect(config.backendPort, 4040);
      expect(config.apiBasePath, '/rpc');
      expect(config.envFiles, <String>['.env', '.env.test']);
      expect(config.seo.siteName, 'Typed App');
      expect(config.seo.title, 'Home');
      expect(config.transitions.defaultTransition, 'slideLeft');
      expect(config.transitions.durationMs, 300);
      expect(config.plugins, <String>['auth']);
      expect(config.ota, isTrue);
    });

    test('no cache block leaves the cache in memory', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: plain_app
dartvel:
  pagesDir: lib/pages
''');
      expect((await DartvelConfig.load(temp)).cache, isNull);
    });

    test('reads dartvel.cache: store, env-referenced url and prefix', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync(r'''
name: cached_app
dartvel:
  cache:
    store: redis
    url: ${REDIS_URL}
    prefix: "shop:"
''');

      final DVCacheConfig cache = (await DartvelConfig.load(temp)).cache!;

      expect(cache.store, DVCacheStore.redis);
      expect(cache.urlVariable, 'REDIS_URL');
      expect(cache.prefix, 'shop:');
    });

    test(
      'a cache store Dartvel does not have stops the load with its code',
      () async {
        File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: cached_app
dartvel:
  cache:
    store: reddis
''');
        await expectLater(
          DartvelConfig.load(temp),
          throwsA(
            isA<DVCacheConfigException>().having(
              (DVCacheConfigException e) => '$e',
              'text',
              allOf(contains('DV-CACHE-001'), contains('reddis')),
            ),
          ),
        );
      },
    );

    test('reads dartvel.sessions: driver, env-referenced url and prefix', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync(r'''
name: sessions_app
dartvel:
  sessions:
    driver: redis
    url: ${REDIS_URL}
''');

      final DVSessionsConfig sessions = (await DartvelConfig.load(temp)).sessions!;

      expect(sessions.driver, DVSessionDriver.redis);
      expect(sessions.urlVariable, 'REDIS_URL');
    });

    test('a session driver Dartvel does not have stops the load with its code', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: sessions_app
dartvel:
  sessions:
    driver: memcached
''');
      await expectLater(
        DartvelConfig.load(temp),
        throwsA(
          isA<DVSessionsConfigException>().having(
            (DVSessionsConfigException e) => '$e',
            'text',
            allOf(contains('DV-SESSION-005'), contains('memcached')),
          ),
        ),
      );
    });

    test('reads dartvel.sync: driver, env-referenced url and prefix', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync(r'''
name: sync_app
dartvel:
  sync:
    driver: redis
    url: ${REDIS_URL}
''');

      final DVSyncConfig sync = (await DartvelConfig.load(temp)).sync!;

      expect(sync.driver, DVSyncDriver.redis);
      expect(sync.urlVariable, 'REDIS_URL');
    });

    test('a sync driver Dartvel does not have stops the load with its code', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: sync_app
dartvel:
  sync:
    driver: kafka
''');
      await expectLater(
        DartvelConfig.load(temp),
        throwsA(
          isA<DVSyncConfigException>().having(
            (DVSyncConfigException e) => '$e',
            'text',
            allOf(contains('DV-SYNC-002'), contains('kafka')),
          ),
        ),
      );
    });

    test('a password written into dartvel.cache.url stops the load', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: cached_app
dartvel:
  cache:
    store: redis
    url: redis://:hunter2@cache.internal:6379
''');
      await expectLater(
        DartvelConfig.load(temp),
        throwsA(
          isA<DVCacheConfigException>().having(
            (DVCacheConfigException e) => e.code,
            'code',
            'DV-CACHE-003',
          ),
        ),
      );
    });

    test('validates dart config file reference', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: dart_config_app
dartvel: dartvel_config.dart
''');
      File(p.join(temp.path, 'dartvel_config.dart')).writeAsStringSync('''
class AppConfig extends DartvelConfig {
  const AppConfig();
}
''');

      final config = await DartvelConfig.load(temp);

      expect(config.dartConfigReference?.relativePath, 'dartvel_config.dart');
      expect(config.dartConfigReference?.className, 'AppConfig');
    });

    test('rejects private dart config classes', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: bad_config_app
dartvel: dartvel_config.dart
''');
      File(p.join(temp.path, 'dartvel_config.dart')).writeAsStringSync('''
class _AppConfig extends DartvelConfig {}
''');

      // Awaited: load() is async, so an un-awaited expect lets the test
      // finish before the expectation is ever checked.
      await expectLater(
        () => DartvelConfig.load(temp),
        throwsA(isA<FormatException>()),
      );
    });

    // dartvel.capture is one of the two things an application writes for
    // change capture. Read with the project's configuration, so every
    // command that loads it refuses a declaration the server could not
    // honour instead of generating one.
    test('reads dartvel.capture', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: capture_app
dartvel:
  capture:
    retention: 14d
    destinations:
      warehouse:
        type: database
        connection: WAREHOUSE_URL
        models: [Order]
        lagThreshold: 10m
''');

      final config = await DartvelConfig.load(temp);

      expect(config.capture?.retention, const Duration(days: 14));
      expect(config.capture?.destinations.single.connection, 'WAREHOUSE_URL');
      expect(config.capture?.destinations.single.models, <String>{'Order'});
    });

    test('a project that declares no capture has none', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: plain_app
dartvel:
  backendPort: 3000
''');

      expect((await DartvelConfig.load(temp)).capture, isNull);
    });

    test('a connection written into the pubspec is DV-CDC-007', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: leaky_app
dartvel:
  capture:
    destinations:
      warehouse:
        type: database
        connection: postgres://etl:hunter2@db.internal/warehouse
''');

      await expectLater(
        () => DartvelConfig.load(temp),
        throwsA(
          isA<DVCaptureConfigError>()
              .having((DVCaptureConfigError e) => e.code, 'code', 'DV-CDC-007')
              .having(
                (DVCaptureConfigError e) => '$e',
                'message',
                isNot(contains('hunter2')),
              ),
        ),
      );
    });

    test('a misspelt capture setting is DV-CDC-006', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: typo_app
dartvel:
  capture:
    retension: 7d
''');

      await expectLater(
        () => DartvelConfig.load(temp),
        throwsA(
          isA<DVCaptureConfigError>().having(
            (DVCaptureConfigError e) => e.code,
            'code',
            'DV-CDC-006',
          ),
        ),
      );
    });

    test('webPrerender is ignored (deprecated)', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: deprecated_app
dartvel:
  webPrerender: true
''');

      final config = await DartvelConfig.load(temp);
      expect(config.ota, isFalse); // default
      final List<String> warnings = dvDeprecatedConfigWarnings(config.raw, 'pubspec.yaml');
      expect(warnings, hasLength(1));
      expect(warnings.single, contains('dartvel.webPrerender'));
      expect(warnings.single, contains('always on'));
    });

    test('no deprecation warning when the key is absent', () async {
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: current_app
dartvel:
  ota: true
''');
      final config = await DartvelConfig.load(temp);
      expect(dvDeprecatedConfigWarnings(config.raw, 'pubspec.yaml'), isEmpty);
    });
  });
}
