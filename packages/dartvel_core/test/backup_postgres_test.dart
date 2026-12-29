// A PostgreSQL backup taken with pg_dump, checked, and put back beside the
// live database before it is switched in -- against a real server.
//
// Runs only when DARTVEL_TEST_PG_CONTAINER names a running PostgreSQL
// container whose tools are reached with `docker exec`, and
// DARTVEL_TEST_PG_DIR is a folder mounted into it at the same path, so the
// dump pg_dump writes is the file the backup hashes.
@Tags(<String>['live'])
library;

import 'dart:io';
import 'dart:io' as io show Platform;

import 'package:dartvel_core/dartvel.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final String? _container = io.Platform.environment['DARTVEL_TEST_PG_CONTAINER'];
final String? _shared = io.Platform.environment['DARTVEL_TEST_PG_DIR'];

Future<ProcessResult> _inContainer(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
}) =>
    Process.run('docker', <String>[
      'exec',
      for (final MapEntry<String, String> e
          in (environment ?? const <String, String>{}).entries) ...<String>[
        '-e',
        '${e.key}=${e.value}',
      ],
      _container!,
      executable,
      ...arguments,
    ]);

Future<String> _psql(String database, String sql) async {
  final ProcessResult r = await _inContainer('psql', <String>[
    '--host=127.0.0.1',
    '--username=postgres',
    '--dbname=$database',
    '--no-psqlrc',
    '--tuples-only',
    '--no-align',
    '--set=ON_ERROR_STOP=1',
    '--command=$sql',
  ], environment: <String, String>{'PGPASSWORD': 'backup-test'});
  if (r.exitCode != 0) fail('psql: ${r.stderr}');
  return '${r.stdout}'.trim();
}

void main() {
  final bool available = _container != null && _shared != null;

  late Directory dir;
  late DVBackups backups;
  const DVDatabaseConnection connection = DVDatabaseConnection(
    engine: DVDatabaseEngine.postgres,
    database: 'shop',
    host: '127.0.0.1',
    port: 5432,
    user: 'postgres',
    password: 'backup-test',
    sslMode: DVSslMode.disable,
  );

  setUp(() async {
    if (!available) return;
    dir = Directory(_shared!).createTempSync('pg_backup_');
    await _psql('postgres', 'DROP DATABASE IF EXISTS shop');
    await _psql('postgres', 'DROP DATABASE IF EXISTS shop_dvbefore');
    await _psql('postgres', 'CREATE DATABASE shop');
    await _psql('shop', 'CREATE TABLE orders (id text primary key, total int)');
    await _psql('shop',
        "INSERT INTO orders SELECT 'o' || g, g * 7 FROM generate_series(1, 200) g");
    backups = DVBackups(
      directory: p.join(dir.path, 'backups'),
      database: connection,
      run: _inContainer,
    );
  });

  tearDown(() async {
    if (!available) return;
    dir.deleteSync(recursive: true);
  });

  test('pg_dump backup restores the exact rows, beside the live database first',
      () async {
    final String before = await _psql('shop', 'SELECT id, total FROM orders ORDER BY id');
    final DVBackupSnapshot snapshot = await backups.create();
    expect(snapshot.database?.engine, DVDatabaseEngine.postgres);

    final DVBackupCheck check = await backups.verify(snapshot.id);
    expect(check.ok, isTrue, reason: check.problems.join('\n'));
    // The throwaway copy verify restored into is gone.
    expect(await _psql('postgres',
        "SELECT count(*) FROM pg_database WHERE datname = 'shop_dvverify'"), '0');

    await _psql('shop', "DELETE FROM orders WHERE id <> 'o1'");
    await _psql('shop', 'UPDATE orders SET total = -1');

    final DVBackupRestore restore = await backups.restore(snapshot.id);
    expect(restore.switched, isTrue);
    expect(await _psql('shop', 'SELECT id, total FROM orders ORDER BY id'), before);
    // What was live is kept, renamed, not dropped.
    expect(await _psql('shop_dvbefore', 'SELECT count(*) FROM orders'), '1');
  }, skip: available ? false : 'Set DARTVEL_TEST_PG_CONTAINER and DARTVEL_TEST_PG_DIR.');

  test('a dump that does not restore fails verify and is never put back',
      () async {
    final DVBackupSnapshot snapshot = await backups.create();
    final File dump = File(p.join(backups.directory, snapshot.id, 'database.pgdump'));
    // pg_dump wrote it as the container's user; replaced, not edited.
    dump.deleteSync();
    dump.writeAsStringSync('not a dump');
    final DVBackupCheck check = await backups.verify(snapshot.id);
    expect(check.ok, isFalse);
    await expectLater(backups.restore(snapshot.id), throwsA(isA<DVBackupException>()));
    expect(await _psql('shop', 'SELECT count(*) FROM orders'), '200');
  }, skip: available ? false : 'Set DARTVEL_TEST_PG_CONTAINER and DARTVEL_TEST_PG_DIR.');
}
