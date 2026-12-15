// E-mail verification at sign-up: the mail with the link, the page's POST that
// spends it, the resend, the sign-in refusal when verification is required,
// and the guard for a function that wants a verified account.
//
// Threats each test below answers (see the PR for the model):
//  * enumeration: resend answers the same for an address with an account and
//    one without, for a verified account and an unverified one, in status,
//    body and in how many mails leave;
//  * replay: a link works once, and not after the address changed;
//  * forgery: another account's id, a link made for another route, an edited
//    link, an expired one -- one answer for all of them;
//  * leakage: the link is in the body of the mail and nowhere else (not the
//    subject, not a response, not a log);
//  * fixation: spending a link while signed in rotates that session;
//  * lock-out: a failure to send mail never fails a sign-up that did not ask
//    for verification, and a required verification that cannot send refuses
//    before it creates an account nobody could confirm.
import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_core/dv.dart';
import 'package:test/test.dart';

const String _password = 'correct horse battery staple';
const String _secret = 'k1-secret-that-is-at-least-thirty-two-chars-long';

class _RecordingMail implements DVMailProvider {
  final List<DVMailMessage> sent = <DVMailMessage>[];
  bool fail = false;

  @override
  Future<void> send(DVMailMessage message) async {
    if (fail) throw StateError('the relay refused ${message.text}');
    sent.add(message);
  }
}

void main() {
  late DateTime now;
  late _RecordingMail mail;
  late DVDatabaseAuthProvider provider;
  late DVSessions sessions;
  late DVVelocityLimiter velocity;

  void installEndpoints({DVEmailVerificationPolicy policy = DVEmailVerificationPolicy.optional}) {
    velocity = DVVelocityLimiter(
      perAccount: const DVVelocityBudget(3, Duration(minutes: 15)),
      perSource: const DVVelocityBudget(50, Duration(minutes: 15)),
    );
    DVAuthEndpoints.install(
      credentials: DVCredentialGuard(
          provider: provider, velocity: velocity, refusalFloor: Duration.zero),
    );
    DVAuthEndpoints.useEmailVerification(policy);
  }

  setUp(() {
    now = DateTime.utc(2026, 12, 11, 9);
    mail = _RecordingMail();
    DVNotificationMail().useProvider(mail);
    const DVNotificationsService().useMailSender(const DVMailAddress('no-reply@app.example'));
    provider = DVDatabaseAuthProvider(MemoryDVDatabaseAdapter(),
        hasher: DVPasswordHasher(iterations: 1000));
    sessions = DVSessions();
    DVSessionAuthentication.install(sessions: sessions);
    DVSignedRoutes.install(DVSignedRoutes(
      keys: DVSigningKeys.single(_secret),
      origin: Uri.parse('https://app.example'),
      clock: () => now,
    ));
    installEndpoints();
  });

  tearDown(() {
    DVAuthEndpoints.uninstall();
    DVSessionAuthentication.uninstall();
    DVSignedRoutes.uninstall();
    const DVNotificationsService().resetRouting();
  });

  Request request(String method, String path,
          {Map<String, Object?>? body, String? bearer}) =>
      Request(
        method: method,
        url: Uri.parse('http://localhost:8080$path'),
        headers: Headers(<String, String>{
          'content-type': 'application/json',
          // Not a browser, asking for the token in the body.
          'x-dartvel-session-delivery': 'token',
          if (bearer != null) 'authorization': 'Bearer $bearer',
        }),
        bodyStream: Stream<List<int>>.value(utf8.encode(jsonEncode(body ?? <String, Object?>{}))),
      );

  Future<(int, Map<String, Object?>)> call(
    Future<Response> Function(Request) handler,
    String path,
    Map<String, Object?> body, {
    String? bearer,
  }) async {
    final Request req = request('POST', path, body: body, bearer: bearer);
    Response response;
    if (bearer == null) {
      response = await handler(req);
    } else {
      final DVSessionAuthenticationResult staged = await DVSessionAuthentication
          .authenticateRequest(authorization: 'Bearer $bearer');
      response = await DVSessionPrincipal.actingAs(
          staged.principal!, () => handler(req));
    }
    final String text = utf8.decode(await response.body!.bytes());
    Map<String, Object?> json = <String, Object?>{};
    try {
      final Object? decoded = jsonDecode(text);
      if (decoded is Map<String, Object?>) json = decoded;
    } on FormatException {
      json = <String, Object?>{'text': text};
    }
    return (response.status, json);
  }

  Future<(int, Map<String, Object?>)> signUp(String email) => call(
      DVAuthEndpoints.signUp,
      DVAuthEndpoints.signUpPath,
      <String, Object?>{'email': email, 'password': _password});

  Future<(int, Map<String, Object?>)> signIn(String email) => call(
      DVAuthEndpoints.signIn,
      DVAuthEndpoints.signInPath,
      <String, Object?>{'email': email, 'password': _password});

  Future<(int, Map<String, Object?>)> resend(String email) => call(
      DVAuthEndpoints.resendVerification,
      DVAuthEndpoints.resendVerificationPath,
      <String, Object?>{'email': email});

  /// The query of the link in [message]'s text, as the page would post it.
  String queryOf(DVMailMessage message) {
    final RegExpMatch? match = RegExp(r'https://app\.example/verify-email\?\S+')
        .firstMatch(message.text);
    expect(match, isNotNull, reason: 'the mail carries the link');
    return Uri.parse(match!.group(0)!).query;
  }

  Future<(int, Map<String, Object?>)> confirm(String query, {String? bearer}) =>
      call(DVAuthEndpoints.verifyEmail, DVAuthEndpoints.verifyEmailPath,
          <String, Object?>{'query': query}, bearer: bearer);

  Future<void> idle() => DVAuthEndpoints.mailIdle();

  group('sign-up', () {
    test('sends one mail to the new address, with a signed link, and the person is signed in and unverified', () async {
      final (int status, Map<String, Object?> body) = await signUp('Ada@Example.com');
      await idle();
      expect(status, 200);
      expect(body['token'], isA<String>());
      expect((body['user'] as Map<String, Object?>)['emailVerified'], isFalse);
      expect(mail.sent, hasLength(1));
      final DVMailMessage message = mail.sent.single;
      expect(message.to.single.email, 'ada@example.com');
      expect(message.from.email, 'no-reply@app.example');
      expect(message.text, contains('https://app.example/verify-email?'));
    });

    test('the link is in the body of the mail and nowhere else', () async {
      final (_, Map<String, Object?> body) = await signUp('ada@example.com');
      await idle();
      final DVMailMessage message = mail.sent.single;
      final String query = queryOf(message);
      expect(message.subject, isNot(contains('dv_sig')));
      expect(message.subject, isNot(contains(Uri.parse('x?$query').queryParameters['uid']!)));
      expect(jsonEncode(body), isNot(contains('dv_sig')));
      expect(message.text, isNot(contains(_password)));
    });

    test('the link carries no address, only an opaque account id and a short binding', () async {
      await signUp('ada@example.com');
      await idle();
      expect(mail.sent.single.text, isNot(contains('ada%40example.com')));
      expect(queryOf(mail.sent.single), isNot(contains('ada')));
    });

    test('off: no mail, no state in the answer, and the endpoints are not there', () async {
      installEndpoints(policy: DVEmailVerificationPolicy.off);
      final (int status, Map<String, Object?> body) = await signUp('ada@example.com');
      await idle();
      expect(status, 200);
      expect(mail.sent, isEmpty);
      expect((body['user'] as Map<String, Object?>).containsKey('emailVerified'), isFalse);
      expect((await confirm('x=1')).$1, 404);
      expect((await resend('ada@example.com')).$1, 404);
    });

    test('a mail that cannot be sent does not fail the sign-up', () async {
      mail.fail = true;
      final (int status, Map<String, Object?> body) = await signUp('ada@example.com');
      await idle();
      expect(status, 200);
      expect(body['token'], isA<String>());
      expect(jsonEncode(body), isNot(contains('relay')));
    });

    test('with no mail configured an optional verification is skipped quietly', () async {
      const DVNotificationsService().resetRouting();
      final (int status, _) = await signUp('ada@example.com');
      await idle();
      expect(status, 200);
      expect(mail.sent, isEmpty);
    });

    test('without signing keys an optional verification is skipped, and required refuses', () async {
      DVSignedRoutes.uninstall();
      expect((await signUp('ada@example.com')).$1, 200);
      installEndpoints(policy: DVEmailVerificationPolicy.required);
      final (int status, Map<String, Object?> body) = await signUp('grace@example.com');
      expect(status, 503);
      expect(body['message'], contains('DARTVEL_SIGNING_KEYS'));
      expect(await provider.userByEmail('grace@example.com'), isNull,
          reason: 'no account nobody could confirm');
    });
  });

  group('the link', () {
    Future<String> newLink({String email = 'ada@example.com'}) async {
      await signUp(email);
      await idle();
      return queryOf(mail.sent.last);
    }

    test('verifies the account, once', () async {
      final String query = await newLink();
      final (int first, Map<String, Object?> body) = await confirm(query);
      expect(first, 200);
      expect(body['verified'], isTrue);
      expect((await provider.userByEmail('ada@example.com'))!.emailVerified, isTrue);
      expect((await confirm(query)).$1, 400);
    });

    test('every way of being refused gives the same answer', () async {
      final String good = await newLink();
      final Uri uri = Uri.parse('x?$good');
      String edit(String name, String value) =>
          Uri(queryParameters: <String, String>{...uri.queryParameters, name: value}).query;
      final (int, Map<String, Object?>) expected = await confirm('');
      final List<(String, String)> bad = <(String, String)>[
        ('empty', ''),
        ('another account', edit('uid', 'acct_someoneelse')),
        ('another binding', edit('a', '0' * 16)),
        ('edited signature', edit('dv_sig', 'A' * 43)),
        ('no signature', Uri(queryParameters: <String, String>{
          for (final MapEntry<String, String> e in uri.queryParameters.entries)
            if (e.key != 'dv_sig') e.key: e.value
        }).query),
        ('garbage', '%%%'),
      ];
      expect(expected.$1, 400);
      for (final (String name, String query) in bad) {
        final (int, Map<String, Object?>) answer = await confirm(query);
        expect(answer.$1, expected.$1, reason: name);
        expect(jsonEncode(answer.$2), jsonEncode(expected.$2), reason: name);
      }
      expect((await provider.userByEmail('ada@example.com'))!.emailVerified, isFalse);
      expect((await confirm(good)).$1, 200, reason: 'forged requests never spent the real link');
    });

    test('expired, it is refused like any other', () async {
      final String query = await newLink();
      now = now.add(const Duration(hours: 24, seconds: 1));
      expect((await confirm(query)).$1, 400);
      expect((await provider.userByEmail('ada@example.com'))!.emailVerified, isFalse);
    });

    test('a link made for another route is not a verification link', () async {
      final DVSignedRoutes signer = DVSignedRoutes.current;
      final String other = signer.sign('/reset-password?uid=${(await provider.signUp('ada@example.com', _password))!.id}&a=0',
          expires: const Duration(hours: 1), once: true);
      expect((await confirm(Uri.parse(other).query)).$1, 400);
    });

    test('after the address changed it proves nothing about the new one', () async {
      final String query = await newLink();
      final AuthUser user = (await provider.userByEmail('ada@example.com'))!;
      await provider.changeEmail(user.id, 'ada2@example.com');
      expect((await confirm(query)).$1, 400);
      expect((await provider.userById(user.id))!.emailVerified, isFalse);
    });

    test('for an account that was deleted it is refused', () async {
      final String query = await newLink();
      final AuthUser user = (await provider.userByEmail('ada@example.com'))!;
      await provider.deleteAccount(user.id);
      expect((await confirm(query)).$1, 400);
    });

    test('spending it while signed in as that person rotates their session', () async {
      final (_, Map<String, Object?> up) = await signUp('ada@example.com');
      await idle();
      final String before = up['token']! as String;
      final (int status, Map<String, Object?> body) =
          await confirm(queryOf(mail.sent.last), bearer: before);
      expect(status, 200);
      expect(body['token'], isA<String>());
      expect(body['token'], isNot(before));
      expect((await DVSessionAuthentication.authenticateRequest(authorization: 'Bearer $before')).principal,
          isNull, reason: 'the old token no longer works');
    });

    test('spending it signed in as somebody else leaves their session alone', () async {
      await signUp('ada@example.com');
      await idle();
      final String query = queryOf(mail.sent.last);
      final (_, Map<String, Object?> other) = await signUp('grace@example.com');
      await idle();
      final String graceToken = other['token']! as String;
      final (int status, Map<String, Object?> body) = await confirm(query, bearer: graceToken);
      expect(status, 200);
      expect(body.containsKey('token'), isFalse);
      expect((await DVSessionAuthentication.authenticateRequest(authorization: 'Bearer $graceToken')).principal,
          isNotNull);
    });

    test('the endpoint counts failures per source, so it cannot be used to guess', () async {
      DVAuthEndpoints.install(
        credentials: DVCredentialGuard(
          provider: provider,
          velocity: DVVelocityLimiter(
              perAccount: const DVVelocityBudget(100, Duration(minutes: 15)),
              perSource: const DVVelocityBudget(3, Duration(minutes: 15))),
          refusalFloor: Duration.zero,
        ),
      );
      for (int i = 0; i < 3; i++) {
        expect((await confirm('x=$i')).$1, 400);
      }
      expect((await confirm('x=4')).$1, 429);
    });
  });

  group('resend', () {
    test('answers the same, and sends the same, whether or not the address has an account', () async {
      await signUp('ada@example.com');
      await idle();
      mail.sent.clear();
      final (int, Map<String, Object?>) known = await resend('ada@example.com');
      final (int, Map<String, Object?>) unknown = await resend('nobody@example.com');
      await idle();
      expect(known.$1, unknown.$1);
      expect(jsonEncode(known.$2), jsonEncode(unknown.$2));
      expect(known.$1, 202);
      expect(mail.sent, hasLength(1));
      expect(mail.sent.single.to.single.email, 'ada@example.com');
    });

    test('a verified account is not mailed again, and says nothing different', () async {
      await signUp('ada@example.com');
      await idle();
      await confirm(queryOf(mail.sent.last));
      mail.sent.clear();
      final (int, Map<String, Object?>) answer = await resend('ada@example.com');
      await idle();
      final (int, Map<String, Object?>) unknown = await resend('nobody@example.com');
      expect(answer.$1, unknown.$1);
      expect(jsonEncode(answer.$2), jsonEncode(unknown.$2));
      expect(mail.sent, isEmpty);
    });

    test('is rate limited per address and the limit is the same for an address with no account', () async {
      await signUp('ada@example.com');
      await idle();
      for (final String email in <String>['ada@example.com', 'nobody@example.com']) {
        final List<int> statuses = <int>[
          for (int i = 0; i < 5; i++) (await resend(email)).$1,
        ];
        expect(statuses, <int>[202, 202, 202, 429, 429], reason: email);
      }
    });

    test('the new link works and the old one still does, each once', () async {
      await signUp('ada@example.com');
      await idle();
      final String first = queryOf(mail.sent.last);
      await resend('ada@example.com');
      await idle();
      final String second = queryOf(mail.sent.last);
      expect(second, isNot(first));
      expect((await confirm(second)).$1, 200);
      expect((await confirm(first)).$1, 200,
          reason: 'idempotent for the account, and each link is spent once');
    });

    test('a mail that cannot be sent is still a 202, and says nothing of why', () async {
      await signUp('ada@example.com');
      await idle();
      mail.fail = true;
      final (int status, Map<String, Object?> body) = await resend('ada@example.com');
      await idle();
      expect(status, 202);
      expect(jsonEncode(body), isNot(contains('relay')));
    });

    test('with no mail configured it says so, the same for every address', () async {
      const DVNotificationsService().resetRouting();
      final (int a, _) = await resend('ada@example.com');
      final (int b, _) = await resend('nobody@example.com');
      expect(<int>[a, b], <int>[503, 503]);
    });

    test('an address that is not one is refused before anything is counted or sent', () async {
      expect((await resend('not an address')).$1, 400);
      expect(mail.sent, isEmpty);
    });
  });

  group('required', () {
    setUp(() => installEndpoints(policy: DVEmailVerificationPolicy.required));

    test('sign-up creates the account, sends the mail, and signs nobody in', () async {
      final (int status, Map<String, Object?> body) = await signUp('ada@example.com');
      await idle();
      expect(status, 202);
      expect(body['verificationRequired'], isTrue);
      expect(body.containsKey('token'), isFalse);
      expect(body.containsKey('session'), isFalse);
      expect(mail.sent, hasLength(1));
    });

    test('sign-in with the right password is refused until the address is confirmed, then works', () async {
      await signUp('ada@example.com');
      await idle();
      final (int refused, Map<String, Object?> body) = await signIn('ada@example.com');
      expect(refused, 403);
      expect(body['error'], 'email_not_verified');
      expect(body.containsKey('token'), isFalse);
      await confirm(queryOf(mail.sent.last));
      expect((await signIn('ada@example.com')).$1, 200);
    });

    test('a wrong password is the ordinary refusal, so this does not say the account exists', () async {
      await signUp('ada@example.com');
      await idle();
      final (int status, Map<String, Object?> body) = await call(
          DVAuthEndpoints.signIn,
          DVAuthEndpoints.signInPath,
          <String, Object?>{'email': 'ada@example.com', 'password': 'not the password'});
      final (int unknownStatus, Map<String, Object?> unknownBody) = await call(
          DVAuthEndpoints.signIn,
          DVAuthEndpoints.signInPath,
          <String, Object?>{'email': 'nobody@example.com', 'password': 'not the password'});
      expect(status, unknownStatus);
      expect(body, unknownBody);
    });

    test('a provider that cannot track verification refuses to run required, at sign-up', () async {
      DVAuthEndpoints.install(
        credentials: DVCredentialGuard(
            provider: _Untracked(), refusalFloor: Duration.zero),
      );
      DVAuthEndpoints.useEmailVerification(DVEmailVerificationPolicy.required);
      expect((await signUp('ada@example.com')).$1, 503);
    });
  });

  group('the guard', () {
    Future<DVSessionPrincipal> principalFor(String email, {bool verified = false}) async {
      final AuthUser user = (await provider.signUp(email, _password))!;
      if (verified) await provider.markEmailVerified(user.id);
      final DVIssuedSession issued = await sessions.create(user.id);
      return DVSessionPrincipal(session: issued.session);
    }

    test('refuses an unverified account with a 403 that names what to do', () async {
      final DVSessionPrincipal principal = await principalFor('ada@example.com');
      await DVSessionPrincipal.actingAs(principal, () async {
        await expectLater(
          DVAuthEndpoints.requireVerifiedEmail(),
          throwsA(isA<DVRefusal>()
              .having((DVRefusal r) => r.status, 'status', 403)
              .having((DVRefusal r) => r.message, 'message', contains('e-mail'))),
        );
      });
    });

    test('lets a verified account through', () async {
      final DVSessionPrincipal principal =
          await principalFor('ada@example.com', verified: true);
      await DVSessionPrincipal.actingAs(
          principal, () => DVAuthEndpoints.requireVerifiedEmail());
    });

    test('DV.Auth.requireVerifiedEmail is the same guard, spelled as a backend function writes it', () async {
      final DVSessionPrincipal principal = await principalFor('ada@example.com');
      await DVSessionPrincipal.actingAs(principal, () async {
        await expectLater(DV.Auth.requireVerifiedEmail(), throwsA(isA<DVRefusal>()));
      });
    });

    test('nobody signed in is a 401, not a pass', () async {
      await expectLater(
        DVAuthEndpoints.requireVerifiedEmail(),
        throwsA(isA<DVRefusal>().having((DVRefusal r) => r.status, 'status', 401)),
      );
    });

    test('a provider that does not track verification does not lock everybody out', () async {
      final _Untracked untracked = _Untracked();
      DVAuthEndpoints.install(
          credentials: DVCredentialGuard(provider: untracked, refusalFloor: Duration.zero));
      final AuthUser user = (await untracked.signUp('ada@example.com', _password))!;
      final DVIssuedSession issued = await sessions.create(user.id);
      await DVSessionPrincipal.actingAs(DVSessionPrincipal(session: issued.session),
          () => DVAuthEndpoints.requireVerifiedEmail());
    });
  });

  group('changing the address', () {
    test('the code that proves the new address also verifies it', () async {
      final (_, Map<String, Object?> up) = await signUp('ada@example.com');
      await idle();
      final String token = up['token']! as String;
      final String? issued = await _issueChangeCode(token);
      expect(issued, isNotNull);
      final (int status, _) = await call(
          DVAuthEndpoints.verifyEmailChange,
          DVAuthEndpoints.emailVerifyPath,
          <String, Object?>{'code': issued},
          bearer: token);
      expect(status, 200);
      final AuthUser moved = (await provider.userByEmail('new@example.com'))!;
      expect(moved.emailVerified, isTrue);
    });
  });
}

/// Starts an address change for the session [token] and answers the code the
/// mail carried, through the installed endpoints.
Future<String?> _issueChangeCode(String token) async {
  final List<DVMailMessage> sent = <DVMailMessage>[];
  DVNotificationMail().useProvider(_Capture(sent));
  final DVSessionAuthenticationResult staged =
      await DVSessionAuthentication.authenticateRequest(authorization: 'Bearer $token');
  final Request req = Request(
    method: 'POST',
    url: Uri.parse('http://localhost:8080${DVAuthEndpoints.emailChangePath}'),
    headers: Headers(<String, String>{
      'content-type': 'application/json',
      'authorization': 'Bearer $token',
    }),
    bodyStream: Stream<List<int>>.value(
        utf8.encode(jsonEncode(<String, Object?>{'email': 'new@example.com'}))),
  );
  await DVSessionPrincipal.actingAs(
      staged.principal!, () => DVAuthEndpoints.requestEmailChange(req));
  final RegExpMatch? code = RegExp(r'\b(\d{6})\b').firstMatch(sent.single.text);
  return code?.group(1);
}

class _Capture implements DVMailProvider {
  _Capture(this.sent);
  final List<DVMailMessage> sent;
  @override
  Future<void> send(DVMailMessage message) async => sent.add(message);
}

/// A provider that cannot say whether an address is verified: it is an
/// [AuthProvider] and an account directory and nothing more.
class _Untracked implements AuthProvider, DVAccountDirectory {
  final LocalAuthProvider _inner = LocalAuthProvider(hasher: DVPasswordHasher(iterations: 1000));

  @override
  Future<AuthUser?> signIn(String email, String password) => _inner.signIn(email, password);

  @override
  Future<AuthUser?> signUp(String email, String password, {String? name}) =>
      _inner.signUp(email, password, name: name);

  @override
  Future<void> signOut() => _inner.signOut();

  @override
  Future<AuthUser?> currentUser() => _inner.currentUser();

  @override
  Stream<AuthUser?> get authStateChanges => _inner.authStateChanges;

  @override
  Future<AuthUser?> userById(String id) async {
    final AuthUser? user = await _inner.userById(id);
    // What this provider knows: who, and nothing about confirmation.
    return user == null ? null : AuthUser(id: user.id, email: user.email, name: user.name);
  }
}
