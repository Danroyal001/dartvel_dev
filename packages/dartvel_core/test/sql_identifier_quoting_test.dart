// A data model field named with an SQL keyword built, analyzed and then
// crashed the web-server binary as it started: SQLite answered
// `near "group": syntax error` to
// `CREATE TABLE IF NOT EXISTS stockitems (..., group TEXT DEFAULT '', ...)`.
// A Dart field may be called anything Dart allows, and group, order, key,
// default, index and select are all ordinary words for a field. Every
// identifier the framework writes into SQL is quoted for the engine it is
// written for: double quotes on SQLite, PostgreSQL and the in-memory
// development database, backticks on MySQL.
//
// PostgreSQL folds an unquoted name to lower case and keeps a quoted one as
// written, so a table made by an earlier release from `itemGroup` has a
// column called `itemgroup`. Quoting `"itemGroup"` would name a column that
// is not there; quoting the folded name names the same column the unquoted
// one always did.
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

const List<String> _keywords = <String>[
  'group',
  'order',
  'key',
  'default',
  'index',
  'select',
];

const DVRecordShape _stock = DVRecordShape(
  collection: 'stockitems',
  key: 'id',
  fields: <String, DVFieldType>{
    'id': DVFieldType.text,
    'group': DVFieldType.text,
    'order': DVFieldType.integer,
    'key': DVFieldType.text,
    'default': DVFieldType.text,
    'index': DVFieldType.integer,
    'select': DVFieldType.text,
  },
  indexes: <DVRecordIndex>[
    DVRecordIndex(<String>['order']),
  ],
);

/// A database that records the SQL it was handed and answers nothing.
class _Recording implements DVDatabaseAdapter, DVSqlDialectAware {
  _Recording(this.sqlDialect);

  @override
  final DVSqlDialect sqlDialect;

  final List<String> sql = <String>[];

  @override
  Future<List<Map<String, Object?>>> query(String statement,
      [List<Object?>? values]) async {
    sql.add(statement);
    return const <Map<String, Object?>>[];
  }

  @override
  Future<int> execute(String statement, [List<Object?>? values]) async {
    sql.add(statement);
    return 1;
  }
}

Future<void> _recordsRoundTrip(DVDatabaseAdapter database) async {
  final DVSqlRecordAdapter records = DVSqlRecordAdapter(database);
  await records.ensure(_stock);
  for (final (String id, String group, int order) in <(String, String, int)>[
    ('a', 'tools', 3),
    ('b', 'food', 1),
    ('c', 'tools', 2),
  ]) {
    await records.insert('stockitems', <String, Object?>{
      'id': id,
      'group': group,
      'order': order,
      'key': 'k-$id',
      'default': 'd-$id',
      'index': order * 10,
      'select': 's-$id',
    });
  }
  expect(
    await records.update(
      'stockitems',
      <String, Object?>{'select': 'chosen', 'default': 'changed'},
      where: DVFilter.equals('key', 'k-c'),
    ),
    1,
  );

  final List<Map<String, Object?>> tools = await records.find(
    'stockitems',
    where: DVFilter.equals('group', 'tools'),
    orderBy: const <DVSort>[DVSort('order')],
    fields: const <String>['id', 'order', 'select', 'default'],
  );
  expect(<Object?>[for (final Map<String, Object?> r in tools) r['id']],
      <Object?>['c', 'a']);
  expect(tools.first['select'], 'chosen');
  expect(tools.first['default'], 'changed');
  expect(
    await records.count('stockitems',
        where: const DVFilter.compare('index', DVCompare.greater, 15)),
    2,
  );
  expect(
    await records.delete('stockitems', where: DVFilter.equals('group', 'food')),
    1,
  );
  expect(
    await records.count('stockitems', where: DVFilter.isNotNull('group')),
    2,
  );
}

void main() {
  group('an identifier is quoted for the engine', () {
    test('double quotes on SQLite and the development database', () {
      for (final DVSqlDialect dialect in <DVSqlDialect>[
        DVSqlDialect.sqlite,
        DVSqlDialect.standard,
      ]) {
        final DVSqlCompiler sql = DVSqlCompiler(dialect);
        expect(sql.identifier('group'), '"group"');
        expect(sql.identifier('itemGroup'), '"itemGroup"');
        expect(sql.table('tenant_a.order'), '"tenant_a"."order"');
      }
    });

    test('backticks on MySQL', () {
      const DVSqlCompiler sql = DVSqlCompiler(DVSqlDialect.mysql);
      expect(sql.identifier('group'), '`group`');
      expect(sql.table('tenant_a.order'), '`tenant_a`.`order`');
    });

    test('PostgreSQL names the column an unquoted name always folded to', () {
      const DVSqlCompiler sql = DVSqlCompiler(DVSqlDialect.postgres);
      expect(sql.identifier('group'), '"group"');
      expect(sql.identifier('itemGroup'), '"itemgroup"');
      expect(sql.table('Tenant_A.Orders'), '"tenant_a"."orders"');
    });

    test('a name that is not an identifier is still refused', () {
      for (final DVSqlDialect dialect in DVSqlDialect.values) {
        final DVSqlCompiler sql = DVSqlCompiler(dialect);
        expect(() => sql.identifier('a"b'), throwsArgumentError);
        expect(() => sql.identifier('a`b'), throwsArgumentError);
        expect(() => sql.identifier('x; DROP TABLE y'), throwsArgumentError);
        expect(() => sql.table('a.b.c'), throwsArgumentError);
      }
    });

    test('a filter and an order name their fields quoted', () {
      final DVFilter filter = DVFilter.all(<DVFilter>[
        DVFilter.equals('group', 'tools'),
        const DVFilter.isNull('default'),
        const DVFilter.inList('key', <Object?>['a']),
        const DVFilter.columns('index', DVCompare.less, 'order'),
        const DVFilter.text('select', DVTextMatch.contains, 'x'),
      ]);
      final Map<DVSqlDialect, String> quote = <DVSqlDialect, String>{
        DVSqlDialect.sqlite: '"',
        DVSqlDialect.postgres: '"',
        DVSqlDialect.standard: '"',
        DVSqlDialect.mysql: '`',
      };
      for (final MapEntry<DVSqlDialect, String> entry in quote.entries) {
        final DVSqlCompiler sql = DVSqlCompiler(entry.key);
        String quoted(String name) => '${entry.value}$name${entry.value}';
        final String where = sql.where(filter, <Object?>[]);
        for (final String name in <String>[
          'group',
          'default',
          'key',
          'index',
          'order',
          'select',
        ]) {
          expect(where, contains(quoted(name)), reason: '${entry.key}: $where');
        }
        expect(sql.orderBy(const <DVSort>[DVSort('order', descending: true)]),
            startsWith(' ORDER BY ${quoted('order')} DESC'));
      }
    });
  });

  group('the record operations', () {
    test('run on SQLite with fields named ${_keywords.join(', ')}', () async {
      final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
      addTearDown(db.close);
      await _recordsRoundTrip(db);
      final List<Map<String, Object?>> indexes =
          await db.query("PRAGMA index_list('stockitems')");
      expect(
        <Object?>[for (final Map<String, Object?> i in indexes) i['name']],
        contains('stockitems_order_idx'),
      );
    });

    test('on SQLite, a quoted column that is not there is an error', () async {
      // SQLite reads a double-quoted name that matches no column as a string
      // literal, for compatibility with MySQL 3. Quoted, `"group" = ?`
      // against a table without the column would compare the word group
      // with the value and answer no rows -- where the bare name failed.
      // The framework's connections turn that off.
      for (final SqliteDVDatabaseAdapter db in <SqliteDVDatabaseAdapter>[
        SqliteDVDatabaseAdapter.memory(),
        SqliteDVDatabaseAdapter.file(':memory:'),
      ]) {
        addTearDown(db.close);
        await db.execute('CREATE TABLE stockitems (id TEXT)');
        await db.execute("INSERT INTO stockitems (id) VALUES ('a')");
        await expectLater(
          db.query('SELECT * FROM "stockitems" WHERE "group" = ?',
              <Object?>['group']),
          throwsA(anything),
        );
      }
    });

    test('run on the development database with the same fields', () async {
      await _recordsRoundTrip(MemoryDVDatabaseAdapter());
    });

    test('add a field named order to a table that predates it', () async {
      final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
      addTearDown(db.close);
      await db.execute('CREATE TABLE stockitems (id VARCHAR(255) PRIMARY KEY)');
      await db.execute("INSERT INTO stockitems (id) VALUES ('old')");

      await _recordsRoundTrip(db);
    });

    test('write MySQL and PostgreSQL statements with their own quotes',
        () async {
      for (final (DVSqlDialect dialect, String open, String close)
          in <(DVSqlDialect, String, String)>[
        (DVSqlDialect.mysql, '`', '`'),
        (DVSqlDialect.postgres, '"', '"'),
      ]) {
        final _Recording database = _Recording(dialect);
        final DVSqlRecordAdapter records = DVSqlRecordAdapter(database);
        await records.ensure(_stock);
        await records.insert(
            'stockitems', <String, Object?>{'id': 'a', 'group': 'g'});
        await records.update('stockitems', <String, Object?>{'order': 2},
            where: DVFilter.equals('group', 'g'));
        await records.find('stockitems',
            where: DVFilter.equals('key', 'k'),
            orderBy: const <DVSort>[DVSort('order')]);
        final String all = database.sql.join('\n');
        String quoted(String name) => '$open$name$close';
        expect(all, contains('CREATE TABLE IF NOT EXISTS ${quoted('stockitems')} ('));
        expect(all, contains('${quoted('group')} TEXT'));
        expect(all, contains('INTO ${quoted('stockitems')} (${quoted('id')}, ${quoted('group')})'));
        expect(all, contains('SET ${quoted('order')} = ?'));
        expect(all, contains('WHERE ${quoted('key')} = ?'));
        expect(all, contains('ORDER BY ${quoted('order')}'));
        expect(all, contains('ON ${quoted('stockitems')} (${quoted('order')})'));
      }
    });
  });

  group('a generated model table', () {
    DVRecordTable stockTable(DVDatabaseAdapter db) => DVRecordTable(
          table: 'stockitems',
          key: 'id',
          columns: <String>['id', ..._keywords],
          types: <String, String>{
            'id': 'VARCHAR(255)',
            'group': 'TEXT',
            'order': 'BIGINT',
            'key': 'TEXT',
            'default': 'TEXT',
            'index': 'BIGINT',
            'select': 'TEXT',
          },
          unique: const <String>{'key'},
          history: const DVHistory(),
          softDelete: true,
          database: db,
        );

    test('saves, finds, orders and deletes a record on SQLite', () async {
      final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
      addTearDown(db.close);
      final DVRecordTable table = stockTable(db);
      await table.ensureSchema();

      for (final (String id, String group, int order) in <(String, String, int)>[
        ('a', 'tools', 3),
        ('b', 'food', 1),
        ('c', 'tools', 2),
      ]) {
        await table.write(<String, Object?>{
          'id': id,
          'group': group,
          'order': order,
          'key': 'k-$id',
          'default': '',
          'index': order,
          'select': 's-$id',
        });
      }
      final DVRecord? read = await table.read('c');
      expect(read?.values['group'], 'tools');
      final DVWriteResult updated = await table.write(
        <String, Object?>{...read!.values, 'select': 'chosen'},
        base: read,
      );
      expect(updated.record.values['select'], 'chosen');

      final List<DVRecord> tools = await table.select(
        where: DVFilter.equals('group', 'tools'),
        orderBy: const <DVSort>[DVSort('order')],
      );
      expect(<Object?>[for (final DVRecord r in tools) r.values['id']],
          <Object?>['c', 'a']);
      expect(await table.countWhere(where: DVFilter.equals('group', 'tools')),
          2);
      expect(await table.hasValue('key', 'k-a'), isTrue);
      expect(await table.aggregate('max', 'order'), 3);
      expect((await table.all()).length, 3);

      await table.delete('b');
      expect(await table.read('b'), isNull);
      expect(await table.history('c'), isNotEmpty);
    });

    test('names its columns quoted on MySQL', () async {
      final _Recording database = _Recording(DVSqlDialect.mysql);
      final DVRecordTable table = stockTable(database);
      await table.ensureSchema();
      await table.read('a');
      await table.select(
        where: DVFilter.equals('group', 'g'),
        orderBy: const <DVSort>[DVSort('order')],
      );
      await table.aggregate('sum', 'index');
      final String all = database.sql.join('\n');
      expect(all, contains('CREATE TABLE IF NOT EXISTS `stockitems` ('));
      expect(all, contains('`group` TEXT'));
      expect(all, contains('`order` BIGINT'));
      expect(all, contains('WHERE `id` = ?'));
      expect(all, contains('`group` = ?'));
      expect(all, contains('ORDER BY `order`'));
      expect(all, contains('SUM(`index`)'));
    });
  });

  test('an erasure walks a model whose fields are named group and key',
      () async {
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
    addTearDown(db.close);
    final DVRecordTable notes = DVRecordTable(
      table: 'order',
      key: 'id',
      columns: const <String>['id', 'key', 'group', 'select'],
      history: const DVHistory(),
      database: db,
    );
    await notes.ensureSchema();
    await notes.write(<String, Object?>{
      'id': 'n1',
      'key': 'u1',
      'group': 'private words',
      'select': 'kept',
    });
    final DVPrivacy privacy = DVPrivacy(
      models: <DVPrivacyModel>[
        DVPrivacyModel(
          name: 'order',
          table: notes,
          subject: const DVSubject.field('key'),
          personal: const <String>{'group'},
          anonymizeOnErase: const <String>{'group'},
          retention: DVRetention.indefinite,
        ),
      ],
      database: db,
      signingKey: List<int>.generate(32, (int i) => i),
    );
    await privacy.ensureSchema();

    await privacy.erase(subject: 'u1', reason: 'DSAR');

    final DVRecord? after = await notes.read('n1');
    expect(after, isNotNull, reason: 'anonymized, not deleted');
    expect(after!.values['group'], isNot('private words'));
    expect(after.values['select'], 'kept');
  });

  test('a local model called order, with a field called group, saves on a '
      'device', () async {
    final Directory directory =
        Directory.systemTemp.createTempSync('dv_local_keywords_');
    addTearDown(() async {
      DVLocalModels.resetForTesting();
      directory.deleteSync(recursive: true);
    });
    DVLocalModels.install(
      database: () => dvLocalModelDatabase(
        'stock',
        directory: directory.path,
        environment: const <String, String>{},
      ),
    );
    DVRecordTable orders(DVDatabaseAdapter database) => DVRecordTable(
          table: 'order',
          key: 'id',
          columns: const <String>['id', 'group', 'index'],
          database: database,
        );
    final DVRecordTable table = orders(
      DVLocalModels.database('Order', table: orders, indexes: const <DVIndex>[
        DVIndex(<String>['group', 'index']),
      ]),
    );
    await table.write(<String, Object?>{'id': 'a', 'group': 'g', 'index': 1});
    expect((await table.read('a'))?.values['group'], 'g');
  });

  test('a browser\'s kept tables survive a reopen, one of them called order',
      () async {
    // The browser's local database keeps each table a statement writes, and
    // reads which one from the statement. A quoted name is still that table.
    final _Snapshots snapshots = _Snapshots();
    Future<DVRecordTable> open(String name) async => DVRecordTable(
          table: name,
          key: 'id',
          columns: const <String>['id', 'group'],
          database: await DVSnapshotDatabaseAdapter.open(snapshots),
        );
    for (final String name in <String>['stockitems', 'order']) {
      final DVRecordTable table = await open(name);
      await table.ensureSchema();
      await table.write(<String, Object?>{'id': 'a', 'group': 'tools'});

      final DVRecordTable reopened = await open(name);
      expect((await reopened.read('a'))?.values['group'], 'tools',
          reason: '$name was not kept');
    }
  });

  test('PostgreSQL search names a column called group quoted', () async {
    final _Recording database = _Recording(DVSqlDialect.postgres);
    // The recording answers no count, so the search stops after its first
    // statement; that statement is the one read here.
    await expectLater(
      DVPostgresSearchProvider<Map<String, Object?>, Object>(
      database: database,
      table: 'order',
      columns: const <String>['group', 'itemTitle'],
      fromRow: (Map<String, Object?> row) => row,
      ).query('lamp'),
      throwsStateError,
    );
    final String all = database.sql.join('\n');
    expect(all, contains("coalesce(\"group\", '')"));
    expect(all, contains("coalesce(\"itemtitle\", '')"));
    expect(all, contains('FROM "order" WHERE'));
  });

  group('the generated schema', () {
    Map<String, Object?> stock({bool withOrder = false}) => <String, Object?>{
          'table': 'stockitems',
          'columns': <String>['id', 'group', if (withOrder) 'order'],
          'columnTypes': <String, Object?>{
            'id': <String, Object?>{'type': 'VARCHAR(255)', 'nullable': true},
            'group': <String, Object?>{
              'type': 'TEXT',
              'nullable': true,
              'default': "''",
            },
            if (withOrder)
              'order': <String, Object?>{'type': 'BIGINT', 'nullable': true},
          },
          'indexes': <Map<String, Object?>>[
            if (withOrder)
              <String, Object?>{
                'columns': <String>['order'],
                'unique': false,
              },
          ],
          'createSql': 'CREATE TABLE IF NOT EXISTS "stockitems" '
              '("id" VARCHAR(255) PRIMARY KEY, "group" TEXT DEFAULT \'\''
              '${withOrder ? ', "order" BIGINT' : ''})',
        };

    test('adds a column named order and an index on it on SQLite', () async {
      final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
      addTearDown(db.close);
      final DVGeneratedSchemaReport first = await dvApplyGeneratedSchema(
        db,
        <Map<String, Object?>>[stock()],
        engine: DVDatabaseEngine.sqlite,
      );
      expect(first.created, <String>['stockitems']);
      await db.execute(
          'INSERT INTO "stockitems" ("id", "group") VALUES (?, ?)',
          <Object?>['a', 'tools']);

      final DVGeneratedSchemaReport again = await dvApplyGeneratedSchema(
        db,
        <Map<String, Object?>>[stock(withOrder: true)],
        engine: DVDatabaseEngine.sqlite,
      );
      expect(again.added, <String>['stockitems.order']);
      expect(again.indexes, <String>['stockitems_order_idx']);
      expect(again.failedIndexes, isEmpty);
      expect(await db.query('SELECT "group", "order" FROM stockitems'),
          <Map<String, Object?>>[
        <String, Object?>{'group': 'tools', 'order': null},
      ]);
    });

    test('a table made unquoted by an earlier release is the same table',
        () async {
      final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
      addTearDown(db.close);
      await db.execute('CREATE TABLE stockitems (id VARCHAR(255) PRIMARY KEY, '
          "itemGroup TEXT DEFAULT '')");
      await db.execute("INSERT INTO stockitems (id) VALUES ('old')");

      final DVGeneratedSchemaReport report = await dvApplyGeneratedSchema(
        db,
        <Map<String, Object?>>[stock(withOrder: true)],
        engine: DVDatabaseEngine.sqlite,
      );
      expect(report.created, isEmpty);
      expect(report.added, <String>['stockitems.group', 'stockitems.order']);
      expect((await db.query('SELECT id FROM stockitems')).single['id'], 'old');
    });

    test('rebuilds a table to upgrade a column named order on SQLite',
        () async {
      final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
      addTearDown(db.close);
      await db.execute('CREATE TABLE stockitems (id TEXT PRIMARY KEY, '
          '"group" TEXT, "order" TEXT)');
      await db.execute(
          'INSERT INTO stockitems (id, "group", "order") VALUES (?, ?, ?)',
          <Object?>['a', 'tools', '7']);

      final DVGeneratedSchemaReport report = await dvApplyGeneratedSchema(
        db,
        <Map<String, Object?>>[stock(withOrder: true)],
        engine: DVDatabaseEngine.sqlite,
        upgradeColumnTypes: true,
      );
      expect(report.upgraded, <String>['stockitems.order']);
      expect(await db.query('SELECT "order" FROM stockitems'),
          <Map<String, Object?>>[
        <String, Object?>{'order': 7},
      ]);
    });

    test('the statements are written in each engine\'s quotes', () {
      final Map<String, Object?> table = stock(withOrder: true);
      expect(
        dvGeneratedSqlFor(table['createSql']! as String, DVDatabaseEngine.mysql),
        'CREATE TABLE IF NOT EXISTS `stockitems` '
        "(`id` VARCHAR(255) PRIMARY KEY, `group` TEXT DEFAULT '', "
        '`order` BIGINT)',
      );
      expect(
        dvGeneratedSqlFor(
          'CREATE TABLE IF NOT EXISTS "stockItems" ("itemGroup" TEXT '
          'DEFAULT \'say "hi"\')',
          DVDatabaseEngine.postgres,
        ),
        'CREATE TABLE IF NOT EXISTS "stockitems" ("itemgroup" TEXT '
        'DEFAULT \'say "hi"\')',
        reason: 'a string literal is not an identifier',
      );
      expect(
        dvAddColumnSql(dvAddColumnFor(table, 'order'),
            engine: DVDatabaseEngine.mysql),
        'ALTER TABLE `stockitems` ADD COLUMN `order` BIGINT',
      );
      expect(
        dvAddColumnSql(dvAddColumnFor(table, 'order'),
            engine: DVDatabaseEngine.postgres, ifNotExists: true),
        'ALTER TABLE "stockitems" ADD COLUMN IF NOT EXISTS "order" BIGINT',
      );
    });

    test('MySQL and PostgreSQL get every statement quoted', () async {
      for (final (DVDatabaseEngine engine, String open) in <(DVDatabaseEngine, String)>[
        (DVDatabaseEngine.mysql, '`'),
        (DVDatabaseEngine.postgres, '"'),
      ]) {
        final _Catalogued database = _Catalogued(engine);
        await dvApplyGeneratedSchema(
          database,
          <Map<String, Object?>>[stock(withOrder: true)],
          engine: engine,
          tenant: 'acme',
        );
        String quoted(String name) => '$open$name$open';
        final String all = database.sql.join('\n');
        expect(all, contains('ADD COLUMN ${quoted('order')} BIGINT'));
        expect(all,
            contains('INDEX ${quoted('stockitems_order_idx')} ON ${quoted('stockitems')} (${quoted('order')})'));
        expect(all, isNot(contains(' order ')), reason: all);
      }
    });
  });
}

/// A server whose catalogue says `stockitems` exists with `id` and `group`.
class _Catalogued implements DVDatabaseAdapter {
  _Catalogued(this.engine);

  final DVDatabaseEngine engine;
  final List<String> sql = <String>[];

  @override
  Future<List<Map<String, Object?>>> query(String statement,
      [List<Object?>? values]) async {
    sql.add(statement);
    if (statement.contains('information_schema.columns') &&
        values != null &&
        values.contains('stockitems')) {
      return <Map<String, Object?>>[
        <String, Object?>{'column_name': 'id', 'data_type': 'varchar'},
        <String, Object?>{'column_name': 'group', 'data_type': 'text'},
      ];
    }
    return const <Map<String, Object?>>[];
  }

  @override
  Future<int> execute(String statement, [List<Object?>? values]) async {
    sql.add(statement);
    return 0;
  }
}

/// Snapshots kept in a map, as a browser keeps them in IndexedDB.
class _Snapshots implements DVTableSnapshots {
  final Map<String, String> kept = <String, String>{};

  @override
  Future<Map<String, String>> readAll() async =>
      Map<String, String>.of(kept);

  @override
  Future<void> write(String table, String snapshot) async =>
      kept[table] = snapshot;

  @override
  Future<void> remove(String table) async => kept.remove(table);
}
