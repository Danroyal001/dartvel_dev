// Studio manages modules the way a WordPress admin manages plugins: it lists
// each one with its state, switches it on and off, removes it (and the data
// it owns), and edits its settings. The registry decides every transition;
// the API only asks it and says what it answered, so a refusal in code is a
// refusal in Studio with the same reason.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Request _request(String method, String path, {Object? body}) => Request(
      method: method,
      url: Uri.parse('http://localhost/__studio/api/$path'),
      headers: Headers(<String, String>{
        'x-dartvel-csrf-token': 'test-token-test-token-test-token',
        if (body != null) 'content-type': 'application/json',
      }),
      bodyStream: body == null
          ? const Stream<List<int>>.empty()
          : Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
    );

void main() {
  late DVModuleRegistry modules;
  late DVStudioApi api;
  late List<String> purged;

  setUp(() async {
    modules = DVModuleRegistry();
    purged = <String>[];
    modules.register(
      id: 'core',
      mountPath: '/',
      config: <String, Object?>{
        'deployment': 'embedded',
        'version': '1.0.0',
        'required': true,
      },
    );
    modules
        .register(
          id: 'invoicing',
          mountPath: '/invoices',
          config: <String, Object?>{
            'deployment': 'embedded',
            'name': 'Invoicing',
            'description': 'Bills customers and keeps the receipts.',
            'version': '2.1.0',
            'dependsOn': <String>['core'],
            'settings': <String, Object?>{
              'currency': <String, Object?>{
                'type': 'choice',
                'options': <String>['NGN', 'USD'],
                'default': 'NGN',
                'label': 'Currency',
                'help': 'What new invoices are written in.',
              },
              'vatBasisPoints': <String, Object?>{'type': 'int', 'default': 750},
              'rounding': <String, Object?>{'type': 'double', 'default': 0.5},
              'sendReceipts': <String, Object?>{'type': 'bool', 'default': true},
              'footer': <String, Object?>{'type': 'string', 'default': ''},
            },
          },
        )
        .ownsData('Invoices', () => purged.add('Invoices'));
    modules.register(
      id: 'reports',
      mountPath: '/reports',
      config: <String, Object?>{
        'deployment': 'embedded',
        'version': '1.0.0',
        'dependsOn': <String>['invoicing'],
      },
    );
    await modules.boot(DVMemoryModuleStateStore());
    api = DVStudioApi(database: MemoryDVDatabaseAdapter(), modules: modules);
  });
  tearDown(DVAuthAuthorization.reset);

  Future<(int, Map<String, Object?>)> call(String method, String path,
      {Object? body}) async {
    final Response response =
        await api.respond(_request(method, path, body: body), path);
    final String text = utf8.decode(await response.body!.bytes());
    return (response.status, (jsonDecode(text) as Map).cast<String, Object?>());
  }

  Map<String, Object?> moduleIn(Map<String, Object?> body, String id) =>
      ((body['modules']! as List).cast<Map<Object?, Object?>>())
          .firstWhere((Map<Object?, Object?> m) => m['id'] == id)
          .cast<String, Object?>();

  group('GET modules/state', () {
    test('lists every module with its state, links and settings', () async {
      final (int status, Map<String, Object?> body) =
          await call('GET', 'modules/state');
      expect(status, 200);
      expect(body['canEdit'], isTrue);
      expect(
          (body['modules']! as List).map((Object? m) => (m! as Map)['id']),
          <String>['core', 'invoicing', 'reports']);
      final Map<String, Object?> invoicing = moduleIn(body, 'invoicing');
      expect(invoicing['name'], 'Invoicing');
      expect(invoicing['description'], 'Bills customers and keeps the receipts.');
      expect(invoicing['version'], '2.1.0');
      expect(invoicing['enabled'], isTrue);
      expect(invoicing['installed'], isTrue);
      expect(invoicing['required'], isFalse);
      expect(invoicing['dependsOn'], <String>['core']);
      expect(invoicing['dependents'], <String>['reports']);
      expect(invoicing['ownedData'], <String>['Invoices']);
      expect(invoicing['failure'], isNull);
      expect(invoicing['lifecycle'], 'active');
      expect(moduleIn(body, 'core')['required'], isTrue);

      final List<Map<Object?, Object?>> settings =
          (invoicing['settings']! as List).cast<Map<Object?, Object?>>();
      expect(settings.map((Map<Object?, Object?> s) => s['key']), <String>[
        'currency',
        'vatBasisPoints',
        'rounding',
        'sendReceipts',
        'footer',
      ]);
      expect(settings.first, <String, Object?>{
        'key': 'currency',
        'type': 'choice',
        'label': 'Currency',
        'help': 'What new invoices are written in.',
        'options': <String>['NGN', 'USD'],
        'default': 'NGN',
        'value': 'NGN',
      });
      expect(settings[1]['type'], 'int');
      expect(settings[2]['type'], 'double');
      expect(settings[3]['type'], 'bool');
      expect(settings[4]['type'], 'string');
    });

    test('a caller who may not manage modules can still read, and is told so',
        () async {
      const DVAuthAuthorization().registerAction(
          dvStudioManageModulesAction, (Object? caller, Object? _) => false);
      final (int status, Map<String, Object?> body) =
          await call('GET', 'modules/state');
      expect(status, 200);
      expect(body['canEdit'], isFalse);
    });
  });

  group('POST modules/<id>/<action>', () {
    test('disable switches it off, and it reads off afterwards', () async {
      await modules.disable('reports');
      final (int status, Map<String, Object?> body) =
          await call('POST', 'modules/invoicing/disable');
      expect(status, 200);
      expect(body['module'], isA<Map<Object?, Object?>>());
      expect((body['module']! as Map)['enabled'], isFalse);
      expect(modules.isEnabled('invoicing'), isFalse);
      final (_, Map<String, Object?> state) = await call('GET', 'modules/state');
      expect(moduleIn(state, 'invoicing')['enabled'], isFalse);
      expect(moduleIn(state, 'invoicing')['lifecycle'], 'suspended');
    });

    test('enable switches it back on', () async {
      await modules.disable('reports');
      await modules.disable('invoicing');
      final (int status, Map<String, Object?> body) =
          await call('POST', 'modules/invoicing/enable');
      expect(status, 200);
      expect((body['module']! as Map)['enabled'], isTrue);
      expect(modules.isEnabled('invoicing'), isTrue);
    });

    test('a module another one needs is refused with 409 and who blocks it',
        () async {
      final (int status, Map<String, Object?> body) =
          await call('POST', 'modules/invoicing/disable');
      expect(status, 409);
      expect(body['blocking'], <String>['reports']);
      expect('${body['error']}', contains('reports'));
      expect(modules.isEnabled('invoicing'), isTrue);
    });

    test('enabling one whose requirement is off is refused with 409', () async {
      await modules.disable('reports');
      await modules.disable('invoicing');
      final (int status, Map<String, Object?> body) =
          await call('POST', 'modules/reports/enable');
      expect(status, 409);
      expect(body['blocking'], <String>['invoicing']);
      expect(modules.isEnabled('reports'), isFalse);
    });

    test('a required module is refused with 409 and its reason', () async {
      final (int status, Map<String, Object?> body) =
          await call('POST', 'modules/core/disable');
      expect(status, 409);
      expect('${body['error']}', contains('required'));
      expect(body['blocking'], isEmpty);
      expect(modules.isEnabled('core'), isTrue);
    });

    test('uninstall removes it and deletes the data it owns', () async {
      await modules.uninstall('reports');
      final (int status, Map<String, Object?> body) =
          await call('POST', 'modules/invoicing/uninstall');
      expect(status, 200);
      expect(purged, <String>['Invoices']);
      expect((body['module']! as Map)['installed'], isFalse);
      expect(modules.isInstalled('invoicing'), isFalse);
    });

    test('an unknown module is 404', () async {
      final (int status, _) = await call('POST', 'modules/nope/disable');
      expect(status, 404);
    });

    test('an unknown action is 404', () async {
      final (int status, _) = await call('POST', 'modules/reports/explode');
      expect(status, 404);
    });

    test('a GET on an action is 405', () async {
      final (int status, _) = await call('GET', 'modules/reports/disable');
      expect(status, 405);
    });

    test('a caller who may not manage modules is refused, and nothing changes',
        () async {
      const DVAuthAuthorization().registerAction(
          dvStudioManageModulesAction, (Object? caller, Object? _) => false);
      final (int status, _) = await call('POST', 'modules/reports/disable');
      expect(status, 403);
      expect(modules.isEnabled('reports'), isTrue);
    });

    test('a write without the CSRF header is refused', () async {
      final Response response = await api.respond(
        Request(
          method: 'POST',
          url: Uri.parse('http://localhost/__studio/api/modules/reports/disable'),
          headers: Headers(<String, String>{}),
          bodyStream: const Stream<List<int>>.empty(),
        ),
        'modules/reports/disable',
      );
      expect(response.status, 403);
      expect(modules.isEnabled('reports'), isTrue);
    });
  });

  group('PUT modules/<id>/settings', () {
    test('saves each value, and the state shows them', () async {
      final (int status, Map<String, Object?> body) =
          await call('PUT', 'modules/invoicing/settings', body: <String, Object?>{
        'currency': 'USD',
        'vatBasisPoints': 500,
        'rounding': 1,
        'sendReceipts': false,
        'footer': 'Thank you',
      });
      expect(status, 200);
      final DVModuleSettings settings = modules.get('invoicing').settings;
      expect(settings.get<String>('currency'), 'USD');
      expect(settings.get<int>('vatBasisPoints'), 500);
      expect(settings.get<double>('rounding'), 1.0);
      expect(settings.get<bool>('sendReceipts'), isFalse);
      expect(settings.get<String>('footer'), 'Thank you');
      final List<Map<Object?, Object?>> shown =
          ((body['module']! as Map)['settings']! as List)
              .cast<Map<Object?, Object?>>();
      expect(shown.first['value'], 'USD');
    });

    test('a value of the wrong type is 400 with the reason, and nothing is saved',
        () async {
      final (int status, Map<String, Object?> body) =
          await call('PUT', 'modules/invoicing/settings', body: <String, Object?>{
        'currency': 'USD',
        'vatBasisPoints': 'lots',
      });
      expect(status, 400);
      expect('${body['error']}', contains('vatBasisPoints'));
      expect(modules.get('invoicing').settings.get<String>('currency'), 'NGN');
    });

    test('an undeclared setting is 400', () async {
      final (int status, Map<String, Object?> body) = await call(
          'PUT', 'modules/invoicing/settings',
          body: <String, Object?>{'colour': 'red'});
      expect(status, 400);
      expect('${body['error']}', contains('colour'));
    });

    test('an unknown module is 404', () async {
      final (int status, _) = await call('PUT', 'modules/nope/settings',
          body: <String, Object?>{'a': 1});
      expect(status, 404);
    });

    test('a caller who may not manage modules is refused', () async {
      const DVAuthAuthorization().registerAction(
          dvStudioManageModulesAction, (Object? caller, Object? _) => false);
      final (int status, _) = await call('PUT', 'modules/invoicing/settings',
          body: <String, Object?>{'currency': 'USD'});
      expect(status, 403);
      expect(modules.get('invoicing').settings.get<String>('currency'), 'NGN');
    });
  });
}
