// What deleting an account leaves behind in the framework's own tables.
//
// `POST /auth/account/delete` (and the sweep that finishes a scheduled
// deletion) runs the project's Data Compliance erasure and then removes the
// account. Every row the framework itself keeps under the person's id has to
// go with it, or the deletion reports success over a record of them.
//
// The silent failures:
//  * sessions marked revoked rather than removed: each kept the device, the
//    place and the times it recorded, under the deleted person's id;
//  * Studio grants (dv_studio_grants) left under the deleted id, on every
//    tenant, so the id stayed on the list of the application's operators;
//  * the first-run owner record (dv_first_run_owner) kept the deleted
//    owner's id and e-mail address, and the file that printed their first
//    password stayed beside the database.
import 'dart:convert';
import 'dart:io' show Directory, File;

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:test/test.dart';

const String _password = 'correct horse battery staple';
final List<int> _signingKey = List<int>.generate(32, (int i) => i * 7 % 256);

typedef _Stores = ({DVDatabaseAdapter database, DVSessionStore sessions});

void main() {
  final List<(String, _Stores Function())> backends = <(String, _Stores Function())>[
    (
      'in-memory session store',
      () => (database: MemoryDVDatabaseAdapter(), sessions: DVMemorySessionStore()),
    ),
    (
      'in-memory database',
      () {
        final DVDatabaseAdapter database = MemoryDVDatabaseAdapter();
        return (database: database, sessions: DVDatabaseSessionStore(database));
      },
    ),
    (
      'sqlite',
      () {
        final DVDatabaseAdapter database = SqliteDVDatabaseAdapter.memory();
        return (database: database, sessions: DVDatabaseSessionStore(database));
      },
    ),
  ];

  for (final (String label, _Stores Function() open) in backends) {
    group(label, () {
      late _Stores stores;
      late DVSessions sessions;
      late DVDatabaseAuthProvider provider;
      late DateTime now;

      setUp(() async {
        now = DateTime.utc(2026, 12, 23, 9);
        stores = open();
        sessions = DVSessions(store: stores.sessions, clock: () => now);
        DVSessionAuthentication.install(sessions: sessions);
        provider = DVDatabaseAuthProvider(stores.database,
            hasher: DVPasswordHasher(iterations: 1000), clock: () => now);
        final DVPrivacy privacy = DVPrivacy(
          models: const <DVPrivacyModel>[],
          database: stores.database,
          signingKey: _signingKey,
          now: () => now,
        );
        await privacy.ensureSchema();
        DVAuthEndpoints.install(
          credentials: DVCredentialGuard(provider: provider, refusalFloor: Duration.zero),
          privacy: privacy,
        );
        DVAuthEndpoints.clock = () => now;
      });

      tearDown(() {
        DVAuthEndpoints.uninstall();
        DVAuthEndpoints.useDeletionGracePeriod(Duration.zero);
        DVAuthEndpoints.clock = DateTime.now;
        DVSessionAuthentication.uninstall();
      });

      Future<(String, DVIssuedSession)> account(String email) async {
        final AuthUser user = (await provider.signUp(email, _password))!;
        final DVIssuedSession phone = await sessions.create(user.id,
            device: 'Pixel 9 on $email', location: 'Uyo for $email');
        await sessions.create(user.id,
            device: 'Laptop of $email', location: 'Eket for $email');
        return (user.id, phone);
      }

      Future<int> deleteAccountWith(DVIssuedSession session, String password) async {
        final Request request = Request(
          method: 'POST',
          url: Uri.parse('http://localhost:8080/api${DVAuthEndpoints.deleteAccountPath}'),
          headers: Headers(<String, String>{
            'content-type': 'application/json',
            'x-dartvel-session-delivery': 'token',
          }),
          bodyStream: Stream<List<int>>.value(utf8.encode(jsonEncode(
              <String, Object?>{'confirm': true, 'password': password}))),
        );
        final Response response = await DVSessionPrincipal.actingAs(
          DVSessionPrincipal(session: session.session),
          () => DVAuthEndpoints.deleteAccount(request),
        );
        return response.status;
      }

      Future<int> deleteAccount(DVIssuedSession session) =>
          deleteAccountWith(session, _password);

      Future<String> stored() async => jsonEncode(await stores.sessions.debugRows());

      test('erases the deleted account\'s sessions, not only revokes them', () async {
        final (String adaId, DVIssuedSession adaPhone) = await account('ada@example.com');
        final (String bobId, _) = await account('bob@example.com');

        expect(await deleteAccount(adaPhone), 200);

        expect(await stores.sessions.forUser(adaId), isEmpty);
        final String rows = await stored();
        expect(rows, isNot(contains(adaId)));
        expect(rows, isNot(contains('ada@example.com')));
        // Somebody else's sessions are theirs, and still sign them in.
        expect(await stores.sessions.forUser(bobId), hasLength(2));
        expect(rows, contains('Pixel 9 on bob@example.com'));
      });

      test('a scheduled deletion erases them when its window closes', () async {
        DVAuthEndpoints.useDeletionGracePeriod(const Duration(days: 7));
        final (String adaId, DVIssuedSession adaPhone) = await account('ada@example.com');

        expect(await deleteAccount(adaPhone), 202);
        // Within the window the account can still be kept, so its sessions
        // only end.
        expect(await stores.sessions.forUser(adaId), hasLength(2));

        now = now.add(const Duration(days: 8));
        await DVAuthEndpoints.eraseScheduledAccount(DVAccountErasureJob(adaId));

        expect(await stores.sessions.forUser(adaId), isEmpty);
        expect(await stored(), isNot(contains(adaId)));
      });
      test('removes the deleted account\'s Studio grants, on every tenant',
          () async {
        final (String adaId, DVIssuedSession adaPhone) = await account('ada@example.com');
        final (String bobId, _) = await account('bob@example.com');
        final DVStudioGrants grants = DVStudioGrants(stores.database);
        await grants.grant(adaId);
        await grants.grant(adaId, tenant: 'acme');
        await grants.grant(bobId);

        expect(await deleteAccount(adaPhone), 200);

        expect(await grants.isGranted(adaId), isFalse);
        expect(await grants.isGranted(adaId, tenant: 'acme'), isFalse);
        expect(await grants.isGranted(bobId), isTrue);
        final String rows = jsonEncode(
            await stores.database.query('SELECT * FROM dv_studio_grants'));
        expect(rows, isNot(contains(adaId)));
        expect(rows, contains(bobId));
      });

      test('a scheduled deletion removes the grants when its window closes',
          () async {
        DVAuthEndpoints.useDeletionGracePeriod(const Duration(days: 7));
        final (String adaId, DVIssuedSession adaPhone) = await account('ada@example.com');
        final DVStudioGrants grants = DVStudioGrants(stores.database);
        await grants.grant(adaId);

        expect(await deleteAccount(adaPhone), 202);
        expect(await grants.isGranted(adaId), isTrue,
            reason: 'within the window the account can still be kept');

        now = now.add(const Duration(days: 8));
        await DVAuthEndpoints.eraseScheduledAccount(DVAccountErasureJob(adaId));

        expect(await grants.isGranted(adaId), isFalse);
      });
      group('the first-run owner', () {
        late Directory data;

        setUp(() {
          data = Directory.systemTemp.createTempSync('dartvel_owner_erasure_');
          const DVDatabase().configure(stores.database);
        });

        tearDown(() {
          const DVDatabase().unconfigure();
          DVFirstRunOwner.debugReset();
          if (data.existsSync()) data.deleteSync(recursive: true);
        });

        Future<DVFirstRunOwner> firstRun() async => (await DVFirstRunOwner.ensure(
              accounts: provider,
              grants: DVStudioGrants(stores.database),
              dataDirectory: data.path,
              email: 'owner@oakline.test',
              announce: (String _) {},
            ))!;

        Future<int> deleteOwner(DVFirstRunOwner owner) async {
          final DVIssuedSession session = await sessions.create(owner.userId);
          return deleteAccountWith(session, owner.password);
        }

        Future<String> ownerRows() async => jsonEncode(
            await stores.database.query('SELECT * FROM dv_first_run_owner'));

        test('loses the deleted owner\'s id, address and password file', () async {
          final DVFirstRunOwner owner = await firstRun();
          final (String bobId, _) = await account('bob@example.com');
          expect(await ownerRows(), contains('owner@oakline.test'));

          expect(await deleteOwner(owner), 200);

          final String rows = await ownerRows();
          expect(rows, isNot(contains(owner.userId)));
          expect(rows, isNot(contains('owner@oakline.test')));
          expect(await DVFirstRunOwner.ownerAddress(), isNull);
          expect(File('${data.path}/${DVFirstRunOwner.passwordFileName}').existsSync(),
              isFalse);
          // The record stays, as a pseudonym: the application had a first
          // run, so nobody else becomes its owner by the owner leaving.
          expect(await DVFirstRunOwner.mayActAsOwner(bobId), isFalse);
          expect(await DVFirstRunOwner.mayActAsOwner(owner.userId), isFalse);
        });

        test('is left alone when somebody else deletes their account', () async {
          final DVFirstRunOwner owner = await firstRun();
          final (_, DVIssuedSession bobPhone) = await account('bob@example.com');

          expect(await deleteAccount(bobPhone), 200);

          expect(await ownerRows(), contains(owner.userId));
          expect(await DVFirstRunOwner.ownerAddress(), 'owner@oakline.test');
          expect(await DVFirstRunOwner.mayActAsOwner(owner.userId), isTrue);
        });

        test('a scheduled deletion of the owner forgets them when its window '
            'closes', () async {
          DVAuthEndpoints.useDeletionGracePeriod(const Duration(days: 7));
          final DVFirstRunOwner owner = await firstRun();

          expect(await deleteOwner(owner), 202);
          expect(await ownerRows(), contains(owner.userId));

          now = now.add(const Duration(days: 8));
          await DVAuthEndpoints.eraseScheduledAccount(
              DVAccountErasureJob(owner.userId));

          final String rows = await ownerRows();
          expect(rows, isNot(contains(owner.userId)));
          expect(rows, isNot(contains('owner@oakline.test')));
        });
      });
    });
  }
}
