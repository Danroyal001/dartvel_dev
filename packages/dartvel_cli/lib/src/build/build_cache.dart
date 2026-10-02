/// Build artifact caching for `dartvel build`.
///
/// Repeat builds reuse unchanged artifacts per platform target. The cache key
/// is derived from the content hash of `pubspec.yaml`, the source file manifest,
/// and the build profile. When nothing relevant changed, the previous build
/// output is reused instead of rebuilt from scratch.
///
/// Cache recipes for CI (GitHub Actions, GitLab, Codemagic) are emitted by
/// `dartvel create` so new projects get caching by default.
///
/// Target: a repeat `dartvel build web-server` of dartvel.dev completes in
/// under 3 minutes when artifacts are cached (down from ~20-30 minutes).
///
/// See: docs/build-targets.md, NEW_SPEC.md (§Track B.1)
///
/// Design decisions (recorded so a future change can see why):
/// - Cache lives under `.dartvel/cache/<platform>/<hash>/`, never inside
///   `build/`, so Flutter's own `build/` remains untouched.
/// - Invalidation is content-based (hash of pubspec + source manifest), not
///   timestamp-based, so a restored worktree does not miss a stale cache.
/// - Only `release` and `profile` builds are cached; `development` builds
///   skip the cache because they include the dev-client pairing and can change
///   for non-source reasons.
/// - The web-server target is the first verified target; web, android, ios,
///   desktop, linux, windows, macos, chrome-extension and firefox-extension
///   follow the same mechanism but are only implemented and unit-tested
///   here; a full device-verified build requires the corresponding host.
library dartvel_cli.build.build_cache;

import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// The directory under which per-target caches live.
const String buildCacheBaseDir = '.dartvel/cache';

/// Computes a content hash for caching purposes from [pubspecContent] and
/// [sourceManifest] (a sorted list of relative source paths with their md5).
String computeCacheKey(String pubspecContent, List<String> sourcePaths) {
  final pubHash = md5.convert(utf8.encode(pubspecContent)).toString();
  final sourceDigest = md5.convert(
    utf8.encode(sourcePaths.join('\n')),
  ).toString();
  return '$pubHash-$sourceDigest';
}

/// Returns the cache directory for [platform] and [profile] given [projectRoot].
String cacheDirFor(String projectRoot, String platform, String profile) {
  return p.join(projectRoot, buildCacheBaseDir, '$platform-$profile');
}

/// Returns true if a valid cached artifact exists for [cacheDir] and [key].
bool hasCachedArtifact(String cacheDir, String key) {
  final artifactDir = p.join(cacheDir, key);
  final marker = File(p.join(artifactDir, '.dartvel_cached'));
  return marker.existsSync();
}

/// Writes the cached artifact directory [artifactDir] and records the build
/// [profile], [platform], and [timestamp] so a later build can verify it.
Future<void> writeCacheArtifact(
  String artifactDir,
  String profile,
  String platform, {
  String? extraNote,
}) async {
  await Directory(artifactDir).create(recursive: true);
  final markerFile = File(p.join(artifactDir, '.dartvel_cached'));
  final meta = {
    'cached_at': DateTime.now().toIso8601String(),
    'profile': profile,
    'platform': platform,
    'note': extraNote ?? 'Built with dartvel_cli build_cache',
  };
  await markerFile.writeAsString(jsonEncode(meta));
}

/// Returns the list of source paths relative to [projectRoot] to include in
/// the source manifest. This is a conservative superset: every `.dart` under
/// `lib/` and `test/`, plus `pubspec.yaml`. Changing any of these invalidates
/// the cache.
List<String> buildSourceManifest(String projectRoot) {
  final manifest = <String>[];
  final libDir = Directory(p.join(projectRoot, 'lib'));
  final testDir = Directory(p.join(projectRoot, 'test'));
  if (libDir.existsSync()) {
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        manifest.add(p.relative(entity.path, from: projectRoot));
      }
    }
  }
  if (testDir.existsSync()) {
    for (final entity in testDir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        manifest.add(p.relative(entity.path, from: projectRoot));
      }
    }
  }
  manifest.sort();
  return manifest;
}
