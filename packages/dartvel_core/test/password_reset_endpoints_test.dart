// Password reset by an e-mailed link: the request, the mail, the page's POST
// that sets the new password, and everything that must stop working after.
//
// Threats each test below answers:
//  * enumeration: the request answers the same for an address with an account
//    and one without, in status, body, mail sent and limit;
//  * replay: a link works once, and not after the password changed some other
//    way -- an old link in a mailbox is a standing credential otherwise;
//  * forgery: another account's id, a link made for another route (the
//    verification link), an edited one, an expired one -- one answer;
//  * takeover that outlives the reset: every session of the person ends, and
//    none is issued -- a reset that signs somebody in would hand a mailbox a
//    way round a second factor;
//  * a refused password spending the link, which would make a typo a dead end;
//  * leakage: the link is in the body of the mail and nowhere else.
import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:test/test.dart';

const String _oldPassword = 'correct horse battery staple';
const String _newPassword = 'a completely different passphrase';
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

class _Breached implements DVBreachedPasswords {
  @override
  Future<bool> contains(String password) async => password == 'breached passphrase 123';
}

void main() {
  late DateTime now;
  late _RecordingMail mail;
  late DVDatabaseAuthProvider provider;
  late DVSessions sessions;

  void installEndpoints({bool reset = true}) {
    DVAuthEndpoints.install(
      credentials: DVCredentialGuard(
        provider: provider,
        velocity: DVVelocityLimiter(
          perAccount: const DVVelocityBudget(3, Duration(minutes: 15)),
          perSource: const DVVelocityBudget(50, Duration(minutes: 15)),
        ),
        breachedPasswords: _Breached(),
        refusalFloor: Duration.zero,
      ),
    );
    DVAuthEndpoints.usePasswordReset(enabled: reset);
    DVAuthEndpoints.useEmailVerification(DVEmailVerificationPolicy.optional);
  }

  setUp(() async {
    now = DateTime.utc(2026, 12, 11, 9);
    mail = _RecordingMail();
    DVNotificationMail().useProvider(mail);
    const DVNotificationsService().useMailSender(const DVMailAddress('no-reply@app.example'));
    provider = DVDatabaseAuthProvider(MemoryDVDatabaseAdapter(),
        hasher: DVPasswordHasher(iterations: 1000), clock: () => now);
    sessions = DVSessions();
    DVSessionAuthentication.install(sessions: sessions);
    DVSignedRoutes.install(DVSignedRoutes(
      keys: DVSigningKeys.single(_secret),
      origin: Uri.parse('https://app.example'),
      clock: () => now,
    ));
    DVAuthEndpoints.clock = () => now;
    installEndpoints();
    await provider.signUp('ada@example.com', _oldPassword);
    now = now.add(const Duration(minutes: 1));
  });

  tearDown(() {
    DVAuthEndpoints.uninstall();
    DVAuthEndpoints.clock = DateTime.now;
    DVSessionAuthentication.uninstall();
    DVSignedRoutes.uninstall();
    const DVNotificationsService().resetRouting();
  });

  Request request(String path, Map<String, Object?> body) => Request(
        method: 'POST',
        url: Uri.parse('http://localhost:8080$path'),
        headers: Headers(<String, String>{
          'content-type': 'application/json',
          'x-dartvel-session-delivery': 'token',
        }),
        bodyStream: Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      );

  Future<(int, Map<String, Object?>)> call(
    Future<Response> Function(Request) handler,
    String path,
    Map<String, Object?> body,
  ) async {
    final Response response = await handler(request(path, body));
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

  Future<(int, Map<String, Object?>)> forgot(String email) => call(
      DVAuthEndpoints.forgotPassword,
      DVAuthEndpoints.forgotPasswordPath,
      <String, Object?>{'email': email});

  Future<(int, Map<String, Object?>)> reset(String query, [String password = _newPassword]) =>
      call(DVAuthEndpoints.resetPassword, DVAuthEndpoints.resetPasswordPath,
          <String, Object?>{'query': query, 'password': password});

  Future<(int, Map<String, Object?>)> signIn(String email, String password) => call(
      DVAuthEndpoints.signIn,
      DVAuthEndpoints.signInPath,
      <String, Object?>{'email': email, 'password': password});

  String queryOf(DVMailMessage message) {
    final RegExpMatch? match =
        RegExp(r'https://app\.example/reset-password\?\S+').firstMatch(message.text);
    expect(match, isNotNull, reason: 'the mail carries the link');
    return Uri.parse(match!.group(0)!).query;
  }

  Future<String> newLink([String email = 'ada@example.com']) async {
    await forgot(email);
    await DVAuthEndpoints.mailIdle();
    return queryOf(mail.sent.last);
  }

  void same((int, Map<String, Object?>) a, (int, Map<String, Object?>) b, {String? reason}) {
    expect(a.$1, b.$1, reason: reason);
    expect(jsonEncode(a.$2), jsonEncode(b.$2), reason: reason);
  }

  group('asking for a link', () {
    test('sends one mail to the address, with a signed link, and answers 202', () async {
      final (int status, Map<String, Object?> body) = await forgot('Ada@Example.com');
      await DVAuthEndpoints.mailIdle();
      expect(status, 202);
      expect(body, <String, Object?>{'sent': true});
      expect(mail.sent, hasLength(1));
      final DVMailMessage message = mail.sent.single;
      expect(message.to.single.email, 'ada@example.com');
      expect(message.from.email, 'no-reply@app.example');
      expect(message.text, contains('https://app.example/reset-password?'));
    });

    test('the link is in the body of the mail and nowhere else', () async {
      final (_, Map<String, Object?> body) = await forgot('ada@example.com');
      await DVAuthEndpoints.mailIdle();
      final DVMailMessage message = mail.sent.single;
      expect(message.subject, isNot(contains('dv_sig')));
      expect(message.subject, isNot(contains('http')));
      expect(jsonEncode(body), isNot(contains('dv_sig')));
      expect(message.text, isNot(contains(_oldPassword)));
    });

    test('the link carries no address, only an opaque account id and a short binding', () async {
      await forgot('ada@example.com');
      await DVAuthEndpoints.mailIdle();
      expect(queryOf(mail.sent.single), isNot(contains('ada')));
    });

    test('answers the same, and sends the same, whether or not the address has an account', () async {
      final (int, Map<String, Object?>) known = await forgot('ada@example.com');
      final (int, Map<String, Object?>) unknown = await forgot('nobody@example.com');
      await DVAuthEndpoints.mailIdle();
      same(known, unknown);
      expect(mail.sent, hasLength(1));
      expect(mail.sent.single.to.single.email, 'ada@example.com');
    });

    test('an unverified and a verified account are both mailed', () async {
      final AuthUser ada = (await provider.userByEmail('ada@example.com'))!;
      await provider.markEmailVerified(ada.id);
      await forgot('ada@example.com');
      await DVAuthEndpoints.mailIdle();
      expect(mail.sent, hasLength(1));
    });

    test('is limited per address, and the limit is the same for an address with no account', () async {
      for (final String email in <String>['ada@example.com', 'nobody@example.com']) {
        final List<int> statuses = <int>[for (int i = 0; i < 5; i++) (await forgot(email)).$1];
        expect(statuses, <int>[202, 202, 202, 429, 429], reason: email);
      }
    });

    test('an address that is not one is refused before anything is counted or sent', () async {
      expect((await forgot('not an address')).$1, 400);
      await DVAuthEndpoints.mailIdle();
      expect(mail.sent, isEmpty);
    });

    test('a mail that cannot be sent is still a 202, and says nothing of why', () async {
      mail.fail = true;
      final (int status, Map<String, Object?> body) = await forgot('ada@example.com');
      await DVAuthEndpoints.mailIdle();
      expect(status, 202);
      expect(jsonEncode(body), isNot(contains('relay')));
    });

    test('with no mail configured it says so, the same for every address', () async {
      const DVNotificationsService().resetRouting();
      final (int a, _) = await forgot('ada@example.com');
      final (int b, _) = await forgot('nobody@example.com');
      expect(<int>[a, b], <int>[503, 503]);
    });

    test('without signing keys it says so rather than mailing a link that cannot work', () async {
      DVSignedRoutes.uninstall();
      final (int status, Map<String, Object?> body) = await forgot('ada@example.com');
      expect(status, 503);
      expect(body['message'], contains('DARTVEL_SIGNING_KEYS'));
    });

    test('off: the endpoints are not there', () async {
      installEndpoints(reset: false);
      expect((await forgot('ada@example.com')).$1, 404);
      expect((await reset('x=1')).$1, 404);
    });
  });

  group('setting the new password', () {
    test('the link sets it, once: the new password signs in, the old does not, and a second use is refused', () async {
      final String query = await newLink();
      final (int status, Map<String, Object?> body) = await reset(query);
      expect(status, 200);
      expect(body['reset'], isTrue);
      expect((await signIn('ada@example.com', _newPassword)).$1, 200);
      expect((await signIn('ada@example.com', _oldPassword)).$1, 400);
      expect((await reset(query, 'yet another long passphrase')).$1, 400);
      expect((await signIn('ada@example.com', _newPassword)).$1, 200,
          reason: 'a replay changed nothing');
    });

    test('signs nobody in: no session and no token come back', () async {
      final (_, Map<String, Object?> body) = await reset(await newLink());
      expect(body.containsKey('token'), isFalse);
      expect(body.containsKey('session'), isFalse);
    });

    test('ends every session of the person, on every device', () async {
      final AuthUser ada = (await provider.userByEmail('ada@example.com'))!;
      final DVIssuedSession phone = await sessions.create(ada.id);
      final DVIssuedSession laptop = await sessions.create(ada.id);
      final DVIssuedSession other = await sessions.create('acct_someone_else');
      await reset(await newLink());
      for (final DVIssuedSession gone in <DVIssuedSession>[phone, laptop]) {
        expect((await DVSessionAuthentication.authenticateRequest(authorization: 'Bearer ${gone.token}')).principal,
            isNull);
      }
      expect((await DVSessionAuthentication.authenticateRequest(authorization: 'Bearer ${other.token}')).principal,
          isNotNull, reason: 'somebody else is not signed out');
    });

    test('every way of being refused gives the same answer', () async {
      final String good = await newLink();
      final Uri uri = Uri.parse('x?$good');
      String edit(String name, String value) =>
          Uri(queryParameters: <String, String>{...uri.queryParameters, name: value}).query;
      final (int, Map<String, Object?>) expected = await reset('');
      expect(expected.$1, 400);
      final List<(String, String)> bad = <(String, String)>[
        ('another account', edit('uid', 'acct_someoneelse')),
        ('another binding', edit('a', '0' * 16)),
        ('edited signature', edit('dv_sig', 'A' * 43)),
        ('edited issue time', edit('t', '1')),
        ('garbage', '%%%'),
      ];
      for (final (String name, String query) in bad) {
        same(await reset(query), expected, reason: name);
      }
      expect((await signIn('ada@example.com', _oldPassword)).$1, 200, reason: 'nothing changed');
      expect((await reset(good)).$1, 200, reason: 'forged requests never spent the real link');
    });

    test('a verification link is not a reset link', () async {
      final AuthUser ada = (await provider.userByEmail('ada@example.com'))!;
      final String other = DVSignedRoutes.current.sign(
        '/verify-email?uid=${ada.id}&a=0&t=${now.millisecondsSinceEpoch}',
        expires: const Duration(hours: 1),
        once: true,
      );
      expect((await reset(Uri.parse(other).query)).$1, 400);
    });

    test('expired, it is refused like any other', () async {
      final String query = await newLink();
      now = now.add(const Duration(hours: 1, seconds: 1));
      expect((await reset(query)).$1, 400);
      expect((await signIn('ada@example.com', _oldPassword)).$1, 200);
    });

    test('a password the rules refuse does not spend the link, so a typo is not a dead end', () async {
      final String query = await newLink();
      final (int weak, Map<String, Object?> weakBody) = await reset(query, 'short');
      expect(weak, 400);
      expect(weakBody['error'], 'weak_password');
      final (int breached, Map<String, Object?> breachedBody) =
          await reset(query, 'breached passphrase 123');
      expect(breached, 400);
      expect(breachedBody['error'], 'breached_password');
      expect((await reset(query)).$1, 200, reason: 'the same link still works');
    });

    test('a missing password is a plain request error and spends nothing', () async {
      final String query = await newLink();
      final (int status, _) = await call(DVAuthEndpoints.resetPassword,
          DVAuthEndpoints.resetPasswordPath, <String, Object?>{'query': query});
      expect(status, 400);
      expect((await reset(query)).$1, 200);
    });

    test('of many simultaneous posts with one link, exactly one sets a password', () async {
      final String query = await newLink();
      final List<(int, Map<String, Object?>)> results = await Future.wait(<Future<(int, Map<String, Object?>)>>[
        for (int i = 0; i < 8; i++) reset(query, 'passphrase number $i is long enough'),
      ]);
      expect(results.where(((int, Map<String, Object?>) r) => r.$1 == 200), hasLength(1));
    });

    test('a link older than the last password change is dead, however it was changed', () async {
      final String query = await newLink();
      now = now.add(const Duration(minutes: 5));
      final AuthUser ada = (await provider.userByEmail('ada@example.com'))!;
      await provider.changePassword(ada.id, 'changed from the account page');
      expect((await reset(query)).$1, 400);
      expect((await signIn('ada@example.com', 'changed from the account page')).$1, 200);
    });

    test('a link issued after the last change works, and an older one dies with the reset', () async {
      final String older = await newLink();
      now = now.add(const Duration(seconds: 30));
      final String newer = await newLink();
      expect((await reset(newer)).$1, 200);
      expect((await reset(older)).$1, 400, reason: 'issued before the password changed');
    });

    test('after the address changed it proves nothing about the new one', () async {
      final String query = await newLink();
      final AuthUser ada = (await provider.userByEmail('ada@example.com'))!;
      await provider.changeEmail(ada.id, 'ada2@example.com');
      expect((await reset(query)).$1, 400);
    });

    test('for an account that was deleted it is refused', () async {
      final String query = await newLink();
      final AuthUser ada = (await provider.userByEmail('ada@example.com'))!;
      await provider.deleteAccount(ada.id);
      expect((await reset(query)).$1, 400);
    });

    test('proves the address too: the account reads as verified afterwards', () async {
      expect((await provider.userByEmail('ada@example.com'))!.emailVerified, isFalse);
      await reset(await newLink());
      expect((await provider.userByEmail('ada@example.com'))!.emailVerified, isTrue);
    });

    test('failures count per source, so it cannot be used to guess', () async {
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
        expect((await reset('x=$i')).$1, 400);
      }
      expect((await reset('x=4')).$1, 429);
    });

    test('a provider that cannot change a password refuses to offer a reset at all', () async {
      DVAuthEndpoints.install(
        credentials: DVCredentialGuard(provider: _NoPasswords(), refusalFloor: Duration.zero),
      );
      expect((await forgot('ada@example.com')).$1, 503);
      expect((await reset('x=1')).$1, 503);
    });
  });
}

/// An account directory and nothing more: it can neither look an address up nor
/// change a password.
class _NoPasswords implements AuthProvider, DVAccountDirectory {
  @override
  Future<AuthUser?> signIn(String email, String password) async => null;
  @override
  Future<AuthUser?> signUp(String email, String password, {String? name}) async => null;
  @override
  Future<void> signOut() async {}
  @override
  Future<AuthUser?> currentUser() async => null;
  @override
  Stream<AuthUser?> get authStateChanges => const Stream<AuthUser?>.empty();
  @override
  Future<AuthUser?> userById(String id) async => null;
}
