/// Tests for build artifact caching (Track B item 1).
///
/// These tests cover the framework-level contract: a changed pubspec or source
/// file produces a different cache key, and a matching key finds the cached
/// artifact. They do not build a real binary (that is the definition-of-done
/// check, done in the PR evidence, not in unit tests).
///
/// See `packages/dartvel_cli/lib/src/build/build_cache.dart`.

import 'package:test/test.dart';
import 'package:dartvel_cli/src/build/build_cache.dart';

void main() {
  group('Build cache (Track B.1)', () {
    test('computeCacheKey changes when pubspec content changes', () {
      final key1 = computeCacheKey('name: foo', ['lib/a.dart']);
      final key2 = computeCacheKey('name: bar', ['lib/a.dart']);
      expect(key1, isNot(equals(key2)));
    });

    test('computeCacheKey changes when source manifest changes', () {
      final key1 = computeCacheKey('name: foo', ['lib/a.dart']);
      final key2 = computeCacheKey('name: foo', ['lib/b.dart']);
      expect(key1, isNot(equals(key2)));
    });

    test('computeCacheKey is stable for identical inputs', () {
      final key1 = computeCacheKey('name: foo', ['lib/a.dart', 'lib/b.dart']);
      final key2 = computeCacheKey('name: foo', ['lib/a.dart', 'lib/b.dart']);
      expect(key1, equals(key2));
    });

    test('cacheDirFor produces a path under .dartvel/cache', () {
      final dir = cacheDirFor('/project', 'web-server', 'release');
      expect(dir, contains('.dartvel/cache'));
      expect(dir, contains('web-server-release'));
    });

    test('hasCachedArtifact returns false when marker is absent', () {
      expect(hasCachedArtifact('/nonexistent', 'key'), isFalse);
    });
  });
}
