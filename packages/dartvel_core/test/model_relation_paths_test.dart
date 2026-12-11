// A condition that reaches through a relation: `o.customer.name.equals('Ada')`.
//
// NEW_SPEC.md: "Automatic relationships" gives `order.customer.equals(ada)`;
// docs/proposals/2026-09-model-queries.md section 1.6 gives the path
// `Order.where((o) => o.customer.region.equals('EU'))`, one statement, with the
// condition on the other model inside it. `has(...)` was the typed long form.
//
// What the tests are for is the answer that looks right and is not: an order
// with no customer leaking into "customer's name is not Ada" (a comparison with
// nothing is not a match), a customer who was soft-deleted still being found
// through the order that points at them, a path negated with `~` picking the
// orders that have no customer, and an ordering across the relation that
// sorts by something other than what was asked.
import 'dart:io' as io;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

enum Tier { free, pro }

class Customer {
  Customer(this.id, this.name, {this.vip = false, this.age = 0, this.region, this.tier = Tier.free});
  final String id;
  final String name;
  final bool vip;
  final int age;
  final String? region;
  final Tier tier;

  static const List<String> columns = <String>['id', 'name', 'vip', 'age', 'region', 'tier'];
  static const Map<String, String> types = <String, String>{
    'id': 'VARCHAR(255)',
    'name': 'TEXT',
    'vip': 'BIGINT',
    'age': 'BIGINT',
    'region': 'TEXT',
    'tier': 'TEXT',
  };
  static Customer fromRecord(DVRecord r) => Customer(
    r.values['id']! as String,
    r.values['name']! as String,
    vip: r.values['vip'] == 1,
    age: (r.values['age']! as num).toInt(),
    region: r.values['region'] as String?,
    tier: Tier.values.byName(r.values['tier']! as String),
  );

  static DVQuery<Customer> Function() queryOver = () => throw StateError('not wired');
  static DVQuery<Customer> get query => queryOver();
}

class Order {
  Order(this.id, this.customerId, this.total);
  final String id;
  final String? customerId;
  final int total;

  static const List<String> columns = <String>['id', 'customerId', 'total'];
  static const Map<String, String> types = <String, String>{
    'id': 'VARCHAR(255)',
    'customerId': 'VARCHAR(255)',
    'total': 'BIGINT',
  };
  static Order fromRecord(DVRecord r) => Order(
    r.values['id']! as String,
    r.values['customerId'] as String?,
    (r.values['total']! as num).toInt(),
  );
  Map<String, Object?> toRow() => <String, Object?>{'id': id, 'customerId': customerId, 'total': total};

  static final Expando<DVLoaded<Customer>> _customerSlot = Expando<DVLoaded<Customer>>('customer');
  static DVQuery<Order> Function() queryOver = () => throw StateError('not wired');
  static DVQuery<Order> get query => queryOver();
}

extension $OrderFields on DVRow<Order> {
  DVTextField<Order> get id => const DVTextField<Order>('id');
  DVNumberField<Order, int> get total => const DVNumberField<Order, int>('total');
  DVBelongsTo<Order, Customer> get customer => DVBelongsTo<Order, Customer>(
    column: 'customerId',
    foreignKeyOf: (Order o) => o.customerId,
    keyOf: (Customer c) => c.id,
    targetKeyColumn: 'id',
    target: () => Customer.query,
    store: (Order o, Customer? c) => Order._customerSlot[o] = DVLoaded<Customer>(c),
  );
}

extension $CustomerFields on DVRow<Customer> {
  DVTextField<Customer> get name => const DVTextField<Customer>('name');
}

/// What the generator writes for a model that other models point at: its
/// fields, reached through the relation. The relation's own `through` is what
/// turns a condition on the customer into a condition on the order.
extension $CustomerPath<M extends Object> on DVBelongsTo<M, Customer> {
  DVTextField<M> get name => DVTextField<M>('name', through: through);
  DVBoolField<M> get vip => DVBoolField<M>('vip', through: through);
  DVNumberField<M, int> get age => DVNumberField<M, int>('age', through: through);
  DVNullableTextField<M> get region => DVNullableTextField<M>('region', through: through);
  DVEnumField<M, Tier> get tier => DVEnumField<M, Tier>('tier', Tier.values, through: through);
}

class _Recording implements DVDatabaseAdapter, DVSqlDialectAware {
  _Recording(this.inner);
  final DVDatabaseAdapter inner;
  final List<String> statements = <String>[];

  @override
  DVSqlDialect get sqlDialect => dvSqlDialectOf(inner);

  @override
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? params]) {
    statements.add(sql);
    return inner.query(sql, params);
  }

  @override
  Future<int> execute(String sql, [List<Object?>? params]) {
    statements.add(sql);
    return inner.execute(sql, params);
  }
}

class _Engine {
  _Engine(this.name, this.engine, this.open, this.close);
  final String name;
  final DVDatabaseEngine? engine;
  final DVDatabaseAdapter Function() open;
  final Future<void> Function(DVDatabaseAdapter) close;
}

Future<bool> _reachable(int port) async {
  try {
    final io.Socket socket = await io.Socket.connect('127.0.0.1', port, timeout: const Duration(seconds: 1));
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
    _Engine('memory', null, MemoryDVDatabaseAdapter.new, (DVDatabaseAdapter d) async {}),
    _Engine('sqlite', DVDatabaseEngine.sqlite, SqliteDVDatabaseAdapter.memory,
        (DVDatabaseAdapter d) async => (d as SqliteDVDatabaseAdapter).close()),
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
    group('relation paths on ${e.name}', () {
      late DVDatabaseAdapter db;
      late _Recording rec;

      DVRecordTable customers(DVDatabaseAdapter d) => DVRecordTable(
        table: 'rp_customers', key: 'id', columns: Customer.columns, types: Customer.types, softDelete: true, database: d);
      DVRecordTable orders(DVDatabaseAdapter d) => DVRecordTable(
        table: 'rp_orders', key: 'id', columns: Order.columns, types: Order.types, database: d);

      Future<List<String>> ids(DVWhere<Order> Function(DVRow<Order> o) predicate) async => <String>[
        for (final Order o in await Order.query.where(predicate).orderBy((DVRow<Order> o) => <DVOrder<Order>>[o.id.asc]).all()) o.id,
      ];

      setUp(() async {
        db = e.open();
        if (e.engine == DVDatabaseEngine.sqlite) await db.execute('PRAGMA foreign_keys = ON');
        for (final String t in <String>['rp_orders', 'rp_customers']) {
          await db.execute('DROP TABLE IF EXISTS $t');
        }
        rec = _Recording(db);
        await customers(rec).ensureSchema();
        await orders(rec).ensureSchema();
        Customer.queryOver = () => DVQuery<Customer>(DVQuerySource<Customer>(table: () => customers(rec), load: Customer.fromRecord));
        Order.queryOver = () => DVQuery<Order>(DVQuerySource<Order>(table: () => orders(rec), load: Order.fromRecord));
        for (final Customer c in <Customer>[
          Customer('c1', 'Ada', vip: true, age: 36, region: 'EU', tier: Tier.pro),
          Customer('c2', 'Grace', age: 45, region: 'US'),
          Customer('c3', 'Lin', age: 29),
        ]) {
          await customers(rec).write(<String, Object?>{
            'id': c.id, 'name': c.name, 'vip': c.vip ? 1 : 0, 'age': c.age, 'region': c.region, 'tier': c.tier.name,
          });
        }
        for (final Order o in <Order>[
          Order('o1', 'c1', 100), Order('o2', 'c1', 200), Order('o3', 'c2', 300), Order('o4', null, 400), Order('o5', 'c3', 500),
        ]) {
          await orders(rec).write(o.toRow());
        }
        rec.statements.clear();
      });
      tearDown(() async {
        for (final String t in <String>['rp_orders', 'rp_customers']) {
          await db.execute('DROP TABLE IF EXISTS $t');
        }
        await e.close(db);
      });

      if (e.engine == null) {
        test('the in-memory database refuses a path by naming the statement, rather than approximating it', () async {
          await expectLater(
            ids((DVRow<Order> o) => o.customer.name.equals('Ada')),
            throwsA(predicate((Object error) => '$error'.toUpperCase().contains('SELECT'))),
          );
        });
        return;
      }

      test('text: orders whose customer is named Ada, in one statement', () async {
        expect(await ids((DVRow<Order> o) => o.customer.name.equals('Ada')), <String>['o1', 'o2']);
        final int selects = rec.statements.where((String s) => s.toUpperCase().startsWith('SELECT')).length;
        expect(selects, 1, reason: 'the condition on the customer is inside the one statement');
      });

      test('text contains, starts with and one of', () async {
        expect(await ids((DVRow<Order> o) => o.customer.name.contains('ra')), <String>['o3']);
        expect(await ids((DVRow<Order> o) => o.customer.name.startsWith('L')), <String>['o5']);
        expect(await ids((DVRow<Order> o) => o.customer.name.oneOf(<String>['Ada', 'Lin'])), <String>['o1', 'o2', 'o5']);
      });

      test('bool, number, nullable and enum fields of the customer', () async {
        expect(await ids((DVRow<Order> o) => o.customer.vip.isTrue), <String>['o1', 'o2']);
        expect(await ids((DVRow<Order> o) => o.customer.age > 30), <String>['o1', 'o2', 'o3']);
        expect(await ids((DVRow<Order> o) => o.customer.age.between(30, 40)), <String>['o1', 'o2']);
        expect(await ids((DVRow<Order> o) => o.customer.region.equals('US')), <String>['o3']);
        expect(await ids((DVRow<Order> o) => o.customer.tier.equals(Tier.pro)), <String>['o1', 'o2']);
      });

      test('a customer with no region: the order is found, the order with no customer is not', () async {
        // o4 has no customer at all. "The customer's region is null" is a
        // statement about a customer, and there is none to say it about.
        expect(await ids((DVRow<Order> o) => o.customer.region.isNull), <String>['o5']);
        expect(await ids((DVRow<Order> o) => o.customer.region.isNotNull), <String>['o1', 'o2', 'o3']);
      });

      test('not equal means a customer who differs, not no customer', () async {
        expect(await ids((DVRow<Order> o) => o.customer.name.notEquals('Ada')), <String>['o3', 'o5'],
            reason: 'o4 has no customer and must not match "customer is not Ada"');
        expect(await ids((DVRow<Order> o) => o.customer.name.noneOf(<String>['Ada'])), <String>['o3', 'o5']);
      });

      test('a path negated with ~ does not pick the order with no customer', () async {
        expect(await ids((DVRow<Order> o) => ~o.customer.name.equals('Ada')), <String>['o3', 'o5']);
      });

      test('it combines with the order\'s own fields and with other paths', () async {
        expect(await ids((DVRow<Order> o) => (o.total > 150) & o.customer.name.equals('Ada')), <String>['o2']);
        expect(await ids((DVRow<Order> o) => o.customer.region.equals('EU') | o.customer.region.equals('US')), <String>['o1', 'o2', 'o3']);
        expect(await ids((DVRow<Order> o) => o.customer.vip.isTrue & o.customer.age.between(30, 40)), <String>['o1', 'o2']);
      });

      test('a soft-deleted customer is not found through the order that points at them', () async {
        await customers(rec).delete('c1');
        expect(await ids((DVRow<Order> o) => o.customer.name.equals('Ada')), isEmpty);
        expect(await ids((DVRow<Order> o) => o.customer.name.equals('Grace')), <String>['o3']);
      });

      test('a count and a page use it too', () async {
        expect(await Order.query.where((DVRow<Order> o) => o.customer.age > 30).count(), 3);
        final DVPaginator<Order> page = await Order.query
            .where((DVRow<Order> o) => o.customer.age > 30)
            .paginate(perPage: 2);
        expect(page.total, 3);
        expect(page.items, hasLength(2));
      });

      test('ordering by a field across the relation is refused, saying why', () {
        expect(
          () => Order.query.orderBy((DVRow<Order> o) => <DVOrder<Order>>[o.customer.name.asc]),
          throwsA(isA<UnsupportedError>().having((UnsupportedError e) => e.message, 'message', contains('join'))),
        );
      });

      test('comparing it with another field of the order is refused, not answered against the wrong table', () {
        expect(
          () => Order.query.where((DVRow<Order> o) => o.customer.age.gtField(o.total)),
          throwsA(isA<UnsupportedError>()),
        );
      });
    });
  }
}
