/// Release metadata is read from the manifest, or the immutable release tag
/// for older manifests. Never use the old running CLI's floors for a new one.
library;

import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import '../update/self_update.dart';
import 'project_upgrade.dart';

typedef DVReleaseText = Future<String> Function(String url);

Future<String> dvFetchReleaseText(String url) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    if (response.statusCode != 200) {
      throw StateError('Could not read $url: HTTP ${response.statusCode}.');
    }
    return await response.transform(utf8.decoder).join();
  } finally {
    client.close();
  }
}

Future<Map<String, Object?>> dvFetchReleaseManifest() async {
  final decoded = jsonDecode(await dvFetchReleaseText(dvLatestManifestUrl));
  if (decoded is! Map<String, Object?>) {
    throw StateError('Release manifest must be an object.');
  }
  return decoded;
}

Future<DVProjectRelease> dvReadProjectRelease(
  Map<String, Object?> manifest, {
  DVReleaseText? fetch,
}) async {
  final version = manifest['version'];
  if (version is! String) {
    throw StateError('Release manifest is missing version.');
  }
  final metadata = manifest['project'];
  if (metadata is Map<String, Object?>) {
    final release = DVProjectRelease.fromJson(metadata);
    if (release.version != version) {
      throw StateError('Project metadata does not match the CLI release.');
    }
    return release;
  }
  // v is the release/tag convention used by release_manifest.dart.
  final read = fetch ?? dvFetchReleaseText;
  final base =
      'https://raw.githubusercontent.com/Danroyal001/dartvel_dev/v$version/packages';
  final specs = await Future.wait(
    ['dartvel_cli', 'dartvel_flutter', 'dartvel_generator'].map((name) async {
      final parsed = loadYaml(await read('$base/$name/pubspec.yaml'));
      if (parsed is! YamlMap) {
        throw StateError('Invalid release pubspec for $name.');
      }
      return parsed;
    }),
  );
  if (specs[0]['version'] != version) {
    throw StateError('Tagged CLI version differs from release.');
  }
  String floor(Object? constraint) {
    final match = RegExp(r'>=\s*(\d+\.\d+\.\d+)').firstMatch('$constraint');
    if (match == null) {
      throw StateError('Release does not declare an SDK minimum: $constraint');
    }
    return match.group(1)!;
  }

  final flutterEnvironment = specs[1]['environment'];
  final flutterConstraint = flutterEnvironment is YamlMap
      ? flutterEnvironment['flutter']
      : null;
  final String flutterFloor;
  if (flutterConstraint != null) {
    flutterFloor = floor(flutterConstraint);
  } else {
    final source = await read('$base/dartvel_cli/lib/src/build/sdk_floor.dart');
    final match = RegExp(r"const String dvFlutterFloor = '([^']+)';")
        .firstMatch(source);
    if (match == null) {
      throw StateError('Release does not declare its Flutter floor.');
    }
    flutterFloor = match.group(1)!;
  }
  return DVProjectRelease.fromJson({
    'version': version,
    'generator': specs[2]['version'],
    'dart': floor(specs[0]['environment']['sdk']),
    'flutter': flutterFloor,
  });
}
