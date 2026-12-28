/// `dartvel.contentApi`: the versioned content API, off unless a project
/// turns it on.
///
/// ```yaml
/// dartvel:
///   contentApi:
///     enabled: true
///     models:
///       Article: { public: true }   # anyone may read, no key needed
///       Product: { writes: true }   # a key with write access may change it
///       Note: true                  # readable with a key, nothing more
/// ```
///
/// The same object as a `DartvelConfig` getter, `contentApi`, so a project
/// that writes its configuration in Dart says it the same way.
library;

import '../edge/rate_limiter.dart' show DVRateLimit;

/// What the content API offers for one data model.
class DVContentApiModelConfig {
  const DVContentApiModelConfig({this.public = false, this.writes = false});

  /// Anybody may read its records without a key. Its own access rules still
  /// have to let anybody read.
  final bool public;

  /// A key with write access may create, change and delete its records.
  final bool writes;

  /// The YAML spelling: `true` when both are off.
  Object toPubspec() => !public && !writes
      ? true
      : <String, Object?>{if (public) 'public': true, if (writes) 'writes': true};

  @override
  bool operator ==(Object other) =>
      other is DVContentApiModelConfig &&
      other.public == public &&
      other.writes == writes;

  @override
  int get hashCode => Object.hash(public, writes);
}

/// `dartvel.contentApi`.
class DVContentApiConfig {
  const DVContentApiConfig({
    this.enabled = false,
    this.path = defaultPath,
    this.models = const <String, DVContentApiModelConfig>{},
    this.rateLimit = defaultRateLimit,
    this.publicRateLimit = defaultPublicRateLimit,
  });

  /// Off: no route answers, whatever else is set.
  static const DVContentApiConfig off = DVContentApiConfig();

  /// The key in the `dartvel:` object.
  static const String key = 'contentApi';

  static const String defaultPath = '/api/v1';
  static const String defaultRateLimit = '600/minute';
  static const String defaultPublicRateLimit = '60/minute';

  /// Whether the API answers at all.
  final bool enabled;

  /// Where it answers. `/api/v1` unless the project says otherwise.
  final String path;

  /// The data models opened from code, by name (`Article`, or
  /// `shop.Order` for a module's). Studio can open others and change these.
  final Map<String, DVContentApiModelConfig> models;

  /// How many requests one key may make, written like `600/minute`.
  final String rateLimit;

  /// How many requests one visitor without a key may make.
  final String publicRateLimit;

  DVRateLimit get keyLimit => DVRateLimit.parse(rateLimit);
  DVRateLimit get visitorLimit => DVRateLimit.parse(publicRateLimit);

  /// Reads the `contentApi` value of the `dartvel:` object. Null is [off].
  /// Throws [ArgumentError] naming the key that is wrong.
  factory DVContentApiConfig.fromPubspec(Object? value) {
    if (value == null) return off;
    if (value == true || value == false) {
      return DVContentApiConfig(enabled: value == true);
    }
    if (value is! Map) {
      throw ArgumentError.value(
        value,
        'dartvel.contentApi',
        'is true, false or a map with enabled and models',
      );
    }
    final Object? enabled = value['enabled'];
    if (enabled != null && enabled is! bool) {
      throw ArgumentError.value(enabled, 'dartvel.contentApi.enabled', 'is true or false');
    }
    final Object? path = value['path'];
    final String at = path == null ? defaultPath : '$path';
    if (!RegExp(r'^/[A-Za-z0-9_\-/.]*[A-Za-z0-9_\-]$').hasMatch(at)) {
      throw ArgumentError.value(
        path,
        'dartvel.contentApi.path',
        'is a path such as /api/v1',
      );
    }
    String limit(String name, String fallback) {
      final Object? given = value[name];
      if (given == null) return fallback;
      try {
        DVRateLimit.parse('$given');
      } on FormatException {
        throw ArgumentError.value(
          given,
          'dartvel.contentApi.$name',
          'is written like 600/minute',
        );
      }
      return '$given'.trim();
    }

    final Object? declared = value['models'];
    final Map<String, DVContentApiModelConfig> models =
        <String, DVContentApiModelConfig>{};
    if (declared is Map) {
      for (final MapEntry<Object?, Object?> entry in declared.entries) {
        final String name = '${entry.key}';
        final Object? model = entry.value;
        if (model == true || model == null) {
          models[name] = const DVContentApiModelConfig();
        } else if (model == false) {
          continue;
        } else if (model is Map) {
          for (final String flag in <String>['public', 'writes']) {
            if (model[flag] != null && model[flag] is! bool) {
              throw ArgumentError.value(
                model[flag],
                'dartvel.contentApi.models.$name.$flag',
                'is true or false',
              );
            }
          }
          models[name] = DVContentApiModelConfig(
            public: model['public'] == true,
            writes: model['writes'] == true,
          );
        } else {
          throw ArgumentError.value(
            model,
            'dartvel.contentApi.models.$name',
            'is true or a map with public and writes',
          );
        }
      }
    } else if (declared != null) {
      throw ArgumentError.value(
        declared,
        'dartvel.contentApi.models',
        'is a map of data model names',
      );
    }
    return DVContentApiConfig(
      enabled: enabled == true,
      path: at,
      models: models,
      rateLimit: limit('rateLimit', defaultRateLimit),
      publicRateLimit: limit('publicRateLimit', defaultPublicRateLimit),
    );
  }

  /// Whether this is [off] in every respect, so the section is left out.
  bool get isDefault =>
      !enabled &&
      path == defaultPath &&
      models.isEmpty &&
      rateLimit == defaultRateLimit &&
      publicRateLimit == defaultPublicRateLimit;

  /// The YAML spelling. Values at their defaults are left out.
  Map<String, Object?> toPubspec() => <String, Object?>{
        if (enabled) 'enabled': true,
        if (path != defaultPath) 'path': path,
        if (rateLimit != defaultRateLimit) 'rateLimit': rateLimit,
        if (publicRateLimit != defaultPublicRateLimit)
          'publicRateLimit': publicRateLimit,
        if (models.isNotEmpty)
          'models': <String, Object?>{
            for (final MapEntry<String, DVContentApiModelConfig> entry
                in models.entries)
              entry.key: entry.value.toPubspec(),
          },
      };

  @override
  bool operator ==(Object other) =>
      other is DVContentApiConfig &&
      other.enabled == enabled &&
      other.path == path &&
      other.rateLimit == rateLimit &&
      other.publicRateLimit == publicRateLimit &&
      other.models.length == models.length &&
      models.entries.every(
          (MapEntry<String, DVContentApiModelConfig> e) => other.models[e.key] == e.value);

  @override
  int get hashCode => Object.hash(enabled, path, rateLimit, publicRateLimit, models.length);
}
