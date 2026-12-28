/// `dartvel.dataApi`: the model data API (`/_dartvel/data/<Model>`) opened
/// to other sites and apps. Off unless a project turns it on.
///
/// ```yaml
/// dartvel:
///   dataApi:
///     enabled: true
///     models:
///       Article: { public: true }   # anyone may read, no key needed
///       Product: { writes: true }   # a key with write access may change it
///       Note: true                  # readable with a key, nothing more
/// ```
///
/// The same object as a `DartvelConfig` getter, `dataApi`, so a project
/// that writes its configuration in Dart says it the same way.
library;

import '../edge/rate_limiter.dart' show DVRateLimit;

/// What the data API offers other sites and apps for one data model.
class DVDataApiModelConfig {
  const DVDataApiModelConfig({this.public = false, this.writes = false});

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
      other is DVDataApiModelConfig &&
      other.public == public &&
      other.writes == writes;

  @override
  int get hashCode => Object.hash(public, writes);
}

/// `dartvel.dataApi`.
class DVDataApiConfig {
  const DVDataApiConfig({
    this.enabled = false,
    this.path = defaultPath,
    this.models = const <String, DVDataApiModelConfig>{},
    this.publicRateLimit = defaultPublicRateLimit,
  });

  /// Off: no key is read, no model written in code is served and the alias
  /// does not answer, whatever else is set. `/_dartvel/data` still serves
  /// the models designed in Studio to the application, as it always has.
  static const DVDataApiConfig off = DVDataApiConfig();

  /// The key in the `dartvel:` object.
  static const String key = 'dataApi';

  static const String defaultPath = '/api/v1';
  static const String defaultPublicRateLimit = '60/minute';

  /// Whether the API answers at all.
  final bool enabled;

  /// Where it answers. `/api/v1` unless the project says otherwise.
  final String path;

  /// The data models opened from code, by name (`Article`, or
  /// `shop.Order` for a module's). Studio can open others and change these.
  final Map<String, DVDataApiModelConfig> models;

  /// How many requests one visitor with neither key nor session may make,
  /// written like `60/minute`. A key's allowance is its rate plan, one of
  /// `dartvel.platformApi.ratePlans`, as every platform API key's is.
  final String publicRateLimit;

  DVRateLimit get visitorLimit => DVRateLimit.parse(publicRateLimit);

  /// Reads the `dataApi` value of the `dartvel:` object. Null is [off].
  /// Throws [ArgumentError] naming the key that is wrong.
  factory DVDataApiConfig.fromPubspec(Object? value) {
    if (value == null) return off;
    if (value == true || value == false) {
      return DVDataApiConfig(enabled: value == true);
    }
    if (value is! Map) {
      throw ArgumentError.value(
        value,
        'dartvel.dataApi',
        'is true, false or a map with enabled and models',
      );
    }
    final Object? enabled = value['enabled'];
    if (enabled != null && enabled is! bool) {
      throw ArgumentError.value(enabled, 'dartvel.dataApi.enabled', 'is true or false');
    }
    final Object? path = value['path'];
    final String at = path == null ? defaultPath : '$path';
    if (!RegExp(r'^/[A-Za-z0-9_\-/.]*[A-Za-z0-9_\-]$').hasMatch(at)) {
      throw ArgumentError.value(
        path,
        'dartvel.dataApi.path',
        'is a path such as /api/v1',
      );
    }
    if (value.containsKey('rateLimit')) {
      throw ArgumentError.value(
        value['rateLimit'],
        'dartvel.dataApi.rateLimit',
        'is not a setting: a key is limited by its rate plan, declared under '
            'dartvel.platformApi.ratePlans and chosen when the key is made',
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
          'dartvel.dataApi.$name',
          'is written like 600/minute',
        );
      }
      return '$given'.trim();
    }

    final Object? declared = value['models'];
    final Map<String, DVDataApiModelConfig> models =
        <String, DVDataApiModelConfig>{};
    if (declared is Map) {
      for (final MapEntry<Object?, Object?> entry in declared.entries) {
        final String name = '${entry.key}';
        final Object? model = entry.value;
        if (model == true || model == null) {
          models[name] = const DVDataApiModelConfig();
        } else if (model == false) {
          continue;
        } else if (model is Map) {
          for (final String flag in <String>['public', 'writes']) {
            if (model[flag] != null && model[flag] is! bool) {
              throw ArgumentError.value(
                model[flag],
                'dartvel.dataApi.models.$name.$flag',
                'is true or false',
              );
            }
          }
          models[name] = DVDataApiModelConfig(
            public: model['public'] == true,
            writes: model['writes'] == true,
          );
        } else {
          throw ArgumentError.value(
            model,
            'dartvel.dataApi.models.$name',
            'is true or a map with public and writes',
          );
        }
      }
    } else if (declared != null) {
      throw ArgumentError.value(
        declared,
        'dartvel.dataApi.models',
        'is a map of data model names',
      );
    }
    return DVDataApiConfig(
      enabled: enabled == true,
      path: at,
      models: models,
      publicRateLimit: limit('publicRateLimit', defaultPublicRateLimit),
    );
  }

  /// Whether this is [off] in every respect, so the section is left out.
  bool get isDefault =>
      !enabled &&
      path == defaultPath &&
      models.isEmpty &&
      publicRateLimit == defaultPublicRateLimit;

  /// The YAML spelling. Values at their defaults are left out.
  Map<String, Object?> toPubspec() => <String, Object?>{
        if (enabled) 'enabled': true,
        if (path != defaultPath) 'path': path,
        if (publicRateLimit != defaultPublicRateLimit)
          'publicRateLimit': publicRateLimit,
        if (models.isNotEmpty)
          'models': <String, Object?>{
            for (final MapEntry<String, DVDataApiModelConfig> entry
                in models.entries)
              entry.key: entry.value.toPubspec(),
          },
      };

  @override
  bool operator ==(Object other) =>
      other is DVDataApiConfig &&
      other.enabled == enabled &&
      other.path == path &&
      other.publicRateLimit == publicRateLimit &&
      other.models.length == models.length &&
      models.entries.every(
          (MapEntry<String, DVDataApiModelConfig> e) => other.models[e.key] == e.value);

  @override
  int get hashCode => Object.hash(enabled, path, publicRateLimit, models.length);
}
