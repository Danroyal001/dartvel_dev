// Studio's Backups screen: its own URL, a document with the backups in it,
// and the API it drives -- back up now, check, stage a restore, change the
// schedule -- with a staged restore switched in at the next start.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const DVAdminMount _mount = DVAdminMount(
  path: '/__studio',
  enabled: true,
  requiresAuth: true,
);

Request _request(String method, String path, {Object? json}) => Request(
  method: method,
  url: Uri.parse('http://localhost:8080$path'),
  headers: Headers(<String, String>{
    if (json != null) 'content-type': 'application/json',
    'x-dartvel-csrf-token': 'abcdefghijklmnopqrstuvwxyz012345',
  }),
  bodyStream: json == null
      ? const Stream<List<int>>.empty()
      : Stream<List<int>>.value(utf8.encode(jsonEncode(json))),
);

Future<Map<String, Object?>> _json(Response? response) async =>
    (jsonDecode(utf8.decode(await response!.body!.bytes())) as Map)
        .cast<String, Object?>();

Future<int> _count(String file) async {
  final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(file);
  try {
    final List<Map<String, Object?>> rows =
        await db.query('SELECT COUNT(*) AS n FROM notes');
    return (rows.single['n']! as num).toInt();
  } finally {
    db.close();
  }
}

void main() {
  late Directory temp;
  late String databaseFile;
  late String filesRoot;
  late DVAdminServer server;
  late SqliteDVDatabaseAdapter database;
  late DVDatabaseConnection connection;
  bool granted = true;

  setUp(() async {
    DVBackupRuntime.resetForTest();
    granted = true;
    temp = Directory.systemTemp.createTempSync('dartvel_studio_backups_');
    databaseFile = p.join(temp.path, 'data', 'data.db');
    filesRoot = p.join(temp.path, 'data', 'files');
    Directory(p.dirname(databaseFile)).createSync(recursive: true);
    connection = DVDatabaseConnection(
      engine: DVDatabaseEngine.sqlite,
      database: databaseFile,
    );
    database = SqliteDVDatabaseAdapter.file(databaseFile);
    await database.execute('CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT)');
    await database.execute("INSERT INTO notes (body) VALUES ('a'), ('b')");
    await DVLocalFileStorageAdapter(root: filesRoot).put('a.txt', <int>[1, 2]);
    DVBackupRuntime.install(
      connection: connection,
      database: database,
      environment: const <String, String>{},
      files: () => DVLocalFileStorageAdapter(root: filesRoot),
    );
    File(p.join(temp.path, 'index.html')).writeAsStringSync('<title>App</title>');
    server = DVAdminServer(
      mount: _mount,
      root: temp.path,
      webRoot: temp.path,
      authenticated: (Request _) async => granted,
      database: database,
    );
  });

  tearDown(() {
    database.close();
    DVBackupRuntime.resetForTest();
    temp.deleteSync(recursive: true);
  });

  test('the screen is listed, with its own URL and one per backup', () {
    expect(dvStudioScreens.map((DVStudioScreenSpec s) => s.id), contains('backups'));
    final DVStudioTarget? one = dvStudioTargetFor(
        '/__studio/backups/20261228T030000000Z', mount: '/__studio');
    expect(one?.screen.id, 'backups');
    expect(one?.objectName, '20261228T030000000Z');
  });

  test('back up now, list, check, stage a restore, switch it in at start',
      () async {
    final Response? created =
        await server.respond(_request('POST', '/__studio/api/backups'));
    expect(created?.status, 201);
    final String id = '${(await _json(created))['id']}';

    final Map<String, Object?> listed =
        await _json(await server.respond(_request('GET', '/__studio/api/backups')));
    expect(listed['available'], isTrue);
    expect((listed['backups']! as List).single, containsPair('id', id));
    // Taking a backup checks it restores.
    expect(listed['lastVerifiedRestore'], isNotNull);

    final Map<String, Object?> check = await _json(await server
        .respond(_request('POST', '/__studio/api/backups/$id/verify')));
    expect(check['ok'], isTrue);

    await database.execute('DELETE FROM notes');
    final Response? staged = await server
        .respond(_request('POST', '/__studio/api/backups/$id/restore'));
    expect(staged?.status, 200);
    expect((await _json(staged))['pendingRestore'], id);
    // Nothing live moved while the server has the database open.
    expect(await _count(databaseFile), 0);

    // The next start: the server's database is closed, the restore switches
    // in before anything opens it.
    database.close();
    expect(
      await DVBackupRuntime.finishPendingRestore(
        connection: connection,
        environment: const <String, String>{},
      ),
      id,
    );
    expect(await _count(databaseFile), 2);
    database = SqliteDVDatabaseAdapter.file(databaseFile);
  });

  test('the schedule and count are saved, and a bad schedule is refused',
      () async {
    final Response? saved = await server.respond(_request(
      'PUT',
      '/__studio/api/backups/settings',
      json: <String, Object?>{'schedule': '30 1 * * *', 'keep': 14, 'enabled': true},
    ));
    expect(saved?.status, 200);
    expect((await DVBackupRuntime.settings()).keep, 14);
    expect((await DVBackupRuntime.settings()).schedule, '30 1 * * *');

    final Response? bad = await server.respond(_request(
      'PUT',
      '/__studio/api/backups/settings',
      json: <String, Object?>{'schedule': 'whenever', 'keep': 14},
    ));
    expect(bad?.status, 400);
    expect((await DVBackupRuntime.settings()).schedule, '30 1 * * *');
  });

  test('a restart is refused without a supervisor to start the server again',
      () async {
    final Response? response =
        await server.respond(_request('POST', '/__studio/api/backups/restart'));
    expect(response?.status, 409);
  });

  test('a caller who may not open Studio gets nothing', () async {
    granted = false;
    final Response? response =
        await server.respond(_request('POST', '/__studio/api/backups'));
    expect(response?.status, isNot(201));
    expect(Directory(p.join(temp.path, 'data', 'backups')).existsSync(), isFalse);
  });

  test('the document lists the backups and the schedule as text', () async {
    await DVBackupRuntime.backUpNow();
    final DVStudioDocument document = dvStudioDocumentFor(
      DVStudioTarget(screen: dvStudioScreenFor('backups')!),
      mount: '/__studio',
      data: DVStudioProjectData(backups: await dvStudioBackupsReport()),
    );
    expect(document.html, contains('<caption>Backups</caption>'));
    expect(document.html, contains('Every day at 03:00'));
    expect(document.html, contains('Database and 1 file'));
    // Times as a person reads them, not as ISO strings.
    expect(document.html, isNot(matches(RegExp(r'T\d{2}:\d{2}:\d{2}'))));
    expect(document.html, contains(' UTC'));
    expect(document.html, contains('href="/__studio/backups/'));
  });

  test('the scheduled backup runs once per occurrence', () async {
    DateTime now = DateTime(2026, 12, 28, 2, 59, 50);
    final DVScheduler scheduler = DVBackupRuntime.schedules(clock: () => now)!;
    await DVBackupRuntime.syncSchedule(scheduler, now: now);
    now = now.add(const Duration(seconds: 5));
    await scheduler.tick();
    final DVBackups backups = await DVBackupRuntime.backups();
    expect(await backups.list(), isEmpty);
    now = now.add(const Duration(seconds: 15));
    await DVBackupRuntime.syncSchedule(scheduler, now: now);
    await scheduler.tick();
    await scheduler.tick();
    expect((await backups.list()).length, 1);
    expect(scheduler.failures, isEmpty);
  });

  test('a schedule saved in Studio is the one the scheduler follows', () async {
    DateTime now = DateTime(2026, 12, 28, 10, 0);
    final DVScheduler scheduler = DVBackupRuntime.schedules(clock: () => now)!;
    await DVBackupRuntime.syncSchedule(scheduler, now: now);
    await DVBackupRuntime.saveSettings(
        <String, Object?>{'schedule': '30 10 * * *', 'keep': 3, 'enabled': true});
    await DVBackupRuntime.syncSchedule(scheduler, now: now);
    now = DateTime(2026, 12, 28, 10, 30, 5);
    await scheduler.tick();
    expect((await (await DVBackupRuntime.backups()).list()).length, 1);

    await DVBackupRuntime.saveSettings(
        <String, Object?>{'schedule': '30 10 * * *', 'keep': 3, 'enabled': false});
    await DVBackupRuntime.syncSchedule(scheduler, now: now);
    expect(scheduler.names, isEmpty);
  });

  test('what a backup holds and when, in words a person reads', () {
    expect(dvBackupContents(<String, Object?>{'database': 'sqlite', 'files': 0}), 'Database');
    expect(dvBackupContents(<String, Object?>{'database': 'sqlite', 'files': 1}),
        'Database and 1 file');
    expect(dvBackupContents(<String, Object?>{'files': 2}), '2 files');
    expect(dvStudioMomentText('2026-12-29T01:38:57.000Z'), '2026-12-29 01:38 UTC');
    expect(dvStudioMomentText('not a time'), 'not a time');
  });
}
