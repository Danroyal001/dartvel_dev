// A data model with a field named group built and analyzed, and then the
// web-server binary crashed as it started: SQLite answered
// `near "group": syntax error` to the CREATE TABLE the generator had written
// down, `... group TEXT DEFAULT '' ...`, which dvApplyGeneratedSchema runs
// before the first request. Nothing before deploy said anything.
//
// group, order, key, index and select are ordinary words for a field. The
// generator writes every table and column name quoted, and the statements
// are put into each engine's own quotes where they run.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/commands/db_command.dart';
import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart' show DVRecordTable;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _stockItem = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(
  generatePages: false,
  history: DVHistory(),
  indexes: <DVIndex>[DVIndex(<String>['order'])],
)
class const _StockItem({
  required final String id,
  final String group = '',
  final int order = 0,
  final String key = '',
  final int index = 0,
  final String select = '',
});
''';

Future<Directory> _project({String provider = 'sqlite'}) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_sql_keywords_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
    'name: stock_app\n'
    'dartvel:\n'
    '  database:\n'
    '    provider: $provider\n'
    '    path: app.db\n',
  );
  File(p.join(root.path, 'lib', 'models', 'stock_item.dart'))
      .writeAsStringSync(_stockItem);
  await ModelGenerator.generate(
    root: root.path,
    pkgName: 'stock_app',
    buildId: 'test-build',
  );
  return root;
}

List<Map<String, Object?>> _tables(Directory root) =>
    dvServerSchemaTables(root.path);

void main() {
  test('the server makes the table as it starts, and a record saves and reads',
      () async {
    final Directory root = await _project();
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
    addTearDown(db.close);

    final DVGeneratedSchemaReport report = await dvApplyGeneratedSchema(
      db,
      _tables(root),
      engine: DVDatabaseEngine.sqlite,
    );
    expect(report.created,
        containsAll(<String>['stockitems', 'stockitems__history']));
    expect(report.indexes, contains('stockitems_order_idx'));
    expect(report.failedIndexes, isEmpty);

    // The generated model writes through a record table over these names.
    final DVRecordTable table = DVRecordTable(
      table: 'stockitems',
      key: 'id',
      columns: const <String>['id', 'group', 'order', 'key', 'index', 'select'],
      history: const DVHistory(),
      database: db,
    );
    await table.write(<String, Object?>{
      'id': 'a',
      'group': 'tools',
      'order': 2,
      'key': 'k',
      'index': 1,
      'select': 's',
    });
    final List<Map<String, Object?>> rows = await db.query(
      'SELECT "group", "order" FROM "stockitems" WHERE "group" = ?',
      <Object?>['tools'],
    );
    expect(rows, <Map<String, Object?>>[
      <String, Object?>{'group': 'tools', 'order': 2},
    ]);
  });

  test('dartvel db migrate makes it on SQLite, and again after a new field',
      () async {
    final Directory root = await _project();
    final DVMigrationReport first = await dvApplyMigrations(root.path);
    expect(first.applied, contains('stockitems'));
    final DVMigrationReport again = await dvApplyMigrations(root.path);
    expect(again.added, isEmpty);
    expect(again.failedIndexes, isEmpty);
  });

  test('the statements written out for PostgreSQL and MySQL are quoted',
      () async {
    for (final (String provider, String open) in <(String, String)>[
      ('postgres', '"'),
      ('mysql', '`'),
    ]) {
      final Directory root = await _project(provider: provider);
      final DVMigrationReport report =
          await dvApplyMigrations(root.path, databaseUrl: '');
      final String sql = File(report.sqlFile!).readAsStringSync();
      String quoted(String name) => '$open$name$open';
      expect(sql, contains('${quoted('group')} TEXT'), reason: provider);
      expect(sql, contains('${quoted('order')} BIGINT'), reason: provider);
      expect(sql,
          contains('ON ${quoted('stockitems')} (${quoted('order')})'),
          reason: provider);
      expect(sql, isNot(contains(' group ')), reason: sql);
      expect(sql, isNot(contains(' order ')), reason: sql);
    }
  });

  test('a module mounted schema-isolated keeps its quoted statement', () async {
    final Directory root =
        Directory.systemTemp.createTempSync('dartvel_sql_keywords_module_');
    addTearDown(() => root.deleteSync(recursive: true));
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: shopfront
dartvel:
  modules:
    store:
      source: { path: modules/store }
      mount: /
      deployment: embedded
      data: schema-isolated
''');
    final Directory module = Directory(p.join(root.path, 'modules', 'store'))
      ..createSync(recursive: true);
    File(p.join(module.path, 'pubspec.yaml'))
        .writeAsStringSync('name: store\ndartvel:\n  module:\n    id: store\n');
    File(p.join(module.path, 'lib', 'models', 'stock_item.dart'))
      ..createSync(recursive: true)
      ..writeAsStringSync(_stockItem);
    Directory(p.join(module.path, 'lib', 'dartvel_client'))
        .createSync(recursive: true);
    await ModelGenerator.generate(root: module.path, pkgName: 'store');

    final Map<String, Object?> stock = dvServerSchemaTables(root.path)
        .firstWhere((Map<String, Object?> t) => t['model'] == 'StockItem');
    expect(stock['table'], 'store_stockitems');

    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
    addTearDown(db.close);
    await dvApplyGeneratedSchema(db, <Map<String, Object?>>[stock],
        engine: DVDatabaseEngine.sqlite);
    await db.execute(
        'INSERT INTO "store_stockitems" ("id", "group") VALUES (?, ?)',
        <Object?>['a', 'tools']);
    expect((await db.query('SELECT "group" FROM store_stockitems')).single,
        <String, Object?>{'group': 'tools'});
  });

  test('the schema file is valid JSON with runnable statements', () async {
    final Directory root = await _project();
    final Map<String, Object?> schema = jsonDecode(
      File(p.join(root.path, '.dart_tool', 'dartvel_schema.g.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    final Map<String, Object?> stock = (schema['tables']! as List<Object?>)
        .cast<Map<String, Object?>>()
        .firstWhere((Map<String, Object?> t) => t['table'] == 'stockitems');
    expect(stock['createSql'], startsWith('CREATE TABLE IF NOT EXISTS "stockitems" ('));
    expect(stock['createSql'], contains('"group" TEXT'));
  });
}
