// Typed columns, indexes and foreign keys the generated schema actually
// creates, on a real database of each kind.
//
// Every generated model column used to be TEXT, a declared index was never
// created, there was no foreign key, and on MySQL an existing table never
// gained a column. A query that compares a number as text answers
// `9 > 10000` wrongly and nothing reports it.
import 'dart:io' as io;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

Map<String, Object?> _tableJson({
  String name = 'ts_orders',
  String? createSql,
  List<Map<String, Object?>> indexes = const <Map<String, Object?>>[],
  List<Map<String, Object?>> foreignKeys = const <Map<String, Object?>>[],
  Map<String, Object?>? extraColumn,
}) {
  final Map<String, Map<String, Object?>> types = <String, Map<String, Object?>>{
    'id': <String, Object?>{'type': 'VARCHAR(255)', 'nullable': true},
    'customer': <String, Object?>{'type': 'VARCHAR(255)', 'nullable': true},
    'total': <String, Object?>{'type': 'BIGINT', 'nullable': true},
    'ratio': <String, Object?>{'type': 'DOUBLE PRECISION', 'nullable': true},
    'note': <String, Object?>{'type': 'TEXT', 'nullable': true},
    '_dv_version': <String, Object?>{'type': 'INTEGER', 'nullable': false, 'default': '1'},
    '_dv_deleted_at': <String, Object?>{'type': 'TEXT', 'nullable': true},
  };
  if (extraColumn != null) types.addAll(<String, Map<String, Object?>>{'extra': extraColumn});
  String definition(String column, Map<String, Object?> spec) =>
      '$column ${spec['type']}${column == 'id' ? ' PRIMARY KEY' : ''}'
      '${spec['nullable'] == false ? ' NOT NULL' : ''}'
      '${spec['default'] == null ? '' : ' DEFAULT ${spec['default']}'}';
  return <String, Object?>{
    'table': name,
    'model': 'Order',
    'tenantScoped': false,
    'columns': types.keys.toList(),
    'columnTypes': types,
    'createSql':
        createSql ??
        'CREATE TABLE IF NOT EXISTS $name (${<String>[
          for (final MapEntry<String, Map<String, Object?>> e in types.entries)
            if (e.key != 'extra') definition(e.key, e.value),
        ].join(', ')})',
    'indexes': indexes,
    'foreignKeys': foreignKeys,
  };
}

Map<String, Object?> _customersJson() => <String, Object?>{
  'table': 'ts_customers',
  'model': 'Customer',
  'tenantScoped': false,
  'columns': <String>['id', 'name'],
  'columnTypes': <String, Object?>{
    'id': <String, Object?>{'type': 'VARCHAR(255)', 'nullable': true},
    'name': <String, Object?>{'type': 'TEXT', 'nullable': true},
  },
  'createSql':
      'CREATE TABLE IF NOT EXISTS ts_customers (id VARCHAR(255) PRIMARY KEY, name TEXT)',
  'indexes': <Object?>[],
  'foreignKeys': <Object?>[],
};

class _Engine {
  _Engine(this.name, this.engine, this.open, this.close);

  final String name;
  final DVDatabaseEngine engine;
  final DVDatabaseAdapter Function() open;
  final Future<void> Function(DVDatabaseAdapter) close;
}

Future<bool> _reachable(int port) async {
  try {
    final io.Socket socket = await io.Socket.connect(
      '127.0.0.1',
      port,
      timeout: const Duration(seconds: 1),
    );
    await socket.close();
    return true;
  } on io.SocketException {
    return false;
  }
}

Future<void> main() async {
  final int? pg = int.tryParse(io.Platform.environment['DARTVEL_TEST_POSTGRES_PORT'] ?? '');
  final int? my = int.tryParse(io.Platform.environment['DARTVEL_TEST_MYSQL_PORT'] ?? '');
  final List<_Engine> engines = <_Engine>[
    _Engine(
      'sqlite',
      DVDatabaseEngine.sqlite,
      SqliteDVDatabaseAdapter.memory,
      (DVDatabaseAdapter d) async => (d as SqliteDVDatabaseAdapter).close(),
    ),
    if (pg != null && await _reachable(pg))
      _Engine(
        'postgres',
        DVDatabaseEngine.postgres,
        () => DVPostgresDatabaseAdapter(port: pg, database: 'dartvel_test', user: 'dartvel', sslMode: DVSslMode.disable),
        (DVDatabaseAdapter d) => (d as DVPostgresDatabaseAdapter).close(),
      ),
    if (my != null && await _reachable(my))
      _Engine(
        'mysql',
        DVDatabaseEngine.mysql,
        () => DVMySqlDatabaseAdapter(port: my, database: 'dartvel_test', user: 'dartvel', password: 'dartvel', sslMode: DVSslMode.disable),
        (DVDatabaseAdapter d) => (d as DVMySqlDatabaseAdapter).close(),
      ),
  ];
  if (pg == null || my == null) {
    test('live PostgreSQL and MySQL (skipped: ports not set)', () {}, skip: 'Set DARTVEL_TEST_POSTGRES_PORT and DARTVEL_TEST_MYSQL_PORT.');
  }

  for (final _Engine e in engines) {
    group('generated schema on ${e.name}', () {
      late DVDatabaseAdapter db;

      Future<void> drop() async {
        for (final String t in <String>['ts_orders', 'ts_customers']) {
          await db.execute('DROP TABLE IF EXISTS $t');
        }
      }

      setUp(() async {
        db = e.open();
        // An in-memory SQLite connection enforces nothing until told to; a file
        // one made by the framework does (SqliteDVDatabaseAdapter.file).
        if (e.engine == DVDatabaseEngine.sqlite) await db.execute('PRAGMA foreign_keys = ON');
        await drop();
      });
      tearDown(() async {
        await drop();
        await e.close(db);
      });

      Future<DVGeneratedSchemaReport> apply(List<Map<String, Object?>> tables, {bool upgrade = false}) =>
          dvApplyGeneratedSchema(db, tables, engine: e.engine, upgradeColumnTypes: upgrade);

      test('numbers are stored as numbers: ordering and comparison are numeric', () async {
        await apply(<Map<String, Object?>>[_tableJson()]);
        final DVRecordTable table = DVRecordTable(
          table: 'ts_orders',
          key: 'id',
          columns: const <String>['id', 'customer', 'total', 'ratio', 'note'],
          database: db,
        );
        for (final (String, int) row in <(String, int)>[('a', 9), ('b', 10000), ('c', 100)]) {
          await table.write(<String, Object?>{'id': row.$1, 'customer': null, 'total': row.$2, 'ratio': 0.5, 'note': null});
        }
        final List<Map<String, Object?>> sorted = await db.query('SELECT id FROM ts_orders ORDER BY total');
        expect(<Object?>[for (final Map<String, Object?> r in sorted) r['id']], <Object?>['a', 'c', 'b']);
        final Map<String, String> types = await dvTableColumnTypes(db, e.engine, 'ts_orders');
        expect(types['total'], anyOf('bigint', 'integer'), reason: '${types['total']}');
        expect(types['ratio'], anyOf('double precision', 'double', 'real'), reason: '${types['ratio']}');
        expect(types['note'], 'text');
      });

      test('a declared index is created, once, and a unique one refuses a repeat', () async {
        final List<Map<String, Object?>> tables = <Map<String, Object?>>[
          _tableJson(indexes: <Map<String, Object?>>[
            <String, Object?>{'columns': <String>['customer', 'total'], 'unique': false},
            <String, Object?>{'columns': <String>['note'], 'unique': true},
          ]),
        ];
        // note is TEXT: a unique index on it needs a bounded type on MySQL.
        tables.single['columnTypes'] = <String, Object?>{
          ...(tables.single['columnTypes']! as Map<String, Object?>),
          'note': <String, Object?>{'type': 'VARCHAR(255)', 'nullable': true},
        };
        tables.single['createSql'] = (tables.single['createSql']! as String).replaceFirst('note TEXT', 'note VARCHAR(255)');
        final DVGeneratedSchemaReport first = await apply(tables);
        expect(first.indexes, hasLength(2));
        final DVGeneratedSchemaReport again = await apply(tables);
        expect(again.indexes, isEmpty, reason: 'already there');
        expect(await dvTableIndexes(db, e.engine, 'ts_orders'), containsAll(<String>[
          'ts_orders_customer_total_idx',
          'ts_orders_note_unique',
        ]));
        await db.execute("INSERT INTO ts_orders (id, note) VALUES ('1', 'same')");
        await expectLater(db.execute("INSERT INTO ts_orders (id, note) VALUES ('2', 'same')"), throwsA(anything));
      });

      test('a unique index over rows that already repeat is reported, not thrown', () async {
        await apply(<Map<String, Object?>>[_tableJson()]);
        await db.execute("INSERT INTO ts_orders (id, note) VALUES ('1', 'x')");
        await db.execute("INSERT INTO ts_orders (id, note) VALUES ('2', 'x')");
        final Map<String, Object?> json = _tableJson(
          indexes: <Map<String, Object?>>[
            <String, Object?>{'columns': <String>['note'], 'unique': true},
          ],
        );
        (json['columnTypes']! as Map<String, Object?>)['note'] = <String, Object?>{'type': 'TEXT', 'nullable': true};
        final DVGeneratedSchemaReport report = await apply(<Map<String, Object?>>[json]);
        expect(report.failedIndexes, hasLength(1));
        expect(report.failedIndexes.single, contains('ts_orders_note_unique'));
      });

      test('a foreign key is enforced', () async {
        await apply(<Map<String, Object?>>[
          _customersJson(),
          _tableJson(foreignKeys: <Map<String, Object?>>[
            <String, Object?>{'column': 'customer', 'references': 'ts_customers', 'referencesColumn': 'id', 'onDelete': 'restrict'},
          ]),
        ]);
        await db.execute("INSERT INTO ts_customers (id, name) VALUES ('c1', 'Ada')");
        await db.execute("INSERT INTO ts_orders (id, customer) VALUES ('o1', 'c1')");
        await expectLater(
          db.execute("INSERT INTO ts_orders (id, customer) VALUES ('o2', 'nobody')"),
          throwsA(anything),
        );
        await expectLater(db.execute("DELETE FROM ts_customers WHERE id = 'c1'"), throwsA(anything));
        // A null reference is no reference.
        await db.execute("INSERT INTO ts_orders (id, customer) VALUES ('o3', NULL)");
      });

      test('a foreign key added to a table that already exists, where the engine can', () async {
        await apply(<Map<String, Object?>>[_customersJson(), _tableJson()]);
        final DVGeneratedSchemaReport report = await apply(<Map<String, Object?>>[
          _customersJson(),
          _tableJson(foreignKeys: <Map<String, Object?>>[
            <String, Object?>{'column': 'customer', 'references': 'ts_customers', 'referencesColumn': 'id', 'onDelete': 'restrict'},
          ]),
        ]);
        if (e.engine == DVDatabaseEngine.sqlite) {
          // SQLite cannot add a constraint to a table; it is said, not hidden.
          expect(report.foreignKeysNotAdded, hasLength(1));
        } else {
          expect(report.foreignKeys, hasLength(1));
          await expectLater(
            db.execute("INSERT INTO ts_orders (id, customer) VALUES ('o2', 'nobody')"),
            throwsA(anything),
          );
        }
      });

      test('a parent made without a primary key is given a unique key so the foreign key can be enforced', () async {
        await db.execute('CREATE TABLE ts_customers (id VARCHAR(255), name TEXT)');
        await db.execute("INSERT INTO ts_customers (id, name) VALUES ('c1', 'Ada')");
        final DVGeneratedSchemaReport report = await apply(<Map<String, Object?>>[
          _customersJson(),
          _tableJson(foreignKeys: <Map<String, Object?>>[
            <String, Object?>{'column': 'customer', 'references': 'ts_customers', 'referencesColumn': 'id', 'onDelete': 'restrict'},
          ]),
        ]);
        expect(report.failedForeignKeys, isEmpty);
        await db.execute("INSERT INTO ts_orders (id, customer) VALUES ('o1', 'c1')");
        await expectLater(db.execute("INSERT INTO ts_orders (id, customer) VALUES ('o2', 'nobody')"), throwsA(anything));
      });

      test('a parent whose key repeats cannot be pointed at: said, and the table still works', () async {
        await db.execute('CREATE TABLE ts_customers (id VARCHAR(255), name TEXT)');
        await db.execute("INSERT INTO ts_customers (id, name) VALUES ('c1', 'Ada')");
        await db.execute("INSERT INTO ts_customers (id, name) VALUES ('c1', 'Ada again')");
        final DVGeneratedSchemaReport report = await apply(<Map<String, Object?>>[
          _customersJson(),
          _tableJson(foreignKeys: <Map<String, Object?>>[
            <String, Object?>{'column': 'customer', 'references': 'ts_customers', 'referencesColumn': 'id', 'onDelete': 'restrict'},
          ]),
        ]);
        expect(report.failedForeignKeys, hasLength(1));
        expect(report.failedForeignKeys.single, contains('ts_orders.customer'));
        await db.execute("INSERT INTO ts_orders (id, customer) VALUES ('o1', 'anyone')");
      });

      test('a column the model gained is added to an existing table, on every engine', () async {
        await apply(<Map<String, Object?>>[_tableJson()]);
        final DVGeneratedSchemaReport report = await apply(<Map<String, Object?>>[
          _tableJson(extraColumn: <String, Object?>{'type': 'BIGINT', 'nullable': true}),
        ]);
        expect(report.added, contains('ts_orders.extra'));
        expect((await dvTableColumnTypes(db, e.engine, 'ts_orders')).keys, contains('extra'));
      });

      test('a legacy TEXT column is reported, and upgraded only when asked', () async {
        // The table an earlier release made: every column TEXT.
        await db.execute(
          'CREATE TABLE ts_orders (id VARCHAR(255) PRIMARY KEY, customer VARCHAR(255), total TEXT, ratio TEXT, note TEXT, '
          '_dv_version INTEGER NOT NULL DEFAULT 1, _dv_deleted_at TEXT)',
        );
        await db.execute("INSERT INTO ts_orders (id, total, ratio) VALUES ('a', '9', '0.5')");
        await db.execute("INSERT INTO ts_orders (id, total, ratio) VALUES ('b', '10000', '2.25')");
        await db.execute("INSERT INTO ts_orders (id, total, ratio) VALUES ('c', '100', NULL)");

        final DVGeneratedSchemaReport noted = await apply(<Map<String, Object?>>[_tableJson()]);
        expect(noted.typeMismatches, containsAll(<String>['ts_orders.total', 'ts_orders.ratio']));
        expect(noted.upgraded, isEmpty);
        expect((await dvTableColumnTypes(db, e.engine, 'ts_orders'))['total'], 'text');

        final DVGeneratedSchemaReport done = await apply(<Map<String, Object?>>[_tableJson()], upgrade: true);
        expect(done.upgraded, containsAll(<String>['ts_orders.total', 'ts_orders.ratio']));
        expect(done.typeMismatches, isEmpty);
        final List<Map<String, Object?>> sorted = await db.query('SELECT id, total, ratio FROM ts_orders ORDER BY total');
        expect(<Object?>[for (final Map<String, Object?> r in sorted) r['id']], <Object?>['a', 'c', 'b']);
        expect(num.parse('${sorted.first['ratio']}'), 0.5);
        expect(sorted[1]['ratio'], isNull, reason: 'a null stays null');
        expect(num.parse('${sorted.last['ratio']}'), 2.25);
        // Rows and the primary key survived.
        await expectLater(db.execute("INSERT INTO ts_orders (id) VALUES ('a')"), throwsA(anything));
      });
    });
  }
}
