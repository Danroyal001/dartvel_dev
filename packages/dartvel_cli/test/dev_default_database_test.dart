// `dartvel dev` gives its backend the project's database with no setup: the
// SQLite file `dartvel.database` names (`dartvel.db` by default), the one
// `dartvel db migrate` and `dartvel dev --release` use. Without it Studio's
// Data, Media, Redirects and Activity screens answered "no database" in
// development unless DATABASE_URL was set by hand. DATABASE_URL still wins.
import 'package:dartvel_cli/src/commands/dev_command.dart' show dvDevServerSource;
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  const DVAdminMount mount = DVAdminMount(path: '/__studio', enabled: true, requiresAuth: true);

  test('the development backend falls back to the project SQLite file', () {
    final String source = dvDevServerSource(
      admin: mount,
      adminRoot: '/project/.dart_tool/dartvel_studio/data',
      projectRoot: '/project',
      sqliteFile: '/project/dartvel.db',
    );
    expect(
      source,
      contains('defaultDatabase: const core.DVDatabaseConnection('
          "engine: core.DVDatabaseEngine.sqlite, database: '/project/dartvel.db')"),
    );
  });

  test('a project on a server database gets no file to fall back to', () {
    final String source = dvDevServerSource(admin: mount, adminRoot: '/x', projectRoot: '/project');
    expect(source, isNot(contains('defaultDatabase:')));
  });
}
