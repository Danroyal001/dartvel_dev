// When an account's password last changed, which is what makes an old reset
// link worthless the moment the password changes by any route.
//
// The silent failures worth a test:
//  * a password change that leaves the old time, so a reset link issued before
//    it still works;
//  * a table from before this column that cannot be read or written after an
//    upgrade;
//  * a provider that cannot say reading as "changed at the epoch", which would
//    kill every link.
import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:test/test.dart';

const String _password = 'correct horse battery staple';

void main() {
  late DateTime now;
  setUp(() => now = DateTime.utc(2026, 12, 11, 9));

  group('DVDatabaseAuthProvider', () {
    late SqliteDVDatabaseAdapter db;
    late DVDatabaseAuthProvider provider;

    setUp(() {
      db = SqliteDVDatabaseAdapter.memory();
      addTearDown(db.close);
      provider = DVDatabaseAuthProvider(db,
          hasher: DVPasswordHasher(iterations: 1000), clock: () => now);
    });

    test('the password is dated from the sign-up', () async {
      final AuthUser ada = (await provider.signUp('a@example.com', _password))!;
      expect(await provider.passwordChangedAt(ada.id), now);
    });

    test('changing it moves the date', () async {
      final AuthUser ada = (await provider.signUp('a@example.com', _password))!;
      now = now.add(const Duration(hours: 2));
      await provider.changePassword(ada.id, 'a different long passphrase');
      expect(await provider.passwordChangedAt(ada.id), now);
    });

    test('an account that is not there has no date', () async {
      expect(await provider.passwordChangedAt('acct_missing'), isNull);
    });

    test('a table an earlier release made, without the column, is upgraded; its accounts have no date', () async {
      await db.execute('CREATE TABLE dv_accounts ('
          'id VARCHAR(64) PRIMARY KEY, email VARCHAR(254) NOT NULL UNIQUE, '
          'name TEXT, password_hash TEXT NOT NULL, created_at BIGINT, email_verified_at BIGINT)');
      final String hash = DVPasswordHasher(iterations: 1000).hash(_password);
      await db.execute(
        'INSERT INTO dv_accounts (id, email, name, password_hash, created_at) VALUES (?, ?, ?, ?, ?)',
        <Object?>['acct_old', 'old@example.com', null, hash, 1],
      );
      final DVDatabaseAuthProvider upgraded = DVDatabaseAuthProvider(db,
          hasher: DVPasswordHasher(iterations: 1000), clock: () => now);
      expect(await upgraded.passwordChangedAt('acct_old'), isNull,
          reason: 'unknown is not "the epoch": it must not kill links');
      await upgraded.changePassword('acct_old', 'a different long passphrase');
      expect(await upgraded.passwordChangedAt('acct_old'), now);
    });
  });

  group('LocalAuthProvider', () {
    test('tracks the same dates', () async {
      final LocalAuthProvider provider = LocalAuthProvider(
          hasher: DVPasswordHasher(iterations: 1000), clock: () => now);
      final AuthUser ada = (await provider.signUp('a@example.com', _password))!;
      expect(await provider.passwordChangedAt(ada.id), now);
      now = now.add(const Duration(hours: 1));
      await provider.changePassword(ada.id, 'a different long passphrase');
      expect(await provider.passwordChangedAt(ada.id), now);
    });
  });
}
