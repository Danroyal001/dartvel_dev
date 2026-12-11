// Forgetting a password, on the device: the client calls, the page that asks
// for a link, and the page the link in the mail opens.
//
// The silent failures here:
//  * the reset page spending the link by opening it -- a mail scanner or a link
//    preview fetches pages, and a one-time link it used up is dead for the
//    person; only the button posts;
//  * the ask-for-a-link page saying whether an address has an account, or
//    echoing the address;
//  * a refused link told apart by reason, in the server's words rather than
//    ones chosen here;
//  * a refused password (too weak, in a breach) ending the form, when the link
//    was not spent and the person should simply choose another;
//  * the reset signing somebody in on the device;
//  * any page overflowing at a common window size, or a heading missing.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _query = 'uid=acct_1&a=0123456789abcdef&t=1796980000000&dv_exp=1796980000&dv_kid=k1&dv_nonce=n&dv_sig=s';

DVHttpResponse _json(int status, Object body) =>
    DVHttpResponse(statusCode: status, body: jsonEncode(body));

typedef _Route = DVHttpResponse Function(DVHttpRequest request);

class _Backend {
  final Map<String, _Route> routes = <String, _Route>{};
  final List<DVHttpRequest> requests = <DVHttpRequest>[];

  Future<DVHttpResponse> send(DVHttpRequest request) async {
    requests.add(request);
    final String path = request.url.path.replaceFirst('/api', '');
    final _Route? route = routes['${request.method} $path'];
    if (route == null) return _json(404, <String, Object?>{'error': 'not_found'});
    return route(request);
  }

  List<String> get paths => <String>[
        for (final DVHttpRequest r in requests)
          '${r.method} ${r.url.path.replaceFirst('/api', '')}',
      ];

  Map<String, Object?> bodyOf(String route) {
    final DVHttpRequest request = requests.lastWhere((DVHttpRequest r) =>
        '${r.method} ${r.url.path.replaceFirst('/api', '')}' == route);
    return jsonDecode(utf8.decode(request.body)) as Map<String, Object?>;
  }
}

const List<Size> _sizes = <Size>[Size(360, 640), Size(800, 600), Size(1440, 900)];

Future<void> settle(WidgetTester tester) async {
  for (int i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pumpAndSettle();
  }
}

void main() {
  late _Backend backend;

  void install() {
    backend = _Backend();
    final DVSessionClient client = DVSessionClient(
      api: (String path) => Uri.parse('https://app.example.test/api$path'),
      tokens: DVMemorySessionTokenStore(),
      web: false,
      send: backend.send,
    );
    DVSessionClient.install(client);
    DVAuth.installDefaultProvider(DVSessionAuthProvider(client));
  }

  setUp(install);

  tearDown(() {
    DVSessionClient.uninstall();
    DV.Test.resetAuthProvider();
  });

  Future<void> pump(WidgetTester tester, Widget page, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: page)));
    await settle(tester);
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  const ValueKey<String> resetPasswordField = ValueKey<String>('dv-reset-password');
  const ValueKey<String> resetSubmit = ValueKey<String>('dv-reset-submit');

  group('the client', () {
    test('asking for a link posts only the address, and a limit is the usual refusal', () async {
      backend.routes['POST /auth/password/forgot'] = (_) => _json(202, <String, Object?>{'sent': true});
      await DV.Auth.forgotPassword('ada@example.com');
      expect(backend.bodyOf('POST /auth/password/forgot'), <String, Object?>{'email': 'ada@example.com'});
      backend.routes['POST /auth/password/forgot'] =
          (_) => _json(429, <String, Object?>{'error': 'too_many_attempts'});
      await expectLater(DV.Auth.forgotPassword('ada@example.com'), throwsA(isA<DVVelocityRefusal>()));
    });

    test('resetting posts the link\'s query and the new password, and signs nobody in', () async {
      backend.routes['POST /auth/password/reset'] = (_) => _json(200, <String, Object?>{'reset': true});
      await DV.Auth.resetPassword(query: _query, password: 'a completely different passphrase');
      expect(backend.bodyOf('POST /auth/password/reset'),
          <String, Object?>{'query': _query, 'password': 'a completely different passphrase'});
      expect(DV.Auth.currentUser, isNull);
      expect(DV.Session.current, isNull);
    });

    test('every refusal is its own exception, in words chosen here', () async {
      backend.routes['POST /auth/password/reset'] = (_) =>
          _json(400, <String, Object?>{'error': 'invalid_link', 'message': 'expired'});
      await expectLater(DV.Auth.resetPassword(query: _query, password: 'x' * 12), throwsA(isA<DVInvalidLink>()));
      backend.routes['POST /auth/password/reset'] =
          (_) => _json(400, <String, Object?>{'error': 'weak_password'});
      await expectLater(DV.Auth.resetPassword(query: _query, password: 'short'),
          throwsA(isA<AuthException>().having((AuthException e) => e.failure, 'failure', AuthFailure.weakPassword)));
      backend.routes['POST /auth/password/reset'] =
          (_) => _json(400, <String, Object?>{'error': 'breached_password'});
      await expectLater(
          DV.Auth.resetPassword(query: _query, password: 'x' * 12), throwsA(isA<DVBreachedPasswordRefusal>()));
    });
  });

  group('ForgotPasswordPage', () {
    for (final Size size in _sizes) {
      testWidgets('asks for the address, posts only on the button '
          '(${size.width.toInt()}x${size.height.toInt()})', (WidgetTester tester) async {
        backend.routes['POST /auth/password/forgot'] = (_) => _json(202, <String, Object?>{'sent': true});
        await pump(tester, DV.Auth.ForgotPasswordPage(), size);
        expect(find.text('Forgot your password?'), findsWidgets);
        expect(tester.getSemantics(find.text('Forgot your password?').first),
            matchesSemantics(isHeader: true, label: 'Forgot your password?'),
            reason: 'one level 1 heading names the page');
        expect(backend.paths, isEmpty);
        await tester.enterText(find.byKey(const ValueKey<String>('dv-forgot-email')), 'nobody@example.com');
        await press(tester, find.byKey(const ValueKey<String>('dv-forgot-submit')));
        expect(backend.bodyOf('POST /auth/password/forgot'), <String, Object?>{'email': 'nobody@example.com'});
        final Finder sent = find.byKey(const ValueKey<String>('dv-forgot-sent'));
        expect(sent, findsOneWidget);
        expect(find.descendant(of: sent, matching: find.textContaining('nobody')), findsNothing,
            reason: 'the address is not echoed');
      });
    }

    testWidgets('says the same thing whether or not the address has an account', (WidgetTester tester) async {
      backend.routes['POST /auth/password/forgot'] = (_) => _json(202, <String, Object?>{'sent': true});
      await pump(tester, DV.Auth.ForgotPasswordPage(), const Size(800, 600));
      await tester.enterText(find.byKey(const ValueKey<String>('dv-forgot-email')), 'ada@example.com');
      await press(tester, find.byKey(const ValueKey<String>('dv-forgot-submit')));
      final String known = tester.widget<Text>(find.descendant(
          of: find.byKey(const ValueKey<String>('dv-forgot-sent')), matching: find.byType(Text))).data ?? '';
      expect(known, 'If that address has an account, a link to choose a new password is on its way.');
    });

    testWidgets('a limit is said in fixed words, not the server\'s', (WidgetTester tester) async {
      backend.routes['POST /auth/password/forgot'] =
          (_) => _json(429, <String, Object?>{'error': 'too_many_attempts', 'message': 'server words'});
      await pump(tester, DV.Auth.ForgotPasswordPage(), const Size(800, 600));
      await tester.enterText(find.byKey(const ValueKey<String>('dv-forgot-email')), 'ada@example.com');
      await press(tester, find.byKey(const ValueKey<String>('dv-forgot-submit')));
      expect(find.text('Too many attempts. Try again later.'), findsOneWidget);
      expect(find.textContaining('server words'), findsNothing);
    });

    testWidgets('an empty address asks for one and posts nothing', (WidgetTester tester) async {
      await pump(tester, DV.Auth.ForgotPasswordPage(), const Size(800, 600));
      await press(tester, find.byKey(const ValueKey<String>('dv-forgot-submit')));
      expect(backend.paths, isEmpty);
      expect(find.byKey(const ValueKey<String>('dv-forgot-error')), findsOneWidget);
    });
  });

  group('ResetPasswordPage', () {
    for (final Size size in _sizes) {
      testWidgets('opening the link posts nothing; the button does '
          '(${size.width.toInt()}x${size.height.toInt()})', (WidgetTester tester) async {
        backend.routes['POST /auth/password/reset'] = (_) => _json(200, <String, Object?>{'reset': true});
        await pump(tester, DV.Auth.ResetPasswordPage(query: _query), size);
        expect(tester.getSemantics(find.text('Choose a new password').first),
            matchesSemantics(isHeader: true, label: 'Choose a new password'));
        expect(backend.paths, isEmpty, reason: 'looking at the page spends nothing');
        await tester.enterText(find.byKey(resetPasswordField), 'a completely different passphrase');
        await press(tester, find.byKey(resetSubmit));
        expect(backend.paths, <String>['POST /auth/password/reset']);
        expect(backend.bodyOf('POST /auth/password/reset'),
            <String, Object?>{'query': _query, 'password': 'a completely different passphrase'});
        expect(find.byKey(const ValueKey<String>('dv-reset-done')), findsOneWidget);
        expect(find.text('Your password is changed. Sign in with it.'), findsOneWidget);
        expect(DV.Auth.currentUser, isNull);
      });
    }

    testWidgets('a refused link reads the same whatever the server said, and offers a new one',
        (WidgetTester tester) async {
      for (final String reason in <String>['expired', 'used', 'forged']) {
        install();
        backend.routes['POST /auth/password/reset'] = (_) =>
            _json(400, <String, Object?>{'error': 'invalid_link', 'message': 'this one is $reason'});
        await pump(tester, DV.Auth.ResetPasswordPage(query: _query), const Size(800, 600));
        await tester.enterText(find.byKey(resetPasswordField), 'a completely different passphrase');
        await press(tester, find.byKey(resetSubmit));
        expect(find.byKey(const ValueKey<String>('dv-reset-invalid')), findsOneWidget);
        expect(find.textContaining('this one is'), findsNothing);
        expect(find.byKey(const ValueKey<String>('dv-reset-new-link')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a password that is refused keeps the form, so the person chooses another',
        (WidgetTester tester) async {
      backend.routes['POST /auth/password/reset'] =
          (_) => _json(400, <String, Object?>{'error': 'weak_password', 'message': 'server words'});
      await pump(tester, DV.Auth.ResetPasswordPage(query: _query), const Size(800, 600));
      await tester.enterText(find.byKey(resetPasswordField), 'short');
      await press(tester, find.byKey(resetSubmit));
      expect(find.text('That password is too weak.'), findsOneWidget);
      expect(find.textContaining('server words'), findsNothing);
      expect(find.byKey(resetSubmit), findsOneWidget, reason: 'the form is still there');
      backend.routes['POST /auth/password/reset'] =
          (_) => _json(400, <String, Object?>{'error': 'breached_password'});
      await tester.enterText(find.byKey(resetPasswordField), 'password12345678');
      await press(tester, find.byKey(resetSubmit));
      expect(find.text('That password has appeared in a data breach. Choose another.'), findsOneWidget);
      backend.routes['POST /auth/password/reset'] = (_) => _json(200, <String, Object?>{'reset': true});
      await tester.enterText(find.byKey(resetPasswordField), 'a completely different passphrase');
      await press(tester, find.byKey(resetSubmit));
      expect(find.byKey(const ValueKey<String>('dv-reset-done')), findsOneWidget);
    });

    testWidgets('an empty password is asked for, not posted', (WidgetTester tester) async {
      await pump(tester, DV.Auth.ResetPasswordPage(query: _query), const Size(800, 600));
      await press(tester, find.byKey(resetSubmit));
      expect(backend.paths, isEmpty);
      expect(find.byKey(const ValueKey<String>('dv-reset-error')), findsOneWidget);
    });

    testWidgets('a limit is said in fixed words', (WidgetTester tester) async {
      backend.routes['POST /auth/password/reset'] =
          (_) => _json(429, <String, Object?>{'error': 'too_many_attempts', 'message': 'server words'});
      await pump(tester, DV.Auth.ResetPasswordPage(query: _query), const Size(800, 600));
      await tester.enterText(find.byKey(resetPasswordField), 'a completely different passphrase');
      await press(tester, find.byKey(resetSubmit));
      expect(find.text('Too many attempts. Try again later.'), findsOneWidget);
      expect(find.textContaining('server words'), findsNothing);
    });

    testWidgets('with no link in the address it asks for one and offers no password field',
        (WidgetTester tester) async {
      await pump(tester, DV.Auth.ResetPasswordPage(query: ''), const Size(800, 600));
      expect(find.byKey(resetPasswordField), findsNothing);
      expect(find.byKey(const ValueKey<String>('dv-reset-new-link')), findsOneWidget);
      expect(backend.paths, isEmpty);
    });
  });

  group('the sign-in form', () {
    testWidgets('links to the page that asks for a reset link, once the router says where it is',
        (WidgetTester tester) async {
      DV.Auth.configurePageRoutes(forgotPassword: const DVRouteTarget('/forgot-password'));
      addTearDown(() => DV.Auth.configurePageRoutes());
      await pump(tester, DV.Auth.SignInWithEmailAndPasswordPage(), const Size(800, 600));
      expect(find.text('Forgot your password?'), findsOneWidget);
    });
  });
}
