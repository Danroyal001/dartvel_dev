// Claiming Studio at <mount>/setup with the setup code from the server log.
//
// The server writes where the setup stands into the page, so the page knows
// on its first frame without asking. While a code is waiting it
// asks for the code and for an account, signing in or signing up through the
// application's own auth endpoints at the mount, then sends the code. Once
// Studio has an owner it says so and offers the sign-in.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/widgets/password_reveal.dart'
    show dvServerDocumentAttribute;
import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _code = 'ABCD-EFGH-JKLM-NPQR-STUV-WXYZ-2345';

class _Server {
  _Server({this.state = 'claim', this.mfa = false});

  String state;
  final bool mfa;
  final List<String> calls = <String>[];
  final List<Map<String, Object?>> bodies = <Map<String, Object?>>[];
  bool signedIn = false;

  Future<DVStudioReply> call(String method, String path, {Object? body}) async {
    calls.add('$method $path');
    final Map<String, Object?> json =
        body is Map ? body.cast<String, Object?>() : const <String, Object?>{};
    bodies.add(json);
    switch ('$method $path') {
      case 'POST api/auth/sign-in':
        if (json['password'] != 'right-password-1') {
          return const DVStudioReply(400, <String, Object?>{'error': 'invalid_credentials'});
        }
        signedIn = !mfa;
        return DVStudioReply(200, <String, Object?>{'mfaRequired': mfa});
      case 'POST api/auth/second-factor':
        if (json['code'] != '123456') {
          return const DVStudioReply(400, <String, Object?>{'error': 'invalid_code'});
        }
        signedIn = true;
        return const DVStudioReply(200, <String, Object?>{});
      case 'POST api/auth/sign-up':
        signedIn = true;
        return const DVStudioReply(200, <String, Object?>{});
      case 'POST api/claim':
        if (!signedIn) return const DVStudioReply(401, <String, Object?>{'error': 'sign_in'});
        if (state == 'owned') {
          return const DVStudioReply(409, <String, Object?>{
            'error': 'owned',
            'message': 'Studio already has an owner. Sign in to open it.',
          });
        }
        if (json['code'] != _code) {
          return const DVStudioReply(403, <String, Object?>{
            'error': 'wrong_code',
            'message': 'That setup code is not right.',
          });
        }
        state = 'owned';
        return const DVStudioReply(200, <String, Object?>{'claimed': true});
    }
    return const DVStudioReply(404, <String, Object?>{});
  }
}

Future<List<String>> _open(WidgetTester tester, _Server server) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The state the server wrote into the setup document.
  final String state = server.state;
  dvServerDocumentAttribute = (String attribute) =>
      attribute == 'data-dv-studio-setup' ? state : null;
  addTearDown(() => dvServerDocumentAttribute = (String _) => null);
  final List<String> opened = <String>[];
  await tester.pumpWidget(DVStudioApp(
    client: DVStudioClient(server.call),
    title: 'Studio · shop',
    location: Uri.parse('https://shop.example/__studio/setup'),
    open: opened.add,
  ));
  await tester.pumpAndSettle();
  return opened;
}

Finder _key(String key) => find.byKey(ValueKey<String>('dv-studio-claim-$key'));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  accessibleNames();
  keyboardAndHeadings();
  testWidgets('a waiting code: the page asks for it and for an account',
      (WidgetTester tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    expect(server.calls, isEmpty, reason: 'nothing is asked before the claim');
    expect(find.text('Claim Studio'), findsWidgets);
    expect(find.text('Setup code'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Finish setting up'), findsNothing,
        reason: 'not the printed-password setup');
  });

  testWidgets('signing in with an existing account, then the code, opens '
      'Studio', (WidgetTester tester) async {
    final _Server server = _Server();
    final List<String> opened = await _open(tester, server);
    await tester.enterText(_key('code'), _code.toLowerCase());
    await tester.enterText(_key('email'), 'ada@example.com');
    await tester.enterText(_key('password'), 'right-password-1');
    await _tap(tester, 'submit');

    expect(server.calls, containsAllInOrder(<String>['POST api/auth/sign-in', 'POST api/claim']));
    expect(server.bodies.last['code'], _code,
        reason: 'sent as printed, whatever case it was typed in');
    expect(opened, <String>['/__studio/']);
  });

  testWidgets('creating an account instead signs up, then claims',
      (WidgetTester tester) async {
    final _Server server = _Server();
    final List<String> opened = await _open(tester, server);
    await _tap(tester, 'mode-sign-up');
    expect(find.text('Name'), findsOneWidget);
    await tester.enterText(_key('code'), _code);
    await tester.enterText(_key('name'), 'Ada');
    await tester.enterText(_key('email'), 'ada@example.com');
    await tester.enterText(_key('password'), 'a-new-password-1');
    await _tap(tester, 'submit');

    expect(server.calls, containsAllInOrder(<String>['POST api/auth/sign-up', 'POST api/claim']));
    expect(server.calls, isNot(contains('POST api/auth/sign-in')));
    expect(opened, <String>['/__studio/']);
  });

  testWidgets('a wrong code says so, and the next try sends only the code',
      (WidgetTester tester) async {
    final _Server server = _Server();
    final List<String> opened = await _open(tester, server);
    await tester.enterText(_key('code'), 'AAAA-BBBB');
    await tester.enterText(_key('email'), 'ada@example.com');
    await tester.enterText(_key('password'), 'right-password-1');
    await _tap(tester, 'submit');

    expect(find.textContaining('not right'), findsOneWidget);
    expect(opened, isEmpty);
    server.calls.clear();

    await tester.enterText(_key('code'), _code);
    await _tap(tester, 'submit');
    expect(server.calls.where((String c) => c.startsWith('POST')), <String>['POST api/claim'],
        reason: 'already signed in: no second sign-in');
    expect(opened, <String>['/__studio/']);
  });

  testWidgets('an account with a second factor is asked for it before the '
      'claim', (WidgetTester tester) async {
    final _Server server = _Server(mfa: true);
    final List<String> opened = await _open(tester, server);
    await tester.enterText(_key('code'), _code);
    await tester.enterText(_key('email'), 'ada@example.com');
    await tester.enterText(_key('password'), 'right-password-1');
    await _tap(tester, 'submit');
    expect(_key('factor'), findsOneWidget);
    await tester.enterText(_key('factor'), '123456');
    await _tap(tester, 'submit');
    expect(server.calls, containsAllInOrder(<String>[
      'POST api/auth/sign-in',
      'POST api/auth/second-factor',
      'POST api/claim',
    ]));
    expect(opened, <String>['/__studio/']);
  });

  testWidgets('once Studio has an owner the page says so and offers the '
      'sign-in', (WidgetTester tester) async {
    final List<String> opened = await _open(tester, _Server(state: 'owned'));
    expect(find.text('Studio already has an owner'), findsOneWidget);
    expect(_key('code'), findsNothing);
    await _tap(tester, 'sign-in');
    expect(opened, <String>['/__studio/login']);
  });

  testWidgets('no owner and no code: the page says how to print one',
      (WidgetTester tester) async {
    await _open(tester, _Server(state: 'none'));
    expect(find.text('Studio has no owner yet'), findsOneWidget);
    expect(find.textContaining('dartvel admin setup-code'), findsOneWidget);
    expect(_key('code'), findsNothing);
  });
}

void accessibleNames() {
  testWidgets('every field is named for a screen reader', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _open(tester, _Server());
    await _tap(tester, 'mode-sign-up');
    for (final (String key, String label) in <(String, String)>[
      ('code', 'Setup code'),
      ('name', 'Name'),
      ('email', 'Email'),
      ('password', 'Password'),
    ]) {
      final SemanticsNode node = tester.getSemantics(
          find.descendant(of: _key(key), matching: find.byType(EditableText)));
      expect(node.getSemanticsData().label, contains(label),
          reason: '$label has no accessible name on its field');
    }
    // A button is announced once, by its name.
    final SemanticsNode button = tester.getSemantics(_key('submit'));
    expect(button.getSemanticsData().label, 'Claim Studio');
    semantics.dispose();
  });
}

void keyboardAndHeadings() {
  testWidgets('Tab reaches every field and button, and the title is a heading',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _open(tester, _Server());
    final Set<String> reached = <String>{};
    const List<String> keys = <String>[
      'code', 'mode-sign-in', 'mode-sign-up', 'email', 'password', 'submit',
    ];
    for (int i = 0; i < 16; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final BuildContext? focused = FocusManager.instance.primaryFocus?.context;
      focused?.visitAncestorElements((Element element) {
        for (final String key in keys) {
          if (element.widget.key == ValueKey<String>('dv-studio-claim-$key')) reached.add(key);
        }
        return true;
      });
    }
    expect(reached, containsAll(keys));
    expect(tester.getSemantics(find.text('Claim Studio').first),
        containsSemantics(isHeader: true));
    semantics.dispose();
  });
}
