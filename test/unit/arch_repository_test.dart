// The pacman repository tool (tool/ci/arch_repository.dart), its pure parts.
import 'package:test/test.dart';

import '../../tool/ci/arch_repository.dart';

void main() {
  group('parsePkgFileName', () {
    test('splits name, version, release and architecture', () {
      final PkgFile file = parsePkgFileName('dartvel-3.50.4-1-x86_64.pkg.tar.zst')!;
      expect(file.name, 'dartvel');
      expect(file.version, '3.50.4');
      expect(file.release, '1');
      expect(file.arch, 'x86_64');
    });

    test('a name with hyphens keeps them', () {
      final PkgFile file = parsePkgFileName('my-app-1.2.0-3-aarch64.pkg.tar.zst')!;
      expect(file.name, 'my-app');
      expect(file.release, '3');
    });

    test('signatures and databases are not packages', () {
      expect(parsePkgFileName('dartvel-3.50.4-1-x86_64.pkg.tar.zst.sig'), isNull);
      expect(parsePkgFileName('dartvel.db.tar.gz'), isNull);
    });
  });

  group('compareArchVersions', () {
    test('compares numeric segments as numbers', () {
      expect(compareArchVersions('3.50.10-1', '3.50.9-1'), greaterThan(0));
      expect(compareArchVersions('3.50.4-1', '3.50.4-1'), 0);
    });

    test('the release decides between the same version', () {
      expect(compareArchVersions('3.50.4-2', '3.50.4-1'), greaterThan(0));
    });

    test('a pre-release suffix is older than the release', () {
      expect(compareArchVersions('3.51.0beta1-1', '3.51.0-1'), lessThan(0));
      expect(compareArchVersions('3.51.0-1', '3.51.0beta1-1'), greaterThan(0));
    });

    test('an epoch outranks everything after it', () {
      expect(compareArchVersions('1:1.0-1', '9.9-1'), greaterThan(0));
    });
  });

  group('prunePackages', () {
    test('keeps the newest N per architecture', () {
      final List<String> names = <String>[
        'dartvel-3.50.2-1-x86_64.pkg.tar.zst',
        'dartvel-3.50.10-1-x86_64.pkg.tar.zst',
        'dartvel-3.50.9-1-x86_64.pkg.tar.zst',
        'dartvel-3.50.2-1-aarch64.pkg.tar.zst',
      ];
      expect(prunePackages(names, keep: 2), <String>['dartvel-3.50.2-1-x86_64.pkg.tar.zst']);
    });

    test('never keeps fewer than one', () {
      expect(prunePackages(<String>['dartvel-3.50.2-1-x86_64.pkg.tar.zst'], keep: 0), isEmpty);
    });
  });

  group('pacmanConfSnippet', () {
    final String text = pacmanConfSnippet(host: 'https://arch.dartvel.dev');

    test('names the repository, the server per architecture and requires signatures', () {
      expect(text, startsWith('[dartvel]\n'));
      expect(text, contains(r'Server = https://arch.dartvel.dev/$arch'));
      expect(text, contains('SigLevel = Required DatabaseRequired\n'));
    });

    test('never turns signature checking off', () {
      expect(text, isNot(contains('Never')));
      expect(text, isNot(contains('TrustAll')));
    });
  });

  group('architectureDirectory', () {
    test('x86_64 and aarch64 only', () {
      expect(architectureDirectory('x86_64'), 'x86_64');
      expect(architectureDirectory('aarch64'), 'aarch64');
      expect(() => architectureDirectory('any'), throwsArgumentError);
    });
  });

  // 3.50.10 was the first two-digit patch: `ls` handed repo-add 3.50.10
  // before 3.50.6..3.50.9, and repo-add keeps the last one it is given, so the
  // database named 3.50.9 as the newest and the publish was refused.
  group('repoAddOrder', () {
    test('hands repo-add the packages oldest first, by pacman version', () {
      expect(
        repoAddOrder(<String>[
          'dartvel-3.50.10-1-x86_64.pkg.tar.zst',
          'dartvel-3.50.6-1-x86_64.pkg.tar.zst',
          'dartvel-3.50.9-1-x86_64.pkg.tar.zst',
          'dartvel-3.50.9-1-x86_64.pkg.tar.zst.sig',
          'dartvel.db.tar.gz',
        ]),
        <String>[
          'dartvel-3.50.6-1-x86_64.pkg.tar.zst',
          'dartvel-3.50.9-1-x86_64.pkg.tar.zst',
          'dartvel-3.50.10-1-x86_64.pkg.tar.zst',
        ],
      );
    });
  });
}
