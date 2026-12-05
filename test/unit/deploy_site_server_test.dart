// tool/deploy_site_server.sh, with fake dart, curl and systemctl on PATH.
//
// 5 Dec 2026: the 3.50.0 deploy of dartvel.dev ran its page check with the
// machine's Dart 3.13, which cannot read the repository's 3.14 language
// version. The check failed for a reason that had nothing to do with the
// site, and the script swapped the old release back in by itself -- a
// rollback nobody asked for (owner, 3 Dec 2026: never roll back unasked;
// fix forward). Two rules follow, both checked here by what the script does
// to the release folders, not by what it says:
// - a Dart below the repository's floor stops the deploy before anything is
//   installed;
// - a release that fails its checks stays live, and the script exits non-zero.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final String _repo = p.normalize(p.join(Directory.current.path));

void main() {
  late Directory root;
  late Directory bin;
  late Directory site;

  setUp(() {
    final Directory temp = Directory.systemTemp.createTempSync('dv_site_deploy_');
    root = Directory(p.join(temp.path, 'srv'))..createSync();
    Directory(p.join(root.path, 'releases', '20260101000000-old')).createSync(recursive: true);
    File(p.join(root.path, 'releases', '20260101000000-old', 'server')).writeAsStringSync('old');
    Link(p.join(root.path, 'current')).createSync(p.join(root.path, 'releases', '20260101000000-old'));
    bin = Directory(p.join(temp.path, 'bin'))..createSync();
    site = Directory(p.join(temp.path, 'build'))..createSync();
    File(p.join(site.path, 'server'))
      ..writeAsStringSync('#!/bin/sh\n')
      ..setLastModifiedSync(DateTime.now());
    Process.runSync('chmod', <String>['755', p.join(site.path, 'server')]);
    void fake(String name, String body) {
      final File f = File(p.join(bin.path, name))..writeAsStringSync('#!/bin/sh\n$body\n');
      Process.runSync('chmod', <String>['755', f.path]);
    }
    fake('systemctl', 'echo 0');
    fake('journalctl', 'true');
    fake('curl', 'exit 0');
    fake('sleep', 'true');
  });
  tearDown(() => root.parent.deleteSync(recursive: true));

  void fakeDart(String version, {required int checkExit}) {
    final File f = File(p.join(bin.path, 'dart'))
      ..writeAsStringSync('#!/bin/sh\n'
          'if [ "\$1" = --version ]; then echo "Dart SDK version: $version (stable)"; exit 0; fi\n'
          'exit $checkExit\n');
    Process.runSync('chmod', <String>['755', f.path]);
  }

  Future<ProcessResult> deploy() => Process.run(
        'bash',
        <String>[p.join(_repo, 'tool', 'deploy_site_server.sh'), '--skip-build'],
        environment: <String, String>{
          'PATH': '${bin.path}:${Platform.environment['PATH']}',
          'DARTVEL_SITE_ROOT': root.path,
          'DARTVEL_SITE_SERVER': p.join(site.path, 'server'),
        },
      );

  List<String> releases() => Directory(p.join(root.path, 'releases'))
      .listSync()
      .map((FileSystemEntity e) => p.basename(e.path))
      .toList()
    ..sort();

  test('a Dart below the repository floor stops the deploy before installing', () async {
    fakeDart('3.13.4', checkExit: 0);
    final ProcessResult result = await deploy();
    expect(result.exitCode, isNot(0), reason: '${result.stdout}${result.stderr}');
    expect('${result.stdout}${result.stderr}', contains('3.13.4'));
    expect(releases(), <String>['20260101000000-old']);
    expect(Link(p.join(root.path, 'current')).targetSync(), endsWith('20260101000000-old'));
  });

  test('a release that fails its checks stays live: no swap back', () async {
    fakeDart('3.14.2', checkExit: 1);
    final ProcessResult result = await deploy();
    expect(result.exitCode, isNot(0));
    expect(releases().length, 2);
    final String current = File(p.join(root.path, 'current')).resolveSymbolicLinksSync();
    expect(p.basename(current), isNot('20260101000000-old'), reason: '${result.stdout}');
  });

  test('a release that passes is live and says so', () async {
    fakeDart('3.14.2', checkExit: 0);
    final ProcessResult result = await deploy();
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(result.stdout, contains('live:'));
  });
}
