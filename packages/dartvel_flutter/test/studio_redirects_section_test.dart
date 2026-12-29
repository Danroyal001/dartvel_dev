// Studio's Redirects screen: the redirects kept in Studio and the ones from
// the project's settings, an add form in plain words, the server's refusal
// shown where the person typed, a confirmation before removing, and each
// redirect's form at its own address.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Server {
  final List<String> calls = <String>[];
  final List<Object?> bodies = <Object?>[];
  List<Map<String, Object?>> stored = <Map<String, Object?>>[
    <String, Object?>{
      'from': '/old',
      'to': '/new',
      'status': 301,
      'kind': 'Moved for good (301)',
      'hits': 12,
      'note': 'Renamed in May',
    },
  ];

  Future<DVStudioReply> call(String method, String path, {Object? body}) async {
    calls.add('$method $path');
    bodies.add(body);
    switch ('$method $path') {
      case 'GET api/redirects':
        return DVStudioReply(200, <String, Object?>{
          'redirects': stored,
          'fromSettings': <Object?>[
            <String, Object?>{'from': '/build', 'to': '/pricing', 'status': 301, 'replaced': false},
            <String, Object?>{'from': '/old', 'to': '/older', 'status': 302, 'replaced': true},
          ],
        });
      case 'POST api/redirects':
        final Map<Object?, Object?> asked = body! as Map<Object?, Object?>;
        if (asked['to'] == '/loop') {
          return const DVStudioReply(422, <String, Object?>{
            'error': 'loop',
            'message': 'This would send visitors round in a circle: /a → /loop → /a.',
          });
        }
        stored = <Map<String, Object?>>[
          ...stored,
          <String, Object?>{...asked.cast<String, Object?>(), 'hits': 0},
        ];
        return DVStudioReply(201, <String, Object?>{
          'redirect': asked,
          'warnings': <String>['Visitors are sent 2 times: /a → /build → /pricing.'],
        });
      case 'DELETE api/redirects/%2Fold':
        stored = <Map<String, Object?>>[];
        return const DVStudioReply(200, <String, Object?>{'deleted': '/old'});
      case 'GET api/redirects/test?path=%2Fold':
        return const DVStudioReply(200, <String, Object?>{
          'start': '/old',
          'end': '/new',
          'hops': <Object?>[
            <String, Object?>{'from': '/old', 'to': '/new', 'status': 301, 'source': 'studio'},
          ],
          'path': '/old → /new',
        });
    }
    return const DVStudioReply(404, <String, Object?>{'error': 'not_found', 'message': 'No.'});
  }
}

Future<void> _open(WidgetTester tester, _Server server,
    {String? redirect, void Function(String?)? onSelect}) async {
  tester.view.physicalSize = const Size(1366, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Material(
      child: DVStudioRedirectsSection(
        client: DVStudioClient(server.call),
        redirect: redirect,
        onSelect: onSelect ?? (_) {},
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(
      find.descendant(of: find.byKey(ValueKey<String>(key)), matching: find.byType(EditableText)), text);
  await tester.pump();
}

void main() {
  testWidgets('lists both kinds, the replaced settings row marked', (WidgetTester tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    expect(find.text('/old'), findsWidgets);
    expect(find.textContaining('12 visits'), findsOneWidget);
    expect(find.text('Renamed in May'), findsOneWidget);
    expect(find.text("From the project's settings"), findsOneWidget);
    expect(find.text('/build'), findsOneWidget);
    expect(find.text('Replaced by a redirect kept in Studio'), findsOneWidget);
  });

  testWidgets('adds a redirect in plain words and shows the chain warning', (WidgetTester tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-add')));
    await tester.pumpAndSettle();
    // In the form: the list behind it names the kinds of its own rows too.
    Finder inForm(String text) =>
        find.descendant(of: find.byKey(const ValueKey<String>('dv-studio-redirect-form-new')), matching: find.text(text));
    expect(inForm('Old address'), findsOneWidget);
    expect(inForm('New address'), findsOneWidget);
    expect(inForm('Moved for good (301)'), findsOneWidget);
    expect(inForm('Moved for now (302)'), findsOneWidget);
    expect(inForm('Gone (410)'), findsOneWidget);
    await _type(tester, 'dv-studio-redirect-from', '/a');
    await _type(tester, 'dv-studio-redirect-to', '/build');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-kind-302')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-save')));
    await tester.pumpAndSettle();
    expect(server.calls, contains('POST api/redirects'));
    expect(server.bodies[server.calls.indexOf('POST api/redirects')],
        <String, Object?>{'from': '/a', 'to': '/build', 'status': 302, 'note': ''});
    expect(find.textContaining('Visitors are sent 2 times'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('dv-studio-redirect-form-new')), findsNothing);
  });

  testWidgets("the server's loop refusal is shown in the form", (WidgetTester tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-add')));
    await tester.pumpAndSettle();
    await _type(tester, 'dv-studio-redirect-from', '/a');
    await _type(tester, 'dv-studio-redirect-to', '/loop');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('round in a circle'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('dv-studio-redirect-form-new')), findsOneWidget);
  });

  testWidgets('Gone hides the new address', (WidgetTester tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('dv-studio-redirect-to')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-kind-410')));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('dv-studio-redirect-to')), findsNothing);
  });

  testWidgets('removing asks first, and Keep it keeps it', (WidgetTester tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-remove-/old')));
    await tester.pumpAndSettle();
    expect(find.text('Remove the redirect from /old?'), findsOneWidget);
    // The settings name /old too, so the dialog says where visitors go next.
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('/older')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-remove-cancel')));
    await tester.pumpAndSettle();
    expect(server.calls.where((String c) => c.startsWith('DELETE')), isEmpty);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-remove-/old')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-remove-confirm')));
    await tester.pumpAndSettle();
    expect(server.calls, contains('DELETE api/redirects/%2Fold'));
  });

  testWidgets("a redirect's own address opens its form; Change sets the address", (WidgetTester tester) async {
    final List<String?> selected = <String?>[];
    final _Server server = _Server();
    await _open(tester, server, onSelect: selected.add);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-edit-/old')));
    expect(selected, <String?>['/old']);
    await _open(tester, _Server(), redirect: 'old');
    expect(find.byKey(const ValueKey<String>('dv-studio-redirect-form-/old')), findsOneWidget);
    expect(find.text('Change this redirect'), findsOneWidget);
  });

  testWidgets('follows an address and says where it ends up', (WidgetTester tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    await _type(tester, 'dv-studio-redirect-test-path', '/old');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-redirect-test')));
    await tester.pumpAndSettle();
    expect(find.textContaining('/old → /new (sent once)'), findsOneWidget);
  });

  testWidgets('every icon control has a tooltip', (WidgetTester tester) async {
    await _open(tester, _Server());
    for (final String tip in <String>[
      'Add a redirect',
      'Import redirects from CSV',
      'Show the redirects as CSV',
      'Refresh',
    ]) {
      // Studio labels controls with DVTooltipTarget: the hover label, the
      // semantic label and the server-rendered title in one.
      expect(find.byWidgetPredicate((Widget w) => w is DVTooltipTarget && w.label == tip), findsOneWidget, reason: tip);
    }
  });
}
