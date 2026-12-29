// A MySQL or MariaDB backup taken with mysqldump, checked, and put back
// beside the live database before it is switched in -- against a real server.
//
// Runs only when DARTVEL_TEST_MYSQL_CONTAINER names a running MySQL or
// MariaDB container whose tools are reached with `docker exec`, and
// DARTVEL_TEST_MYSQL_DIR is a folder mounted into it at the same path.
@Tags(<String>['live'])
library;

import 'dart:io';
import 'dart:io' as io show Platform;

import 'package:dartvel_core/dartvel.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final String? _container = io.Platform.environment['DARTVEL_TEST_MYSQL_CONTAINER'];
final String? _shared = io.Platform.environment['DARTVEL_TEST_MYSQL_DIR'];

/// MariaDB 11 names its tools mariadb and mariadb-dump; the MySQL names are
/// the ones the backups call.
const Map<String, String> _tools = <String, String>{
  'mysql': 'mariadb',
  'mysqldump': 'mariadb-dump',
};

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
      _tools[executable] ?? executable,
      ...arguments,
    ]);

Future<String> _sql(String sql, {String? database}) async {
  final ProcessResult r = await _inContainer('mysql', <String>[
    '--host=127.0.0.1',
    '--port=3306',
    '--user=root',
    '--protocol=TCP',
    '--batch',
    '--skip-column-names',
    if (database != null) '--database=$database',
    '--execute=$sql',
  ], environment: <String, String>{'MYSQL_PWD': 'backup-test'});
  if (r.exitCode != 0) fail('mysql: ${r.stderr}');
  return '${r.stdout}'.trim();
}

void main() {
  final bool available = _container != null && _shared != null;
  const String skip = 'Set DARTVEL_TEST_MYSQL_CONTAINER and DARTVEL_TEST_MYSQL_DIR.';

  late Directory dir;
  late DVBackups backups;
  const DVDatabaseConnection connection = DVDatabaseConnection(
    engine: DVDatabaseEngine.mysql,
    database: 'shop',
    host: '127.0.0.1',
    port: 3306,
    user: 'root',
    password: 'backup-test',
  );

  setUp(() async {
    if (!available) return;
    dir = Directory(_shared!).createTempSync('mysql_backup_');
    await _sql('DROP DATABASE IF EXISTS shop');
    await _sql('DROP DATABASE IF EXISTS shop_dvbefore');
    await _sql('CREATE DATABASE shop');
    await _sql('CREATE TABLE orders (id VARCHAR(10) PRIMARY KEY, total INT)',
        database: 'shop');
    await _sql('CREATE TABLE notes (id INT PRIMARY KEY, body TEXT)', database: 'shop');
    for (int i = 1; i <= 50; i++) {
      await _sql("INSERT INTO orders VALUES ('o$i', ${i * 7})", database: 'shop');
    }
    await _sql("INSERT INTO notes VALUES (1, 'kept')", database: 'shop');
    backups = DVBackups(
      directory: p.join(dir.path, 'backups'),
      database: connection,
      run: _inContainer,
    );
  });

  tearDown(() {
    if (available) dir.deleteSync(recursive: true);
  });

  test('mysqldump backup restores the exact rows, beside the live database first',
      () async {
    final String orders = await _sql('SELECT id, total FROM orders ORDER BY id', database: 'shop');
    final DVBackupSnapshot snapshot = await backups.create();
    expect(snapshot.database?.engine, DVDatabaseEngine.mysql);
    final DVBackupCheck check = await backups.verify(snapshot.id);
    expect(check.ok, isTrue, reason: check.problems.join('\n'));
    expect(await _sql("SHOW DATABASES LIKE 'shop_dvverify'"), isEmpty);

    await _sql('DELETE FROM orders', database: 'shop');
    await _sql('DROP TABLE notes', database: 'shop');
    await _sql('CREATE TABLE added_later (id INT)', database: 'shop');

    await backups.restore(snapshot.id);
    expect(await _sql('SELECT id, total FROM orders ORDER BY id', database: 'shop'), orders);
    expect(await _sql('SELECT body FROM notes', database: 'shop'), 'kept');
    expect(await _sql("SHOW TABLES LIKE 'added_later'", database: 'shop'), isEmpty);
    // What was live is kept beside it.
    expect(await _sql("SHOW TABLES LIKE 'added_later'", database: 'shop_dvbefore'),
        'added_later');
  }, skip: available ? false : skip);
}
