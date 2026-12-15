import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVCacheConfig, DVSessionsConfig;
import 'package:dartvel_core/framework.dart' show DVCaptureConfig, DVSyncConfig;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../build/runtime_packages.dart' show dvReadRuntimeSection;
import '../utils/helpers.dart';
import '../generators/primary_constructors.dart';
import 'dartvel_section.dart' show dvWithSeoDefaults;

class DartvelConfig {
  final String packageName;
  final String pagesDir;
  final String modelsDir;
  final String backendDir;
  final String componentsDir;
  final String stylesDir;
  final String servicesDir;
  final String backendHost;
  final int backendPort;
  final String devBackendHost;
  final String prodBackendHost;
  final String apiBasePath;
  final List<String> envFiles;
  final DartvelSeoConfig seo;
  final DartvelTransitionConfig transitions;
  final bool normalizeTrailingSlash;
  final String notFoundRedirect;
  final List<String> plugins;
  final bool ota;
  final YamlMap raw;
  final DartvelDartConfigReference? dartConfigReference;

  /// `dartvel.cache`: where the generated server keeps `DV.Cache` entries.
  /// Null when the project names no store, which leaves them in memory.
  final DVCacheConfig? cache;

  /// `dartvel.sessions`: where the generated server keeps sessions. Null when
  /// the project names no driver, which leaves them in the database it has,
  /// or in memory.
  final DVSessionsConfig? sessions;

  /// `dartvel.sync`: how the generated server shares model changes and
  /// presence with its other instances. Null keeps them in this process.
  final DVSyncConfig? sync;
  final Map<String, Object?>? telegram;

  /// `dartvel.capture`: where captured data models are delivered, or null
  /// when the project declares none. Parsed here, so a declaration the
  /// server could not honour stops every command that reads the project
  /// (`DV-CDC-006`, `DV-CDC-007`) rather than generating it.
  final DVCaptureConfig? capture;

  const DartvelConfig({
    required this.packageName,
    required this.pagesDir,
    required this.modelsDir,
    required this.backendDir,
    required this.componentsDir,
    required this.stylesDir,
    required this.servicesDir,
    required this.backendHost,
    required this.backendPort,
    required this.devBackendHost,
    required this.prodBackendHost,
    required this.apiBasePath,
    required this.envFiles,
    required this.seo,
    required this.transitions,
    required this.normalizeTrailingSlash,
    required this.notFoundRedirect,
    required this.plugins,
    required this.ota,
    required this.raw,
    this.dartConfigReference,
    this.cache,
    this.sessions,
    this.sync,
    this.telegram,
    this.capture,
  });

  static Future<DartvelConfig> load(Directory root) async {
    final pubspec = File(p.join(root.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) {
      throw FileSystemException('pubspec.yaml not found', pubspec.path);
    }
    final yaml = loadYaml(await pubspec.readAsString());
    if (yaml is! YamlMap) {
      throw const FormatException('pubspec.yaml must contain a YAML map.');
    }
    final packageName = (yaml['name'] ?? 'app').toString();
    final dartvel = yaml['dartvel'];
    final DartvelDartConfigReference? dartConfigReference;
    final YamlMap raw;
    if (dartvel is String) {
      dartConfigReference = DartvelDartConfigReference.validate(
        root: root,
        relativePath: dartvel,
      );
      raw = YamlMap.wrap(<String, Object?>{});
    } else {
      dartConfigReference = null;
      // The same seo defaults every other reader sees (dvWithSeoDefaults):
      // without them the route generator left out the readable /sitemap page
      // on a site whose sitemap.xml was there (Dor Xtra, 1 Dec 2026).
      raw = YamlMap.wrap(dvWithSeoDefaults(dartvel is YamlMap ? dartvel : <Object?, Object?>{}));
    }

    final backendPort = asInt(raw['backendPort'], 3000);
    final seo = _map(raw['seo']) ?? _map(raw['webSeoDefaults']);
    final transitions = _map(raw['webTransitions']) ?? _map(raw['transitions']);
    return DartvelConfig(
      packageName: packageName,
      pagesDir: _string(raw['pagesDir'], 'lib/pages'),
      modelsDir: _string(raw['modelsDir'], 'lib/models'),
      backendDir: _string(raw['backendDir'], 'lib/backend'),
      componentsDir: _string(raw['componentsDir'], 'lib/components'),
      stylesDir: _string(raw['stylesDir'], 'lib/styles'),
      servicesDir: _string(raw['servicesDir'], 'lib/services'),
      backendHost: _string(raw['backendHost'], '0.0.0.0'),
      backendPort: backendPort,
      devBackendHost: _string(
        raw['devBackendHost'],
        'http://localhost:$backendPort',
      ),
      prodBackendHost: _string(raw['prodBackendHost'], ''),
      apiBasePath: _string(raw['apiBasePath'], '/api'),
      envFiles: _stringList(raw['envFiles'], const <String>[
        '.env',
        '.env.local',
      ]),
      seo: DartvelSeoConfig(
        siteName: _string(seo?['siteName'], ''),
        title: _string(seo?['defaultTitle'] ?? seo?['title'], ''),
        description: _string(
          seo?['defaultDescription'] ?? seo?['description'],
          '',
        ),
        image: _string(seo?['defaultImage'] ?? seo?['image'], ''),
        twitterHandle: _string(seo?['twitterHandle'], ''),
      ),
      transitions: DartvelTransitionConfig(
        defaultTransition: _string(transitions?['default'], 'fade'),
        durationMs: asInt(transitions?['durationMs'], 220),
        curve: _string(transitions?['curve'], 'easeInOut'),
      ),
      normalizeTrailingSlash: asBool(
        raw['routingNormalizeTrailingSlash'],
        true,
      ),
      notFoundRedirect: _string(raw['notFoundRedirect'], ''),
      plugins: _stringList(raw['plugins'], const <String>[]),
      ota: asBool(raw['ota'], false),
      raw: raw,
      dartConfigReference: dartConfigReference,
      // Through the reader the server opens the store with, so a block the
      // build accepts is one the server can honour. Throws
      // DVCacheConfigException, DV-CACHE-001 to 003, for one it cannot.
      cache: DVCacheConfig.read(raw['cache']),
      // The same, for DVSessionsConfigException, DV-SESSION-005 and 006.
      sessions: DVSessionsConfig.read(raw['sessions']),
      // And DVSyncConfigException, DV-SYNC-002 and 003.
      sync: DVSyncConfig.read(raw['sync']),
      capture: DVCaptureConfig.parse(raw['capture']),
      telegram: raw['telegram'] == null ? null : dvReadRuntimeSection('telegram', raw['telegram']),
    );
  }

  static String _string(Object? value, String fallback) =>
      value == null ? fallback : value.toString();

  static YamlMap? _map(Object? value) => value is YamlMap ? value : null;

  static List<String> _stringList(Object? value, List<String> fallback) {
    if (value is! YamlList) return List<String>.unmodifiable(fallback);
    return List<String>.unmodifiable(
      value.where((item) => item != null).map((item) => item.toString()),
    );
  }
}

class DartvelSeoConfig {
  final String siteName;
  final String title;
  final String description;
  final String image;
  final String twitterHandle;

  const DartvelSeoConfig({
    required this.siteName,
    required this.title,
    required this.description,
    required this.image,
    required this.twitterHandle,
  });
}

class DartvelTransitionConfig {
  final String defaultTransition;
  final int durationMs;
  final String curve;

  const DartvelTransitionConfig({
    required this.defaultTransition,
    required this.durationMs,
    required this.curve,
  });
}

class DartvelDartConfigReference {
  final String relativePath;
  final String className;

  const DartvelDartConfigReference({
    required this.relativePath,
    required this.className,
  });

  static DartvelDartConfigReference validate({
    required Directory root,
    required String relativePath,
  }) {
    final file = File(p.join(root.path, relativePath));
    if (!file.existsSync()) {
      throw FileSystemException(
        'Dartvel Dart config file not found',
        file.path,
      );
    }
    final content = dvDesugarPrimaryConstructors(file.readAsStringSync());
    final match = RegExp(
      r'class\s+([A-Z][A-Za-z0-9_]*)\s+extends\s+DartvelConfig\b',
    ).firstMatch(content);
    if (match == null) {
      throw FormatException(
        'Dartvel Dart config must expose a public class extending DartvelConfig: ${file.path}',
      );
    }
    return DartvelDartConfigReference(
      relativePath: relativePath,
      className: match.group(1)!,
    );
  }
}

/// Keys `dartvel:` used to take and no longer does, with what to say about each.
///
/// One list, read by the build and by `dartvel doctor`, so the two never word
/// the same deprecation differently.
const Map<String, String> dvDeprecatedConfigKeys = <String, String>{
  'webPrerender': 'prerendering is always on for web builds, and web-server '
      'renders on request. This key is ignored and will be removed.',
};

/// Keys under `dartvel.accessibility` that were renamed: the old key, then
/// what to say. The old key is still read until it is removed.
const Map<String, String> dvDeprecatedAccessibilityKeys = <String, String>{
  'controls': 'renamed `dartvel.accessibility.defaultControls` in 3.47.17 '
      '(same values: true, or a map such as {floatingButton: false}). The old '
      'key still works in this release and is removed in the next; rename it. '
      'A DartvelConfig class renames accessibilityControls to '
      'accessibilityDefaultControls.',
};

/// One warning line per deprecated key found in [dartvelSection].
List<String> dvDeprecatedConfigWarnings(Map<dynamic, dynamic> dartvelSection, String pubspecPath) {
  final Object? accessibility = dartvelSection['accessibility'];
  return <String>[
    for (final MapEntry<String, String> deprecated in dvDeprecatedConfigKeys.entries)
      if (dartvelSection.containsKey(deprecated.key))
        '[!] Deprecated config: `dartvel.${deprecated.key}` in $pubspecPath: ${deprecated.value}',
    if (accessibility is Map)
      for (final MapEntry<String, String> deprecated in dvDeprecatedAccessibilityKeys.entries)
        if (accessibility.containsKey(deprecated.key))
          '[!] Deprecated config: `dartvel.accessibility.${deprecated.key}` in $pubspecPath: ${deprecated.value}',
  ];
}
