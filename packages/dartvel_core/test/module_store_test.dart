// Module state has to outlive the process: switching a module off in Studio
// and restarting the server must find it still off. The generated server
// keeps it in the framework database, and uninstalling a module empties the
// tables its data models own.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  late MemoryDVDatabaseAdapter database;

  setUp(() => database = MemoryDVDatabaseAdapter());

  test('state saved through the database store is there after a restart',
      () async {
    final DVModuleStateStore first = DVDatabaseModuleStateStore(database);
    await first.save(const DVModuleState(
      id: 'reports',
      enabled: false,
      installedVersion: '1.2.0',
      settings: <String, Object?>{'pageSize': 50},
    ));
    await first.save(const DVModuleState(id: 'invoicing'));

    final Map<String, DVModuleState> loaded =
        await DVDatabaseModuleStateStore(database).load();
    expect(loaded.keys, unorderedEquals(<String>['reports', 'invoicing']));
    expect(loaded['reports']!.enabled, isFalse);
    expect(loaded['reports']!.installedVersion, '1.2.0');
    expect(loaded['reports']!.settings['pageSize'], 50);
  });

  test('saving one module replaces only that one', () async {
    final DVModuleStateStore store = DVDatabaseModuleStateStore(database);
    await store.save(const DVModuleState(id: 'a', installedVersion: '1'));
    await store.save(const DVModuleState(id: 'b', installedVersion: '1'));
    await store.save(const DVModuleState(id: 'a', enabled: false, installedVersion: '1'));
    final Map<String, DVModuleState> loaded = await store.load();
    expect(loaded['a']!.enabled, isFalse);
    expect(loaded['b']!.enabled, isTrue);
  });

  test('an empty database loads as nothing saved', () async {
    expect(await DVDatabaseModuleStateStore(database).load(), isEmpty);
  });

  test('purging a module table deletes every record in it and nothing else',
      () async {
    final DVRecordAdapter records = DVRecordAdapter.over(database);
    const DVRecordShape reports = DVRecordShape(
      collection: 'reports',
      key: 'id',
      fields: <String, DVFieldType>{'id': DVFieldType.text},
    );
    const DVRecordShape invoices = DVRecordShape(
      collection: 'invoices',
      key: 'id',
      fields: <String, DVFieldType>{'id': DVFieldType.text},
    );
    await records.ensure(reports);
    await records.ensure(invoices);
    await records.insert('reports', <String, Object?>{'id': 'r1'});
    await records.insert('reports', <String, Object?>{'id': 'r2'});
    await records.insert('invoices', <String, Object?>{'id': 'i1'});

    final int deleted =
        await dvPurgeModuleTable('reports', 'reports', database: database);
    expect(deleted, 2);
    expect(await records.count('reports'), 0);
    expect(await records.count('invoices'), 1);
  });

  group('a server with no database', () {
    test('boots its modules and keeps their state for the run', () async {
      // The generated server passes the configured adapter, which is null
      // when the application has no database: that must not stop it.
      expect(const DVDatabase().configuredAdapter, isNull);
      final DVModuleStateStore store = DVModuleStateStore.forServer(null);
      final DVModuleRegistry modules = DVModuleRegistry()
        ..register(
          id: 'reports',
          mountPath: '/reports',
          config: const <String, Object?>{'deployment': 'embedded', 'version': '1'},
        );
      await modules.boot(store);
      expect(modules.isEnabled('reports'), isTrue);
      await modules.disable('reports');
      expect(modules.isEnabled('reports'), isFalse);
      expect((await store.load())['reports']!.enabled, isFalse);
    });

    test('uses the database when there is one', () async {
      final DVModuleStateStore store = DVModuleStateStore.forServer(database);
      await store.save(const DVModuleState(id: 'a', enabled: false, installedVersion: '1'));
      expect((await DVDatabaseModuleStateStore(database).load())['a']!.enabled, isFalse);
    });
  });

  group('a server whose database is down', () {
    test('still starts: modules come up as declared, and it says why',
        () async {
      // A down database must not stop the server starting (the signing
      // startup test holds the server to that); module state is no
      // exception.
      final DVModuleRegistry modules = DVModuleRegistry()
        ..register(
          id: 'reports',
          mountPath: '/reports',
          config: const <String, Object?>{'deployment': 'embedded', 'version': '1'},
        )
        ..register(
          id: 'extras',
          mountPath: '/extras',
          config: const <String, Object?>{
            'deployment': 'embedded',
            'version': '1',
            'enabled': false,
          },
        );
      await modules.boot(_DownStore());
      expect(modules.isEnabled('reports'), isTrue);
      expect(modules.isEnabled('extras'), isFalse);
      expect(modules.stateProblem, contains('database down'));
    });
  });
}

class _DownStore implements DVModuleStateStore {
  @override
  Future<Map<String, DVModuleState>> load() async =>
      throw StateError('database down');

  @override
  Future<void> save(DVModuleState state) async =>
      throw StateError('database down');
}
