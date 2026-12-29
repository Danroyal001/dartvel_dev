// Backups of an application's database and files, and putting one back.
//
// The failures that matter are the quiet ones: a backup that reports success
// and cannot be restored; a restore that half-lands and leaves the live data
// neither the old nor the snapshot; a write-ahead log from the old database
// replayed onto the restored one; a copy whose bytes changed on disk and is
// restored anyway; a half-written snapshot listed as a backup; retention that
// deletes the only verified copy; and a restore staged for the next start that
// never switches in.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Every row of every table, in a stable order: what "identical data" means.
Future<String> dumpOf(String databaseFile) async {
  final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(databaseFile);
  try {
    final List<Map<String, Object?>> tables = await db.query(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name NOT LIKE 'sqlite_%' ORDER BY name",
    );
    final StringBuffer out = StringBuffer();
    for (final Map<String, Object?> table in tables) {
      final String name = '${table['name']}';
      out.writeln('# $name');
      for (final Map<String, Object?> row
          in await db.query('SELECT * FROM "$name" ORDER BY 1')) {
        out.writeln(jsonEncode(row));
      }
    }
    return out.toString();
  } finally {
    db.close();
  }
}

/// Every file under [root] and the hash of its bytes.
Map<String, String> filesOf(String root) {
  final Directory dir = Directory(root);
  if (!dir.existsSync()) return <String, String>{};
  return <String, String>{
    for (final FileSystemEntity entity in dir.listSync(recursive: true))
      if (entity is File)
        p.relative(entity.path, from: root).replaceAll(r'\', '/'):
            sha256.convert(entity.readAsBytesSync()).toString(),
  };
}

void main() {
  late Directory temp;
  late String dataDir;
  late String databaseFile;
  late String filesRoot;
  late String backupDir;
  late DateTime now;

  DVBackups backups({DVBackupSettings settings = const DVBackupSettings()}) =>
      DVBackups(
        directory: backupDir,
        database: DVDatabaseConnection(
          engine: DVDatabaseEngine.sqlite,
          database: databaseFile,
        ),
        files: DVLocalFileStorageAdapter(root: filesRoot),
        settings: settings,
        clock: () => now,
      );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('dv_backup_test_');
    dataDir = p.join(temp.path, 'data');
    databaseFile = p.join(dataDir, 'data.db');
    filesRoot = p.join(dataDir, 'files');
    backupDir = p.join(temp.path, 'backups');
    now = DateTime.utc(2026, 12, 28, 3);
    Directory(dataDir).createSync(recursive: true);
    // The live database, in WAL mode as the server opens it, holding rows in
    // its log that a plain file copy would miss.
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(databaseFile);
    await db.execute('CREATE TABLE orders (id TEXT PRIMARY KEY, total INTEGER)');
    for (int i = 0; i < 50; i++) {
      await db.execute('INSERT INTO orders VALUES (?, ?)', <Object?>['o$i', i * 7]);
    }
    db.close();
    final DVLocalFileStorageAdapter files = DVLocalFileStorageAdapter(root: filesRoot);
    await files.put('avatars/ada.png', List<int>.generate(4096, (int i) => i % 251));
    await files.put('invoices/2026/0001.pdf', utf8.encode('%PDF invoice one'));
  });

  tearDown(() async {
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  test('a backup restored gives back exactly the data and files it took',
      () async {
    final String rowsBefore = await dumpOf(databaseFile);
    final Map<String, String> filesBefore = filesOf(filesRoot);

    final DVBackupSnapshot snapshot = await backups().create();
    expect(snapshot.database?.engine, DVDatabaseEngine.sqlite);
    expect(snapshot.files.map((DVBackupEntry e) => e.path),
        unorderedEquals(<String>['avatars/ada.png', 'invoices/2026/0001.pdf']));

    // Life goes on after the backup: rows change, a file is replaced, one is
    // added, one is removed.
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(databaseFile);
    await db.execute('DELETE FROM orders WHERE id = ?', <Object?>['o3']);
    await db.execute('UPDATE orders SET total = 0');
    await db.execute('INSERT INTO orders VALUES (?, ?)', <Object?>['late', 1]);
    db.close();
    final DVLocalFileStorageAdapter files = DVLocalFileStorageAdapter(root: filesRoot);
    await files.put('avatars/ada.png', utf8.encode('replaced'));
    await files.put('avatars/new.png', utf8.encode('new'));
    await files.delete('invoices/2026/0001.pdf');
    expect(await dumpOf(databaseFile), isNot(rowsBefore));

    now = now.add(const Duration(hours: 1));
    final DVBackupRestore restore = await backups().restore(snapshot.id);
    expect(restore.switched, isTrue);

    expect(await dumpOf(databaseFile), rowsBefore);
    expect(filesOf(filesRoot), filesBefore);
    // What was live is kept beside it, not destroyed.
    expect(File('$databaseFile.before-restore').existsSync(), isTrue);
  });

  test('the backup holds rows still in the write-ahead log', () async {
    // A connection left open keeps its writes in data.db-wal; a copy of
    // data.db alone would not have them.
    final SqliteDVDatabaseAdapter open = SqliteDVDatabaseAdapter.file(databaseFile);
    await open.execute('INSERT INTO orders VALUES (?, ?)', <Object?>['in-wal', 99]);
    final String rows = await dumpOf(databaseFile);
    final DVBackupSnapshot snapshot = await backups().create();
    await open.execute('DELETE FROM orders');
    open.close();

    await backups().restore(snapshot.id);
    expect(await dumpOf(databaseFile), rows);
    expect(await dumpOf(databaseFile), contains('in-wal'));
  });

  test('the old write-ahead log is not replayed onto the restored database',
      () async {
    final DVBackupSnapshot snapshot = await backups().create();
    final String rows = await dumpOf(databaseFile);
    final SqliteDVDatabaseAdapter open = SqliteDVDatabaseAdapter.file(databaseFile);
    await open.execute('INSERT INTO orders VALUES (?, ?)', <Object?>['after', 1]);
    // Left open, so its log is on disk beside the file at restore time.
    expect(File('$databaseFile-wal').existsSync(), isTrue);
    await backups().restore(snapshot.id);
    open.close();
    expect(await dumpOf(databaseFile), rows);
  });

  test('verify checks every byte and restores a test copy', () async {
    final DVBackupSnapshot snapshot = await backups().create();
    final DVBackupCheck ok = await backups().verify(snapshot.id);
    expect(ok.ok, isTrue, reason: ok.problems.join('\n'));
    expect(backups().lastVerifiedRestore, now);

    // One byte of a stored file changes on disk.
    final File stored = File(p.join(backupDir, snapshot.id, 'files', 'avatars', 'ada.png'));
    final List<int> bytes = stored.readAsBytesSync();
    bytes[10] = bytes[10] ^ 0xff;
    stored.writeAsBytesSync(bytes);

    final DVBackupCheck bad = await backups().verify(snapshot.id);
    expect(bad.ok, isFalse);
    expect(bad.problems.single, contains('avatars/ada.png'));
    // A copy that does not match is never put back.
    await expectLater(backups().restore(snapshot.id), throwsA(isA<DVBackupException>()));
    expect(filesOf(filesRoot)['avatars/ada.png'], isNot(sha256.convert(bytes).toString()));
  });

  test('a database copy that does not open as a database fails verify',
      () async {
    final DVBackupSnapshot snapshot = await backups().create();
    final File copy = File(p.join(backupDir, snapshot.id, snapshot.database!.path));
    copy.writeAsBytesSync(utf8.encode('not a database'));
    // The manifest is rewritten to match, as if the copy had been bad from
    // the start: the hash alone cannot catch that, the test restore must.
    final File manifest = File(p.join(backupDir, snapshot.id, 'manifest.json'));
    final Map<String, Object?> json =
        (jsonDecode(manifest.readAsStringSync()) as Map).cast<String, Object?>();
    final Map<String, Object?> database =
        (json['database']! as Map).cast<String, Object?>();
    database['sha256'] = sha256.convert(copy.readAsBytesSync()).toString();
    database['size'] = copy.lengthSync();
    json['database'] = database;
    manifest.writeAsStringSync(jsonEncode(json));

    final DVBackupCheck check = await backups().verify(snapshot.id);
    expect(check.ok, isFalse);
    expect(backups().lastVerifiedRestore, isNull);
  });

  test('a snapshot that died half way is not listed', () async {
    await backups().create();
    Directory(p.join(backupDir, '.20261228T020000000Z.partial')).createSync();
    Directory(p.join(backupDir, 'not-a-backup')).createSync();
    expect((await backups().list()).length, 1);
  });

  test('list is newest first and says what each holds', () async {
    final DVBackupSnapshot first = await backups().create();
    now = now.add(const Duration(days: 1));
    final DVBackupSnapshot second = await backups().create();
    final List<DVBackupSnapshot> listed = await backups().list();
    expect(listed.map((DVBackupSnapshot s) => s.id), <String>[second.id, first.id]);
    expect(listed.first.createdAt, now);
    expect(listed.first.size, greaterThan(4096));
  });

  test('retention keeps the newest and never the last verified alone',
      () async {
    final List<String> ids = <String>[];
    for (int i = 0; i < 5; i++) {
      ids.add((await backups().create()).id);
      now = now.add(const Duration(days: 1));
    }
    final List<String> removed =
        await backups(settings: const DVBackupSettings(keep: 2)).prune();
    expect(removed, unorderedEquals(ids.sublist(0, 3)));
    expect((await backups().list()).map((DVBackupSnapshot s) => s.id),
        <String>[ids[4], ids[3]]);

    // An age limit removes what is older, but always leaves the newest one:
    // a server that was off for a month must not wake up with no backup.
    now = now.add(const Duration(days: 90));
    final List<String> aged = await backups(
      settings: const DVBackupSettings(keep: 10, maxAge: Duration(days: 30)),
    ).prune();
    expect(aged, <String>[ids[3]]);
    expect((await backups().list()).single.id, ids[4]);
  });

  test('a restore staged for the next start switches in when applied',
      () async {
    final String rows = await dumpOf(databaseFile);
    final Map<String, String> files = filesOf(filesRoot);
    final DVBackupSnapshot snapshot = await backups().create();
    final SqliteDVDatabaseAdapter open = SqliteDVDatabaseAdapter.file(databaseFile);
    await open.execute('DELETE FROM orders');
    open.close();
    await DVLocalFileStorageAdapter(root: filesRoot).put('extra.txt', <int>[1]);

    final DVBackupRestore staged =
        await backups().restore(snapshot.id, switchNow: false);
    expect(staged.switched, isFalse);
    // Nothing live has moved yet.
    expect(await dumpOf(databaseFile), isNot(rows));
    expect(backups().pendingRestore, snapshot.id);

    expect(await backups().applyPendingRestore(), snapshot.id);
    expect(await dumpOf(databaseFile), rows);
    expect(filesOf(filesRoot), files);
    expect(backups().pendingRestore, isNull);
    // Applying again is nothing to do.
    expect(await backups().applyPendingRestore(), isNull);
  });

  test('files on a store that is not a folder are put back object by object',
      () async {
    final DVMemoryFileStorageAdapter bucket = DVMemoryFileStorageAdapter();
    await bucket.put('a.txt', utf8.encode('one'));
    await bucket.put('b/c.txt', utf8.encode('two'));
    final DVBackups withBucket = DVBackups(
      directory: backupDir,
      files: bucket,
      clock: () => now,
    );
    final DVBackupSnapshot snapshot = await withBucket.create();
    expect(snapshot.database, isNull);
    await bucket.put('a.txt', utf8.encode('changed'));
    await bucket.put('d.txt', utf8.encode('new'));
    await withBucket.restore(snapshot.id);
    expect(await bucket.list(), <String>['a.txt', 'b/c.txt']);
    expect(utf8.decode(await bucket.get('a.txt')), 'one');
  });

  test('backups kept inside the files folder are not backed up into themselves',
      () async {
    final DVBackups inside = DVBackups(
      directory: p.join(filesRoot, '.backups'),
      files: DVLocalFileStorageAdapter(root: filesRoot),
      clock: () => now,
    );
    await inside.create();
    now = now.add(const Duration(minutes: 1));
    final DVBackupSnapshot second = await inside.create();
    expect(second.files.map((DVBackupEntry e) => e.path),
        everyElement(isNot(startsWith('.backups'))));
  });

  test('an id that names no backup, or climbs out of the folder, is refused',
      () async {
    await expectLater(backups().restore('20990101T000000000Z'),
        throwsA(isA<DVBackupException>()));
    await expectLater(backups().verify('../data'),
        throwsA(isA<DVBackupException>()));
  });

  test('settings read from pubspec configuration', () {
    final DVBackupSettings settings = DVBackupSettings.fromConfig(
      <Object?, Object?>{'schedule': '30 2 * * *', 'keep': 14, 'max_age_days': 60},
    );
    expect(settings.schedule, '30 2 * * *');
    expect(settings.keep, 14);
    expect(settings.maxAge, const Duration(days: 60));
    expect(() => DVBackupSettings.fromConfig(<Object?, Object?>{'schedule': 'often'}),
        throwsFormatException);
    expect(() => DVBackupSettings.fromConfig(<Object?, Object?>{'keep': 0}),
        throwsFormatException);
  });
}
