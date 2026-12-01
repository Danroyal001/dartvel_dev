// One build cache per app, shared by every checkout of it.
//
// The cache lived in each checkout's .dartvel/cache, and a release builds
// every app from a fresh worktree, so every release build started cold: the
// web compile and every page capture again, for code another checkout of the
// same app had built an hour before (owner, 1 Dec 2026: builds blocking
// everything behind them). Entries are keyed by what went into them, so two
// checkouts of one app can share them safely.
import 'dart:io';

import 'package:dartvel_cli/src/build/build_cache.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Directory checkout(Directory parent, String folder, String package) {
  final Directory dir = Directory(p.join(parent.path, folder))..createSync(recursive: true);
  File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('name: $package\n');
  return dir;
}

void main() {
  late Directory work;
  setUp(() => work = Directory.systemTemp.createTempSync('dv_shared_cache_'));
  tearDown(() => work.deleteSync(recursive: true));

  test('two checkouts of one app share one cache folder, named for the app', () {
    final Directory home = Directory(p.join(work.path, 'home'))..createSync();
    final String a = dvSharedBuildCacheRoot(checkout(work, 'wt-one', 'sigmadev').path, environment: {'HOME': home.path});
    final String b = dvSharedBuildCacheRoot(checkout(work, 'wt-two', 'sigmadev').path, environment: {'HOME': home.path});
    expect(a, b);
    expect(a, p.join(home.path, '.dartvel', 'cache', 'builds', 'sigmadev'));
  });

  test('different apps never share', () {
    final Map<String, String> env = {'HOME': work.path};
    expect(dvSharedBuildCacheRoot(checkout(work, 'x', 'tellreels').path, environment: env),
        isNot(dvSharedBuildCacheRoot(checkout(work, 'y', 'payseal').path, environment: env)));
  });

  test('DARTVEL_BUILD_CACHE moves it', () {
    final String root = dvSharedBuildCacheRoot(checkout(work, 'z', 'dorxtra').path,
        environment: {'HOME': work.path, 'DARTVEL_BUILD_CACHE': '/srv/cache'});
    expect(root, p.join('/srv/cache', 'dorxtra'));
  });

  test('an entry one checkout stored is restored in another', () {
    final Map<String, String> env = {'HOME': work.path};
    final Directory one = checkout(work, 'one', 'learnacer');
    final Directory two = checkout(work, 'two', 'learnacer');
    final Directory output = Directory(p.join(one.path, 'build', 'web'))..createSync(recursive: true);
    File(p.join(output.path, 'main.dart.js')).writeAsStringSync('compiled');
    DVBuildCache(one.path, root: dvSharedBuildCacheRoot(one.path, environment: env)).store('flutter-web', 'k1', output);

    final Directory target = Directory(p.join(two.path, 'build', 'web'));
    final bool restored = DVBuildCache(two.path, root: dvSharedBuildCacheRoot(two.path, environment: env)).restore('flutter-web', 'k1', target);
    expect(restored, isTrue);
    expect(File(p.join(target.path, 'main.dart.js')).readAsStringSync(), 'compiled');
    expect(Directory(p.join(two.path, dvBuildCacheDirectory)).existsSync(), isFalse, reason: 'nothing written inside the checkout');
  });
}
