// The apt repository tool (tool/ci/apt_repository.dart), its pure parts.
//
// What a wrong answer here costs: an ordering that puts 3.50.9 above 3.50.10
// means `apt upgrade` never offers the release and the prune deletes the
// newest package, and a Packages entry whose digest or size disagrees with the
// file makes apt refuse the whole repository. None of those throw; each
// produces a plausible-looking repository, so each is asserted here. Version
// mapping (a tag to a Debian version) and the control file belong to the
// packaging library and are tested there.
import 'package:test/test.dart';

import '../../tool/ci/apt_repository.dart';

void main() {
  group('compareDebVersions', () {
    test('3.50.10 sorts above 3.50.9, numerically not as text', () {
      expect(compareDebVersions('3.50.10-1', '3.50.9-1'), greaterThan(0));
      expect(compareDebVersions('3.50.9-1', '3.50.10-1'), lessThan(0));
      expect(compareDebVersions('3.50.4-1', '3.50.4-1'), 0);
    });

    test('a tilde sorts before everything, even the end of the string', () {
      expect(compareDebVersions('3.51.0~beta.1-1', '3.51.0-1'), lessThan(0));
      expect(compareDebVersions('3.51.0~beta.1-1', '3.51.0~beta.2-1'), lessThan(0));
    });

    test('the revision decides between the same upstream version', () {
      expect(compareDebVersions('3.50.4-2', '3.50.4-1'), greaterThan(0));
    });

    test('an epoch outranks everything after it', () {
      expect(compareDebVersions('1:1.0-1', '9.9-1'), greaterThan(0));
    });

    test('letters sort before non-letters, as dpkg orders them', () {
      expect(compareDebVersions('1.0a-1', '1.0+-1'), lessThan(0));
    });
  });

  group('parseDebFileName', () {
    test('reads package, version and architecture from the file name', () {
      final DebFile file = parseDebFileName('dartvel_3.50.4-1_amd64.deb')!;
      expect(file.name, 'dartvel');
      expect(file.version, '3.50.4-1');
      expect(file.arch, 'amd64');
    });

    test('anything else is not a package', () {
      expect(parseDebFileName('Packages'), isNull);
      expect(parseDebFileName('dartvel.deb'), isNull);
    });
  });

  group('packagesEntry', () {
    test('appends location and digests to the control paragraph', () {
      final String entry = packagesEntry(
        control: 'Package: dartvel\nVersion: 3.50.4-1\n',
        filename: 'pool/main/d/dartvel/dartvel_3.50.4-1_amd64.deb',
        size: 12345,
        md5: 'a' * 32,
        sha1: 'b' * 40,
        sha256: 'c' * 64,
      );
      expect(entry, startsWith('Package: dartvel\nVersion: 3.50.4-1\n'));
      expect(entry, contains('Filename: pool/main/d/dartvel/dartvel_3.50.4-1_amd64.deb\n'));
      expect(entry, contains('Size: 12345\n'));
      expect(entry, contains('MD5sum: ${'a' * 32}\n'));
      expect(entry, contains('SHA1: ${'b' * 40}\n'));
      expect(entry, contains('SHA256: ${'c' * 64}\n'));
      expect(entry, endsWith('\n'));
    });

    test('drops any location or digest the package already carried', () {
      final String entry = packagesEntry(
        control: 'Package: dartvel\nSize: 1\nSHA256: stale\nVersion: 3.50.4-1\n',
        filename: 'pool/main/d/dartvel/x.deb',
        size: 2,
        md5: 'a' * 32,
        sha1: 'b' * 40,
        sha256: 'c' * 64,
      );
      expect(entry, isNot(contains('stale')));
      expect('Size: '.allMatches(entry).length, 1);
    });
  });

  group('releaseFile', () {
    test('lists every index with size and digest and names the architectures', () {
      final String release = releaseFile(
        suite: 'stable',
        component: 'main',
        architectures: <String>['amd64', 'arm64'],
        date: DateTime.utc(2026, 12, 10, 21, 5, 7),
        files: <ReleaseIndex>[
          ReleaseIndex(
            path: 'main/binary-amd64/Packages',
            size: 10,
            md5: 'a' * 32,
            sha1: 'b' * 40,
            sha256: 'c' * 64,
          ),
        ],
      );
      expect(release, contains('Origin: Dartvel\n'));
      expect(release, contains('Label: Dartvel\n'));
      expect(release, contains('Suite: stable\n'));
      expect(release, contains('Codename: stable\n'));
      expect(release, contains('Architectures: amd64 arm64\n'));
      expect(release, contains('Components: main\n'));
      expect(release, contains('Date: Thu, 10 Dec 2026 21:05:07 UTC\n'));
      expect(release, contains('MD5Sum:\n ${'a' * 32}'));
      expect(release, contains('SHA1:\n ${'b' * 40}'));
      expect(release, contains('SHA256:\n ${'c' * 64}'));
      expect(release, contains(' main/binary-amd64/Packages\n'));
    });

    test('the same inputs give the same bytes', () {
      String build() => releaseFile(
            suite: 'stable',
            component: 'main',
            architectures: <String>['amd64'],
            date: DateTime.utc(2026, 12, 10),
            files: <ReleaseIndex>[
              ReleaseIndex(path: 'p', size: 1, md5: 'a' * 32, sha1: 'b' * 40, sha256: 'c' * 64),
            ],
          );
      expect(build(), build());
    });
  });

  group('sourcesFile', () {
    test('is a deb822 entry that pins the key with Signed-By', () {
      final String sources = sourcesFile(host: 'https://apt.dartvel.dev');
      expect(sources, contains('Types: deb\n'));
      expect(sources, contains('URIs: https://apt.dartvel.dev\n'));
      expect(sources, contains('Suites: stable\n'));
      expect(sources, contains('Components: main\n'));
      expect(sources, contains('Architectures: amd64 arm64\n'));
      expect(sources, contains('Signed-By: /usr/share/keyrings/dartvel.gpg\n'));
    });
  });

  group('pruneOldVersions', () {
    test('keeps the newest N per architecture and drops the rest', () {
      final List<String> names = <String>[
        'dartvel_3.50.2-1_amd64.deb',
        'dartvel_3.50.10-1_amd64.deb',
        'dartvel_3.50.9-1_amd64.deb',
        'dartvel_3.50.10-1_arm64.deb',
      ];
      expect(
        pruneOldVersions(names, keep: 2),
        <String>['dartvel_3.50.2-1_amd64.deb'],
      );
    });

    test('never prunes below one', () {
      expect(
        pruneOldVersions(<String>['dartvel_3.50.2-1_amd64.deb'], keep: 0),
        isEmpty,
      );
    });
  });
}
