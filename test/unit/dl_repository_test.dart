// The download site tool (tool/ci/dl_repository.dart), its pure parts.
//
// What a wrong answer costs: a /latest that moves backwards sends every
// `curl | sh` user to an older release, a SHA256SUMS that lists a file under a
// different name makes the installer refuse a good download, and a release
// directory holding a file of another version signs and publishes it under
// this one. None of those throw; each is asserted here.
import 'package:test/test.dart';

import '../../tool/ci/dl_repository.dart';

void main() {
  group('compareReleaseVersions', () {
    test('compares numeric parts as numbers', () {
      expect(compareReleaseVersions('3.50.10', '3.50.9'), greaterThan(0));
      expect(compareReleaseVersions('3.50.4', '3.50.4'), 0);
      expect(compareReleaseVersions('3.9.0', '3.50.0'), lessThan(0));
    });

    test('a pre-release is older than its release', () {
      expect(compareReleaseVersions('3.51.0-beta.1', '3.51.0'), lessThan(0));
      expect(compareReleaseVersions('3.51.0-beta.2', '3.51.0-beta.1'), greaterThan(0));
    });

    test('a leading v is ignored', () {
      expect(compareReleaseVersions('v3.50.4', '3.50.4'), 0);
    });
  });

  group('releaseDirectory', () {
    test('is releases/v<version>', () {
      expect(releaseDirectory('3.50.4'), 'releases/v3.50.4');
      expect(releaseDirectory('v3.50.4'), 'releases/v3.50.4');
    });

    test('refuses anything that is not a version, so no path can be injected', () {
      expect(() => releaseDirectory('../etc'), throwsFormatException);
      expect(() => releaseDirectory('latest'), throwsFormatException);
      expect(() => releaseDirectory('3.50'), throwsFormatException);
    });
  });

  group('latestAfterPublishing', () {
    test('moves forward to a newer release', () {
      expect(latestAfterPublishing(current: '3.50.4', published: '3.50.5'), '3.50.5');
    });

    test('never moves backwards when an older release is published', () {
      expect(latestAfterPublishing(current: '3.50.4', published: '3.49.9'), '3.50.4');
    });

    test('a pre-release never becomes latest over a release', () {
      expect(latestAfterPublishing(current: '3.50.4', published: '3.51.0-beta.1'), '3.50.4');
    });

    test('the first release becomes latest', () {
      expect(latestAfterPublishing(current: null, published: '3.50.4'), '3.50.4');
    });
  });

  group('sha256SumsFile', () {
    test('is sorted by name, two spaces between digest and name', () {
      final String text = sha256SumsFile(<String, String>{
        'b.tar.gz': 'b' * 64,
        'a.AppImage': 'a' * 64,
      });
      expect(text, '${'a' * 64}  a.AppImage\n${'b' * 64}  b.tar.gz\n');
    });

    test('never lists itself or its signature', () {
      final String text = sha256SumsFile(<String, String>{
        'a.tar.gz': 'a' * 64,
        'SHA256SUMS': 'c' * 64,
        'SHA256SUMS.asc': 'd' * 64,
      });
      expect(text, isNot(contains('SHA256SUMS')));
    });

    test('parses back to the same table', () {
      final Map<String, String> table = <String, String>{'x.tar.gz': 'e' * 64, 'y.AppImage': 'f' * 64};
      expect(parseSha256Sums(sha256SumsFile(table)), table);
    });
  });

  group('latestFile', () {
    test('is the version and a newline, nothing else', () {
      expect(latestFile('3.50.4'), '3.50.4\n');
      expect(latestFile('v3.50.4'), '3.50.4\n');
    });
  });

  group('foreignFiles', () {
    test('names files whose name does not carry the version', () {
      expect(
        foreignFiles(<String>['dartvel-3.50.4-linux-x86_64.tar.gz', 'dartvel-3.50.3-linux-x86_64.tar.gz'], '3.50.4'),
        <String>['dartvel-3.50.3-linux-x86_64.tar.gz'],
      );
    });

    test('a file that only contains the version as part of a longer number is foreign', () {
      expect(foreignFiles(<String>['dartvel-13.50.41-linux.tar.gz'], '3.50.4'), <String>['dartvel-13.50.41-linux.tar.gz']);
      expect(foreignFiles(<String>['dartvel-13.50.4-linux.tar.gz'], '3.50.4'), <String>['dartvel-13.50.4-linux.tar.gz']);
    });

    test('nothing is foreign when every file carries it', () {
      expect(foreignFiles(<String>['dartvel-3.50.4-x86_64.AppImage'], '3.50.4'), isEmpty);
    });
  });

  group('pruneReleases', () {
    test('keeps the newest N and names the rest', () {
      expect(
        pruneReleases(<String>['v3.50.2', 'v3.50.10', 'v3.50.9', 'v3.49.0'], keep: 2),
        <String>['v3.49.0', 'v3.50.2'],
      );
    });

    test('never prunes below one', () {
      expect(pruneReleases(<String>['v3.50.2'], keep: 0), isEmpty);
    });

    test('leaves directories that are not releases alone', () {
      expect(pruneReleases(<String>['v3.50.2', 'notes', 'seed'], keep: 1), isEmpty);
    });
  });
}
