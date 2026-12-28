/// An asset-only edit without a recompile.
///
/// Flutter's web build copies each declared asset byte for byte to
/// `build/web/assets/<asset path>`, and nothing else it writes depends on an
/// asset's contents: the asset manifest lists names, not bytes. So when the
/// only inputs of the web build that changed are the contents of declared
/// assets, the last build's output with those files written over is what a
/// full build would write, and it takes a second instead of minutes.
///
/// Everything that would make that untrue refuses: a font (Flutter subsets
/// icon fonts by the code that uses them), an asset added or removed (the
/// manifest changes), asset transformers, a pubspec change, any Dart, and a
/// copy in the output that is not the old file byte for byte (so a build
/// that did transform it is never patched).
library;

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Writes each changed asset of [changed] (input labels, project-relative)
/// over its copy in [output] and returns true, or returns false and touches
/// nothing when the change is not assets only. [previous] holds the last
/// build's content hash of each input by label.
bool dvPatchChangedAssets({
  required String projectRoot,
  required Directory output,
  required List<String> changed,
  required Map<String, String> previous,
}) {
  if (changed.isEmpty) return false;
  final ({List<String> assets, Set<String> fonts})? declared = _declared(projectRoot);
  if (declared == null) return false;
  final List<({File source, File copy})> patches = <({File source, File copy})>[];
  for (final String label in changed) {
    final String? relative = _assetPath(label, declared);
    if (relative == null) return false;
    final File source = File(p.join(projectRoot, relative));
    final File copy = File(p.join(output.path, 'assets', relative));
    final String? old = previous[label];
    if (!source.existsSync() || !copy.existsSync() || old == null) return false;
    if (sha256.convert(copy.readAsBytesSync()).toString() != old) return false;
    patches.add((source: source, copy: copy));
  }
  for (final ({File source, File copy}) patch in patches) {
    patch.copy.writeAsBytesSync(patch.source.readAsBytesSync());
  }
  return true;
}

/// The declared asset paths and font files, or null when the pubspec has
/// something this cannot account for (transformers, flavors, unreadable).
({List<String> assets, Set<String> fonts})? _declared(String projectRoot) {
  final File pubspec = File(p.join(projectRoot, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  final Object? doc;
  try {
    doc = loadYaml(pubspec.readAsStringSync());
  } on Object {
    return null;
  }
  final Object? flutter = doc is Map ? doc['flutter'] : null;
  if (flutter is! Map) return null;
  final List<String> assets = <String>[];
  final Object? listed = flutter['assets'];
  if (listed is List) {
    for (final Object? asset in listed) {
      if (asset is String) {
        assets.add(asset);
      } else if (asset is Map) {
        if (asset.containsKey('transformers') || asset.containsKey('flavors') || asset.containsKey('platforms')) {
          return null;
        }
        final Object? path = asset['path'];
        if (path is String) assets.add(path);
      }
    }
  }
  final Set<String> fonts = <String>{};
  final Object? families = flutter['fonts'];
  if (families is List) {
    for (final Object? family in families) {
      final Object? files = family is Map ? family['fonts'] : null;
      if (files is! List) continue;
      for (final Object? font in files) {
        final Object? path = font is Map ? font['asset'] : null;
        if (path is String) fonts.add(p.normalize(path).replaceAll(r'\', '/'));
      }
    }
  }
  return (assets: assets, fonts: fonts);
}

/// Whether every label of [changed] is the contents of a declared, non-font
/// asset of the project at [projectRoot] (nothing added or removed), the
/// precondition [dvPatchChangedAssets] checks first.
bool dvChangedAssetsOnly({required String projectRoot, required List<String> changed}) {
  if (changed.isEmpty) return false;
  final ({List<String> assets, Set<String> fonts})? declared = _declared(projectRoot);
  if (declared == null) return false;
  for (final String label in changed) {
    if (_assetPath(label, declared) == null) return false;
  }
  return true;
}

/// [label] as a declared asset's project-relative path, or null when it is
/// not one (added, removed, a font, outside every declared path).
String? _assetPath(String label, ({List<String> assets, Set<String> fonts}) declared) {
  if (label.endsWith(' (added)') || label.endsWith(' (removed)')) return null;
  final String relative = p.normalize(label).replaceAll(r'\', '/');
  if (relative.startsWith('../') || p.isAbsolute(relative)) return null;
  if (declared.fonts.contains(relative)) return null;
  final bool isAsset = declared.assets.any((String asset) =>
      asset.endsWith('/') ? relative.startsWith(asset) : relative == p.normalize(asset).replaceAll(r'\', '/'));
  return isAsset ? relative : null;
}
