// The repository tools report failure through their exit code, because
// tool/publish_linux_packages.sh stops on it. A Dart `main` that returns an int
// does not set the exit code (the value is ignored), so a tool written that way
// answers 0 whatever happened and the script publishes on, which is how an
// unverified repository would go live. This runs each tool as a process.
import 'dart:io';

import 'package:test/test.dart';

void main() {
  const List<String> tools = <String>[
    'tool/ci/apt_repository.dart',
    'tool/ci/rpm_repository.dart',
    'tool/ci/arch_repository.dart',
    'tool/ci/apk_repository.dart',
    'tool/ci/dl_repository.dart',
    'tool/ci/flatpak_repository.dart',
  ];

  for (final String tool in tools) {
    test('$tool exits 64 when it is not told what to publish', () {
      final ProcessResult result = Process.runSync(Platform.resolvedExecutable, <String>[tool]);
      expect(result.exitCode, 64, reason: '${result.stderr}');
    });

    test('$tool exits 64 for an argument it does not know', () {
      final ProcessResult result = Process.runSync(Platform.resolvedExecutable, <String>[tool, '--no-such-flag']);
      expect(result.exitCode, 64);
    });
  }

  for (final String tool in tools.where((String t) => !t.contains('flatpak'))) {
    test('$tool --verify-only exits non-zero for a repository that is not there', () {
      final Directory empty = Directory.systemTemp.createTempSync('exit_test');
      try {
        final ProcessResult result = Process.runSync(Platform.resolvedExecutable, <String>[tool, '--verify-only', '--root', empty.path]);
        expect(result.exitCode, isNot(0), reason: '${result.stdout}${result.stderr}');
      } finally {
        empty.deleteSync(recursive: true);
      }
    });
  }
}
