// `dartvel dev` keeps DV.FileStorage's files on disk, as a web-server binary
// does (#641): `files` in DARTVEL_DATA_DIR, else in the project's own
// `.dartvel` folder (ignored by git), so a restart of the development
// backend -- which happens on every change -- keeps every uploaded file.
import 'package:dartvel_cli/src/commands/dev_command.dart' show dvDevServerSource;
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  for (final bool studio in <bool>[true, false]) {
    test('the development backend keeps files on disk '
        '(Studio ${studio ? 'on' : 'off'})', () {
      final String source = dvDevServerSource(
        admin: DVAdminMount(path: '/__studio', enabled: studio, requiresAuth: true),
        adminRoot: '/project/.dart_tool/dartvel_studio/data',
        projectRoot: '/project',
      );
      final int keep = source.indexOf('core.dvKeepServerFilesIn(');
      expect(keep, greaterThan(0), reason: source);
      expect(source, contains("Platform.environment['DARTVEL_DATA_DIR']"));
      expect(source, contains("'/project/.dartvel'"));
      // Before the backend starts, so nothing is kept in memory first.
      expect(keep, lessThan(source.indexOf('gen.startBackend(')));
    });
  }
}
