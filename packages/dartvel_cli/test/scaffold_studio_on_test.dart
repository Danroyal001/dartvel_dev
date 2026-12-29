// Studio is part of every app: a new project's release build serves it at the
// admin mount as guarded routes, so the scaffold turns it on. A release build
// of a project that does not say so keeps it off (dvAdminMount), which is
// the safe default for an application nobody configured.
import 'package:dartvel_cli/src/build/admin_mount.dart';
import 'package:dartvel_cli/src/templates/project_templates.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('a new project serves Studio in its release build, behind sign-in', () {
    final Object? dartvel =
        (loadYaml(ProjectTemplates.pubspecTemplate(name: 'probe', org: 'dev.dartvel')) as Map)['dartvel'];
    final DVAdminMount release = dvAdminMount(dartvel, release: true);
    expect(release.enabled, isTrue);
    expect(release.requiresAuth, isTrue);
    expect(release.path, '/__studio');
  });

  test('so does a project with no web target: Studio is served by its server', () {
    final Object? dartvel = (loadYaml(
        ProjectTemplates.pubspecTemplate(name: 'probe', org: 'dev.dartvel', web: false)) as Map)['dartvel'];
    expect(dvAdminMount(dartvel, release: true).enabled, isTrue);
  });

  test('a project that never said keeps Studio off in a release build', () {
    expect(dvAdminMount(const <String, Object?>{}, release: true).enabled, isFalse);
    expect(dvAdminMount(const <String, Object?>{}, release: false).enabled, isTrue);
  });
}
