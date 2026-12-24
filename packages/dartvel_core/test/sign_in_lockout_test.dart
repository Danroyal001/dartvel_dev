// A locked sign-in has to say so -- to the person and to the operator --
// without saying anything more about the account than a wrong password does.
//
// Found building the hotel and CRM twins (22 Dec 2026): after a few wrong
// passwords the right one was refused for fifteen minutes, the screen said
// "wrong password", and the log said nothing anybody could find. The silent
// failures worth a test:
//  * a lock that tells the client nothing about how long to wait, so every
//    sign-in screen can only say "try again later" or, worse, "wrong password";
//  * a lock nobody logs when it begins, so an operator cannot tell a locked
//    account from a broken provider;
//  * a log line or a refusal that carries the address or the password;
//  * a refusal that differs between an address with an account and one
//    without, which turns the lock into an enumeration oracle.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_core/src/observability/observability.dart';
import 'package:test/test.dart';

const String _password = 'correct horse battery staple';
const String _source = '203.0.113.9';

void main() {
  late DateTime now;
  late DVMemoryLogSink logs;

  setUp(() async {
    now = DateTime.utc(2026, 12, 22, 9);
    logs = DVMemoryLogSink();
    DVObservability.useLogging(sinks: <DVLogSink>[logs], keepBuffer: false);
    final DVDatabaseAuthProvider provider = DVDatabaseAuthProvider(
        MemoryDVDatabaseAdapter(),
        hasher: DVPasswordHasher(iterations: 1000),
        clock: () => now);
    await provider.signUp('ada@example.com', _password);
    DVSessionAuthentication.install(sessions: DVSessions());
    DVAuthEndpoints.install(
      credentials: DVCredentialGuard(
        provider: provider,
        velocity: DVVelocityLimiter(
          perAccount: const DVVelocityBudget(3, Duration(minutes: 15)),
          perSource: const DVVelocityBudget(50, Duration(minutes: 15)),
          clock: () => now,
        ),
        refusalFloor: Duration.zero,
        clock: () => now,
      ),
    );
    DVAuthEndpoints.clock = () => now;
  });

  tearDown(() {
    DVAuthEndpoints.uninstall();
    DVAuthEndpoints.clock = DateTime.now;
    DVSessionAuthentication.uninstall();
    DVObservability.resetLogging();
  });

  Future<(int, Map<String, Object?>, Map<String, String>)> signIn(
    String email, [
    String password = _password,
  ]) async {
    final Response response = await DVAuthEndpoints.signIn(Request(
      method: 'POST',
      url: Uri.parse('http://localhost:8080${DVAuthEndpoints.signInPath}'),
      headers: Headers(<String, String>{
        'content-type': 'application/json',
        'x-dartvel-session-delivery': 'token',
        'x-forwarded-for': _source,
      }),
      bodyStream: Stream<List<int>>.value(
          utf8.encode(jsonEncode(<String, Object?>{'email': email, 'password': password}))),
    ));
    final String text = utf8.decode(await response.body!.bytes());
    final Map<String, String> headers = <String, String>{
      for (final String name in const <String>['retry-after'])
        if (response.headers.get(name) case final String value) name: value,
    };
    return (response.status, jsonDecode(text) as Map<String, Object?>, headers);
  }

  Future<void> failThreeTimes(String email) async {
    for (int i = 0; i < 3; i++) {
      final (int status, Map<String, Object?> body, _) = await signIn(email, 'not the password');
      expect(status, 400);
      expect(body['error'], 'invalid_credentials');
    }
  }

  test('the right password on a locked account is refused as a lock, with how long to wait', () async {
    await failThreeTimes('ada@example.com');
    now = now.add(const Duration(minutes: 1));

    final (int status, Map<String, Object?> body, Map<String, String> headers) =
        await signIn('ada@example.com');

    expect(status, 429);
    expect(body['error'], 'too_many_attempts',
        reason: 'a lock answered as invalid_credentials sends people hunting for a typo');
    expect(body['retryAfter'], 14 * 60,
        reason: 'the lock lifts when the oldest counted failure leaves the window');
    expect(headers['retry-after'], '${14 * 60}');
    expect(body['message'], 'Too many tries. Wait 14 minutes.');
  });

  test('an address with no account is locked in exactly the same words', () async {
    await failThreeTimes('ada@example.com');
    await failThreeTimes('nobody@example.com');

    final (int knownStatus, Map<String, Object?> known, _) = await signIn('ada@example.com');
    final (int unknownStatus, Map<String, Object?> unknown, _) = await signIn('nobody@example.com');

    expect(unknownStatus, knownStatus);
    expect(unknown, known, reason: 'the lock must not tell the two apart');
  });

  test('the lock is logged once, when it begins, without the address, the source or the password', () async {
    await signIn('ada@example.com', 'not the password');
    await signIn('ada@example.com', 'not the password');
    expect(logs.records.where((DVLogRecord r) => r.code == 'DV-EDGE-005'), isEmpty,
        reason: 'two failures are within the budget');

    await signIn('ada@example.com', 'not the password');
    final List<DVLogRecord> locked =
        logs.records.where((DVLogRecord r) => r.event == 'auth.locked').toList();
    expect(locked, hasLength(1), reason: 'the failure that fills the budget starts the lock');
    final DVLogRecord record = locked.single;
    expect(record.level, DVLogLevel.warn);
    expect(record.code, 'DV-EDGE-005');
    expect(record.context['scope'], 'account');
    expect(record.context['retryAfterSeconds'], 15 * 60);
    expect(record.message, contains('15 minutes'));

    // Refused attempts while locked do not start it again.
    await signIn('ada@example.com');
    await signIn('ada@example.com', 'not the password');
    expect(logs.records.where((DVLogRecord r) => r.event == 'auth.locked'), hasLength(1));

    for (final DVLogRecord any in logs.records) {
      expect(any.context.values.map((Object? value) => '$value'),
          isNot(contains('ada@example.com')));
      final String line = any.toJsonLine();
      expect(line, isNot(contains('ada@example.com')));
      expect(line, isNot(contains(_source)));
      expect(line, isNot(contains('not the password')));
      expect(line, isNot(contains(_password)));
    }
  });

  test('the 429, the DVLockedOut event and the log agree on the wait, and neither is doubled', () async {
    final List<DVLockedOut> heard = <DVLockedOut>[];
    const DVEvents().listen<DVLockedOut>((DVLockedOut event) => heard.add(event));
    addTearDown(() => const DVEvents().clear());

    await failThreeTimes('ada@example.com');
    now = now.add(const Duration(minutes: 1));
    final (int status, Map<String, Object?> body, _) = await signIn('ada@example.com');
    final (int again, _, _) = await signIn('ada@example.com');

    expect(status, 429);
    expect(again, 429);
    expect(heard, hasLength(2),
        reason: 'the event is per refused attempt, as it was before the lock was logged');
    expect(heard.first.retryAfter.inSeconds, body['retryAfter'],
        reason: 'a listener and a sign-in screen are told the same wait');
    expect(logs.records.where((DVLogRecord r) => r.event == 'auth.locked'), hasLength(1),
        reason: 'the operator line is once per lock, not once per event');
  });
}
