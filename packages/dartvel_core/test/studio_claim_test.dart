// Claiming Studio on a fresh deployment, with a one-time setup code.
//
// A web-server build starts with nobody allowed into Studio. Until now the
// only way in was `dartvel admin grant` on the server, by hand. On its first
// start with no Studio owner the server now prints a setup code to its log,
// keeps only a hash of it, and the first person to type that code on
// `<mount>/setup` -- signed in or freshly signed up -- becomes the owner.
// After that the code is gone and the page says Studio already has an owner.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

late SqliteDVDatabaseAdapter database;
late DVStudioGrants grants;
late DVRateLimiter limiter;
late List<String> printed;

DVStudioClaim claimOver(SqliteDVDatabaseAdapter adapter) => DVStudioClaim(
      adapter,
      grants: DVStudioGrants(adapter),
      limiter: limiter,
    );

/// The code a log line carries, in its printed form: groups of four.
final RegExp printedCode = RegExp(r'[A-Z2-9]{4}(?:-[A-Z2-9]{4}){6}');

String codeIn(List<String> lines) =>
    printedCode.firstMatch(lines.join('\n'))!.group(0)!;

Future<List<Map<String, Object?>>> claimRows() async =>
    DVRecordAdapter.over(database).find(DVStudioClaim.table);

void main() {
  setUp(() {
    database = SqliteDVDatabaseAdapter.memory();
    grants = DVStudioGrants(database);
    limiter = DVRateLimiter();
    printed = <String>[];
  });

  tearDown(() => database.close());

  group('the code', () {
    test('a first start with no owner prints a code once and keeps only its '
        'hash', () async {
      final String? code =
          await claimOver(database).startUp(mount: '/__studio', announce: printed.add);

      expect(code, isNotNull);
      expect(printed.join('\n'), contains(code));
      expect(printed.join('\n'), contains('/__studio/setup'),
          reason: 'the log says where to type it');
      final List<Map<String, Object?>> rows = await claimRows();
      expect(rows, hasLength(1));
      final String stored = jsonEncode(rows.single);
      expect(stored, isNot(contains(code)));
      expect(stored, isNot(contains(code!.replaceAll('-', ''))),
          reason: 'only a hash of the code is stored');
    });

    test('carries at least 128 bits of secure randomness', () async {
      expect(DVStudioClaim.codeBits, greaterThanOrEqualTo(128));
      final Set<String> seen = <String>{};
      for (int i = 0; i < 20; i++) {
        final SqliteDVDatabaseAdapter fresh = SqliteDVDatabaseAdapter.memory();
        addTearDown(fresh.close);
        final String code = (await claimOver(fresh)
            .startUp(mount: '/__studio', announce: (_) {}))!;
        expect(code, matches(printedCode));
        seen.add(code);
      }
      expect(seen, hasLength(20));
    });

    test('a restart prints no code again and keeps the one it has', () async {
      final String code =
          (await claimOver(database).startUp(mount: '/__studio', announce: printed.add))!;
      final String hashBefore = jsonEncode(await claimRows());
      final List<String> second = <String>[];

      final String? again =
          await claimOver(database).startUp(mount: '/__studio', announce: second.add);

      expect(again, isNull);
      expect(second.join('\n'), isNot(contains(code)));
      expect(second.join('\n'), contains('dartvel admin setup-code'),
          reason: 'says how to get a fresh code when the first log is lost');
      expect(jsonEncode(await claimRows()), hashBefore);
    });

    test('an application that already has a Studio owner gets no code',
        () async {
      await grants.grant('u-owner');

      final String? code =
          await claimOver(database).startUp(mount: '/__studio', announce: printed.add);

      expect(code, isNull);
      expect(printed, isEmpty);
      expect(await claimRows(), isEmpty);
    });

    test('an application with its own Studio.access rule gets no code: its '
        'operators are already let in by it', () async {
      const DVAuthAuthorization()
          .registerAction(dvStudioAccessAction, (Object? caller, Object? _) => true);
      addTearDown(DVAuthAuthorization.reset);

      final String? code =
          await claimOver(database).startUp(mount: '/__studio', announce: printed.add);

      expect(code, isNull);
      expect(printed, isEmpty);
      expect(await claimOver(database).state(), DVStudioSetupState.owned);
    });

    test('the grants default alone is not a rule of the application\'s',
        () async {
      grants.install();
      addTearDown(DVAuthAuthorization.reset);
      expect(await claimOver(database).startUp(mount: '/__studio', announce: printed.add),
          isNotNull);
    });

    test('a code left from before an owner was granted is thrown away',
        () async {
      await claimOver(database).startUp(mount: '/__studio', announce: (_) {});
      await grants.grant('u-granted-by-hand');

      await claimOver(database).startUp(mount: '/__studio', announce: printed.add);

      expect(await claimRows(), isEmpty);
    });

    test('issuing a fresh code replaces the lost one', () async {
      final String first =
          (await claimOver(database).startUp(mount: '/__studio', announce: (_) {}))!;
      final String second =
          await claimOver(database).issue(mount: '/__studio', announce: printed.add);

      expect(second, isNot(first));
      expect(printed.join('\n'), contains(second));
      expect(await claimOver(database).claim(code: first, userId: 'u-a', source: 's'),
          DVStudioClaimOutcome.wrongCode,
          reason: 'the old code no longer works');
      expect(await claimOver(database).claim(code: second, userId: 'u-a', source: 's'),
          DVStudioClaimOutcome.claimed);
    });

    test('no fresh code once Studio has an owner', () async {
      await grants.grant('u-owner');
      expect(
        () => claimOver(database).issue(mount: '/__studio', announce: printed.add),
        throwsA(isA<StateError>()),
      );
      expect(printed, isEmpty);
    });
  });

  group('claiming', () {
    late String code;

    setUp(() async {
      code = (await claimOver(database).startUp(mount: '/__studio', announce: (_) {}))!;
    });

    test('the right code makes that account the owner', () async {
      expect(await claimOver(database).claim(code: code, userId: 'u-ada', source: 's'),
          DVStudioClaimOutcome.claimed);
      expect(await grants.isGranted('u-ada'), isTrue);
    });

    test('is typed the way people type: any case, spaces or no dashes',
        () async {
      final String typed = ' ${code.toLowerCase().replaceAll('-', ' ')} ';
      expect(await claimOver(database).claim(code: typed, userId: 'u-ada', source: 's'),
          DVStudioClaimOutcome.claimed);
    });

    test('a wrong code grants nothing', () async {
      final String wrong =
          code.substring(0, code.length - 1) + (code.endsWith('A') ? 'B' : 'A');
      expect(await claimOver(database).claim(code: wrong, userId: 'u-mallory', source: 's'),
          DVStudioClaimOutcome.wrongCode);
      expect(await grants.isGranted('u-mallory'), isFalse);
      expect(await grants.list(), isEmpty);
    });

    test('the code works once: a second claim is refused, even with it',
        () async {
      await claimOver(database).claim(code: code, userId: 'u-ada', source: 's');

      expect(await claimOver(database).claim(code: code, userId: 'u-bob', source: 's'),
          DVStudioClaimOutcome.owned);
      expect(await grants.isGranted('u-bob'), isFalse);
      expect(await claimRows(), isEmpty, reason: 'the hash is gone too');
    });

    test('no claim after a restart once an owner exists', () async {
      await claimOver(database).claim(code: code, userId: 'u-ada', source: 's');
      // A new process over the same database.
      final DVStudioClaim restarted = claimOver(database);

      expect(await restarted.startUp(mount: '/__studio', announce: printed.add), isNull);
      expect(printed, isEmpty);
      expect(await restarted.state(), DVStudioSetupState.owned);
      expect(await restarted.claim(code: code, userId: 'u-bob', source: 's'),
          DVStudioClaimOutcome.owned);
    });

    test('no claim once somebody was granted with dartvel admin grant',
        () async {
      await grants.grant('u-granted-by-hand');

      expect(await claimOver(database).claim(code: code, userId: 'u-ada', source: 's'),
          DVStudioClaimOutcome.owned);
      expect(await grants.isGranted('u-ada'), isFalse);
    });

    test('two claims at once with the right code: exactly one wins', () async {
      final List<DVStudioClaimOutcome> outcomes =
          await Future.wait(<Future<DVStudioClaimOutcome>>[
        claimOver(database).claim(code: code, userId: 'u-ada', source: 'a'),
        claimOver(database).claim(code: code, userId: 'u-bob', source: 'b'),
      ]);
      expect(outcomes.where((DVStudioClaimOutcome o) => o == DVStudioClaimOutcome.claimed),
          hasLength(1));
      expect(await grants.list(), hasLength(1));
    });

    test('attempts are rate limited per client, the right code included',
        () async {
      final DVStudioClaim claim = claimOver(database);
      for (int i = 0; i < DVStudioClaim.defaultAttemptLimit.maxAttempts; i++) {
        expect(await claim.claim(code: 'WRONG', userId: 'u-mallory', source: '203.0.113.9'),
            DVStudioClaimOutcome.wrongCode);
      }
      expect(await claim.claim(code: code, userId: 'u-mallory', source: '203.0.113.9'),
          DVStudioClaimOutcome.limited);
      expect(await grants.list(), isEmpty);
      // Somebody else is not locked out by it.
      expect(await claim.claim(code: code, userId: 'u-ada', source: '198.51.100.4'),
          DVStudioClaimOutcome.claimed);
    });

    test('nothing to claim when no code was ever issued', () async {
      final SqliteDVDatabaseAdapter fresh = SqliteDVDatabaseAdapter.memory();
      addTearDown(fresh.close);
      expect(await claimOver(fresh).claim(code: code, userId: 'u-ada', source: 's'),
          DVStudioClaimOutcome.noCode);
      expect(await claimOver(fresh).state(), DVStudioSetupState.none);
    });
  });

  group('the comparison', () {
    test('is constant time: every byte is looked at, whatever differs', () {
      final Uint8List a = Uint8List.fromList(List<int>.generate(32, (int i) => i));
      expect(dvConstantTimeEquals(a, Uint8List.fromList(a)), isTrue);
      expect(dvConstantTimeEquals(a, Uint8List.fromList(<int>[99, ...a.skip(1)])), isFalse);
      expect(dvConstantTimeEquals(a, Uint8List.fromList(<int>[...a.take(31), 99])), isFalse);
      expect(dvConstantTimeEquals(a, a.sublist(0, 31)), isFalse);
      expect(dvConstantTimeEquals(const <int>[], const <int>[]), isTrue);
    });
  });
}
