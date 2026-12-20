// Studio manages modules the way a WordPress admin manages plugins: each one
// has an On/Off switch, a Remove that says what it will delete before it
// does, the reason when another module is in the way, and a settings form at
// its own address built from what the module declares.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object?> invoicingState({
  bool enabled = true,
  bool installed = true,
  Map<String, Object?> values = const <String, Object?>{},
}) =>
    <String, Object?>{
      'id': 'invoicing',
      'name': 'Invoicing',
      'description': 'Bills customers and keeps the receipts.',
      'version': '2.1.0',
      'mount': '/invoices',
      'enabled': enabled,
      'installed': installed,
      'required': false,
      'dependsOn': <String>['core'],
      'dependents': <String>['reports'],
      'ownedData': <String>['Invoices', 'Receipts'],
      'failure': null,
      'lifecycle': enabled ? 'active' : 'suspended',
      'settings': <Object?>[
        <String, Object?>{
          'key': 'currency',
          'type': 'choice',
          'label': 'Currency',
          'help': 'What new invoices are written in.',
          'options': <String>['NGN', 'USD'],
          'default': 'NGN',
          'value': values['currency'] ?? 'NGN',
        },
        <String, Object?>{
          'key': 'vatBasisPoints',
          'type': 'int',
          'label': 'Vat basis points',
          'help': null,
          'options': <String>[],
          'default': 750,
          'value': values['vatBasisPoints'] ?? 750,
        },
        <String, Object?>{
          'key': 'rounding',
          'type': 'double',
          'label': 'Rounding',
          'help': null,
          'options': <String>[],
          'default': 0.5,
          'value': values['rounding'] ?? 0.5,
        },
        <String, Object?>{
          'key': 'sendReceipts',
          'type': 'bool',
          'label': 'Send receipts',
          'help': null,
          'options': <String>[],
          'default': true,
          'value': values['sendReceipts'] ?? true,
        },
        <String, Object?>{
          'key': 'footer',
          'type': 'string',
          'label': 'Footer',
          'help': null,
          'options': <String>[],
          'default': '',
          'value': values['footer'] ?? '',
        },
      ],
    };

const Map<String, Object?> coreState = <String, Object?>{
  'id': 'core',
  'name': 'Core',
  'description': null,
  'version': '1.0.0',
  'mount': '/',
  'enabled': true,
  'installed': true,
  'required': true,
  'dependsOn': <String>[],
  'dependents': <String>['invoicing'],
  'ownedData': <String>[],
  'failure': null,
  'lifecycle': 'active',
  'settings': <Object?>[],
};

/// The backend the section is served by, answering what each test sets.
class _Server {
  _Server({this.refuseDisable, this.canEdit = true});

  /// The registry's words when it refuses a disable, or null to allow it.
  final String? refuseDisable;
  final bool canEdit;
  Map<String, Object?> invoicing = invoicingState();
  final List<String> calls = <String>[];
  final List<Object?> bodies = <Object?>[];

  Future<DVStudioReply> call(String method, String path, {Object? body}) async {
    calls.add('$method $path');
    bodies.add(body);
    switch ('$method $path') {
      case 'GET api/graph':
        return const DVStudioReply(200, <String, Object?>{'modules': <Object?>[]});
      case 'GET api/modules/state':
        return DVStudioReply(200, <String, Object?>{
          'modules': <Object?>[coreState, invoicing],
          'canEdit': canEdit,
        });
      case 'POST api/modules/invoicing/disable':
        if (refuseDisable != null) {
          return DVStudioReply(409, <String, Object?>{
            'error': refuseDisable,
            'message': refuseDisable,
            'blocking': <String>['reports'],
          });
        }
        invoicing = invoicingState(enabled: false);
        return DVStudioReply(200, <String, Object?>{'module': invoicing});
      case 'POST api/modules/invoicing/enable':
        invoicing = invoicingState();
        return DVStudioReply(200, <String, Object?>{'module': invoicing});
      case 'POST api/modules/invoicing/uninstall':
        invoicing = invoicingState(enabled: false, installed: false);
        return DVStudioReply(200, <String, Object?>{'module': invoicing});
      case 'PUT api/modules/invoicing/settings':
        invoicing = invoicingState(
            values: (body! as Map<Object?, Object?>).cast<String, Object?>());
        return DVStudioReply(200, <String, Object?>{'module': invoicing});
    }
    return const DVStudioReply(404, <String, Object?>{'error': 'not_found'});
  }
}

Future<List<String>> open(WidgetTester tester, _Server server,
    {String? module}) async {
  tester.view.physicalSize = const Size(1280, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final List<String> selected = <String>[];
  final DVStudioClient client = DVStudioClient(server.call);
  await tester.pumpWidget(MaterialApp(
    home: Material(
      child: DVStudioModulesSection(
        manifest: client.manifest,
        client: client,
        module: module,
        onSelect: selected.add,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return selected;
}

Finder key(String value) => find.byKey(ValueKey<String>(value));

void main() {
  testWidgets('each module shows its state and turning it off asks the server',
      (WidgetTester tester) async {
    final _Server server = _Server();
    await open(tester, server);

    expect(find.text('Invoicing'), findsOneWidget);
    expect(find.text('Bills customers and keeps the receipts.'), findsOneWidget);
    expect(find.descendant(of: key('dv-studio-module-invoicing'), matching: find.text('On')),
        findsOneWidget);
    // The switch's name says what it is for and which way it is set.
    expect(find.bySemanticsLabel('Invoicing enabled, on'), findsOneWidget);

    await tester.tap(key('dv-studio-module-switch-invoicing'));
    await tester.pumpAndSettle();

    expect(server.calls, contains('POST api/modules/invoicing/disable'));
    expect(find.descendant(of: key('dv-studio-module-invoicing'), matching: find.text('Off')),
        findsOneWidget);
    expect(find.bySemanticsLabel('Invoicing enabled, off'), findsOneWidget);

    await tester.tap(key('dv-studio-module-switch-invoicing'));
    await tester.pumpAndSettle();
    expect(server.calls, contains('POST api/modules/invoicing/enable'));
    expect(find.bySemanticsLabel('Invoicing enabled, on'), findsOneWidget);
  });

  testWidgets('a change asks the app to read module state again, so its menus '
      'and routes follow', (WidgetTester tester) async {
    int refreshed = 0;
    DV.Modules.refreshFromServer = () async => refreshed++;
    addTearDown(() => DV.Modules.refreshFromServer = null);
    final _Server server = _Server();
    await open(tester, server);
    await tester.tap(key('dv-studio-module-switch-invoicing'));
    await tester.pumpAndSettle();
    expect(refreshed, 1);
  });

  testWidgets('a refusal says why, in the registry\'s words, and the switch stays',
      (WidgetTester tester) async {
    final _Server server = _Server(
        refuseDisable: 'cannot disable "invoicing" because reports requires it. '
            'Disable that one first.');
    await open(tester, server);

    await tester.tap(key('dv-studio-module-switch-invoicing'));
    await tester.pumpAndSettle();

    expect(find.textContaining('because reports requires it'), findsOneWidget);
    expect(find.bySemanticsLabel('Invoicing enabled, on'), findsOneWidget);
  });

  testWidgets('a required module cannot be switched off or removed',
      (WidgetTester tester) async {
    await open(tester, _Server());

    expect(find.descendant(of: key('dv-studio-module-core'), matching: find.text('Required')),
        findsOneWidget);
    expect(key('dv-studio-module-remove-core'), findsNothing);
    final _Server server = _Server();
    await open(tester, server);
    await tester.tap(key('dv-studio-module-switch-core'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(server.calls.where((String c) => c.startsWith('POST')), isEmpty);
  });

  testWidgets('Remove asks first, naming the data it deletes and that it cannot '
      'be undone', (WidgetTester tester) async {
    final _Server server = _Server();
    await open(tester, server);

    await tester.tap(key('dv-studio-module-remove-invoicing'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Invoices'), findsWidgets);
    expect(find.textContaining('Receipts'), findsWidgets);
    expect(find.textContaining('cannot be undone'), findsOneWidget);
    expect(server.calls, isNot(contains('POST api/modules/invoicing/uninstall')));

    // Cancel sends nothing.
    await tester.tap(key('dv-studio-module-remove-cancel'));
    await tester.pumpAndSettle();
    expect(server.calls, isNot(contains('POST api/modules/invoicing/uninstall')));

    await tester.tap(key('dv-studio-module-remove-invoicing'));
    await tester.pumpAndSettle();
    await tester.tap(key('dv-studio-module-remove-confirm'));
    await tester.pumpAndSettle();
    expect(server.calls, contains('POST api/modules/invoicing/uninstall'));
    expect(find.descendant(of: key('dv-studio-module-invoicing'), matching: find.text('Not installed')),
        findsOneWidget);
  });

  testWidgets('Settings opens the module at its own address',
      (WidgetTester tester) async {
    final List<String> selected = await open(tester, _Server());

    await tester.tap(key('dv-studio-module-settings-invoicing'));
    await tester.pumpAndSettle();
    expect(selected, <String>['invoicing']);
    // A module that declares no settings offers no link to an empty form.
    expect(key('dv-studio-module-settings-core'), findsNothing);
  });

  testWidgets('the settings form draws a field for each type and saves them',
      (WidgetTester tester) async {
    final _Server server = _Server();
    await open(tester, server, module: 'invoicing');

    for (final String setting in <String>[
      'currency',
      'vatBasisPoints',
      'rounding',
      'sendReceipts',
      'footer',
    ]) {
      expect(key('dv-studio-module-setting-invoicing-$setting'), findsOneWidget,
          reason: setting);
    }
    expect(find.text('What new invoices are written in.'), findsOneWidget);
    expect(find.bySemanticsLabel('Send receipts, on'), findsOneWidget);

    await tester.enterText(
        find.descendant(
            of: key('dv-studio-module-setting-invoicing-vatBasisPoints'),
            matching: find.byType(EditableText)),
        '500');
    await tester.enterText(
        find.descendant(
            of: key('dv-studio-module-setting-invoicing-rounding'),
            matching: find.byType(EditableText)),
        '1.25');
    await tester.enterText(
        find.descendant(
            of: key('dv-studio-module-setting-invoicing-footer'),
            matching: find.byType(EditableText)),
        'Thank you');
    await tester.tap(key('dv-studio-module-setting-invoicing-sendReceipts'));
    await tester.pumpAndSettle();
    await tester.tap(key('dv-studio-module-setting-invoicing-currency'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD').last);
    await tester.pumpAndSettle();

    await tester.tap(key('dv-studio-module-settings-save-invoicing'));
    await tester.pumpAndSettle();

    expect(server.calls, contains('PUT api/modules/invoicing/settings'));
    expect(server.bodies.last, <String, Object?>{
      'currency': 'USD',
      'vatBasisPoints': 500,
      'rounding': 1.25,
      'sendReceipts': false,
      'footer': 'Thank you',
    });
    expect(find.text('Saved.'), findsOneWidget);
  });

  testWidgets('a number that is not one is caught before anything is sent',
      (WidgetTester tester) async {
    final _Server server = _Server();
    await open(tester, server, module: 'invoicing');

    await tester.enterText(
        find.descendant(
            of: key('dv-studio-module-setting-invoicing-vatBasisPoints'),
            matching: find.byType(EditableText)),
        'lots');
    await tester.tap(key('dv-studio-module-settings-save-invoicing'));
    await tester.pumpAndSettle();

    expect(server.calls, isNot(contains('PUT api/modules/invoicing/settings')));
    expect(find.textContaining('whole number'), findsOneWidget);
  });

  testWidgets('someone who may not manage modules sees the state and no controls',
      (WidgetTester tester) async {
    final _Server server = _Server(canEdit: false);
    await open(tester, server);

    expect(find.descendant(of: key('dv-studio-module-invoicing'), matching: find.text('On')),
        findsOneWidget);
    expect(key('dv-studio-module-remove-invoicing'), findsNothing);
    await tester.tap(key('dv-studio-module-switch-invoicing'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(server.calls.where((String c) => c.startsWith('POST')), isEmpty);
  });
}
