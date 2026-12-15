// Confirming an address, on the device: the client calls, the page the link in
// the mail opens, and what sign-up and sign-in say when the server asks for
// confirmation first.
//
// The silent failures here:
//  * the page spending the link by opening it -- a mail scanner or a link
//    preview that fetches the page would use the one-time link up, so the
//    person finds it dead; only the button posts;
//  * a refused link told apart by reason -- forged, expired and used must read
//    the same, in words chosen here rather than the server's;
//  * the resend form saying whether an address has an account;
//  * a sign-up that asked for confirmation shown as "your account is ready",
//    or a session kept for an account that cannot sign in yet;
//  * a rotated session after confirming that the device does not keep;
//  * any page overflowing at a common window size, or a heading missing.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _token = 'dvs_AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
const String _rotated = 'dvs_BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
const String _query = 'uid=acct_1&a=0123456789abcdef&dv_exp=1796980000&dv_kid=k1&dv_nonce=n&dv_sig=s';

Map<String, Object?> _session(String id) => <String, Object?>{
      'id': id,
      'userId': 'local_1',
      'tenant': 'default',
      'createdAt': '2026-09-15T12:00:00.000Z',
      'lastSeenAt': '2026-09-15T12:30:00.000Z',
      'claims': <String, Object?>{},
      'mfaSatisfiedAt': null,
      'isCurrent': true,
    };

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
  late DVSessionClient client;

  void install() {
    backend = _Backend();
    client = DVSessionClient(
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

  group('the client', () {
    test('a sign-up the server holds for confirmation signs nobody in and says so', () async {
      backend.routes['POST /auth/sign-up'] = (_) => _json(202, <String, Object?>{
            'user': <String, Object?>{'id': 'local_9', 'email': 'new@example.com', 'emailVerified': false},
            'verificationRequired': true,
          });
      await expectLater(
        DV.Auth.signUp(email: 'new@example.com', password: 'correct horse battery'),
        throwsA(isA<DVEmailVerificationRequired>()),
      );
      expect(DV.Auth.currentUser, isNull);
      expect(DV.Session.current, isNull);
    });

    test('a sign-in refused until the address is confirmed is its own refusal, and signs nobody in', () async {
      backend.routes['POST /auth/sign-in'] = (_) => _json(403, <String, Object?>{
            'error': 'email_not_verified',
            'message': 'server words that must not be shown',
          });
      await expectLater(
        DV.Auth.signInWithEmailAndPassword(email: 'ada@example.com', password: 'correct horse'),
        throwsA(isA<DVEmailNotVerified>()),
      );
      expect(DV.Auth.currentUser, isNull);
    });

    test('the signed-in person carries whether the address is confirmed', () async {
      backend.routes['POST /auth/sign-in'] = (_) => _json(200, <String, Object?>{
            'user': <String, Object?>{'id': 'local_1', 'email': 'ada@example.com', 'emailVerified': false},
            'mfaRequired': false,
            'session': _session('ses_here'),
            'token': _token,
          });
      await DV.Auth.signInWithEmailAndPassword(
          email: 'ada@example.com', password: 'correct horse');
      final DVAuthUser user = DV.Auth.currentUser!;
      expect(user.emailVerified, isFalse);
      expect(DV.Auth.currentUser!.emailVerified, isFalse);
    });

    test('confirming posts the link\'s query, and a refusal is one exception whatever the reason', () async {
      backend.routes['POST /auth/verify-email'] = (_) =>
          _json(400, <String, Object?>{'error': 'invalid_link', 'message': 'expired'});
      await expectLater(DV.Auth.confirmEmail(_query), throwsA(isA<DVInvalidLink>()));
      expect(backend.bodyOf('POST /auth/verify-email'), <String, Object?>{'query': _query});
    });

    test('confirming while signed in keeps the session the server rotated to', () async {
      backend.routes['POST /auth/sign-in'] = (_) => _json(200, <String, Object?>{
            'user': <String, Object?>{'id': 'local_1', 'email': 'ada@example.com', 'emailVerified': false},
            'mfaRequired': false,
            'session': _session('ses_here'),
            'token': _token,
          });
      await DV.Auth.signInWithEmailAndPassword(email: 'ada@example.com', password: 'correct horse');
      backend.routes['POST /auth/verify-email'] = (_) => _json(200, <String, Object?>{
            'verified': true,
            'session': _session('ses_rotated'),
            'token': _rotated,
          });
      await DV.Auth.confirmEmail(_query);
      expect(DV.Session.current!.id, 'ses_rotated');
      expect(DV.Auth.currentUser!.emailVerified, isTrue);
      final DVHttpRequest sent = backend.requests.last;
      expect(sent.headers['authorization'], 'Bearer $_token',
          reason: 'the old token was presented, the new one adopted after');
    });

    test('resending posts only the address, and a limit is the usual refusal', () async {
      backend.routes['POST /auth/verify-email/resend'] = (_) => _json(202, <String, Object?>{'sent': true});
      await DV.Auth.resendVerification('ada@example.com');
      expect(backend.bodyOf('POST /auth/verify-email/resend'), <String, Object?>{'email': 'ada@example.com'});
      backend.routes['POST /auth/verify-email/resend'] =
          (_) => _json(429, <String, Object?>{'error': 'too_many_attempts'});
      await expectLater(DV.Auth.resendVerification('ada@example.com'), throwsA(isA<DVVelocityRefusal>()));
    });
  });

  group('VerifyEmailPage', () {
    for (final Size size in _sizes) {
      testWidgets('opening the link posts nothing; the button does '
          '(${size.width.toInt()}x${size.height.toInt()})', (WidgetTester tester) async {
        backend.routes['POST /auth/verify-email'] = (_) => _json(200, <String, Object?>{'verified': true});
        await pump(tester, DV.Auth.VerifyEmailPage(query: _query), size);
        expect(find.text('Confirm your e-mail address'), findsOneWidget);
        expect(tester.getSemantics(find.text('Confirm your e-mail address')),
            matchesSemantics(isHeader: true, label: 'Confirm your e-mail address'),
            reason: 'one level 1 heading names the page');
        expect(backend.paths, isEmpty, reason: 'looking at the page spends nothing');
        await press(tester, find.byKey(const ValueKey<String>('dv-verify-confirm')));
        expect(backend.paths, <String>['POST /auth/verify-email']);
        expect(find.byKey(const ValueKey<String>('dv-verify-done')), findsOneWidget);
        expect(find.text('Your e-mail address is confirmed.'), findsOneWidget);
      });
    }

    testWidgets('a refused link reads the same whatever the server said, and offers a new one',
        (WidgetTester tester) async {
      for (final String reason in <String>['expired', 'used', 'forged']) {
        install();
        backend.routes['POST /auth/verify-email'] = (_) =>
            _json(400, <String, Object?>{'error': 'invalid_link', 'message': 'this one is $reason'});
        await pump(tester, DV.Auth.VerifyEmailPage(query: _query), const Size(800, 600));
        await press(tester, find.byKey(const ValueKey<String>('dv-verify-confirm')));
        expect(find.byKey(const ValueKey<String>('dv-verify-error')), findsOneWidget);
        expect(find.textContaining('this one is'), findsNothing);
        expect(find.byKey(const ValueKey<String>('dv-verify-resend')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('with no link in the address it asks for the e-mail address and nothing is posted',
        (WidgetTester tester) async {
      await pump(tester, DV.Auth.VerifyEmailPage(query: ''), const Size(800, 600));
      expect(find.byKey(const ValueKey<String>('dv-verify-confirm')), findsNothing);
      expect(find.byKey(const ValueKey<String>('dv-verify-email')), findsOneWidget);
      expect(backend.paths, isEmpty);
    });

    testWidgets('resending says the same thing for every address', (WidgetTester tester) async {
      backend.routes['POST /auth/verify-email/resend'] = (_) => _json(202, <String, Object?>{'sent': true});
      await pump(tester, DV.Auth.VerifyEmailPage(query: ''), const Size(800, 600));
      await tester.enterText(find.byKey(const ValueKey<String>('dv-verify-email')), 'nobody@example.com');
      await press(tester, find.byKey(const ValueKey<String>('dv-verify-resend')));
      expect(backend.bodyOf('POST /auth/verify-email/resend'), <String, Object?>{'email': 'nobody@example.com'});
      final Finder sent = find.byKey(const ValueKey<String>('dv-verify-sent'));
      expect(sent, findsOneWidget);
      expect(find.descendant(of: sent, matching: find.textContaining('nobody')), findsNothing,
          reason: 'the address is not echoed');
    });

    testWidgets('a limit is said in fixed words, not the server\'s', (WidgetTester tester) async {
      backend.routes['POST /auth/verify-email/resend'] =
          (_) => _json(429, <String, Object?>{'error': 'too_many_attempts', 'message': 'server words'});
      await pump(tester, DV.Auth.VerifyEmailPage(query: ''), const Size(800, 600));
      await tester.enterText(find.byKey(const ValueKey<String>('dv-verify-email')), 'ada@example.com');
      await press(tester, find.byKey(const ValueKey<String>('dv-verify-resend')));
      expect(find.text('Too many attempts. Try again later.'), findsOneWidget);
      expect(find.textContaining('server words'), findsNothing);
    });
  });

  group('SignUpPage and the sign-in page when confirmation comes first', () {
    testWidgets('sign-up tells the person to check their mail, not that the account is ready',
        (WidgetTester tester) async {
      backend.routes['POST /auth/sign-up'] = (_) => _json(202, <String, Object?>{
            'user': <String, Object?>{'id': 'local_9', 'email': 'new@example.com', 'emailVerified': false},
            'verificationRequired': true,
          });
      await pump(tester, DV.Auth.SignUpPage(), const Size(800, 600));
      await tester.enterText(find.byKey(const ValueKey<String>('dv-signup-email')), 'new@example.com');
      await tester.enterText(
          find.byKey(const ValueKey<String>('dv-signup-password')), 'correct horse battery');
      await press(tester, find.byKey(const ValueKey<String>('dv-signup-submit')));
      expect(find.byKey(const ValueKey<String>('dv-signup-check-mail')), findsOneWidget);
      expect(find.text('Your account is ready.'), findsNothing);
      expect(DV.Auth.currentUser, isNull);
    });

    testWidgets('sign-in says to confirm first, and offers to send the link again',
        (WidgetTester tester) async {
      backend.routes['POST /auth/sign-in'] = (_) => _json(403, <String, Object?>{
            'error': 'email_not_verified',
            'message': 'server words',
          });
      backend.routes['POST /auth/verify-email/resend'] = (_) => _json(202, <String, Object?>{'sent': true});
      await pump(tester, DV.Auth.SignInWithEmailAndPasswordPage(), const Size(800, 600));
      await tester.enterText(find.byKey(const ValueKey<String>('dv-auth-email')), 'ada@example.com');
      await tester.enterText(find.byKey(const ValueKey<String>('dv-auth-password')), 'correct horse');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(find.byKey(const ValueKey<String>('dv-auth-unverified')), findsOneWidget);
      expect(find.textContaining('server words'), findsNothing);
      await press(tester, find.byKey(const ValueKey<String>('dv-auth-resend')));
      expect(backend.bodyOf('POST /auth/verify-email/resend'), <String, Object?>{'email': 'ada@example.com'});
    });
  });

  group('ProfilePage', () {
    testWidgets('an address that is not confirmed says so and offers the link again; a confirmed one does not',
        (WidgetTester tester) async {
      backend.routes['POST /auth/sign-in'] = (_) => _json(200, <String, Object?>{
            'user': <String, Object?>{'id': 'local_1', 'email': 'ada@example.com', 'emailVerified': false},
            'mfaRequired': false,
            'session': _session('ses_here'),
            'token': _token,
          });
      backend.routes['GET /auth/account'] = (_) => _json(200, <String, Object?>{
            'account': <String, Object?>{'id': 'local_1', 'email': 'ada@example.com', 'emailVerified': false},
          });
      backend.routes['POST /auth/verify-email/resend'] = (_) => _json(202, <String, Object?>{'sent': true});
      await DV.Auth.signInWithEmailAndPassword(email: 'ada@example.com', password: 'correct horse');
      await pump(tester, DV.Auth.ProfilePage(), const Size(800, 600));
      expect(find.byKey(const ValueKey<String>('dv-profile-unverified')), findsOneWidget);
      await press(tester, find.byKey(const ValueKey<String>('dv-profile-resend')));
      expect(backend.bodyOf('POST /auth/verify-email/resend'), <String, Object?>{'email': 'ada@example.com'});

      backend.routes['GET /auth/account'] = (_) => _json(200, <String, Object?>{
            'account': <String, Object?>{'id': 'local_1', 'email': 'ada@example.com', 'emailVerified': true},
          });
      await tester.pumpWidget(const SizedBox());
      await pump(tester, DV.Auth.ProfilePage(), const Size(800, 600));
      expect(find.byKey(const ValueKey<String>('dv-profile-unverified')), findsNothing);
    });
  });
}
