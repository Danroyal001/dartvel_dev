// Relationships between models: belongs-to, has-many, eager loading, and the
// foreign key the database enforces.
//
// NEW_SPEC.md: "Automatic relationships." A field named `<model>Id` that
// refers to a declared model is a relation. It gives a typed predicate on the
// owner (`order.customer.equals(ada)`), a lazy accessor (`order.customer`),
// the inverse on the target (`customer.orders`), eager loading that is one
// extra statement however many rows (`include`), and a foreign key.
import 'dart:io' as io;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

class Customer {
  Customer(this.id, this.name, {this.vip = false});
  final String id;
  final String name;
  final bool vip;

  static const List<String> columns = <String>['id', 'name', 'vip'];
  static const Map<String, String> types = <String, String>{
    'id': 'VARCHAR(255)',
    'name': 'TEXT',
    'vip': 'BIGINT',
  };
  static Customer fromRecord(DVRecord r) => Customer(
    r.values['id']! as String,
    r.values['name']! as String,
    vip: r.values['vip'] == 1,
  );

  // What the generator writes on the target of a relation.
  static final Expando<List<Order>> _ordersSlot = Expando<List<Order>>('orders');
  DVRelationList<Customer, Order> get orders => DVRelationList<Customer, Order>(
    this,
    _ordersSlot,
    Order.query.where((DVRow<Order> o) => o.customerId.equals(id)),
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

  // What the generator writes on the model that holds the key.
  static final Expando<DVLoaded<Customer>> _customerSlot = Expando<DVLoaded<Customer>>('customer');
  DVRelation<Order, Customer> get customer => DVRelation<Order, Customer>(
    this,
    _customerSlot,
    () => customerId == null ? Future<Customer?>.value() : Customer.query.find(customerId!),
  );

  static DVQuery<Order> Function() queryOver = () => throw StateError('not wired');
  static DVQuery<Order> get query => queryOver();
}

extension $OrderFields on DVRow<Order> {
  DVTextField<Order> get id => const DVTextField<Order>('id');
  DVNullableTextField<Order> get customerId => const DVNullableTextField<Order>('customerId');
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
  DVTextField<Customer> get id => const DVTextField<Customer>('id');
  DVBoolField<Customer> get vip => const DVBoolField<Customer>('vip');
  DVHasMany<Customer, Order> get orders => DVHasMany<Customer, Order>(
    parentKeyOf: (Customer c) => c.id,
    parentKeyColumn: 'id',
    childColumn: 'customerId',
    childForeignKeyOf: (Order o) => o.customerId,
    child: () => Order.query,
    store: (Customer c, List<Order> items) => Customer._ordersSlot[c] = items,
  );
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
    group('relations on ${e.name}', () {
      late DVDatabaseAdapter db;
      late _Recording rec;

      DVRecordTable customers(DVDatabaseAdapter d) => DVRecordTable(
        table: 'rl_customers', key: 'id', columns: Customer.columns, types: Customer.types, softDelete: true, database: d);
      DVRecordTable orders(DVDatabaseAdapter d) => DVRecordTable(
        table: 'rl_orders', key: 'id', columns: Order.columns, types: Order.types, database: d);

      setUp(() async {
        db = e.open();
        if (e.engine == DVDatabaseEngine.sqlite) await db.execute('PRAGMA foreign_keys = ON');
        for (final String t in <String>['rl_orders', 'rl_customers']) {
          await db.execute('DROP TABLE IF EXISTS $t');
        }
        rec = _Recording(db);
        await customers(rec).ensureSchema();
        await orders(rec).ensureSchema();
        Customer.queryOver = () => DVQuery<Customer>(DVQuerySource<Customer>(table: () => customers(rec), load: Customer.fromRecord));
        Order.queryOver = () => DVQuery<Order>(DVQuerySource<Order>(table: () => orders(rec), load: Order.fromRecord));
        for (final (String, String, bool) c in <(String, String, bool)>[('c1', 'Ada', true), ('c2', 'Grace', false), ('c3', 'Lin', false)]) {
          await customers(rec).write(<String, Object?>{'id': c.$1, 'name': c.$2, 'vip': c.$3 ? 1 : 0});
        }
        for (final Order o in <Order>[
          Order('o1', 'c1', 100), Order('o2', 'c1', 200), Order('o3', 'c2', 300), Order('o4', null, 400), Order('o5', 'c1', 500),
        ]) {
          await orders(rec).write(o.toRow());
        }
        rec.statements.clear();
      });
      tearDown(() async {
        for (final String t in <String>['rl_orders', 'rl_customers']) {
          await db.execute('DROP TABLE IF EXISTS $t');
        }
        await e.close(db);
      });

      int selects() => rec.statements.where((String s) => s.toUpperCase().startsWith('SELECT')).length;

      test('belongs-to: the owner is filtered by the related model, or by its absence', () async {
        final Customer ada = (await Customer.query.find('c1'))!;
        expect(<String>[for (final Order o in await Order.query.where((DVRow<Order> o) => o.customer.equals(ada)).all()) o.id],
            unorderedEquals(<String>['o1', 'o2', 'o5']));
        final Customer grace = (await Customer.query.find('c2'))!;
        expect(<String>[for (final Order o in await Order.query.where((DVRow<Order> o) => o.customer.oneOf(<Customer>[ada, grace])).all()) o.id],
            unorderedEquals(<String>['o1', 'o2', 'o3', 'o5']));
        expect(<String>[for (final Order o in await Order.query.where((DVRow<Order> o) => o.customer.isNull).all()) o.id], <String>['o4']);
        expect((await Order.query.where((DVRow<Order> o) => o.customer.isNotNull).count()), 4);
      });

      test('an unloaded relation says so rather than answering null', () async {
        final Order order = (await Order.query.find('o1'))!;
        expect(order.customer.isLoaded, isFalse);
        expect(() => order.customer.value, throwsA(isA<DVRelationNotLoadedError>()));
        final Customer? loaded = await order.customer.load();
        expect(loaded?.name, 'Ada');
        expect(order.customer.isLoaded, isTrue);
        expect(order.customer.value?.name, 'Ada');
        final Order orphan = (await Order.query.find('o4'))!;
        expect(await orphan.customer.load(), isNull);
        expect(orphan.customer.value, isNull, reason: 'loaded, and there is none');
      });

      test('include loads the related rows in one more statement, not one per row', () async {
        final List<Order> all = await Order.query
            .orderBy((DVRow<Order> o) => <DVOrder<Order>>[o.id.asc])
            .include((DVRow<Order> o) => <DVInclude<Order>>[o.customer])
            .all();
        expect(selects(), 2, reason: 'orders, then the customers they name');
        expect(<String?>[for (final Order o in all) o.customer.value?.name], <String?>['Ada', 'Ada', 'Grace', null, 'Ada']);
        expect(all.every((Order o) => o.customer.isLoaded), isTrue);
      });

      test('include works on first, find and pages too', () async {
        final Order? one = await Order.query.include((DVRow<Order> o) => <DVInclude<Order>>[o.customer]).find('o3');
        expect(one!.customer.value?.name, 'Grace');
        final DVPaginator<Order> page = await Order.query
            .include((DVRow<Order> o) => <DVInclude<Order>>[o.customer])
            .paginate(perPage: 2);
        expect(page.items.every((Order o) => o.customer.isLoaded), isTrue);
      });

      test('has-many: the inverse is a query scoped to the owner', () async {
        final Customer ada = (await Customer.query.find('c1'))!;
        expect(await ada.orders.query.count(), 3);
        expect(await ada.orders.where((DVRow<Order> o) => o.total > 150).count(), 2);
        expect(() => ada.orders.items, throwsA(isA<DVRelationNotLoadedError>()));
        final List<Order> loaded = await ada.orders.load();
        expect(<String>[for (final Order o in loaded) o.id], unorderedEquals(<String>['o1', 'o2', 'o5']));
        expect(ada.orders.items.length, 3);
      });

      test('include on has-many loads every owner children in one statement', () async {
        final List<Customer> all = await Customer.query
            .orderBy((DVRow<Customer> c) => <DVOrder<Customer>>[c.id.asc])
            .include((DVRow<Customer> c) => <DVInclude<Customer>>[c.orders])
            .all();
        expect(selects(), 2);
        expect(<int>[for (final Customer c in all) c.orders.items.length], <int>[3, 1, 0]);
      });

      test('a related row the reader may not see (soft-deleted) is a null, not a stale copy', () async {
        await customers(db).delete('c2');
        final List<Order> all = await Order.query
            .where((DVRow<Order> o) => o.id.equals('o3'))
            .include((DVRow<Order> o) => <DVInclude<Order>>[o.customer])
            .all();
        expect(all.single.customer.value, isNull);
      });

      test('a condition on the related model is one statement: has, any and none', () async {
        // Ada (c1) is a vip with three orders; Grace (c2) has one; Lin (c3) none.
        Future<List<String>> ordersOf(DVWhere<Order> Function(DVRow<Order>) p) async =>
            <String>[for (final Order o in await Order.query.where(p).orderBy((DVRow<Order> r) => <DVOrder<Order>>[r.id.asc]).all()) o.id];
        Future<List<String>> customersOf(DVWhere<Customer> Function(DVRow<Customer>) p) async =>
            <String>[for (final Customer c in await Customer.query.where(p).orderBy((DVRow<Customer> r) => <DVOrder<Customer>>[r.id.asc]).all()) c.id];
        if (e.engine == null) {
          await expectLater(
            ordersOf((DVRow<Order> o) => o.customer.has((DVRow<Customer> c) => c.vip.isTrue)),
            throwsA(anything),
            reason: 'the in-memory development database runs no subqueries, and says so',
          );
          return;
        }
        rec.statements.clear();
        expect(await ordersOf((DVRow<Order> o) => o.customer.has((DVRow<Customer> c) => c.vip.isTrue)), <String>['o1', 'o2', 'o5']);
        expect(selects(), 1, reason: 'one statement, not the customers loaded and filtered');
        expect(await ordersOf((DVRow<Order> o) => o.customer.has((DVRow<Customer> c) => c.vip.isFalse)), <String>['o3']);
        expect(await customersOf((DVRow<Customer> c) => c.orders.any((DVRow<Order> o) => o.total > 250)), <String>['c1', 'c2']);
        expect(await customersOf((DVRow<Customer> c) => c.orders.any()), <String>['c1', 'c2']);
        expect(await customersOf((DVRow<Customer> c) => c.orders.none()), <String>['c3']);
        expect(await customersOf((DVRow<Customer> c) => c.orders.none((DVRow<Order> o) => o.total > 250)), <String>['c3']);
        // Composes with other conditions.
        expect(
          await customersOf((DVRow<Customer> c) => c.vip.isTrue & c.orders.any((DVRow<Order> o) => o.total < 150)),
          <String>['c1'],
        );
        // A soft-deleted customer is not one the condition sees.
        await customers(db).delete('c1');
        expect(await ordersOf((DVRow<Order> o) => o.customer.has((DVRow<Customer> c) => c.vip.isTrue)), isEmpty);
      });

      test('a customer filter and its orders compose: customers who have a big order', () async {
        // A relation is a key: this is a subquery by key, done as two
        // statements, never by loading every order.
        final List<Order> big = await Order.query.where((DVRow<Order> o) => o.total >= 300).all();
        final List<String> ids = <String>[for (final Order o in big) if (o.customerId != null) o.customerId!];
        final List<Customer> who = await Customer.query.where((DVRow<Customer> c) => c.id.oneOf(ids)).all();
        expect(<String>[for (final Customer c in who) c.name], unorderedEquals(<String>['Ada', 'Grace']));
      });

      if (e.engine != null) {
        test('the foreign key refuses an order for a customer that does not exist', () async {
          await db.execute('DROP TABLE IF EXISTS rl_orders');
          await db.execute('DROP TABLE IF EXISTS rl_customers');
          Map<String, Object?> table(String name, List<String> cols, Map<String, String> types, List<Object?> fks) => <String, Object?>{
            'table': name, 'model': name, 'tenantScoped': false, 'columns': cols,
            'columnTypes': <String, Object?>{for (final MapEntry<String, String> t in types.entries) t.key: <String, Object?>{'type': t.value, 'nullable': true}},
            'createSql': 'CREATE TABLE IF NOT EXISTS $name (${<String>[for (final String c in cols) '$c ${types[c]}${c == 'id' ? ' PRIMARY KEY' : ''}'].join(', ')})',
            'indexes': <Object?>[], 'foreignKeys': fks,
          };
          await dvApplyGeneratedSchema(db, <Map<String, Object?>>[
            table('rl_orders', Order.columns, Order.types, <Object?>[
              <String, Object?>{'column': 'customerId', 'references': 'rl_customers', 'referencesColumn': 'id', 'onDelete': 'restrict'},
            ]),
            table('rl_customers', Customer.columns, Customer.types, <Object?>[]),
          ], engine: e.engine!);
          await db.execute("INSERT INTO rl_customers (id, name, vip) VALUES ('c1', 'Ada', 1)");
          await db.execute("INSERT INTO rl_orders (id, customerId, total) VALUES ('o1', 'c1', 1)");
          await expectLater(db.execute("INSERT INTO rl_orders (id, customerId, total) VALUES ('o2', 'nobody', 1)"), throwsA(anything));
        });
      }
    });
  }
}
