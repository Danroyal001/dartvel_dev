// Closing a tenant: DV.Tenants.remove(id).
//
// There was no way to do it. A multi-tenant application (hotel-dv, closing a
// hotel) wrote `DELETE FROM <t> WHERE dv_tenant = ?` over the registered
// tenant-scoped tables -- and a mounted module registered none of its tables
// (its generated client passed an empty set, the names being resolved at run
// time), so the app read every table with a dv_tenant column out of
// sqlite_master instead. A tenant left half removed keeps its guests' names,
// its staff's sessions and its operators on the list.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

DVRecordShape _shape(String table) => DVRecordShape(
      collection: table,
      fields: const <String, DVFieldType>{
        'id': DVFieldType.text,
        dvTenantColumnName: DVFieldType.text,
      },
    );

Future<void> _rows(DVDatabaseAdapter database, String table,
    Map<String, List<String>> idsByTenant) async {
  final DVRecordAdapter records = DVRecordAdapter.over(database);
  await records.ensure(_shape(table));
  for (final MapEntry<String, List<String>> tenant in idsByTenant.entries) {
    for (final String id in tenant.value) {
      await records.insert(
          table, <String, Object?>{'id': id, dvTenantColumnName: tenant.key});
    }
  }
}

Future<List<String>> _left(DVDatabaseAdapter database, String table) async =>
    <String>[
      for (final Map<String, Object?> row in await DVRecordAdapter.over(database)
          .find(table, orderBy: const <DVSort>[DVSort('id')]))
        '${row['dv_tenant']}/${row['id']}',
    ];

void main() {
  late DVDatabaseAdapter database;

  setUp(() {
    DVTenants.reset();
    dvModuleRegistry.resetForTesting();
    database = SqliteDVDatabaseAdapter.memory();
    const DVDatabase().configure(database);
  });

  tearDown(() {
    DVTenants.reset();
    dvModuleRegistry.resetForTesting();
    const DVDatabase().unconfigure();
  });

  group('a mounted module registers its tenant-scoped tables', () {
    test('under the names its mount gives them', () {
      dvModuleRegistry.register(
          id: 'store',
          mountPath: '/store',
          config: <String, Object?>{'data': 'schema-isolated'});
      dvModuleRegistry.register(id: 'rooms', mountPath: '/rooms');

      dvRegisterModuleTenantScopedTables('store', <String>{'orders'});
      dvRegisterModuleTenantScopedTables('rooms', <String>{'bookings'});

      expect(dvTenantScopedTables, containsAll(<String>['store_orders', 'bookings']));
    });

    test('so raw SQL over a module table that forgets the tenant is refused',
        () {
      dvModuleRegistry.register(id: 'rooms', mountPath: '/rooms');
      dvRegisterModuleTenantScopedTables('rooms', <String>{'bookings'});

      expect(dvUnscopedTablesIn('SELECT count(*) FROM bookings'),
          <String>['bookings']);
    });

    test('a module in a database of its own is not checked against the '
        "application's", () {
      dvModuleRegistry.register(
          id: 'ledger',
          mountPath: '/ledger',
          config: <String, Object?>{'data': 'database-isolated'});
      dvRegisterModuleTenantScopedTables('ledger', <String>{'entries'});

      expect(dvTenantScopedTables, isNot(contains('entries')));
    });
  });

  group('DV.Tenants.remove', () {
    test("removes the tenant's rows from every scoped table, modules' too, "
        'and nobody else\'s', () async {
      dvRegisterTenantScopedTables(<String>{'rooms'});
      dvModuleRegistry.register(
          id: 'store',
          mountPath: '/store',
          config: <String, Object?>{'data': 'schema-isolated'});
      dvRegisterModuleTenantScopedTables('store', <String>{'orders'});
      final DVDatabaseAdapter ledgerDatabase = SqliteDVDatabaseAdapter.memory();
      dvModuleRegistry.register(
          id: 'ledger',
          mountPath: '/ledger',
          config: <String, Object?>{'data': 'database-isolated'})
        .useDatabase(ledgerDatabase);
      dvRegisterModuleTenantScopedTables('ledger', <String>{'entries'});

      await _rows(database, 'rooms', <String, List<String>>{
        'acme': <String>['r1', 'r2'],
        'globex': <String>['r1'],
      });
      await _rows(database, 'store_orders', <String, List<String>>{
        'acme': <String>['o1'],
        'globex': <String>['o2'],
      });
      await _rows(ledgerDatabase, 'entries', <String, List<String>>{
        'acme': <String>['e1'],
        'globex': <String>['e2'],
      });

      final int removed = await const DVTenants().remove('acme');

      expect(removed, 4);
      expect(await _left(database, 'rooms'), <String>['globex/r1']);
      expect(await _left(database, 'store_orders'), <String>['globex/o2']);
      expect(await _left(ledgerDatabase, 'entries'), <String>['globex/e2']);
    });

    test("signs out the tenant's sessions and takes its Studio grants away",
        () async {
      final DVSessions sessions = DVSessions(store: DVMemorySessionStore());
      final DVIssuedSession acme = await sessions.create('u1', tenant: 'acme');
      final DVIssuedSession globex =
          await sessions.create('u1', tenant: 'globex');
      final DVStudioGrants grants = DVStudioGrants(database);
      await grants.grant('u1', tenant: 'acme');
      await grants.grant('u1', tenant: 'globex');

      await const DVTenants().remove('acme', sessions: sessions);

      expect(await sessions.authenticate(acme.token), isNull);
      expect(await sessions.authenticate(globex.token), isNotNull);
      expect(await grants.isGranted('u1', tenant: 'acme'), isFalse);
      expect(await grants.isGranted('u1', tenant: 'globex'), isTrue);
    });

    test('a table never created has nothing to remove', () async {
      dvRegisterTenantScopedTables(<String>{'never_used'});

      expect(await const DVTenants().remove('acme'), 0);
    });

    test('the default tenant is not removable', () async {
      expect(() => const DVTenants().remove(DVTenants.defaultTenant),
          throwsArgumentError);
      expect(() => const DVTenants().remove('  '), throwsArgumentError);
    });
  });
}
