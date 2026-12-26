// A queued write still says it is waiting after the application restarts
// with no network.
//
// The sync state of a record used to live only in memory, so a till reloaded
// during an outage showed every order it had not sent as synced until a
// replay ran -- and with no network no replay runs. These tests write offline,
// throw the store away as a reload does, open it again over the same device
// database, and ask before anything has been sent.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

DVOfflineStore _store(DVDatabaseAdapter database) => DVOfflineStore(
      table: DVRecordTable(
        table: 'tickets',
        key: 'id',
        columns: const <String>['id', 'reference'],
        database: database,
      ),
      policy: const DVOffline(strategy: DVConflict.lastWriteWins),
      persistent: true,
    );

/// Snapshots kept in a map, standing in for IndexedDB across a reload.
class _Snapshots implements DVTableSnapshots {
  final Map<String, String> saved = <String, String>{};

  @override
  Future<Map<String, String>> readAll() async => Map<String, String>.of(saved);

  @override
  Future<void> remove(String table) async => saved.remove(table);

  @override
  Future<void> write(String table, String snapshot) async =>
      saved[table] = snapshot;
}

void main() {
  test('a write queued before a reload is pending after it, on a SQL store',
      () async {
    final MemoryDVDatabaseAdapter device = MemoryDVDatabaseAdapter();
    final DVOfflineStore before = _store(device);
    await before.ensureSchema();
    await before.write(<String, Object?>{'id': 't1', 'reference': 'A'});
    expect(before.syncStateOf('t1'), DVSyncState.pending);

    final DVOfflineStore after = _store(device);
    await after.ensureSchema();
    expect(after.syncStateOf('t1'), DVSyncState.pending);
  });

  test('a write queued before a reload is pending after it, in a browser',
      () async {
    final _Snapshots indexedDb = _Snapshots();
    final DVOfflineStore before =
        _store(await DVSnapshotDatabaseAdapter.open(indexedDb));
    await before.ensureSchema();
    await before.write(<String, Object?>{'id': 't1', 'reference': 'A'});
    await before.write(<String, Object?>{'id': 't2', 'reference': 'B'});

    final DVOfflineStore after =
        _store(await DVSnapshotDatabaseAdapter.open(indexedDb));
    await after.ensureSchema();
    expect(after.syncStateOf('t1'), DVSyncState.pending);
    expect(after.syncStateOf('t2'), DVSyncState.pending);
    expect((await after.pending()).length, 2);
  });

  test('an integer key is pending after a reload too', () async {
    final _Snapshots indexedDb = _Snapshots();
    DVOfflineStore open(DVDatabaseAdapter database) => DVOfflineStore(
          table: DVRecordTable(
            table: 'slips',
            key: 'id',
            columns: const <String>['id', 'reference'],
            database: database,
          ),
          policy: const DVOffline(strategy: DVConflict.lastWriteWins),
          persistent: true,
        );
    final DVOfflineStore before =
        open(await DVSnapshotDatabaseAdapter.open(indexedDb));
    await before.ensureSchema();
    await before.write(<String, Object?>{'id': 7, 'reference': 'A'});

    final DVOfflineStore after =
        open(await DVSnapshotDatabaseAdapter.open(indexedDb));
    await after.ensureSchema();
    expect(after.syncStateOf(7), DVSyncState.pending);
  });
}
