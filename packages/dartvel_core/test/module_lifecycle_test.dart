// A module is a feature an application can switch on and off while it runs,
// the way a WordPress plugin is: enabled, disabled (the application keeps
// working, the module's pages, menus and listeners go away), uninstalled
// (its data is removed), and refused when another module still needs it.
// The state survives a restart because it is kept in a store, and the
// registry is what decides each transition.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  late DVModuleRegistry modules;
  late DVMemoryModuleStateStore store;
  late List<String> calls;

  DVModuleHooks hooksFor(String id) => DVModuleHooks(
        install: (DVModule m) => calls.add('$id.install'),
        enable: (DVModule m) => calls.add('$id.enable'),
        disable: (DVModule m) => calls.add('$id.disable'),
        uninstall: (DVModule m) => calls.add('$id.uninstall'),
        upgrade: (DVModule m, DVModuleUpgrade u) =>
            calls.add('$id.upgrade ${u.from}->${u.to}'),
      );

  void mountShop({
    String coreVersion = '1.0.0',
    String invoicingVersion = '1.0.0',
    bool invoicingEnabled = true,
  }) {
    modules.register(
      id: 'core',
      mountPath: '/',
      config: <String, Object?>{
        'deployment': 'embedded',
        'version': coreVersion,
        'required': true,
      },
      hooks: hooksFor('core'),
    );
    modules.register(
      id: 'invoicing',
      mountPath: '/',
      config: <String, Object?>{
        'deployment': 'embedded',
        'version': invoicingVersion,
        'dependsOn': <String>['core'],
        if (!invoicingEnabled) 'enabled': false,
        'settings': <String, Object?>{
          'currency': <String, Object?>{
            'type': 'string',
            'default': 'NGN',
            'label': 'Default currency',
          },
          'vatBasisPoints': <String, Object?>{'type': 'int', 'default': 750},
          'sendReceipts': <String, Object?>{'type': 'bool', 'default': true},
        },
      },
      hooks: hooksFor('invoicing'),
    );
    modules.register(
      id: 'reports',
      mountPath: '/reports',
      config: <String, Object?>{
        'deployment': 'embedded',
        'version': '1.0.0',
        'dependsOn': <String>['invoicing'],
      },
      hooks: hooksFor('reports'),
    );
  }

  setUp(() {
    modules = DVModuleRegistry();
    store = DVMemoryModuleStateStore();
    calls = <String>[];
  });

  group('boot', () {
    test('installs every enabled module once, requirements first', () async {
      mountShop();
      await modules.boot(store);
      expect(calls, <String>[
        'core.install',
        'core.enable',
        'invoicing.install',
        'invoicing.enable',
        'reports.install',
        'reports.enable',
      ]);
      expect(modules.isEnabled('invoicing'), isTrue);
      expect(modules('invoicing').lifecycle.value, DVModuleLifecycle.active);
      expect(store.states['invoicing']!.installedVersion, '1.0.0');
    });

    test('a second boot of the same versions runs no install hook', () async {
      mountShop();
      await modules.boot(store);
      calls.clear();

      modules = DVModuleRegistry();
      mountShop();
      await modules.boot(store);
      expect(calls, isEmpty);
      expect(modules.isEnabled('reports'), isTrue);
    });

    test('a new version runs the upgrade hook with both versions', () async {
      mountShop();
      await modules.boot(store);
      calls.clear();

      modules = DVModuleRegistry();
      mountShop(invoicingVersion: '1.1.0');
      await modules.boot(store);
      expect(calls, <String>['invoicing.upgrade 1.0.0->1.1.0']);
      expect(store.states['invoicing']!.installedVersion, '1.1.0');
    });

    test('a module disabled before the restart is still disabled after it',
        () async {
      mountShop();
      await modules.boot(store);
      await modules.disable('reports');

      modules = DVModuleRegistry();
      mountShop();
      await modules.boot(store);
      expect(modules.isEnabled('reports'), isFalse);
      expect(modules('reports').lifecycle.value, DVModuleLifecycle.suspended);
    });

    test('a mount that says enabled: false starts disabled and uninstalled',
        () async {
      mountShop(invoicingEnabled: false);
      await modules.boot(store);
      expect(modules.isEnabled('invoicing'), isFalse);
      expect(modules.isInstalled('invoicing'), isFalse);
      // reports needs invoicing, so it cannot be on either.
      expect(modules.isEnabled('reports'), isFalse);
      expect(calls, <String>['core.install', 'core.enable']);
    });
  });

  group('disable', () {
    test('suspends the module, runs its hook and persists', () async {
      mountShop();
      await modules.boot(store);
      calls.clear();
      await modules.disable('reports');
      expect(calls, <String>['reports.disable']);
      expect(modules.isEnabled('reports'), isFalse);
      expect(modules.isInstalled('reports'), isTrue);
      expect(store.states['reports']!.enabled, isFalse);
    });

    test('is refused while an enabled module requires it, naming it',
        () async {
      mountShop();
      await modules.boot(store);
      calls.clear();
      await expectLater(
        modules.disable('invoicing'),
        throwsA(isA<DVModuleDependencyException>()
            .having((DVModuleDependencyException e) => e.blocking,
                'blocking', <String>['reports'])
            .having((DVModuleDependencyException e) => '$e', 'message',
                contains('reports'))),
      );
      expect(modules.isEnabled('invoicing'), isTrue);
      expect(calls, isEmpty);
    });

    test('is refused for a required module', () async {
      mountShop();
      await modules.boot(store);
      await expectLater(
        modules.disable('core'),
        throwsA(isA<DVModuleRequiredException>()),
      );
      expect(modules.isEnabled('core'), isTrue);
    });

    test('dependentsOf names every module that requires it', () async {
      mountShop();
      await modules.boot(store);
      expect(modules.dependentsOf('core'), <String>['invoicing']);
      expect(modules.dependentsOf('invoicing'), <String>['reports']);
      expect(modules.dependenciesOf('reports'), <String>['invoicing']);
    });
  });

  group('enable', () {
    test('is refused while a requirement is disabled', () async {
      mountShop();
      await modules.boot(store);
      await modules.disable('reports');
      await modules.disable('invoicing');
      await expectLater(
        modules.enable('reports'),
        throwsA(isA<DVModuleDependencyException>().having(
            (DVModuleDependencyException e) => e.blocking,
            'blocking',
            <String>['invoicing'])),
      );
      expect(modules.isEnabled('reports'), isFalse);
    });

    test('installs a module that was never installed', () async {
      mountShop(invoicingEnabled: false);
      await modules.boot(store);
      calls.clear();
      await modules.enable('invoicing');
      expect(calls, <String>['invoicing.install', 'invoicing.enable']);
      expect(store.states['invoicing']!.installedVersion, '1.0.0');
    });

    test('an unknown id throws the unknown-module error', () async {
      mountShop();
      await modules.boot(store);
      expect(() => modules.enable('nope'),
          throwsA(isA<DVUnknownModuleException>()));
    });
  });

  group('uninstall', () {
    test('disables, runs the hook, purges the data and forgets settings',
        () async {
      mountShop();
      await modules.boot(store);
      final List<String> purged = <String>[];
      modules('reports').ownsData('Report', () async => purged.add('Report'));
      calls.clear();

      await modules.uninstall('reports');
      expect(calls, <String>['reports.disable', 'reports.uninstall']);
      expect(purged, <String>['Report']);
      expect(modules.isInstalled('reports'), isFalse);
      expect(modules.isEnabled('reports'), isFalse);
      expect(modules('reports').lifecycle.value, DVModuleLifecycle.unloaded);
      expect(store.states['reports']!.installedVersion, isNull);
    });

    test('the uninstall hook runs before the data is purged', () async {
      mountShop();
      await modules.boot(store);
      final List<String> order = <String>[];
      modules('reports').ownsData('Report', () async => order.add('purge'));
      calls.clear();
      await modules.uninstall('reports');
      // The hook may still need to read what it is about to lose.
      expect(calls.last, 'reports.uninstall');
      expect(order, <String>['purge']);
    });

    test('is refused while an installed module requires it', () async {
      mountShop();
      await modules.boot(store);
      await modules.disable('reports');
      // reports is off but still installed: its data may point at invoices.
      await expectLater(
        modules.uninstall('invoicing'),
        throwsA(isA<DVModuleDependencyException>().having(
            (DVModuleDependencyException e) => e.blocking,
            'blocking',
            <String>['reports'])),
      );
      expect(modules.isInstalled('invoicing'), isTrue);
    });

    test('a required module cannot be uninstalled', () async {
      mountShop();
      await modules.boot(store);
      await expectLater(
          modules.uninstall('core'), throwsA(isA<DVModuleRequiredException>()));
    });

    test('enabling it again installs it fresh', () async {
      mountShop();
      await modules.boot(store);
      await modules.uninstall('reports');
      calls.clear();
      await modules.enable('reports');
      expect(calls, <String>['reports.install', 'reports.enable']);
    });

    test('stays uninstalled across a restart', () async {
      mountShop();
      await modules.boot(store);
      await modules.uninstall('reports');
      calls.clear();
      modules = DVModuleRegistry();
      mountShop();
      await modules.boot(store);
      expect(modules.isInstalled('reports'), isFalse);
      expect(calls, isEmpty);
    });
  });

  group('settings', () {
    test('reads the declared default until one is saved', () async {
      mountShop();
      await modules.boot(store);
      final DVModuleSettings settings = modules('invoicing').settings;
      expect(settings.get<String>('currency'), 'NGN');
      expect(settings.get<int>('vatBasisPoints'), 750);
      await settings.set('currency', 'USD');
      expect(settings.get<String>('currency'), 'USD');
      expect(store.states['invoicing']!.settings['currency'], 'USD');
    });

    test('survive a restart', () async {
      mountShop();
      await modules.boot(store);
      await modules('invoicing').settings.set('sendReceipts', false);
      modules = DVModuleRegistry();
      mountShop();
      await modules.boot(store);
      expect(modules('invoicing').settings.get<bool>('sendReceipts'), isFalse);
    });

    test('refuse a key the module does not declare', () async {
      mountShop();
      await modules.boot(store);
      await expectLater(modules('invoicing').settings.set('colour', 'red'),
          throwsA(isA<ArgumentError>()));
    });

    test('refuse a value of the wrong type rather than store it', () async {
      mountShop();
      await modules.boot(store);
      await expectLater(
          modules('invoicing').settings.set('vatBasisPoints', '7.5%'),
          throwsA(isA<ArgumentError>()));
      expect(modules('invoicing').settings.get<int>('vatBasisPoints'), 750);
    });

    test('describe themselves for a generated settings form', () async {
      mountShop();
      await modules.boot(store);
      final List<DVModuleSetting> fields = modules('invoicing').settings.fields;
      expect(fields.map((DVModuleSetting f) => f.key),
          <String>['currency', 'vatBasisPoints', 'sendReceipts']);
      expect(fields.first.label, 'Default currency');
      expect(fields.first.type, DVModuleSettingType.string);
      // A field with no label is labelled from its key, never left blank.
      expect(fields[1].label, 'Vat basis points');
    });

    test('are emptied by uninstall', () async {
      mountShop();
      await modules.boot(store);
      await modules('invoicing').settings.set('currency', 'USD');
      await modules.uninstall('reports');
      await modules.disable('invoicing');
      await modules.uninstall('invoicing');
      await modules.enable('invoicing');
      expect(modules('invoicing').settings.get<String>('currency'), 'NGN');
    });
  });

  group('contributions', () {
    const DVModuleSlot<String> menu = DVModuleSlot<String>('test.menu');

    test('come from enabled modules only, in order', () async {
      mountShop();
      await modules.boot(store);
      modules('reports').contribute(menu, 'Reports', order: 30);
      modules('invoicing').contribute(menu, 'Invoices', order: 10);
      modules.contribute(menu, 'Home', order: 0);
      expect(modules.contributions(menu), <String>['Home', 'Invoices', 'Reports']);

      await modules.disable('reports');
      expect(modules.contributions(menu), <String>['Home', 'Invoices']);

      await modules.enable('reports');
      expect(modules.contributions(menu), <String>['Home', 'Invoices', 'Reports']);
    });

    test('carry the module that made them', () async {
      mountShop();
      await modules.boot(store);
      modules('invoicing').contribute(menu, 'Invoices');
      final List<DVModuleContribution<String>> all =
          modules.contributionsWithOwners(menu);
      expect(all.single.moduleId, 'invoicing');
      expect(all.single.value, 'Invoices');
    });

    test('a slot is typed: another slot with the same name is the same slot',
        () async {
      mountShop();
      await modules.boot(store);
      modules('invoicing').contribute(menu, 'Invoices');
      expect(modules.contributions(const DVModuleSlot<String>('test.menu')),
          <String>['Invoices']);
    });
  });

  group('changes', () {
    test('every transition is announced', () async {
      mountShop();
      await modules.boot(store);
      final List<String> seen = <String>[];
      final StreamSubscription<DVModule> sub =
          modules.changes.listen((DVModule m) => seen.add(m.id));
      await modules.disable('reports');
      await modules.enable('reports');
      await modules('invoicing').settings.set('currency', 'USD');
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen, <String>['reports', 'reports', 'invoicing']);
    });
  });

  group('topics', () {
    test("a disabled module's subscriptions go quiet and come back", () async {
      mountShop();
      await modules.boot(store);
      final List<Object?> heard = <Object?>[];
      modules('reports').subscribe('commerce.purchase', heard.add);
      await modules.publish('commerce.purchase', 1);
      await modules.disable('reports');
      await modules.publish('commerce.purchase', 2);
      await modules.enable('reports');
      await modules.publish('commerce.purchase', 3);
      expect(heard, <Object?>[1, 3]);
    });
  });

  test('without boot every registered module is enabled, as before', () {
    mountShop();
    expect(modules.isEnabled('reports'), isTrue);
    expect(modules('reports').enabled, isTrue);
  });

  test('a failing install hook leaves the module off and says which', () async {
    modules.register(
      id: 'broken',
      mountPath: '/b',
      config: const <String, Object?>{'deployment': 'embedded', 'version': '1'},
      hooks: DVModuleHooks(install: (_) => throw StateError('no table')),
    );
    await modules.boot(store);
    expect(modules.isEnabled('broken'), isFalse);
    expect(modules('broken').lifecycle.value, DVModuleLifecycle.failed);
    expect(modules('broken').failure, contains('no table'));
  });

  group('pages of a switched-off module', () {
    test('are found by route, whatever the mount point', () async {
      mountShop();
      await modules.boot(store);
      modules.routeOwners = const <String, String>{
        '/invoices': 'invoicing',
        '/invoices/:id': 'invoicing',
        '/reports/sales': 'reports',
      };
      expect(modules.disabledOwnerOf('/invoices/42'), isNull);
      await modules.disable('reports');
      expect(modules.disabledOwnerOf('/reports/sales'), 'reports');
      expect(modules.disabledOwnerOf('/reports/sales?x=1'), 'reports');
      expect(modules.disabledOwnerOf('/invoices/42'), isNull);
      // A page nobody owns is the application's, and stays.
      expect(modules.disabledOwnerOf('/'), isNull);
      // A longer path is not the same page.
      expect(modules.disabledOwnerOf('/reports/sales/2026'), isNull);
    });
  });

  group('a client mirroring its server', () {
    test("takes the server's answer without running any hook", () async {
      mountShop();
      await modules.boot(store);
      await modules.disable('reports');
      final Map<String, Object?> wire = modules.publicStates();
      // Only on and installed travel: settings stay on the server.
      expect(wire['reports'], <String, Object?>{'enabled': false, 'installed': true});

      final DVModuleRegistry client = DVModuleRegistry();
      final DVModuleRegistry saved = modules;
      modules = client;
      mountShop();
      calls.clear();
      client.adoptPublic(wire);
      expect(calls, isEmpty);
      expect(client.isEnabled('reports'), isFalse);
      expect(client.isEnabled('invoicing'), isTrue);
      modules = saved;
    });
  });

  test('a refused setting says what it takes in plain words', () async {
    mountShop();
    await modules.boot(store);
    await expectLater(
      modules('invoicing').settings.set('vatBasisPoints', 'lots'),
      throwsA(isA<ArgumentError>().having((ArgumentError e) => '$e', 'message',
          allOf(contains('a whole number'), isNot(contains('a int'))))),
    );
  });
}
