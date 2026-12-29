// Authentication events: Registered, LoggedIn, LoggedOut, LoginFailed, LockedOut,
// PasswordWasReset and EmailVerified, announced through `DV.Events` so an
// application can audit, notify or count them.
//
// The silent failures worth a test:
//  * an event that carries a password, a token, a link or a code -- listeners
//    forward events to logs and queues;
//  * a failed-login event that says whether the account exists, which makes
//    every listener an enumeration oracle;
//  * a LoggedIn announced for a session that cannot do anything yet (a second
//    factor still owed), or not announced when the factor is presented;
//  * a listener that throws, or is slow to fail, taking sign-in down with it;
//  * a lock-out announced for every attempt of a flood rather than counted
//    where the refusal is, or never.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_core/dv.dart';
import 'package:test/test.dart';

const String _password = 'correct horse battery staple';
const String _newPassword = 'a completely different passphrase';
const String _secret = 'k1-secret-that-is-at-least-thirty-two-chars-long';

class _RecordingMail implements DVMailProvider {
  final List<DVMailMessage> sent = <DVMailMessage>[];

  @override
  Future<void> send(DVMailMessage message) async => sent.add(message);
}

void main() {
  late DateTime now;
  late _RecordingMail mail;
  late DVDatabaseAuthProvider provider;
  late DVSecondFactors factors;
  late List<Object> heard;
  late DVSessions sessions;

  setUp(() {
    now = DateTime.utc(2026, 12, 11, 9);
    mail = _RecordingMail();
    DVNotificationMail().useProvider(mail);
    const DVNotificationsService().useMailSender(const DVMailAddress('no-reply@app.example'));
    provider = DVDatabaseAuthProvider(MemoryDVDatabaseAdapter(),
        hasher: DVPasswordHasher(iterations: 1000), clock: () => now);
    sessions = DVSessions();
    DVSessionAuthentication.install(sessions: sessions);
    factors = DVSecondFactors(
      store: DVDatabaseSecondFactorStore(MemoryDVDatabaseAdapter()),
      cipher: DVFieldCipher.secure(DVFieldKeyring(<DVFieldKey>[
        DVFieldKey('k1', Uint8List.fromList(List<int>.generate(32, (int i) => i))),
      ])),
      issuer: 'Oakline',
      clock: () => now,
    );
    DVAuthEndpoints.install(
      credentials: DVCredentialGuard(
        provider: provider,
        velocity: DVVelocityLimiter(
          perAccount: const DVVelocityBudget(3, Duration(minutes: 15)),
          perSource: const DVVelocityBudget(50, Duration(minutes: 15)),
        ),
        refusalFloor: Duration.zero,
      ),
      secondFactors: factors,
    );
    DVAuthEndpoints.useEmailVerification(DVEmailVerificationPolicy.optional);
    DVAuthEndpoints.usePasswordReset();
    DVAuthEndpoints.clock = () => now;
    DVSignedRoutes.install(DVSignedRoutes(
      keys: DVSigningKeys.single(_secret),
      origin: Uri.parse('https://app.example'),
      clock: () => now,
    ));
    heard = <Object>[];
    const DVEvents().listen<DVAuthEvent>((DVAuthEvent event) => heard.add(event));
  });

  tearDown(() {
    const DVEvents().clear();
    DVAuthEndpoints.uninstall();
    DVAuthEndpoints.clock = DateTime.now;
    DVSessionAuthentication.uninstall();
    DVSignedRoutes.uninstall();
    const DVNotificationsService().resetRouting();
  });

  Request request(String path, Map<String, Object?> body, {String? bearer}) => Request(
        method: 'POST',
        url: Uri.parse('http://localhost:8080$path'),
        headers: Headers(<String, String>{
          'content-type': 'application/json',
          'x-dartvel-session-delivery': 'token',
          if (bearer != null) 'authorization': 'Bearer $bearer',
        }),
        bodyStream: Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      );

  Future<(int, Map<String, Object?>)> call(
    Future<Response> Function(Request) handler,
    String path,
    Map<String, Object?> body, {
    String? bearer,
  }) async {
    final Request req = request(path, body, bearer: bearer);
    final Response response = await handler(req);
    final String text = response.body == null ? '' : utf8.decode(await response.body!.bytes());
    Map<String, Object?> json = <String, Object?>{};
    try {
      final Object? decoded = jsonDecode(text);
      if (decoded is Map<String, Object?>) json = decoded;
    } on FormatException {
      json = <String, Object?>{'text': text};
    }
    return (response.status, json);
  }

  Future<(int, Map<String, Object?>)> signUp(String email) => call(DVAuthEndpoints.signUp,
      DVAuthEndpoints.signUpPath, <String, Object?>{'email': email, 'password': _password});

  Future<(int, Map<String, Object?>)> signIn(String email, [String password = _password]) => call(
      DVAuthEndpoints.signIn,
      DVAuthEndpoints.signInPath,
      <String, Object?>{'email': email, 'password': password});

  List<T> only<T>() => heard.whereType<T>().toList();

  group('registering', () {
    test('announces who registered, once', () async {
      final (int status, Map<String, Object?> body) = await signUp('Ada@Example.com');
      expect(status, 200);
      expect(only<DVRegistered>(), hasLength(1));
      final DVRegistered event = only<DVRegistered>().single;
      expect(event.email, 'ada@example.com');
      expect(event.userId, (body['user']! as Map<String, Object?>)['id']);
    });

    test('a sign-up that is refused announces nothing', () async {
      await signUp('ada@example.com');
      heard.clear();
      expect((await signUp('ada@example.com')).$1, 409);
      await call(DVAuthEndpoints.signUp, DVAuthEndpoints.signUpPath,
          <String, Object?>{'email': 'grace@example.com', 'password': 'short'});
      expect(heard, isEmpty);
    });
  });

  group('signing out', () {
    setUp(() async {
      await signUp('ada@example.com');
      heard.clear();
    });

    test('announces who signed out, from where, once, and nothing for a '
        'sign-out that carried no session', () async {
      final (int status, Map<String, Object?> body) = await signIn('ada@example.com');
      expect(status, 200);
      heard.clear();
      final (int out, _) = await call(DVAuthEndpoints.signOut, DVAuthEndpoints.signOutPath,
          <String, Object?>{}, bearer: body['token']! as String);
      expect(out, 204);
      expect(only<DVLoggedOut>(), hasLength(1));
      final AuthUser ada = (await provider.userByEmail('ada@example.com'))!;
      expect(only<DVLoggedOut>().single.userId, ada.id);
      expect(only<DVLoggedOut>().single.source, isNotEmpty);
      heard.clear();
      await call(DVAuthEndpoints.signOut, DVAuthEndpoints.signOutPath, <String, Object?>{});
      expect(only<DVLoggedOut>(), isEmpty);
    });
  });

  group('signing in', () {
    setUp(() async {
      await signUp('ada@example.com');
      heard.clear();
    });

    test('announces who signed in, from where, once', () async {
      expect((await signIn('ada@example.com')).$1, 200);
      expect(only<DVLoggedIn>(), hasLength(1));
      final DVLoggedIn event = only<DVLoggedIn>().single;
      expect(event.email, 'ada@example.com');
      expect(event.source, isNotEmpty);
      expect(only<DVLoginFailed>(), isEmpty);
    });

    test('with a second factor owed, nothing is announced until it is presented, and then once', () async {
      final AuthUser ada = (await provider.userByEmail('ada@example.com'))!;
      final DVTotpEnrollment enrollment = await factors.beginTotp(ada.id, account: ada.email);
      final Uint8List secret = DVTotp.base32Decode(enrollment.secret);
      String code() => const DVTotp().generate(secret, at: now);
      expect(await factors.confirmTotp(ada.id, code()), isTrue);
      now = now.add(const Duration(minutes: 2));
      heard.clear();

      final (int status, Map<String, Object?> body) = await signIn('ada@example.com');
      expect(status, 200);
      expect(body['mfaRequired'], isTrue);
      expect(only<DVLoggedIn>(), isEmpty, reason: 'a session that cannot do anything yet is not a login');

      final String token = body['token']! as String;
      final DVSessionAuthenticationResult staged =
          await DVSessionAuthentication.authenticateRequest(authorization: 'Bearer $token');
      expect(staged.principal, isNull, reason: 'still waiting for its factor');
      final (int second, _) = await call(DVAuthEndpoints.secondFactor, DVAuthEndpoints.secondFactorPath,
          <String, Object?>{'code': code()}, bearer: token);
      expect(second, 200);
      expect(only<DVLoggedIn>(), hasLength(1));
      expect(only<DVLoggedIn>().single.email, 'ada@example.com');
    });

    test('a wrong password announces a failure carrying what was typed as an address and where from, and nothing else', () async {
      expect((await signIn('ada@example.com', 'not the password')).$1, 400);
      expect(only<DVLoginFailed>(), hasLength(1));
      final DVLoginFailed event = only<DVLoginFailed>().single;
      expect(event.email, 'ada@example.com');
      expect(event.source, isNotEmpty);
      expect(only<DVLoggedIn>(), isEmpty);
    });

    test('an address with no account announces a failure that looks exactly the same', () async {
      await signIn('ada@example.com', 'not the password');
      await signIn('nobody@example.com', 'not the password');
      final List<DVLoginFailed> failures = only<DVLoginFailed>();
      expect(failures, hasLength(2));
      // Same type, same fields: nothing for a listener to tell the two apart by.
      expect(failures[0].toString().replaceAll('ada@example.com', 'X'),
          failures[1].toString().replaceAll('nobody@example.com', 'X'));
    });

    test('no event carries the password, a token, a link or a code', () async {
      await signIn('ada@example.com', 'not the password');
      final (_, Map<String, Object?> body) = await signIn('ada@example.com');
      final String token = body['token']! as String;
      for (final Object event in heard) {
        final String text = event.toString();
        expect(text, isNot(contains('not the password')));
        expect(text, isNot(contains(_password)));
        expect(text, isNot(contains(token)));
        expect(text, isNot(contains('dv_sig')));
      }
    });

    test('the lock-out is announced where the refusal is: at the attempt that is refused, with when to come back', () async {
      for (int i = 0; i < 3; i++) {
        await signIn('ada@example.com', 'not the password');
      }
      expect(only<DVLockedOut>(), isEmpty, reason: 'three failures are within the budget');
      heard.clear();
      final (int status, _) = await signIn('ada@example.com', _password);
      expect(status, 429);
      expect(only<DVLockedOut>(), hasLength(1));
      final DVLockedOut event = only<DVLockedOut>().single;
      expect(event.scope, 'account');
      expect(event.retryAfter, greaterThan(Duration.zero));
      expect(only<DVLoggedIn>(), isEmpty, reason: 'the right password was never tried');
      expect(only<DVLoginFailed>(), isEmpty, reason: 'a refusal before trying is a lock-out, not a failed login');
    });
  });

  group('after a reset or a confirmation', () {
    test('a confirmed address is announced once, and a spent link announces nothing the second time', () async {
      await signUp('ada@example.com');
      await DVAuthEndpoints.mailIdle();
      final String query = Uri.parse(
              RegExp(r'https://app\.example/verify-email\?\S+').firstMatch(mail.sent.last.text)!.group(0)!)
          .query;
      heard.clear();
      expect((await call(DVAuthEndpoints.verifyEmail, DVAuthEndpoints.verifyEmailPath,
              <String, Object?>{'query': query})).$1, 200);
      expect(only<DVEmailVerified>(), hasLength(1));
      expect(only<DVEmailVerified>().single.email, 'ada@example.com');
      expect((await call(DVAuthEndpoints.verifyEmail, DVAuthEndpoints.verifyEmailPath,
              <String, Object?>{'query': query})).$1, 400);
      expect(only<DVEmailVerified>(), hasLength(1));
    });

    test('a reset password is announced once, and a refused password announces nothing', () async {
      await signUp('ada@example.com');
      now = now.add(const Duration(minutes: 1));
      await call(DVAuthEndpoints.forgotPassword, DVAuthEndpoints.forgotPasswordPath,
          <String, Object?>{'email': 'ada@example.com'});
      await DVAuthEndpoints.mailIdle();
      final String query = Uri.parse(
              RegExp(r'https://app\.example/reset-password\?\S+').firstMatch(mail.sent.last.text)!.group(0)!)
          .query;
      heard.clear();
      await call(DVAuthEndpoints.resetPassword, DVAuthEndpoints.resetPasswordPath,
          <String, Object?>{'query': query, 'password': 'short'});
      expect(heard, isEmpty);
      expect((await call(DVAuthEndpoints.resetPassword, DVAuthEndpoints.resetPasswordPath,
              <String, Object?>{'query': query, 'password': _newPassword})).$1, 200);
      expect(only<DVPasswordWasReset>(), hasLength(1));
      expect(only<DVPasswordWasReset>().single.email, 'ada@example.com');
      expect(only<DVLoggedIn>(), isEmpty, reason: 'a reset signs nobody in');
    });
  });

  group('listeners', () {
    test('one that throws does not take sign-in down', () async {
      await signUp('ada@example.com');
      heard.clear();
      // After the recorder: DV.Events stops delivering to later listeners of an
      // event once one throws, which is its own contract and not changed here.
      const DVEvents().listen<DVLoggedIn>((DVLoggedIn _) => throw StateError('the audit log is down'), priority: -10);
      expect((await signIn('ada@example.com')).$1, 200);
      expect(only<DVLoggedIn>(), hasLength(1));
    });

    test('one that is asynchronous is waited for, so what it writes is written before the answer', () async {
      await signUp('ada@example.com');
      final List<String> order = <String>[];
      const DVEvents().listen<DVLoggedIn>((DVLoggedIn _) async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        order.add('listener');
      });
      await signIn('ada@example.com');
      order.add('answered');
      expect(order, <String>['listener', 'answered']);
    });

    test('with none registered nothing is held back or logged as an error', () async {
      const DVEvents().clear();
      expect((await signUp('ada@example.com')).$1, 200);
      expect((await signIn('ada@example.com')).$1, 200);
    });
  });
}
