// `dartvel db migrate` said it had migrated and had touched no database.
//
// It discovered the local schema, printed "[+] Migrated table: orders" for
// each one and "Migration complete. N tables synced successfully", and then
// wrote a JSON snapshot. No statement was ever executed. The generated
// `createTableSql` -- one per model, correct, carrying the tenant column --
// was called by nothing anywhere in the repository, and the index said
// "dartvel db migrate creates those tables under the same names".
//
// Two halves, and they have to arrive together. The generator writes the
// statements down where something other than Dart can read them, and the
// command runs them. Written by the generator rather than rebuilt here,
// because a second parser deciding what a table's columns are is how the
// migration comes to create one table and the queries to read another.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/commands/db_command.dart';
import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:dartvel_core/dartvel.dart'
    show DVHistory, SqliteDVDatabaseAdapter;
import 'package:dartvel_core/framework.dart' show DVRecord, DVRecordTable;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _order = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(tenantScoped: true)
class _Order {
  final String id;
  final String total;
  const _Order({required this.id, required this.total});
}
''';

Future<Directory> _project(String model) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_migrate_');
  Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
  Directory(
    p.join(root.path, 'lib', 'dartvel_client'),
  ).createSync(recursive: true);
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
    'name: migrate_app\n'
    'dartvel:\n'
    '  database:\n'
    '    provider: sqlite\n'
    '    path: app.db\n',
  );
  File(p.join(root.path, 'lib', 'models', 'order.dart'))
      .writeAsStringSync(model);
  await ModelGenerator.generate(
    root: root.path,
    pkgName: 'migrate_app',
    buildId: 'test-build',
  );
  return root;
}

void main() {
  group('the generator writes the statements down', () {
    test('one per model, with the columns the queries use', () async {
      final Directory root = await _project(_order);
      addTearDown(() => root.deleteSync(recursive: true));

      final File artifact = File(
        p.join(root.path, '.dart_tool', 'dartvel_schema.g.json'),
      );
      expect(artifact.existsSync(), isTrue);

      final Map<String, Object?> schema =
          jsonDecode(artifact.readAsStringSync()) as Map<String, Object?>;
      final List<Object?> tables = schema['tables']! as List<Object?>;
      final Map<String, Object?> orders =
          tables.first as Map<String, Object?>;

      expect(orders['table'], 'orders');
      expect(orders['model'], 'Order');
      expect(orders['tenantScoped'], isTrue);
      // The tenant column is in the statement, or the migration creates a
      // table every generated query then fails against.
      expect(orders['createSql'], contains('dv_tenant'));
      expect(orders['createSql'], startsWith('CREATE TABLE IF NOT EXISTS'));
      expect(
        (orders['columns']! as List<Object?>).cast<String>(),
        containsAll(<String>['dv_tenant', 'id', 'total']),
      );
    });

    test('the columns are the ones the model itself carries', () async {
      // Two sources for one table is how the migration creates one shape and
      // the queries read another, and neither side would notice.
      //
      // The two statements are not the same string, and should not be: the
      // model resolves its table name at run time, because under
      // schemaPerTenant that name depends on which tenant is asking. What
      // has to agree is the columns, which is what a query names and what a
      // CREATE TABLE provides.
      final Directory root = await _project(_order);
      addTearDown(() => root.deleteSync(recursive: true));

      final String models = File(
        p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'),
      ).readAsStringSync();
      final Map<String, Object?> schema = jsonDecode(
        File(p.join(root.path, '.dart_tool', 'dartvel_schema.g.json'))
            .readAsStringSync(),
      ) as Map<String, Object?>;
      final Map<String, Object?> orders =
          (schema['tables']! as List<Object?>).first as Map<String, Object?>;
      final String createSql = orders['createSql']! as String;
      final List<String> columns =
          (orders['columns']! as List<Object?>).cast<String>();

      // The migration statement is runnable SQL, not a Dart interpolation.
      expect(createSql, isNot(contains('\$')));
      expect(createSql, contains('CREATE TABLE IF NOT EXISTS "orders" ('));
      for (final String column in columns) {
        expect(createSql, contains('"$column" '));
        expect(models, contains(column));
      }
      // And the model's own statement resolves its name for the tenant
      // rather than writing it in.
      expect(models, contains("dvTenantTable('orders')"));
    });
  });

  group('migrate runs them', () {
    test('the table is there afterwards, with its columns', () async {
      final Directory root = await _project(_order);
      addTearDown(() => root.deleteSync(recursive: true));

      final DVMigrationReport report = await dvApplyMigrations(root.path);

      expect(report.applied, contains('orders'));
      expect(report.skippedReason, isNull);

      final List<String> columns = await dvSqliteColumns(
        p.join(root.path, 'app.db'),
        'orders',
      );
      expect(columns, containsAll(<String>['dv_tenant', 'id', 'total']));
    });

    test('running it twice is not an error', () async {
      // A migration somebody runs on every deploy has to be safe to run on
      // every deploy.
      final Directory root = await _project(_order);
      addTearDown(() => root.deleteSync(recursive: true));

      await dvApplyMigrations(root.path);
      final DVMigrationReport again = await dvApplyMigrations(root.path);

      expect(again.applied, contains('orders'));
    });

    test('a provider it cannot reach is said, not claimed', () async {
      // The failure this whole change exists to remove: reporting success
      // for work that did not happen. The CLI has no connection to a managed
      // Postgres, and saying so with the statements to run is worth more
      // than a green line.
      final Directory root = await _project(_order);
      addTearDown(() => root.deleteSync(recursive: true));
      File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
        'name: migrate_app\n'
        'dartvel:\n'
        '  database:\n'
        '    provider: postgres\n',
      );

      final DVMigrationReport report = await dvApplyMigrations(root.path);

      expect(report.applied, isEmpty);
      expect(report.skippedReason, contains('postgres'));
      // With the statements written out, so there is something to run.
      expect(
        File(p.join(root.path, '.dart_tool', 'dartvel_migration.sql'))
            .existsSync(),
        isTrue,
      );
    });

    test('a project with no models migrates nothing and says so', () async {
      final Directory root =
          await Directory.systemTemp.createTemp('dartvel_migrate_empty_');
      addTearDown(() => root.deleteSync(recursive: true));
      Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
      File(p.join(root.path, 'pubspec.yaml'))
          .writeAsStringSync('name: empty_app\n');

      final DVMigrationReport report = await dvApplyMigrations(root.path);

      expect(report.applied, isEmpty);
      expect(report.skippedReason, isNull);
    });
  });

  group('a table that already exists', () {
    // CREATE TABLE IF NOT EXISTS is a no-op against a table that is already
    // there, so a model that gained a column since the table was made never
    // gets it, and every query naming that column fails against a database
    // the migration has just reported as migrated.
    const String unscoped = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Order {
  final String id;
  final String total;
  const _Order({required this.id, required this.total});
}
''';

    Future<Directory> migratedThenScoped({int rows = 0}) async {
      final Directory root = await _project(unscoped);
      await dvApplyMigrations(root.path);
      for (int i = 0; i < rows; i++) {
        await dvSqliteExecute(
          p.join(root.path, 'app.db'),
          "INSERT INTO orders (id, total) VALUES ('$i', '10')",
        );
      }
      // The model gains the annotation after the table exists, which is the
      // whole case: a deployment turning multi-tenancy on.
      File(p.join(root.path, 'lib', 'models', 'order.dart'))
          .writeAsStringSync(_order);
      await ModelGenerator.generate(
        root: root.path,
        pkgName: 'migrate_app',
        buildId: 'test-build-2',
      );
      return root;
    }

    test('an added column reaches an empty table', () async {
      final Directory root = await migratedThenScoped();
      addTearDown(() => root.deleteSync(recursive: true));

      final DVMigrationReport report = await dvApplyMigrations(root.path);

      expect(report.added, contains('orders.dv_tenant'));
      expect(
        await dvSqliteColumns(p.join(root.path, 'app.db'), 'orders'),
        contains('dv_tenant'),
      );
    });

    test('a table with rows is refused until somebody says whose they are',
        () async {
      // The rows were written before the column existed, so they belong to
      // no tenant -- and a predicate on every read hides all of them from
      // everybody. That is not a smaller version of the feature: the table
      // reads as empty, which looks like data loss and is indistinguishable
      // from it until somebody checks.
      final Directory root = await migratedThenScoped(rows: 3);
      addTearDown(() => root.deleteSync(recursive: true));

      final DVMigrationReport report = await dvApplyMigrations(root.path);

      expect(report.needsTenant, contains('orders'));
      expect(report.added, isNot(contains('orders.dv_tenant')));
      // Nothing altered, so the application on the old code still works.
      expect(
        await dvSqliteColumns(p.join(root.path, 'app.db'), 'orders'),
        isNot(contains('dv_tenant')),
      );
    });

    test('naming the tenant migrates the rows to it', () async {
      final Directory root = await migratedThenScoped(rows: 3);
      addTearDown(() => root.deleteSync(recursive: true));

      final DVMigrationReport report =
          await dvApplyMigrations(root.path, tenant: 'acme');

      expect(report.needsTenant, isEmpty);
      expect(report.added, contains('orders.dv_tenant'));
      expect(
        await dvSqliteRows(
          p.join(root.path, 'app.db'),
          "SELECT COUNT(*) AS n FROM orders WHERE dv_tenant = 'acme'",
        ),
        <Map<String, Object?>>[
          <String, Object?>{'n': 3},
        ],
      );
    });

    test('orphaning them is possible and has to be asked for', () async {
      // A deployment whose existing rows genuinely belong to nobody -- a
      // staging database, a table being emptied -- can say so. What it
      // cannot do is have that happen by default.
      final Directory root = await migratedThenScoped(rows: 3);
      addTearDown(() => root.deleteSync(recursive: true));

      final DVMigrationReport report =
          await dvApplyMigrations(root.path, orphanExistingRows: true);

      expect(report.needsTenant, isEmpty);
      expect(report.added, contains('orders.dv_tenant'));
      expect(
        await dvSqliteRows(
          p.join(root.path, 'app.db'),
          'SELECT COUNT(*) AS n FROM orders WHERE dv_tenant IS NULL',
        ),
        <Map<String, Object?>>[
          <String, Object?>{'n': 3},
        ],
      );
    });

    test('an ordinary added column needs no permission', () async {
      // Only the tenant column hides rows. A new field is null on the old
      // ones, which is what adding a field means.
      final Directory root = await _project(_order);
      addTearDown(() => root.deleteSync(recursive: true));
      await dvApplyMigrations(root.path);
      await dvSqliteExecute(
        p.join(root.path, 'app.db'),
        "INSERT INTO orders (dv_tenant, id, total) VALUES ('acme', '1', '10')",
      );

      File(p.join(root.path, 'lib', 'models', 'order.dart'))
          .writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel(tenantScoped: true)
class _Order {
  final String id;
  final String total;
  final String note;
  const _Order({required this.id, required this.total, required this.note});
}
''');
      await ModelGenerator.generate(
        root: root.path,
        pkgName: 'migrate_app',
        buildId: 'test-build-3',
      );

      final DVMigrationReport report = await dvApplyMigrations(root.path);

      expect(report.added, contains('orders.note'));
      expect(report.needsTenant, isEmpty);
    });
  });

  _recordVersionGroup();
}

const String _plainOrder = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Order {
  final String id;
  final String total;
  const _Order({required this.id, required this.total});
}
''';

// The privacy walk, change capture, record history and a generated save all
// write a row only at the version they read. A table with no version column
// cannot be written that way at all, and one whose rows hold a NULL version
// is worse: `_dv_version = ?` never matches NULL, so every conditional write
// against those rows conflicts, and a sweep skips them for ever while
// reporting each run as contended.
void _recordVersionGroup() {
  group('record versions', () {
    test('a model keeping history gets the table its history is written to',
        () async {
      // Without it the first save of the model fails: the record table
      // writes the entry in the same step as the change, and a change whose
      // entry cannot be written is rolled back (DV-HISTORY-005).
      final Directory root = await _project('''
import 'package:dartvel_core/dartvel.dart';

@DVModel(history: DVHistory(keep: Duration(days: 30)))
class _Order {
  final String id;
  final String total;
  const _Order({required this.id, required this.total});
}
''');
      addTearDown(() => root.deleteSync(recursive: true));

      final DVMigrationReport report = await dvApplyMigrations(root.path);

      expect(report.applied, contains('orders__history'));
      final String file = p.join(root.path, 'app.db');
      expect(
        await dvSqliteColumns(file, 'orders__history'),
        <String>[
          'entry_id', 'record_key', 'record_version', 'actor', 'tenant',
          'transaction_id', 'occurred_at', 'changes', 'deleted', 'restored',
        ],
      );
      final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(file);
      addTearDown(db.close);
      final DVRecordTable orders = DVRecordTable(
        table: 'orders',
        key: 'id',
        columns: const <String>['id', 'total'],
        history: const DVHistory(keep: Duration(days: 30)),
        database: db,
      );
      await orders.write(<String, Object?>{'id': '1', 'total': '10'});
      expect(await orders.history('1'), hasLength(1));
    });

    test('a model keeping no history gets no history table', () async {
      final Directory root = await _project(_plainOrder);
      addTearDown(() => root.deleteSync(recursive: true));
      final DVMigrationReport report = await dvApplyMigrations(root.path);
      expect(report.applied, isNot(contains('orders__history')));
    });

    test(
        'the statements written for PostgreSQL add the version to a table '
        'that is already there', () async {
      // CREATE TABLE IF NOT EXISTS changes nothing on an existing table, so
      // a file holding only that would leave production unerasable.
      final Directory root = await _project(_plainOrder);
      addTearDown(() => root.deleteSync(recursive: true));
      File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
        'name: migrate_app\n'
        'dartvel:\n'
        '  database:\n'
        '    provider: postgres\n',
      );

      await dvApplyMigrations(root.path);

      final String sql = File(
        p.join(root.path, '.dart_tool', 'dartvel_migration.sql'),
      ).readAsStringSync();
      expect(
        sql,
        contains('ALTER TABLE "orders" ADD COLUMN IF NOT EXISTS "_dv_version" '
            'INTEGER NOT NULL DEFAULT 1;'),
      );
      expect(
        sql,
        contains('ALTER TABLE "orders" ADD COLUMN IF NOT EXISTS "_dv_deleted_at" '
            'TEXT;'),
      );
    });

    test('a generated table carries the record table\'s bookkeeping columns',
        () async {
      final Directory root = await _project(_plainOrder);
      addTearDown(() => root.deleteSync(recursive: true));

      final Map<String, Object?> orders = ((jsonDecode(
        File(p.join(root.path, '.dart_tool', 'dartvel_schema.g.json'))
            .readAsStringSync(),
      ) as Map<String, Object?>)['tables']! as List<Object?>)
          .first as Map<String, Object?>;
      expect((orders['columns']! as List<Object?>).cast<String>(),
          containsAll(<String>['_dv_version', '_dv_deleted_at']));
      expect(orders['createSql'],
          contains('"_dv_version" INTEGER NOT NULL DEFAULT 1'));

      await dvApplyMigrations(root.path);
      expect(
        await dvSqliteColumns(p.join(root.path, 'app.db'), 'orders'),
        containsAll(<String>['_dv_version', '_dv_deleted_at']),
      );
    });

    test(
        'rows written before the column existed are at version one, and a '
        'conditional write matches them', () async {
      final Directory root = await _project(_plainOrder);
      addTearDown(() => root.deleteSync(recursive: true));
      final String file = p.join(root.path, 'app.db');
      // The table the generator created before this change.
      await dvSqliteExecute(file, 'CREATE TABLE orders (id TEXT, total TEXT)');
      for (int i = 0; i < 3; i++) {
        await dvSqliteExecute(
            file, "INSERT INTO orders (id, total) VALUES ('$i', '10')");
      }

      final DVMigrationReport report = await dvApplyMigrations(root.path);

      expect(report.added,
          containsAll(<String>['orders._dv_version', 'orders._dv_deleted_at']));
      expect(
        await dvSqliteRows(file,
            'SELECT COUNT(*) AS n FROM orders WHERE _dv_version = 1'),
        <Map<String, Object?>>[
          <String, Object?>{'n': 3},
        ],
      );

      final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(file);
      addTearDown(db.close);
      final DVRecordTable table = DVRecordTable(
        table: 'orders',
        key: 'id',
        columns: const <String>['id', 'total'],
        database: db,
      );
      final DVRecord read = (await table.read('1'))!;
      expect(read.version, 1);
      final DVRecord written = (await table.write(
        <String, Object?>{'id': '1', 'total': '11'},
        base: read,
      ))
          .record;
      expect(written.version, 2);
    });
  });
}
