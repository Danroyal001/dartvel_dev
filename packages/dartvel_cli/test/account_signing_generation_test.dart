// The generated server installs the keys signed links are made with.
//
// What a signed link does is dartvel_core's signed_routes_test. This pins what
// account.g.dart wires: keys from DARTVEL_SIGNING_KEYS, else the database's,
// the origin links are made under, the spent-link store and its sweep. A
// server that silently signed with nothing, or never swept, would be a link
// forger or a table that only grows.
import 'package:dartvel_cli/src/generators/account_generator.dart';
import 'package:test/test.dart';

void main() {
  final String source = AccountGenerator.render(
    appName: 'Bank',
    siteUrl: 'https://bank.example/',
  );

  test('the keys come from DARTVEL_SIGNING_KEYS first, then the database', () {
    expect(source, contains('Future<void> configureDartvelBackendSigning('));
    expect(source, contains('DVSigningKeys.fromEnvironment(environment)'));
    expect(source, contains('DVDatabaseSigningKeys(database).load()'));
  });

  test('links are made under the project\'s site URL, as an origin', () {
    expect(source, contains("const String? dartvelAccountSiteUrl = 'https://bank.example/';"));
    expect(source, contains('origin: origin'));
  });

  test('with no site URL links are paths, and the generated file says so', () {
    final String bare = AccountGenerator.render(appName: 'Bank');
    expect(bare, contains('const String? dartvelAccountSiteUrl = null;'));
  });

  test('spent links live in the database when there is one, and are swept with the account sweep', () {
    expect(source, contains('DVDatabaseSignedRouteStore(database)'));
    expect(source, contains('DVSignedRoutes.current.store.purge()'));
  });

  test('an application that installed its own signing keeps them', () {
    expect(source, contains('if (DVSignedRoutes.isInstalled) return;'));
  });

  test('only a development run makes up throwaway keys, and says so', () {
    expect(source, contains("environment['DARTVEL_ENVIRONMENT'] == 'development'"));
  });
}
