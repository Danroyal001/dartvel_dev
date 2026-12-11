// What an account remembers about its address: whether somebody proved they
// receive mail there.
//
// The silent failures worth a test:
//  * an account that reads as verified because nobody said otherwise;
//  * an address changed without the new one losing the old one's proof, which
//    would make a typo or a takeover look confirmed;
//  * a database from before this column that cannot be read or written after
//    an upgrade;
//  * a provider that cannot answer reading as "unverified", which would lock
//    every account out of an application that never asked for verification.
import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:test/test.dart';

const String _password = 'correct horse battery staple';

void main() {
  group('DVDatabaseAuthProvider', () {
    late SqliteDVDatabaseAdapter db;
    late DVDatabaseAuthProvider provider;

    setUp(() {
      db = SqliteDVDatabaseAdapter.memory();
      addTearDown(db.close);
      provider = DVDatabaseAuthProvider(db, hasher: DVPasswordHasher(iterations: 1000));
    });

    test('a new account is unverified, and says so everywhere an account is read', () async {
      final AuthUser created = (await provider.signUp('a@example.com', _password))!;
      expect(created.emailVerified, isFalse);
      expect((await provider.userById(created.id))!.emailVerified, isFalse);
      expect((await provider.userByEmail('a@example.com'))!.emailVerified, isFalse);
      expect((await provider.signIn('a@example.com', _password))!.emailVerified, isFalse);
    });

    test('marking an address verified is remembered, and only for that account', () async {
      final AuthUser a = (await provider.signUp('a@example.com', _password))!;
      final AuthUser b = (await provider.signUp('b@example.com', _password))!;
      await provider.markEmailVerified(a.id);
      expect((await provider.userById(a.id))!.emailVerified, isTrue);
      expect((await provider.userById(b.id))!.emailVerified, isFalse);
      expect((await provider.signIn('a@example.com', _password))!.emailVerified, isTrue);
    });

    test('marking an account that is not there is an error, not a silent success', () async {
      expect(() => provider.markEmailVerified('acct_missing'), throwsStateError);
    });

    test('a new address is unverified until it is proved, even when the old one was', () async {
      final AuthUser a = (await provider.signUp('a@example.com', _password))!;
      await provider.markEmailVerified(a.id);
      final AuthUser moved = await provider.changeEmail(a.id, 'new@example.com');
      expect(moved.emailVerified, isFalse);
      expect((await provider.userById(a.id))!.emailVerified, isFalse);
    });

    test('changing to the address it already has keeps the proof', () async {
      final AuthUser a = (await provider.signUp('a@example.com', _password))!;
      await provider.markEmailVerified(a.id);
      final AuthUser same = await provider.changeEmail(a.id, 'A@Example.com');
      expect(same.emailVerified, isTrue);
    });

    test('a table an earlier release made, without the column, is upgraded and keeps its accounts as unverified', () async {
      await db.execute('CREATE TABLE dv_accounts ('
          'id VARCHAR(64) PRIMARY KEY, email VARCHAR(254) NOT NULL UNIQUE, '
          'name TEXT, password_hash TEXT NOT NULL, created_at BIGINT)');
      final String hash = DVPasswordHasher(iterations: 1000).hash(_password);
      await db.execute(
        'INSERT INTO dv_accounts (id, email, name, password_hash, created_at) '
        'VALUES (?, ?, ?, ?, ?)',
        <Object?>['acct_old', 'old@example.com', null, hash, 1],
      );
      final DVDatabaseAuthProvider upgraded =
          DVDatabaseAuthProvider(db, hasher: DVPasswordHasher(iterations: 1000));
      expect((await upgraded.signIn('old@example.com', _password))!.emailVerified, isFalse);
      await upgraded.markEmailVerified('acct_old');
      expect((await upgraded.userById('acct_old'))!.emailVerified, isTrue);
    });
  });

  group('LocalAuthProvider', () {
    late LocalAuthProvider provider;
    setUp(() => provider = LocalAuthProvider(hasher: DVPasswordHasher(iterations: 1000)));

    test('tracks the same state as the database provider', () async {
      final AuthUser a = (await provider.signUp('a@example.com', _password))!;
      expect(a.emailVerified, isFalse);
      await provider.markEmailVerified(a.id);
      expect((await provider.userById(a.id))!.emailVerified, isTrue);
      expect((await provider.signIn('a@example.com', _password))!.emailVerified, isTrue);
      final AuthUser moved = await provider.changeEmail(a.id, 'b@example.com');
      expect(moved.emailVerified, isFalse);
    });
  });

  group('AuthUser', () {
    test('a provider that does not track verification gives null, which is not false', () {
      const AuthUser user = AuthUser(id: '1', email: 'a@example.com');
      expect(user.emailVerified, isNull);
      expect(user.toJson().containsKey('emailVerified'), isFalse);
    });

    test('round-trips through JSON when it is known', () {
      const AuthUser user =
          AuthUser(id: '1', email: 'a@example.com', emailVerified: true);
      expect(user.toJson()['emailVerified'], isTrue);
      expect(AuthUser.fromJson(user.toJson()).emailVerified, isTrue);
      expect(AuthUser.fromJson(const AuthUser(id: '1', email: 'a@b.c', emailVerified: false).toJson())
          .emailVerified, isFalse);
    });
  });
}
