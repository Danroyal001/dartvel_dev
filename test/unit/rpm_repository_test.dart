// The dnf/yum repository tool (tool/ci/rpm_repository.dart), its pure parts.
import 'package:test/test.dart';

import '../../tool/ci/rpm_repository.dart';

void main() {
  group('compareRpmVersions', () {
    test('compares numeric segments as numbers', () {
      expect(compareRpmVersions('3.50.10', '3.50.9'), greaterThan(0));
      expect(compareRpmVersions('3.50.4', '3.50.4'), 0);
      expect(compareRpmVersions('3.9', '3.50'), lessThan(0));
    });

    test('a tilde sorts below the release, a caret above it', () {
      expect(compareRpmVersions('3.51.0~beta.1', '3.51.0'), lessThan(0));
      expect(compareRpmVersions('3.51.0', '3.51.0~beta.1'), greaterThan(0));
      expect(compareRpmVersions('3.51.0^1', '3.51.0'), greaterThan(0));
      expect(compareRpmVersions('3.51.0', '3.51.0^1'), lessThan(0));
    });

    test('a number is newer than letters in the same place', () {
      expect(compareRpmVersions('1.0.1', '1.0.a'), greaterThan(0));
    });
  });

  group('parseRpmFileName', () {
    test('splits name, version, release and architecture', () {
      final RpmFile file = parseRpmFileName('dartvel-3.50.4-1.x86_64.rpm')!;
      expect(file.name, 'dartvel');
      expect(file.version, '3.50.4');
      expect(file.release, '1');
      expect(file.arch, 'x86_64');
    });

    test('a name with hyphens keeps them', () {
      final RpmFile file = parseRpmFileName('my-app-1.2.0-3.aarch64.rpm')!;
      expect(file.name, 'my-app');
      expect(file.version, '1.2.0');
      expect(file.release, '3');
    });

    test('anything that is not a package is null', () {
      expect(parseRpmFileName('repomd.xml'), isNull);
      expect(parseRpmFileName('dartvel-3.50.4-1.src.rpm'), isNull);
    });
  });

  group('pruneOldRpms', () {
    test('keeps the newest N of each architecture', () {
      final List<String> names = <String>[
        'dartvel-3.50.2-1.x86_64.rpm',
        'dartvel-3.50.10-1.x86_64.rpm',
        'dartvel-3.50.9-1.x86_64.rpm',
        'dartvel-3.50.2-1.aarch64.rpm',
      ];
      expect(pruneOldRpms(names, keep: 2), <String>['dartvel-3.50.2-1.x86_64.rpm']);
    });

    test('never keeps fewer than one', () {
      expect(pruneOldRpms(<String>['dartvel-3.50.2-1.x86_64.rpm'], keep: 0), isEmpty);
    });

    test('a higher revision of the same version is newer', () {
      expect(
        pruneOldRpms(<String>['dartvel-3.50.4-1.x86_64.rpm', 'dartvel-3.50.4-2.x86_64.rpm'], keep: 1),
        <String>['dartvel-3.50.4-1.x86_64.rpm'],
      );
    });
  });

  group('repoFile', () {
    final String text = repoFile(host: 'https://rpm.dartvel.dev');

    test('names the repository, both signature checks and the key', () {
      expect(text, startsWith('[dartvel]\n'));
      expect(text, contains('name=Dartvel\n'));
      expect(text, contains(r'baseurl=https://rpm.dartvel.dev/$basearch'));
      expect(text, contains('enabled=1\n'));
      expect(text, contains('gpgcheck=1\n'));
      expect(text, contains('repo_gpgcheck=1\n'));
      expect(text, contains('gpgkey=https://rpm.dartvel.dev/dartvel.asc\n'));
    });

    test('never disables a check', () {
      expect(text, isNot(contains('gpgcheck=0')));
    });
  });

  group('architectureDirectory', () {
    test('x86_64 and aarch64 each have a directory, others are refused', () {
      expect(architectureDirectory('x86_64'), 'x86_64');
      expect(architectureDirectory('aarch64'), 'aarch64');
      expect(() => architectureDirectory('noarch'), throwsArgumentError);
      expect(() => architectureDirectory('i686'), throwsArgumentError);
    });
  });
}
