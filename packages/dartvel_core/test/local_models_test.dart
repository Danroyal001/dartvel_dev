// A data model that lives on the device and nowhere else.
//
// `@DVModel(offline:)` is a cache of a server's model: every write is queued
// for the server, and the next one is refused once 10,000 are waiting
// (DV-OFFLINE-002). A desktop app with no backend cannot keep a song library,
// an imported Bible (31,102 verses) or a usage log that way, because nothing
// ever drains the queue. `@DVModel(local: true)` keeps the records in the
// device's own database with no queue at all.
//
// These tests drive the runtime the generated model is built on, the way the
// generated `save()` does: read the stored row, write at that version.
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_core/src/database/sqlite_adapter_ffi.dart';
import 'package:test/test.dart';

DVRecordTable _verses(DVDatabaseAdapter database) => DVRecordTable(
      table: 'verses',
      key: 'id',
      columns: const <String>['id', 'book', 'chapter', 'text'],
      database: database,
    );

DVRecordTable _records() => _verses(
      DVLocalModels.database('Verse', table: _verses, indexes: const <DVIndex>[
        DVIndex(<String>['book', 'chapter']),
      ]),
    );

/// What the generated `save()` does for a local model.
Future<void> _save(String id, String book, int chapter, String text) async {
  final DVRecordTable records = _records();
  final DVRecord? stored = await records.read(id);
  await records.write(
    <String, Object?>{'id': id, 'book': book, 'chapter': chapter, 'text': text},
    base: stored,
    onConflict: DVConflict.lastWriteWins,
  );
}

void main() {
  late Directory directory;

  Future<DVDatabaseAdapter> openFile() => dvLocalModelDatabase(
        'church',
        directory: directory.path,
        environment: const <String, String>{},
      );

  setUp(() {
    directory = Directory.systemTemp.createTempSync('dv_local_models_');
  });

  tearDown(() async {
    DVLocalModels.resetForTesting();
    await DVOfflineSync.resetForTesting();
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  test('50,000 saves with no server all succeed and survive a restart',
      () async {
    // Five times the bound that refuses an offline model's next write, and
    // more than one imported Bible. Nothing here has a server to drain to.
    DVLocalModels.install(database: openFile);

    for (int index = 0; index < 50000; index++) {
      await _save('v$index', 'Psalms', index % 150, 'verse $index');
    }
    expect(await _records().all().then((List<DVRecord> r) => r.length), 50000);

    // The application closes. The next launch opens the same file.
    (await DVLocalModels.open() as SqliteDVDatabaseAdapter).close();
    DVLocalModels.resetForTesting();
    DVLocalModels.install(database: openFile);

    final DVRecord? last = await _records().read('v49999');
    expect(last?.values['text'], 'verse 49999');
    expect((await _records().all()).length, 50000);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('a save over an existing key replaces the row, never queues a copy',
      () async {
    DVLocalModels.install(database: openFile);

    await _save('v1', 'John', 3, 'first');
    await _save('v1', 'John', 3, 'second');

    final List<DVRecord> all = await _records().all();
    expect(all, hasLength(1));
    expect(all.single.values['text'], 'second');
  });

  test('a local model never produces a pending mutation', () async {
    DVLocalModels.install(database: openFile);
    await _save('v1', 'John', 3, 'text');
    await _records().delete('v1');

    final SqliteDVDatabaseAdapter database =
        await DVLocalModels.open() as SqliteDVDatabaseAdapter;
    final List<Map<String, Object?>> tables = await database.query(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final List<Object?> names = <Object?>[
      for (final Map<String, Object?> row in tables) row['name'],
    ];
    expect(names, contains('verses'));
    expect(names.where((Object? name) => '$name'.contains('__')), isEmpty,
        reason: 'no mutation log, no server copy, no applied ids');
  });

  test('the table and its key index are made the first time it is used, '
      'again on a database that was reopened', () async {
    DVLocalModels.install(database: openFile);
    await _save('v1', 'John', 3, 'text');
    (await DVLocalModels.open() as SqliteDVDatabaseAdapter).close();
    DVLocalModels.resetForTesting();
    DVLocalModels.install(database: openFile);
    // Nothing prepared by hand on the second launch.
    expect((await _records().read('v1'))?.values['book'], 'John');

    final SqliteDVDatabaseAdapter database =
        await DVLocalModels.open() as SqliteDVDatabaseAdapter;
    final List<Map<String, Object?>> indexes = await database.query(
      "SELECT name, sql FROM sqlite_master WHERE type = 'index' "
      "AND tbl_name = 'verses'",
    );
    final String declared = indexes.map((Map<String, Object?> r) => '${r['sql']}').join('\n');
    expect(declared, contains('UNIQUE INDEX'));
    expect(declared, contains('(id)'));
    expect(declared, contains('(book, chapter)'));
  });

  test('queries count, filter and order in the database', () async {
    DVLocalModels.install(database: openFile);
    for (int index = 0; index < 30; index++) {
      await _save('v$index', index.isEven ? 'John' : 'Mark', index, 't$index');
    }
    final DVQuery<DVRecord> query = DVQuery<DVRecord>(DVQuerySource<DVRecord>(
      table: _records,
      load: (DVRecord record) => record,
    ));
    const DVTextField<DVRecord> book = DVTextField<DVRecord>('book');
    const DVNumberField<DVRecord, int> chapter =
        DVNumberField<DVRecord, int>('chapter');

    expect(await query.count(), 30);
    final DVQuery<DVRecord> johnAfterTen =
        query.where((DVRow<DVRecord> _) => book.equals('John') & (chapter > 10));
    expect(await johnAfterTen.count(), 9);
    final List<DVRecord> ordered = await johnAfterTen
        .orderBy((DVRow<DVRecord> _) => <DVOrder<DVRecord>>[chapter.desc])
        .all();
    expect(<Object?>[for (final DVRecord r in ordered) r.values['chapter']],
        <Object?>[28, 26, 24, 22, 20, 18, 16, 14, 12]);
  });

  test('signing out does not empty a local model', () async {
    // An offline store is a copy of a server's rows and goes when the person
    // signs out. A local model is the only copy there is.
    DVLocalModels.install(database: openFile);
    await _save('v1', 'John', 3, 'text');

    await DVOfflineSync.signedOut();

    expect((await _records().all()), hasLength(1));
  });

  test('is a file of its own, apart from the offline copies', () async {
    await dvLocalModelDatabase(
      'church',
      directory: directory.path,
      environment: const <String, String>{},
    );
    final DVDatabaseAdapter offline = await dvLocalOfflineDatabase(
      'church',
      directory: directory.path,
      environment: const <String, String>{},
    );
    expect(offline, isA<SqliteDVDatabaseAdapter>());

    final List<String> files = <String>[
      for (final FileSystemEntity entity in directory.listSync())
        if (entity.path.endsWith('.sqlite')) entity.uri.pathSegments.last,
    ]..sort();
    expect(files, <String>['church.local.sqlite', 'church.offline.sqlite']);
  });

  test('is in memory under flutter test, as the offline store is', () async {
    final DVDatabaseAdapter database = await dvLocalModelDatabase(
      'church',
      environment: const <String, String>{'FLUTTER_TEST': 'true'},
    );
    expect(database, isA<MemoryDVDatabaseAdapter>());
  });

  test('an offline model still refuses its next write at the bound', () async {
    // The bound is the offline model's, for the queue it has, and unchanged.
    final DVOfflineStore store = DVOfflineStore(
      table: DVRecordTable(
        table: 'orders',
        key: 'id',
        columns: const <String>['id'],
        database: MemoryDVDatabaseAdapter(),
      ),
      policy: const DVOffline(
        strategy: DVConflict.lastWriteWins,
        maxMutations: 3,
      ),
    );
    await store.ensureSchema();
    for (int index = 0; index < 3; index++) {
      await store.write(<String, Object?>{'id': 'o$index'});
    }
    await expectLater(
      store.write(<String, Object?>{'id': 'o3'}),
      throwsA(isA<DVOfflineQueueFullError>()),
    );
  });
}
