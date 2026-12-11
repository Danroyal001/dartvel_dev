// The Alpine apk repository tool (tool/ci/apk_repository.dart), its pure parts.
import 'package:test/test.dart';

import '../../tool/ci/apk_repository.dart';

void main() {
  group('parseApkFileName', () {
    test('splits name, version and revision', () {
      final ApkFile file = parseApkFileName('dartvel-3.50.4-r0.apk')!;
      expect(file.name, 'dartvel');
      expect(file.version, '3.50.4');
      expect(file.revision, 0);
    });

    test('a name with hyphens keeps them', () {
      final ApkFile file = parseApkFileName('my-app-1.2.0-r3.apk')!;
      expect(file.name, 'my-app');
      expect(file.revision, 3);
    });

    test('an index or a key is not a package', () {
      expect(parseApkFileName('APKINDEX.tar.gz'), isNull);
      expect(parseApkFileName('dartvel-3.50.4.apk'), isNull);
    });
  });

  group('compareApkVersions', () {
    test('compares numeric segments as numbers', () {
      expect(compareApkVersions('3.50.10-r0', '3.50.9-r0'), greaterThan(0));
      expect(compareApkVersions('3.50.4-r0', '3.50.4-r0'), 0);
    });

    test('the revision decides between the same version', () {
      expect(compareApkVersions('3.50.4-r1', '3.50.4-r0'), greaterThan(0));
      expect(compareApkVersions('3.50.4-r10', '3.50.4-r9'), greaterThan(0));
    });

    test('_rc, _beta and _alpha are older than the release; _p is newer', () {
      expect(compareApkVersions('3.51.0_rc1-r0', '3.51.0-r0'), lessThan(0));
      expect(compareApkVersions('3.51.0_beta1-r0', '3.51.0_rc1-r0'), lessThan(0));
      expect(compareApkVersions('3.51.0_alpha1-r0', '3.51.0_beta1-r0'), lessThan(0));
      expect(compareApkVersions('3.51.0_p1-r0', '3.51.0-r0'), greaterThan(0));
    });

    test('a trailing letter is newer', () {
      expect(compareApkVersions('1.0a-r0', '1.0-r0'), greaterThan(0));
    });
  });

  group('pruneApks', () {
    test('keeps the newest N per package', () {
      final List<String> names = <String>[
        'dartvel-3.50.2-r0.apk',
        'dartvel-3.50.10-r0.apk',
        'dartvel-3.50.9-r0.apk',
      ];
      expect(pruneApks(names, keep: 2), <String>['dartvel-3.50.2-r0.apk']);
    });

    test('never keeps fewer than one', () {
      expect(pruneApks(<String>['dartvel-3.50.2-r0.apk'], keep: 0), isEmpty);
    });
  });

  group('keyFileName', () {
    test('is the key name apk looks up: <maintainer>-<hex>.rsa.pub', () {
      expect(keyFileName('dartvel@apk.dartvel.dev-6571a3c2.rsa'), 'dartvel@apk.dartvel.dev-6571a3c2.rsa.pub');
    });

    test('refuses a name that is not a private key file', () {
      expect(() => keyFileName('dartvel.pem'), throwsArgumentError);
    });
  });

  group('repositoriesLine', () {
    test('is the base apk appends the architecture and APKINDEX to', () {
      expect(repositoriesLine(host: 'https://apk.dartvel.dev'), 'https://apk.dartvel.dev/v3/main');
    });
  });

  group('architectureDirectory', () {
    test('x86_64 and aarch64 only', () {
      expect(architectureDirectory('x86_64'), 'x86_64');
      expect(() => architectureDirectory('armv7'), throwsArgumentError);
    });
  });
}
