// The part every package repository shares: building the new state beside the
// live one and swapping it in with one rename.
//
// A repository that is half written is worse than a stale one: apt and dnf
// verify the index against the files, so a window in which the index names a
// package that is not there yet (or the reverse) fails every client's update.
// These tests run against real directories because the property is about the
// filesystem, not about a function's return value.
import 'dart:io';

import 'package:test/test.dart';

import '../../tool/ci/repo_publish.dart';

void main() {
  late Directory temp;
  late String root;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('repo_publish_test');
    root = '${temp.path}/apt.example.dev';
    Directory(root).createSync();
  });
  tearDown(() => temp.deleteSync(recursive: true));

  Directory stageWith(Map<String, String> files, {int pid = 1}) {
    final Directory staging = dvStageRepository(root, pid: pid);
    for (final MapEntry<String, String> e in files.entries) {
      File('${staging.path}/${e.key}')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(e.value);
    }
    return staging;
  }

  test('the first publish makes current point at the new state', () {
    final Directory staging = stageWith(<String, String>{'dists/InRelease': 'one'});
    dvPublishRepository(staging, root, stamp: 'r1');
    expect(File('$root/current/dists/InRelease').readAsStringSync(), 'one');
    expect(Link('$root/current').targetSync(), 'releases/r1');
    expect(Directory(staging.path).existsSync(), isFalse, reason: 'staging moved into place');
  });

  test('a second publish swaps current and keeps the old state as previous', () {
    dvPublishRepository(stageWith(<String, String>{'f': 'one'}), root, stamp: 'r1');
    dvPublishRepository(stageWith(<String, String>{'f': 'two'}, pid: 2), root, stamp: 'r2');
    expect(File('$root/current/f').readAsStringSync(), 'two');
    expect(File('$root/previous/f').readAsStringSync(), 'one');
  });

  test('only the current and the previous state are kept', () {
    for (int n = 1; n <= 4; n++) {
      dvPublishRepository(stageWith(<String, String>{'f': '$n'}, pid: n), root, stamp: 'r$n');
    }
    final List<String> kept = Directory('$root/releases')
        .listSync()
        .map((FileSystemEntity e) => e.uri.pathSegments.where((String s) => s.isNotEmpty).last)
        .toList()
      ..sort();
    expect(kept, <String>['r3', 'r4']);
  });

  test('staging starts empty and carries the pool over without copying it', () {
    dvPublishRepository(
      stageWith(<String, String>{'pool/main/d/dartvel/a.deb': 'bytes', 'dists/InRelease': 'old'}),
      root,
      stamp: 'r1',
    );
    final Directory next = dvStageRepository(root, pid: 9, carry: <String>['pool']);
    expect(File('${next.path}/pool/main/d/dartvel/a.deb').readAsStringSync(), 'bytes');
    expect(File('${next.path}/dists/InRelease').existsSync(), isFalse,
        reason: 'indexes are rebuilt, never carried');
    final String live = Process.runSync('stat', <String>['-c', '%i', '$root/current/pool/main/d/dartvel/a.deb']).stdout as String;
    final String staged = Process.runSync('stat', <String>['-c', '%i', '${next.path}/pool/main/d/dartvel/a.deb']).stdout as String;
    expect(staged, live, reason: 'a hard link: same file, no second copy');
  });

  test('a run that fails before the swap leaves the live repository untouched', () {
    dvPublishRepository(stageWith(<String, String>{'f': 'live'}), root, stamp: 'r1');
    final Directory next = dvStageRepository(root, pid: 5);
    File('${next.path}/f').writeAsStringSync('half written');
    dvDiscardStaging(next);
    expect(File('$root/current/f').readAsStringSync(), 'live');
    expect(next.existsSync(), isFalse);
    expect(Directory('$root/releases').listSync().length, 1);
  });

  test('replacing an index never rewrites the file the live repository serves', () {
    dvPublishRepository(
      stageWith(<String, String>{'pool/p.deb': 'pkg', 'dists/Release': 'old'}),
      root,
      stamp: 'r1',
    );
    final Directory next = dvStageRepository(root, pid: 3, carry: <String>['pool']);
    dvWriteReplacing('${next.path}/pool/p.deb', 'rewritten'.codeUnits);
    expect(File('$root/current/pool/p.deb').readAsStringSync(), 'pkg',
        reason: 'the hard-linked pool file is replaced, not truncated in place');
  });

  test('a staging path is inside the repository root, named by the process', () {
    final Directory staging = dvStageRepository(root, pid: 4242);
    expect(staging.path, '$root/staging.4242');
  });

  test('a stale staging directory from a crashed run is cleared first', () {
    final Directory stale = Directory('$root/staging.7')..createSync(recursive: true);
    File('${stale.path}/junk').writeAsStringSync('x');
    final Directory staging = dvStageRepository(root, pid: 7);
    expect(File('${staging.path}/junk').existsSync(), isFalse);
  });
}
