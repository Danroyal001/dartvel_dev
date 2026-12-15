// The typed model query API, against every SQL engine the repo has.
//
// NEW_SPEC.md writes `WorkOrder.where((order) => order.isOpen).count()` and
// `Order.where((order) => order.isOverdue).sum((order) => order.cost)`, and
// the Models section lists "Queries" among what a model generates. Until now
// a model had `all()` and `find(key)`, so a page that wanted the open orders
// loaded every order and filtered in Dart.
//
// Each group runs the same expectations against one engine: the in-memory
// development database, SQLite, and -- when a server is reachable through
// DARTVEL_TEST_POSTGRES_PORT and DARTVEL_TEST_MYSQL_PORT -- PostgreSQL and
// MySQL. A real database is the point: a query that only the fake can answer
// proves nothing.
import 'dart:io' as io;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

enum OrderStatus { open, paid, shipped, cancelled }

/// What the generator writes for a model, written out by hand.
class Order {
  const Order({
    required this.id,
    required this.customerId,
    required this.totalCents,
    required this.discount,
    required this.status,
    required this.placedAt,
    required this.vip,
    this.shippedAt,
    this.note,
  });

  final String id;
  final String customerId;
  final int totalCents;
  final double discount;
  final OrderStatus status;
  final DateTime placedAt;
  final bool vip;
  final DateTime? shippedAt;
  final String? note;

  static const List<String> columns = <String>[
    'id',
    'customerId',
    'totalCents',
    'discount',
    'status',
    'placedAt',
    'vip',
    'shippedAt',
    'note',
  ];

  static const Map<String, String> types = <String, String>{
    'id': 'TEXT',
    'customerId': 'TEXT',
    'totalCents': 'BIGINT',
    'discount': 'DOUBLE PRECISION',
    'status': 'TEXT',
    'placedAt': 'TEXT',
    'vip': 'BIGINT',
    'shippedAt': 'TEXT',
    'note': 'TEXT',
  };

  Map<String, Object?> toRow() => <String, Object?>{
    'id': id,
    'customerId': customerId,
    'totalCents': totalCents,
    'discount': discount,
    'status': status.name,
    'placedAt': placedAt.toIso8601String(),
    'vip': vip ? 1 : 0,
    'shippedAt': shippedAt?.toIso8601String(),
    'note': note,
  };

  static Order fromRecord(DVRecord record) {
    final Map<String, Object?> row = record.values;
    return Order(
      id: row['id']! as String,
      customerId: row['customerId']! as String,
      totalCents: (row['totalCents']! as num).toInt(),
      discount: (row['discount']! as num).toDouble(),
      status: OrderStatus.values.byName(row['status']! as String),
      placedAt: DateTime.parse(row['placedAt']! as String),
      vip: row['vip'] == 1 || row['vip'] == true,
      shippedAt: row['shippedAt'] == null
          ? null
          : DateTime.parse(row['shippedAt']! as String),
      note: row['note'] as String?,
    );
  }
}

/// What the generator writes beside a model: one typed member per field.
extension $OrderFields on DVRow<Order> {
  DVTextField<Order> get id => const DVTextField<Order>('id');
  DVTextField<Order> get customerId => const DVTextField<Order>('customerId');
  DVNumberField<Order, int> get totalCents =>
      const DVNumberField<Order, int>('totalCents');
  DVNumberField<Order, double> get discount =>
      const DVNumberField<Order, double>('discount');
  DVEnumField<Order, OrderStatus> get status =>
      const DVEnumField<Order, OrderStatus>('status', OrderStatus.values);
  DVDateField<Order> get placedAt => const DVDateField<Order>('placedAt');
  DVBoolField<Order> get vip => const DVBoolField<Order>('vip');
  DVNullableDateField<Order> get shippedAt =>
      const DVNullableDateField<Order>('shippedAt');
  DVNullableTextField<Order> get note =>
      const DVNullableTextField<Order>('note');
}

DateTime _day(int month, int day) => DateTime.utc(2026, month, day);

final List<Order> _orders = <Order>[
  Order(
    id: 'o1',
    customerId: 'c1',
    totalCents: 900,
    discount: 0.5,
    status: OrderStatus.open,
    placedAt: _day(1, 5),
    vip: false,
    note: 'rush 50% off',
  ),
  Order(
    id: 'o2',
    customerId: 'c1',
    totalCents: 10000,
    discount: 1.5,
    status: OrderStatus.paid,
    placedAt: _day(1, 10),
    vip: true,
    shippedAt: _day(1, 12),
  ),
  Order(
    id: 'o3',
    customerId: 'c2',
    totalCents: 25000,
    discount: 2.25,
    status: OrderStatus.paid,
    placedAt: _day(2, 1),
    vip: false,
    shippedAt: _day(2, 3),
    note: 'Gift_wrap',
  ),
  Order(
    id: 'o4',
    customerId: 'c2',
    totalCents: 5,
    discount: 0,
    status: OrderStatus.cancelled,
    placedAt: _day(2, 15),
    vip: false,
    note: 'x',
  ),
  Order(
    id: 'o5',
    customerId: 'c3',
    totalCents: 100000,
    discount: 10,
    status: OrderStatus.open,
    placedAt: _day(3, 1),
    vip: true,
    note: 'Ada',
  ),
  Order(
    id: 'o6',
    customerId: 'c3',
    totalCents: 12000,
    discount: 3,
    status: OrderStatus.shipped,
    placedAt: _day(3, 5),
    vip: true,
    shippedAt: _day(3, 6),
    note: 'ada lovelace',
  ),
];

/// Records every statement, so a test can say what reached the database.
class _Recording implements DVDatabaseAdapter, DVSqlDialectAware {
  _Recording(this.inner);

  @override
  DVSqlDialect get sqlDialect => dvSqlDialectOf(inner);

  final DVDatabaseAdapter inner;
  final List<String> statements = <String>[];
  final List<List<Object?>> parameters = <List<Object?>>[];

  @override
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? params]) {
    statements.add(sql);
    parameters.add(params ?? const <Object?>[]);
    return inner.query(sql, params);
  }

  @override
  Future<int> execute(String sql, [List<Object?>? params]) {
    statements.add(sql);
    parameters.add(params ?? const <Object?>[]);
    return inner.execute(sql, params);
  }
}

class _Engine {
  _Engine(this.name, this.open, {this.close});

  final String name;
  final Future<DVDatabaseAdapter> Function() open;
  final Future<void> Function(DVDatabaseAdapter)? close;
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
  final int? postgresPort = int.tryParse(
    io.Platform.environment['DARTVEL_TEST_POSTGRES_PORT'] ?? '',
  );
  final int? mysqlPort = int.tryParse(
    io.Platform.environment['DARTVEL_TEST_MYSQL_PORT'] ?? '',
  );

  final List<_Engine> engines = <_Engine>[
    _Engine('memory', () async => MemoryDVDatabaseAdapter()),
    _Engine('sqlite', () async => SqliteDVDatabaseAdapter.memory(),
        close: (DVDatabaseAdapter db) async =>
            (db as SqliteDVDatabaseAdapter).close()),
    if (postgresPort != null && await _reachable(postgresPort))
      _Engine(
        'postgres',
        () async => DVPostgresDatabaseAdapter(
          port: postgresPort,
          database: 'dartvel_test',
          user: 'dartvel',
          password: 'dartvel',
          sslMode: DVSslMode.disable,
        ),
        close: (DVDatabaseAdapter db) =>
            (db as DVPostgresDatabaseAdapter).close(),
      ),
    if (mysqlPort != null && await _reachable(mysqlPort))
      _Engine(
        'mysql',
        () async => DVMySqlDatabaseAdapter(
          port: mysqlPort,
          database: 'dartvel_test',
          user: 'dartvel',
          password: 'dartvel',
          sslMode: DVSslMode.disable,
        ),
        close: (DVDatabaseAdapter db) => (db as DVMySqlDatabaseAdapter).close(),
      ),
  ];

  if (postgresPort == null || mysqlPort == null) {
    test(
      'live PostgreSQL and MySQL (skipped: DARTVEL_TEST_POSTGRES_PORT or '
      'DARTVEL_TEST_MYSQL_PORT is not set)',
      () {},
      skip: 'Set both to disposable servers to run the live groups.',
    );
  }

  for (final _Engine engine in engines) {
    group('model queries on ${engine.name}', () {
      late DVDatabaseAdapter db;
      late _Recording recording;
      late DVQuery<Order> orders;
      const String table = 'qt_orders';

      DVRecordTable tableFor(DVDatabaseAdapter database, {DVRecordScope? scope}) =>
          DVRecordTable(
            table: table,
            key: 'id',
            columns: <String>[...Order.columns, if (scope != null) scope.column],
            types: <String, String>{
              ...Order.types,
              if (scope != null) scope.column: 'TEXT',
            },
            softDelete: true,
            scope: scope,
            database: database,
          );

      DVQuery<Order> queryOver(DVDatabaseAdapter database, {DVRecordScope? scope}) =>
          DVQuery<Order>(
            DVQuerySource<Order>(
              table: () => tableFor(database, scope: scope),
              load: Order.fromRecord,
            ),
          );

      setUp(() async {
        db = await engine.open();
        await db.execute('DROP TABLE IF EXISTS $table');
        recording = _Recording(db);
        await tableFor(recording).ensureSchema();
        final DVRecordTable seed = tableFor(recording);
        for (final Order order in _orders) {
          await seed.write(order.toRow());
        }
        orders = queryOver(recording);
        recording.statements.clear();
        recording.parameters.clear();
      });

      tearDown(() async {
        await db.execute('DROP TABLE IF EXISTS $table');
        await engine.close?.call(db);
      });

      Future<List<String>> ids(DVQuery<Order> query) async =>
          <String>[for (final Order o in await query.all()) o.id];

      test('where compares numbers as numbers, not as text', () async {
        // 900 > 10000 as text; typed columns are what make 5 < 900 < 10000.
        expect(
          await ids(orders.where((DVRow<Order> o) => o.totalCents > 10000)),
          unorderedEquals(<String>['o3', 'o5', 'o6']),
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.totalCents >= 10000)),
          unorderedEquals(<String>['o2', 'o3', 'o5', 'o6']),
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.totalCents < 900)),
          <String>['o4'],
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.totalCents <= 900)),
          unorderedEquals(<String>['o1', 'o4']),
        );
        expect(
          await ids(
            orders.where((DVRow<Order> o) => o.totalCents.between(900, 10000)),
          ),
          unorderedEquals(<String>['o1', 'o2']),
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.discount > 2)),
          unorderedEquals(<String>['o3', 'o5', 'o6']),
        );
      });

      test('equals, notEquals, oneOf and noneOf, on text and on an enum', () async {
        expect(
          await ids(orders.where((DVRow<Order> o) => o.id.equals('o2'))),
          <String>['o2'],
        );
        expect(
          await ids(
            orders.where((DVRow<Order> o) => o.status.equals(OrderStatus.paid)),
          ),
          unorderedEquals(<String>['o2', 'o3']),
        );
        expect(
          await ids(
            orders.where(
              (DVRow<Order> o) => o.status.notEquals(OrderStatus.paid),
            ),
          ),
          unorderedEquals(<String>['o1', 'o4', 'o5', 'o6']),
        );
        expect(
          await ids(
            orders.where(
              (DVRow<Order> o) =>
                  o.status.oneOf(<OrderStatus>[OrderStatus.open, OrderStatus.paid]),
            ),
          ),
          unorderedEquals(<String>['o1', 'o2', 'o3', 'o5']),
        );
        expect(
          await ids(
            orders.where(
              (DVRow<Order> o) => o.status.noneOf(<OrderStatus>[
                OrderStatus.open,
                OrderStatus.paid,
              ]),
            ),
          ),
          unorderedEquals(<String>['o4', 'o6']),
        );
        // An empty list matches nothing for oneOf and everything for noneOf.
        expect(
          await ids(
            orders.where((DVRow<Order> o) => o.id.oneOf(const <String>[])),
          ),
          isEmpty,
        );
        expect(
          (await ids(
            orders.where((DVRow<Order> o) => o.id.noneOf(const <String>[])),
          )).length,
          6,
        );
      });

      test('null checks, boolean and date columns', () async {
        expect(
          await ids(orders.where((DVRow<Order> o) => o.shippedAt.isNull)),
          unorderedEquals(<String>['o1', 'o4', 'o5']),
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.shippedAt.isNotNull)),
          unorderedEquals(<String>['o2', 'o3', 'o6']),
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.vip.isTrue)),
          unorderedEquals(<String>['o2', 'o5', 'o6']),
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.vip.isFalse)),
          unorderedEquals(<String>['o1', 'o3', 'o4']),
        );
        expect(
          await ids(
            orders.where((DVRow<Order> o) => o.placedAt >= _day(2, 1)),
          ),
          unorderedEquals(<String>['o3', 'o4', 'o5', 'o6']),
        );
        expect(
          await ids(
            orders.where(
              (DVRow<Order> o) => o.placedAt.between(_day(1, 6), _day(2, 20)),
            ),
          ),
          unorderedEquals(<String>['o2', 'o3', 'o4']),
        );
      });

      test('text predicates escape LIKE wildcards and honour case', () async {
        expect(
          await ids(orders.where((DVRow<Order> o) => o.note.contains('50%'))),
          <String>['o1'],
          reason: '% in the value is a literal percent sign',
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.note.contains('t_w'))),
          <String>['o3'],
          reason: '_ in the value is a literal underscore',
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.note.contains('ada'))),
          unorderedEquals(<String>['o5', 'o6']),
          reason: 'case-insensitive unless asked otherwise',
        );
        expect(
          await ids(
            orders.where(
              (DVRow<Order> o) => o.note.contains('ada', caseSensitive: true),
            ),
          ),
          <String>['o6'],
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.note.startsWith('Gift'))),
          <String>['o3'],
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.note.endsWith('lace'))),
          <String>['o6'],
        );
        expect(
          await ids(orders.where((DVRow<Order> o) => o.note.contains(''))),
          unorderedEquals(<String>['o1', 'o3', 'o4', 'o5', 'o6']),
          reason: 'every row that has a note',
        );
      });

      test('a hostile value is a parameter, never SQL', () async {
        const String hostile = "x'; DROP TABLE $table; --";
        expect(
          await ids(orders.where((DVRow<Order> o) => o.note.equals(hostile))),
          isEmpty,
        );
        expect(await orders.count(), 6);
        final String sql = recording.statements.join('\n');
        expect(sql, isNot(contains('DROP TABLE')));
        expect(
          recording.parameters.expand((List<Object?> p) => p),
          contains(hostile),
        );
      });

      test('predicates combine with & | ~ and successive where calls', () async {
        expect(
          await ids(
            orders.where(
              (DVRow<Order> o) =>
                  o.status.equals(OrderStatus.paid) & (o.totalCents > 10000),
            ),
          ),
          <String>['o3'],
        );
        expect(
          await ids(
            orders.where(
              (DVRow<Order> o) =>
                  o.status.equals(OrderStatus.cancelled) |
                  (o.totalCents > 50000),
            ),
          ),
          unorderedEquals(<String>['o4', 'o5']),
        );
        expect(
          await ids(
            orders.where(
              (DVRow<Order> o) => ~o.status.equals(OrderStatus.open),
            ),
          ),
          unorderedEquals(<String>['o2', 'o3', 'o4', 'o6']),
        );
        expect(
          await ids(
            orders
                .where((DVRow<Order> o) => o.status.equals(OrderStatus.paid))
                .where((DVRow<Order> o) => o.vip.isTrue),
          ),
          <String>['o2'],
        );
        expect(
          await ids(
            orders.where(
              (DVRow<Order> o) =>
                  (o.status.equals(OrderStatus.open) |
                      o.status.equals(OrderStatus.paid)) &
                  o.shippedAt.isNull,
            ),
          ),
          unorderedEquals(<String>['o1', 'o5']),
        );
      });

      test('a not over a null comparison does not match the null rows', () async {
        // SQL's three-valued logic: NOT (note = 'x') is unknown where note is
        // null. The query says what it means, and the engines agree.
        expect(
          await ids(orders.where((DVRow<Order> o) => ~o.note.equals('x'))),
          unorderedEquals(<String>['o1', 'o3', 'o5', 'o6']),
        );
      });

      test('orderBy sorts numbers numerically, ties by the next key', () async {
        expect(
          await ids(
            orders.orderBy((DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.asc]),
          ),
          <String>['o4', 'o1', 'o2', 'o6', 'o3', 'o5'],
        );
        expect(
          await ids(
            orders.orderBy(
              (DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.desc],
            ),
          ),
          <String>['o5', 'o3', 'o6', 'o2', 'o1', 'o4'],
        );
        expect(
          await ids(
            orders.orderBy(
              (DVRow<Order> o) => <DVOrder<Order>>[
                o.customerId.desc,
                o.totalCents.asc,
              ],
            ),
          ),
          <String>['o6', 'o5', 'o4', 'o3', 'o1', 'o2'],
        );
      });

      test('nulls sort first ascending, and nullsLast moves them', () async {
        expect(
          (await ids(
            orders.orderBy(
              (DVRow<Order> o) => <DVOrder<Order>>[o.shippedAt.asc, o.id.asc],
            ),
          )),
          <String>['o1', 'o4', 'o5', 'o2', 'o3', 'o6'],
        );
        expect(
          (await ids(
            orders.orderBy(
              (DVRow<Order> o) => <DVOrder<Order>>[
                o.shippedAt.asc.nullsLast,
                o.id.asc,
              ],
            ),
          )),
          <String>['o2', 'o3', 'o6', 'o1', 'o4', 'o5'],
        );
        expect(
          (await ids(
            orders.orderBy(
              (DVRow<Order> o) => <DVOrder<Order>>[o.shippedAt.desc, o.id.asc],
            ),
          )),
          <String>['o6', 'o3', 'o2', 'o1', 'o4', 'o5'],
        );
      });

      test('limit and offset are applied by the database', () async {
        final DVQuery<Order> byTotal = orders.orderBy(
          (DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.asc],
        );
        expect(await ids(byTotal.limit(2)), <String>['o4', 'o1']);
        expect(await ids(byTotal.limit(2).offset(2)), <String>['o2', 'o6']);
        expect(await ids(byTotal.offset(4)), <String>['o3', 'o5']);
        expect(await ids(byTotal.limit(0)), isEmpty);
        expect(() => byTotal.limit(-1), throwsArgumentError);
        expect(() => byTotal.offset(-1), throwsArgumentError);
        recording.statements.clear();
        await byTotal.limit(2).all();
        expect(recording.statements.single.toUpperCase(), contains('LIMIT'));
      });

      test('first, firstOrNull, find, count and exists', () async {
        final DVQuery<Order> byTotal = orders.orderBy(
          (DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.desc],
        );
        expect((await byTotal.first()).id, 'o5');
        expect(
          (await byTotal.where((DVRow<Order> o) => o.totalCents < 100).first()).id,
          'o4',
        );
        expect(
          await orders
              .where((DVRow<Order> o) => o.totalCents > 1000000)
              .firstOrNull(),
          isNull,
        );
        await expectLater(
          orders.where((DVRow<Order> o) => o.totalCents > 1000000).first(),
          throwsA(isA<DVNotFoundError>()),
        );
        expect((await orders.find('o3'))?.totalCents, 25000);
        expect(await orders.find('missing'), isNull);
        expect(
          await orders
              .where((DVRow<Order> o) => o.status.equals(OrderStatus.open))
              .find('o3'),
          isNull,
          reason: 'find answers within this query, not the whole table',
        );
        expect(await orders.count(), 6);
        expect(
          await orders
              .where((DVRow<Order> o) => o.status.equals(OrderStatus.paid))
              .count(),
          2,
        );
        expect(
          await orders.where((DVRow<Order> o) => o.vip.isTrue).exists(),
          isTrue,
        );
        expect(
          await orders
              .where((DVRow<Order> o) => o.totalCents > 1000000)
              .exists(),
          isFalse,
        );
      });

      test('count, exists and first are not load-all-and-filter', () async {
        recording.statements.clear();
        await orders.where((DVRow<Order> o) => o.vip.isTrue).count();
        expect(recording.statements.single.toUpperCase(), contains('COUNT'));
        expect(recording.statements.single.toUpperCase(), contains('WHERE'));

        recording.statements.clear();
        await orders.where((DVRow<Order> o) => o.vip.isTrue).exists();
        expect(recording.statements.single.toUpperCase(), contains('LIMIT 1'));

        recording.statements.clear();
        await orders.where((DVRow<Order> o) => o.vip.isTrue).first();
        expect(recording.statements.single.toUpperCase(), contains('LIMIT 1'));

        recording.statements.clear();
        await orders.where((DVRow<Order> o) => o.totalCents > 10).all();
        expect(recording.statements.single.toUpperCase(), contains('WHERE'));
      });

      test('sum, avg, min and max are aggregates in the database', () async {
        final DVQuery<Order> paid = orders.where(
          (DVRow<Order> o) => o.status.equals(OrderStatus.paid),
        );
        final int total = await paid.sum((DVRow<Order> o) => o.totalCents);
        expect(total, 35000);
        expect(
          await orders.sum((DVRow<Order> o) => o.discount),
          closeTo(17.25, 0.0001),
        );
        expect(
          await paid.avg((DVRow<Order> o) => o.totalCents),
          closeTo(17500, 0.0001),
        );
        expect(await orders.min((DVRow<Order> o) => o.totalCents), 5);
        expect(await orders.max((DVRow<Order> o) => o.totalCents), 100000);
        expect(
          await orders.max((DVRow<Order> o) => o.placedAt),
          _day(3, 5),
        );
        expect(
          await orders.min((DVRow<Order> o) => o.shippedAt),
          _day(1, 12),
          reason: 'null rows are ignored',
        );
        expect(
          await orders.max((DVRow<Order> o) => o.status),
          isA<OrderStatus>(),
        );

        final DVQuery<Order> none = orders.where(
          (DVRow<Order> o) => o.totalCents > 1000000,
        );
        expect(await none.sum((DVRow<Order> o) => o.totalCents), 0);
        expect(await none.sum((DVRow<Order> o) => o.discount), 0.0);
        expect(await none.avg((DVRow<Order> o) => o.totalCents), isNull);
        expect(await none.min((DVRow<Order> o) => o.totalCents), isNull);
        expect(await none.max((DVRow<Order> o) => o.placedAt), isNull);

        recording.statements.clear();
        await orders.sum((DVRow<Order> o) => o.totalCents);
        expect(recording.statements.single.toUpperCase(), contains('SUM('));
      });

      test('a query is immutable: extending it leaves the original alone', () async {
        final DVQuery<Order> open = orders.where(
          (DVRow<Order> o) => o.status.equals(OrderStatus.open),
        );
        final DVQuery<Order> big = open.where(
          (DVRow<Order> o) => o.totalCents > 50000,
        );
        expect(await open.count(), 2);
        expect(await big.count(), 1);
        expect(await open.count(), 2);
      });

      test('soft-deleted rows are left out unless withDeleted', () async {
        final DVRecordTable writer = tableFor(db);
        await writer.delete('o2');
        expect(
          await ids(orders.where((DVRow<Order> o) => o.vip.isTrue)),
          unorderedEquals(<String>['o5', 'o6']),
        );
        expect(await orders.count(), 5);
        expect(await orders.sum((DVRow<Order> o) => o.totalCents), 900 + 25000 + 5 + 100000 + 12000);
        expect(
          await ids(
            orders.withDeleted.where((DVRow<Order> o) => o.vip.isTrue),
          ),
          unorderedEquals(<String>['o2', 'o5', 'o6']),
        );
        expect(await orders.withDeleted.count(), 6);
        expect((await orders.withDeleted.find('o2'))?.id, 'o2');
        expect(await orders.find('o2'), isNull);
      });

      test('a tenant scope applies to every query', () async {
        final DVRecordTable acme = tableFor(
          db,
          scope: const DVRecordScope('dv_tenant', 'acme'),
        );
        await db.execute('DROP TABLE IF EXISTS $table');
        await acme.ensureSchema();
        await acme.write(<String, Object?>{..._orders[0].toRow(), 'dv_tenant': 'acme'});
        await tableFor(
          db,
          scope: const DVRecordScope('dv_tenant', 'globex'),
        ).write(<String, Object?>{..._orders[1].toRow(), 'dv_tenant': 'globex'});

        final DVQuery<Order> acmeOrders = queryOver(
          db,
          scope: const DVRecordScope('dv_tenant', 'acme'),
        );
        expect(await ids(acmeOrders), <String>['o1']);
        expect(await acmeOrders.count(), 1);
        expect(
          await acmeOrders.where((DVRow<Order> o) => o.vip.isTrue).count(),
          0,
        );
        expect(await acmeOrders.sum((DVRow<Order> o) => o.totalCents), 900);
      });

      test('query, where and orderBy are lazy: nothing runs until a terminal', () async {
        orders
            .where((DVRow<Order> o) => o.vip.isTrue)
            .orderBy((DVRow<Order> o) => <DVOrder<Order>>[o.id.asc])
            .limit(1);
        expect(recording.statements, isEmpty);
      });

      test('paginate counts, pages by number and says where it is', () async {
        final DVQuery<Order> byTotal = orders.orderBy(
          (DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.asc],
        );
        final DVPaginator<Order> second = await byTotal.paginate(
          page: 2,
          perPage: 2,
        );
        expect(<String>[for (final Order o in second.items) o.id], <String>['o2', 'o6']);
        expect(second.total, 6);
        expect(second.perPage, 2);
        expect(second.currentPage, 2);
        expect(second.lastPage, 3);
        expect(second.hasMorePages, isTrue);
        expect(second.from, 3);
        expect(second.to, 4);

        final DVPaginator<Order> last = await byTotal.paginate(page: 3, perPage: 2);
        expect(<String>[for (final Order o in last.items) o.id], <String>['o3', 'o5']);
        expect(last.hasMorePages, isFalse);

        final DVPaginator<Order> beyond = await byTotal.paginate(page: 9, perPage: 2);
        expect(beyond.items, isEmpty);
        expect(beyond.total, 6);

        final DVPaginator<Order> none = await orders
            .where((DVRow<Order> o) => o.totalCents > 1000000)
            .paginate();
        expect(none.items, isEmpty);
        expect(none.total, 0);
        expect(none.lastPage, 1);
        expect(none.from, isNull);

        expect(() => byTotal.paginate(page: 0), throwsArgumentError);
        expect(() => byTotal.paginate(perPage: 0), throwsArgumentError);
      });

      test('pages are stable across ties: the key is the last sort key', () async {
        final DVQuery<Order> byCustomer = orders.orderBy(
          (DVRow<Order> o) => <DVOrder<Order>>[o.customerId.asc],
        );
        final List<String> seen = <String>[];
        for (int page = 1; page <= 3; page++) {
          seen.addAll(<String>[
            for (final Order o in (await byCustomer.paginate(page: page, perPage: 2)).items) o.id,
          ]);
        }
        expect(seen, <String>['o1', 'o2', 'o3', 'o4', 'o5', 'o6']);
      });

      test('simplePaginate skips the count and learns whether there is more', () async {
        final DVQuery<Order> byTotal = orders.orderBy(
          (DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.asc],
        );
        recording.statements.clear();
        final DVSimplePage<Order> first = await byTotal.simplePaginate(perPage: 4);
        expect(first.items.length, 4);
        expect(first.hasMorePages, isTrue);
        expect(
          recording.statements.where((String s) => s.toUpperCase().contains('COUNT')),
          isEmpty,
        );
        final DVSimplePage<Order> next = await byTotal.simplePaginate(page: 2, perPage: 4);
        expect(<String>[for (final Order o in next.items) o.id], <String>['o3', 'o5']);
        expect(next.hasMorePages, isFalse);
        expect(next.currentPage, 2);
      });

      test('cursorPaginate walks every row once, whatever the order', () async {
        for (final List<DVOrder<Order>> Function(DVRow<Order>) order in <List<DVOrder<Order>> Function(DVRow<Order>)>[
          (DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.desc],
          (DVRow<Order> o) => <DVOrder<Order>>[o.customerId.asc],
          (DVRow<Order> o) => <DVOrder<Order>>[o.shippedAt.asc, o.id.desc],
          (DVRow<Order> o) => <DVOrder<Order>>[o.shippedAt.desc, o.id.asc],
          (DVRow<Order> o) => <DVOrder<Order>>[o.shippedAt.asc.nullsLast, o.id.asc],
          (DVRow<Order> o) => <DVOrder<Order>>[o.shippedAt.desc.putNullsFirst, o.id.asc],
          (DVRow<Order> o) => <DVOrder<Order>>[o.vip.desc, o.placedAt.asc],
        ]) {
          final DVQuery<Order> query = orders.orderBy(order);
          final List<String> expected = await ids(query);
          final List<String> walked = <String>[];
          String? token;
          int pages = 0;
          do {
            final DVCursorPage<Order> page = await query.cursorPaginate(
              perPage: 2,
              after: token,
            );
            walked.addAll(<String>[for (final Order o in page.items) o.id]);
            token = page.next;
            expect(page.hasMorePages, token != null);
            pages++;
          } while (token != null && pages < 10);
          expect(walked, expected);
          expect(pages, 3);
        }
      });

      test('a cursor from another query is refused, not followed', () async {
        final DVQuery<Order> byTotal = orders.orderBy(
          (DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.asc],
        );
        final DVCursorPage<Order> page = await byTotal.cursorPaginate(perPage: 2);
        final DVQuery<Order> other = orders
            .where((DVRow<Order> o) => o.vip.isTrue)
            .orderBy((DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.asc]);
        await expectLater(
          other.cursorPaginate(perPage: 2, after: page.next),
          throwsA(isA<DVCursorError>()),
        );
        await expectLater(
          byTotal.cursorPaginate(perPage: 2, after: 'not-a-cursor'),
          throwsA(isA<DVCursorError>()),
        );
        expect(
          (await byTotal.cursorPaginate(perPage: 2, after: page.next)).items.length,
          2,
        );
      });

      test('cursorPaginate pages in the database: no offset, a keyset filter', () async {
        final DVQuery<Order> byTotal = orders.orderBy(
          (DVRow<Order> o) => <DVOrder<Order>>[o.totalCents.asc],
        );
        final DVCursorPage<Order> first = await byTotal.cursorPaginate(perPage: 2);
        recording.statements.clear();
        await byTotal.cursorPaginate(perPage: 2, after: first.next);
        final String sql = recording.statements.single.toUpperCase();
        expect(sql, contains('WHERE'));
        expect(sql, contains('LIMIT 3'));
        expect(sql, isNot(contains('OFFSET')));
      });

      test('field names are checked, not trusted', () {
        expect(
          () => const DVTextField<Order>('id; DROP TABLE x').equals('a'),
          throwsArgumentError,
        );
      });
    });
  }

  group('the filter tree', () {
    test('DVMemoryRecordEngine answers the same predicates without SQL', () async {
      final DVMemoryRecordEngine engine = DVMemoryRecordEngine();
      await engine.ensure(const DVRecordShape(
        collection: 'things',
        key: 'id',
        fields: <String, DVFieldType>{
          'id': DVFieldType.text,
          'name': DVFieldType.text,
          'n': DVFieldType.integer,
        },
      ));
      for (final (String, String?, int) row in <(String, String?, int)>[
        ('a', 'Ada_1', 5),
        ('b', 'bob%', 10),
        ('c', null, 20),
      ]) {
        await engine.insert('things', <String, Object?>{
          'id': row.$1,
          'name': row.$2,
          'n': row.$3,
        });
      }
      Future<List<Object?>> idsOf(DVFilter filter) async => <Object?>[
        for (final Map<String, Object?> r in await engine.find(
          'things',
          where: filter,
          orderBy: const <DVSort>[DVSort('id')],
        ))
          r['id'],
      ];
      expect(await idsOf(DVFilter.inList('n', <Object?>[5, 20])), <Object?>['a', 'c']);
      expect(await idsOf(DVFilter.not(DVFilter.equals('n', 5))), <Object?>['b', 'c']);
      expect(
        await idsOf(DVFilter.text('name', DVTextMatch.contains, 'a_')),
        <Object?>['a'],
      );
      expect(
        await idsOf(DVFilter.text('name', DVTextMatch.startsWith, 'BOB')),
        <Object?>['b'],
      );
      expect(
        await idsOf(
          DVFilter.text('name', DVTextMatch.startsWith, 'BOB', caseSensitive: true),
        ),
        isEmpty,
      );
    });
  });
}
