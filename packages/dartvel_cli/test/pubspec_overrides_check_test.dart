// A pubspec_overrides.yaml that drops the application's own overrides.
//
// pub reads `dependency_overrides` from pubspec_overrides.yaml *instead of*
// the pubspec's whenever the file declares that key, so an override the
// application pinned for a reason disappears without a word. The LMS twin
// pinned `image: 4.10.2` (pdf needs an archive image 4.11 cannot use), added
// a pubspec_overrides.yaml to build against a local Dartvel CLI, and pub
// resolved image 4.11.0: the web build passed and the server compile failed
// ten minutes later on `decodeLazy isn't defined for ZLibDecoder`.
//
// Dartvel cannot change which file pub reads, so `dartvel build`, `dartvel
// dev` and `dartvel doctor` say which overrides the file leaves out before
// anything is resolved.
import 'dart:io';

import 'package:dartvel_cli/src/doctor/pubspec_overrides_check.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _pubspec = '''
name: lms
environment:
  sdk: ">=3.14.0 <4.0.0"
dependencies:
  image: any
  pdf: ^3.12.0
dependency_overrides:
  image: 4.10.2
  archive:
    git:
      url: https://github.com/example/archive.git
      ref: abc123
''';

Directory project({String pubspec = _pubspec, String? overrides}) {
  final Directory root =
      Directory.systemTemp.createTempSync('dartvel_overrides_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(pubspec);
  if (overrides != null) {
    File(p.join(root.path, 'pubspec_overrides.yaml'))
        .writeAsStringSync(overrides);
  }
  return root;
}

void main() {
  test('an overrides file that leaves out the app\'s own overrides names them',
      () {
    final DVPubspecOverridesCheck check = DVPubspecOverridesCheck.run(project(
      overrides: '''
dependency_overrides:
  dartvel_cli:
    path: /home/dev/dartvel_dev/packages/dartvel_cli
''',
    ).path);

    expect(check.ok, isFalse);
    expect(check.dropped, <String>['image', 'archive']);
    final String report = check.lines.join('\n');
    expect(report, contains('pubspec_overrides.yaml'));
    // What was pinned, so it can be copied over as it was.
    expect(report, contains('image: 4.10.2'));
    expect(report, contains('archive:'));
    expect(report, contains('url: https://github.com/example/archive.git'));
    // And the package the file does override is not reported as dropped.
    expect(report, isNot(contains('dartvel_cli: ')));
  });

  test('an overrides file that carries the app\'s overrides drops nothing', () {
    final DVPubspecOverridesCheck check = DVPubspecOverridesCheck.run(project(
      overrides: '''
dependency_overrides:
  dartvel_cli:
    path: /home/dev/dartvel_dev/packages/dartvel_cli
  image: 4.10.2
  archive:
    git:
      url: https://github.com/example/archive.git
      ref: abc123
''',
    ).path);

    expect(check.ok, isTrue);
    expect(check.dropped, isEmpty);
    expect(check.lines, isEmpty);
  });

  test('the file overriding the same package differently is its choice', () {
    // Pinning another version on purpose is what the file is for; it is
    // replaced, not dropped.
    final DVPubspecOverridesCheck check = DVPubspecOverridesCheck.run(project(
      overrides: '''
dependency_overrides:
  image:
    path: ../image
  archive: 3.6.1
''',
    ).path);

    expect(check.ok, isTrue);
  });

  test('a file with an empty dependency_overrides drops them all', () {
    // pub reads the key, empty or not, in place of the pubspec's.
    final DVPubspecOverridesCheck check = DVPubspecOverridesCheck.run(
        project(overrides: 'dependency_overrides:\n').path);

    expect(check.dropped, <String>['image', 'archive']);
  });

  test('a file that declares no dependency_overrides drops nothing', () {
    // pub keeps the pubspec's overrides when the file does not name the key.
    final DVPubspecOverridesCheck check = DVPubspecOverridesCheck.run(
        project(overrides: '# kept for later\n').path);

    expect(check.ok, isTrue);
  });

  test('no overrides file, or no overrides in the pubspec, is nothing to say',
      () {
    expect(DVPubspecOverridesCheck.run(project().path).ok, isTrue);
    expect(
      DVPubspecOverridesCheck.run(project(
        pubspec: 'name: lms\ndependencies:\n  image: any\n',
        overrides: 'dependency_overrides:\n  image: 4.10.2\n',
      ).path)
          .ok,
      isTrue,
    );
  });

  test('a file that will not parse is reported, not guessed at', () {
    final DVPubspecOverridesCheck check = DVPubspecOverridesCheck.run(
        project(overrides: 'dependency_overrides: [oops\n').path);

    expect(check.ok, isFalse);
    expect(check.lines.join('\n'), contains('pubspec_overrides.yaml'));
  });
}
