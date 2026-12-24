// A feature each tenant switches for itself.
//
// Module state was one setting for the whole application: the
// `dartvel_module_state` table had no tenant, and the gate in front of a
// module's pages and functions read the application-wide switch. A
// multi-tenant application could not let one tenant turn a feature off for
// itself (hotel-dv, H21: only the platform owner could switch features, and
// every other hotel saw them read-only).
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  late MemoryDVDatabaseAdapter database;

  setUp(() {
    database = MemoryDVDatabaseAdapter();
    dvModuleRegistry.resetForTesting();
    DVTenants.reset();
  });

  tearDown(() {
    dvModuleRegistry.resetForTesting();
    DVTenants.reset();
  });

  _removedTenant();

  const DVTenants tenants = DVTenants();

  Future<void> boot() async {
    dvModuleRegistry.register(id: 'bar', mountPath: '/bar');
    dvModuleRegistry.register(id: 'spa', mountPath: '/spa');
    dvModuleRegistry.register(
        id: 'spa_bookings',
        mountPath: '/spa-bookings',
        config: <String, Object?>{
          'dependsOn': <String>['spa'],
        });
    await dvModuleRegistry.boot(DVDatabaseModuleStateStore(database));
  }

  test('one tenant switches a module off for itself, and nobody else',
      () async {
    await boot();

    await dvModuleRegistry.disable('bar', tenant: 'grand');

    expect(tenants.withTenant('grand', () => dvModuleRegistry.isEnabled('bar')),
        isFalse);
    expect(tenants.withTenant('palm', () => dvModuleRegistry.isEnabled('bar')),
        isTrue);
    expect(dvModuleRegistry.isEnabled('bar'), isTrue,
        reason: 'the application-wide switch is untouched');
    expect(dvModuleRegistry.isEnabledFor('bar', 'grand'), isFalse);
    // What the app in the tenant's browser is told.
    expect(
        tenants.withTenant('grand', () => dvModuleRegistry.publicStates()['bar']),
        containsPair('enabled', false));
    // A tenant's pages follow its switch.
    dvModuleRegistry.routeOwners = const <String, String>{'/bar': 'bar'};
    expect(
        tenants.withTenant('grand', () => dvModuleRegistry.disabledOwnerOf('/bar')),
        'bar');
    expect(
        tenants.withTenant('palm', () => dvModuleRegistry.disabledOwnerOf('/bar')),
        isNull);
  });

  test("a tenant's switch is kept across a restart", () async {
    await boot();
    await dvModuleRegistry.disable('bar', tenant: 'grand');

    dvModuleRegistry.resetForTesting();
    await boot();

    expect(dvModuleRegistry.isEnabledFor('bar', 'grand'), isFalse);
    expect(dvModuleRegistry.isEnabledFor('bar', 'palm'), isTrue);

    await dvModuleRegistry.enable('bar', tenant: 'grand');
    expect(dvModuleRegistry.isEnabledFor('bar', 'grand'), isTrue);
  });

  test("a tenant's switch keeps to the modules' requirements", () async {
    await boot();

    await expectLater(dvModuleRegistry.disable('spa', tenant: 'grand'),
        throwsA(isA<DVModuleDependencyException>()));
    await dvModuleRegistry.disable('spa_bookings', tenant: 'grand');
    await dvModuleRegistry.disable('spa', tenant: 'grand');
    await expectLater(dvModuleRegistry.enable('spa_bookings', tenant: 'grand'),
        throwsA(isA<DVModuleDependencyException>()));
  });

  test('switched off for the whole application, it is off for every tenant',
      () async {
    await boot();
    await dvModuleRegistry.enable('bar', tenant: 'grand');
    await dvModuleRegistry.disable('bar');

    expect(dvModuleRegistry.isEnabledFor('bar', 'grand'), isFalse);
  });
}

void _removedTenant() {
  test("a removed tenant's switches go with it", () async {
    final MemoryDVDatabaseAdapter database = MemoryDVDatabaseAdapter();
    const DVDatabase().configure(database);
    addTearDown(() => const DVDatabase().unconfigure());
    dvModuleRegistry.register(id: 'bar', mountPath: '/bar');
    await dvModuleRegistry.boot(DVDatabaseModuleStateStore(database));
    await dvModuleRegistry.disable('bar', tenant: 'grand');

    await const DVTenants().remove('grand');

    expect(dvModuleRegistry.switchedOffBy('grand'), isEmpty);
    dvModuleRegistry.resetForTesting();
    dvModuleRegistry.register(id: 'bar', mountPath: '/bar');
    await dvModuleRegistry.boot(DVDatabaseModuleStateStore(database));
    expect(dvModuleRegistry.isEnabledFor('bar', 'grand'), isTrue,
        reason: 'a tenant opened later under the name starts as the app does');
  });
}
