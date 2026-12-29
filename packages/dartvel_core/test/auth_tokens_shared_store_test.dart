// A code that is mailed has to outlive the process that mailed it.
//
// DVAuthTokens (magic links, one-time passcodes, the email verification code)
// kept every issued secret in its own memory. A restart between "we sent you
// a code" and the person typing it lost the code, and behind a load balancer
// the request that redeems it lands on another process that never saw it --
// both read as "That code is invalid", which is what a typo reads as too.
//
// DVSignedRoutes already keeps its single-use records in the application's
// database (DVDatabaseSignedRouteStore, installed by the generated server).
// DVAuthTokens now keeps its records there too, so a second instance, or the
// same server after a restart, redeems what the first issued -- once.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  late MemoryDVDatabaseAdapter database;

  setUp(() {
    database = MemoryDVDatabaseAdapter();
    DVSignedRoutes.install(DVSignedRoutes(
      keys: DVSigningKeys.single('k' * 40),
      store: DVDatabaseSignedRouteStore(database),
    ));
  });

  tearDown(DVSignedRoutes.uninstall);

  test('a passcode issued by one process is redeemed by another, once', () async {
    final String code = await DVAuthTokens().issueOtp('ada@example.test');

    // A restart, or the next request landing on another instance.
    final DVAuthTokens other = DVAuthTokens();
    final DVAuthTokenResult redeemed = await other.redeemOtp('ada@example.test', code);
    expect(redeemed.isSuccess, isTrue, reason: redeemed.reveal);
    expect(redeemed.identifier, 'ada@example.test');

    expect((await DVAuthTokens().redeemOtp('ada@example.test', code)).isSuccess, isFalse,
        reason: 'single use across processes');
  });

  test('wrong guesses count across processes', () async {
    final String code = await DVAuthTokens(maxAttempts: 3).issueOtp('bo@example.test');
    final String wrong = code == '000000' ? '111111' : '000000';
    for (int i = 0; i < 3; i++) {
      await DVAuthTokens(maxAttempts: 3).redeemOtp('bo@example.test', wrong);
    }
    final DVAuthTokenResult after =
        await DVAuthTokens(maxAttempts: 3).redeemOtp('bo@example.test', code);
    expect(after.failure, DVAuthTokenFailure.throttled,
        reason: 'spreading guesses over instances must not reset the count');
  });

  test('a magic link issued by one process is redeemed by another, once', () async {
    final DVMagicLink link = await DVAuthTokens()
        .issueMagicLink('cy@example.test', baseUrl: Uri.parse('https://app.test/in'));
    final DVAuthTokenResult first = await DVAuthTokens().redeemMagicLink(link.token);
    expect(first.identifier, 'cy@example.test');
    expect((await DVAuthTokens().redeemMagicLink(link.token)).isSuccess, isFalse);
  });

  test('the secret is never stored, only its hash', () async {
    final String code = await DVAuthTokens().issueOtp('di@example.test');
    final List<Map<String, Object?>> rows =
        await database.query('SELECT * FROM dv_auth_tokens');
    expect(rows, hasLength(1));
    expect(rows.single.values.map((Object? v) => '$v'), isNot(contains(code)));
  });

  test('without a database each instance keeps its own, as before', () async {
    DVSignedRoutes.uninstall();
    final String code = await DVAuthTokens().issueOtp('ed@example.test');
    expect((await DVAuthTokens().redeemOtp('ed@example.test', code)).isSuccess, isFalse);
    final DVAuthTokens same = DVAuthTokens();
    final String again = await same.issueOtp('ed@example.test');
    expect((await same.redeemOtp('ed@example.test', again)).isSuccess, isTrue);
  });
}
