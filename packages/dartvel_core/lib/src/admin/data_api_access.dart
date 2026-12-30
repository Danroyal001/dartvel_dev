/// What the model data API (`/_dartvel/data/<Model>`) needs to be reached
/// from outside the application: keys for other sites and apps, the switch
/// that opens a data model to them, the filter and sort a list takes, and
/// the OpenAPI document of what a caller may read.
///
/// None of it is a second API. [DVModelDataApi] answers every request, at
/// `/_dartvel/data` and at the stable alias (`/api/v1` by default) when the
/// project turns outside access on (`dartvel.dataApi.enabled`); this file is
/// the parts it and Studio's API screen share.
///
/// Keys are made and taken back on Studio's API screen. They are platform
/// API keys (`dvk_`), stored as a hash and shown once.
library;

import 'dart:convert';

import '../auth/api_keys.dart';
import '../auth/api_scopes.dart';
import '../auth/platform_api.dart' show DVPlatformApi;
import '../config/data_api.dart';
import '../database/adapter.dart';
import '../database/records.dart';
import '../http/wintercg.dart';
import '../openapi/openapi_document.dart';
import '../tenancy/tenants.dart';
import 'model_data_api.dart' show DVModelDataApi;
import 'studio_platforms.dart' show dvStudioSaveSetting, dvStudioSetting;
import 'studio_api.dart';

/// Where a model's outside-access switch is kept: Studio's keyed settings
/// (`dartvel_studio_settings`), one key per data model under this prefix.
const String dvDataApiSettingPrefix = 'dataApi.models.';

/// What the data API offers outside callers for one model, and where that was said.
class DVDataApiModelSetting {
  const DVDataApiModelSetting({
    required this.model,
    this.enabled = false,
    this.public = false,
    this.writes = false,
    this.source = 'default',
  });

  final String model;
  final bool enabled;
  final bool public;
  final bool writes;

  /// `studio`, `pubspec` or `default`.
  final String source;

  Map<String, Object?> toJson() => <String, Object?>{
        'model': model,
        'enabled': enabled,
        'public': public,
        'writes': writes,
        'source': source,
      };
}

/// The scopes a data API key carries.
abstract final class DVDataApiScopes {
  /// Read every opened model.
  static const String read = 'data.read';

  /// Read and write every opened model.
  static const String write = 'data.write';

  static String readOf(String model) => '$read:$model';
  static String writeOf(String model) => '$write:$model';

  /// Whether [scopes] belong to the data API.
  static bool owns(Iterable<String> scopes) =>
      scopes.isNotEmpty && scopes.every((String s) => s.startsWith('data.'));

  /// The declaration a key is issued against: the two broad scopes and one
  /// pair per model.
  static DVApiScopes declared(Iterable<String> models) {
    String safe(String model) => model.replaceAll('.', '_');
    return DVApiScopes(<String, List<String>>{
      read: const <String>['Data.view'],
      write: const <String>['Data.view', 'Data.write'],
      for (final String model in models) ...<String, List<String>>{
        readOf(model): <String>['${safe(model)}.view'],
        writeOf(model): <String>['${safe(model)}.view', '${safe(model)}.write'],
      },
    });
  }
}

/// The data API's keys, over [database]: the platform API's keys, issued
/// with data scopes.
Future<DVApiKeys> dvDataApiKeys(
  DVDatabaseAdapter database,
  Iterable<String> models,
) async {
  final DVApiKeys keys = DVApiKeys(
    database: database,
    scopes: DVDataApiScopes.declared(models),
  );
  final Set<String> done = _keyTables[database] ??= <String>{};
  if (done.add('keys')) await keys.ensureSchema();
  return keys;
}

final Expando<Set<String>> _keyTables = Expando<Set<String>>();

/// Every model's setting: a switch made in Studio, else what `pubspec.yaml`
/// says, else closed.
Future<Map<String, DVDataApiModelSetting>> dvDataApiSettings(
  DVDatabaseAdapter database,
  List<DVStudioModelSpec> models,
  DVDataApiConfig config,
) async {
  final Map<String, DVDataApiModelSetting> settings = <String, DVDataApiModelSetting>{};
  for (final DVStudioModelSpec spec in models) {
    final Object? saved = await dvStudioSetting(database, '$dvDataApiSettingPrefix${spec.id}');
    settings[spec.id] = switch ((saved, config.models[spec.id])) {
      (final Map<Object?, Object?> saved, _) => DVDataApiModelSetting(
          model: spec.id,
          enabled: saved['enabled'] == true,
          public: saved['public'] == true,
          writes: saved['writes'] == true,
          source: 'studio',
        ),
      (_, final DVDataApiModelConfig declared) => DVDataApiModelSetting(
          model: spec.id,
          enabled: true,
          public: declared.public,
          writes: declared.writes,
          source: 'pubspec',
        ),
      _ => DVDataApiModelSetting(model: spec.id),
    };
  }
  return settings;
}

/// Stores [setting], made with the switch on a model's settings in Studio.
Future<void> dvSaveDataApiSetting(
  DVDatabaseAdapter database,
  DVDataApiModelSetting setting,
) =>
    dvStudioSaveSetting(database, '$dvDataApiSettingPrefix${setting.model}', <String, Object?>{
      'enabled': setting.enabled,
      'public': setting.public,
      'writes': setting.writes,
    });

/// The filter and order a list request asks for, or the reason it cannot
/// be answered.
///
/// `filter[field]=value` matches a value exactly; `filter[field][op]=value`
/// takes `ne`, `contains`, `startsWith`, `in` (comma separated), and `lt`,
/// `lte`, `gt`, `gte`, which compare numbers as numbers and text and dates
/// as text. `sort=field,-other` orders, a minus for descending, a number
/// field by its value. A sensitive field is neither: filtering by a hidden value
/// would tell the caller what it is, a letter at a time.
({DVFilter? where, List<DVSort> sort, String? problem}) dvDataApiQuery(
  DVStudioModelSpec spec,
  Uri url,
) {
  ({DVFilter? where, List<DVSort> sort, String? problem}) refuse(String why) =>
      (where: null, sort: const <DVSort>[], problem: why);
  DVStudioFieldSpec? fieldOf(String name) => spec.fields
      .where((DVStudioFieldSpec f) => f.name == name && !f.sensitive)
      .firstOrNull;
  String base(DVStudioFieldSpec field) => field.type.replaceAll('?', '').trim();
  // Every field a person designs is kept as text, so a number field asks
  // the database to compare its values as numbers: as text, "10" < "9".
  bool numeric(DVStudioFieldSpec field) =>
      field.options == null && const <String>{'int', 'double', 'num'}.contains(base(field));
  Object? stored(DVStudioFieldSpec field, String value) => base(field) == 'bool'
      ? (value == 'true' || value == '1' ? '1' : '0')
      : value;

  final List<DVFilter> filters = <DVFilter>[];
  final RegExp shape = RegExp(r'^filter\[([^\]]+)\](?:\[([A-Za-z]+)\])?$');
  for (final MapEntry<String, List<String>> entry in url.queryParametersAll.entries) {
    if (!entry.key.startsWith('filter')) continue;
    final RegExpMatch? match = shape.firstMatch(entry.key);
    if (match == null) return refuse('${entry.key} is written filter[field] or filter[field][op].');
    final DVStudioFieldSpec? field = fieldOf(match.group(1)!);
    if (field == null) return refuse('${spec.id} has no field ${match.group(1)} to filter by.');
    final String op = match.group(2) ?? 'eq';
    for (final String value in entry.value) {
      final DVFilter? filter = switch (op) {
        'eq' => DVFilter.equals(field.name, stored(field, value)),
        'ne' => DVFilter.compare(field.name, DVCompare.notEqual, stored(field, value)),
        'contains' => DVFilter.text(field.name, DVTextMatch.contains, value),
        'startsWith' => DVFilter.text(field.name, DVTextMatch.startsWith, value),
        'in' => DVFilter.inList(field.name, <Object?>[
            for (final String v in value.split(',')) stored(field, v),
          ]),
        'lt' || 'lte' || 'gt' || 'gte' => DVFilter.compare(
            field.name,
            switch (op) {
              'lt' => DVCompare.less,
              'lte' => DVCompare.lessOrEqual,
              'gt' => DVCompare.greater,
              _ => DVCompare.greaterOrEqual,
            },
            numeric(field) ? num.tryParse(value) : value,
            numeric: numeric(field),
          ),
        _ => null,
      };
      if (filter == null) {
        return refuse('$op is not a filter. Use eq, ne, contains, startsWith, in, lt, lte, gt or gte.');
      }
      if (filter is DVFieldFilter && filter.numeric && filter.value == null) {
        return refuse('${field.name} is a number; $value is not one.');
      }
      filters.add(filter);
    }
  }
  final List<DVSort> sort = <DVSort>[];
  for (final String part in (url.queryParameters['sort'] ?? '').split(',')) {
    final String name = part.trim();
    if (name.isEmpty) continue;
    final bool descending = name.startsWith('-');
    final DVStudioFieldSpec? field = fieldOf(descending ? name.substring(1) : name);
    if (field == null) return refuse('${spec.id} has no field ${descending ? name.substring(1) : name} to sort by.');
    sort.add(DVSort(field.name, descending: descending, numeric: numeric(field)));
  }
  if (sort.isEmpty) sort.add(DVSort(spec.key));
  return (
    where: filters.isEmpty ? null : DVFilter.all(filters),
    sort: sort,
    problem: null,
  );
}

/// The OpenAPI 3.1 document for [models], each as [settings] opens it, at
/// [base]: built by the framework's one OpenAPI builder, as the backend
/// functions' document is.
Map<String, Object?> dvDataApiOpenApi(
  List<DVStudioModelSpec> models,
  Map<String, DVDataApiModelSetting> settings, {
  required String base,
  Uri? origin,
}) {
  Map<String, Object?> typeOf(DVStudioFieldSpec field) => field.options != null
      ? <String, Object?>{'type': 'string', 'enum': field.options}
      : dvOpenApiSchemaOf(field.type);
  Map<String, Object?> ref(String name) =>
      <String, Object?>{r'$ref': '#/components/schemas/$name'};
  Map<String, Object?> json(String description, Map<String, Object?> schema) =>
      <String, Object?>{
        'description': description,
        'content': <String, Object?>{
          'application/json': <String, Object?>{'schema': schema},
        },
      };
  const Map<String, Object?> notFound = <String, Object?>{'description': 'Not found'};
  const Map<String, Object?> integer = <String, Object?>{'type': 'integer'};

  final Map<String, Object?> schemas = <String, Object?>{};
  final List<DVOpenApiOperation> operations = <DVOpenApiOperation>[];
  for (final DVStudioModelSpec spec in models) {
    final String name = spec.id;
    final String id = name.replaceAll('.', '_');
    final bool writes = settings[name]?.writes == true;
    schemas[name] = <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        for (final DVStudioFieldSpec field in spec.fields)
          if (!field.sensitive) field.name: typeOf(field),
      },
    };
    final Map<String, Object?> record = <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'key': const <String, Object?>{'type': 'string'},
        'version': integer,
        'values': ref(name),
      },
    };
    final String collection = '/$name';
    final String one = '/$name/<key>';
    operations.add(DVOpenApiOperation(
      method: 'get',
      path: collection,
      name: 'list$id',
      summary: 'List $name records',
      parameters: <Map<String, Object?>>[
        <String, Object?>{'name': 'limit', 'in': 'query', 'schema': <String, Object?>{'type': 'integer', 'minimum': 1, 'maximum': DVModelDataApi.maxLimit, 'default': DVModelDataApi.defaultLimit}},
        <String, Object?>{'name': 'offset', 'in': 'query', 'schema': <String, Object?>{'type': 'integer', 'minimum': 0, 'default': 0}},
        <String, Object?>{'name': 'sort', 'in': 'query', 'description': 'Fields, comma separated; a minus for descending.', 'schema': <String, Object?>{'type': 'string'}},
        <String, Object?>{'name': 'filter', 'in': 'query', 'style': 'deepObject', 'explode': true, 'description': 'filter[field]=value, or filter[field][op]=value with ne, contains, startsWith, in, lt, lte, gt, gte.', 'schema': <String, Object?>{'type': 'object'}},
      ],
      responses: <String, Object?>{
        '200': json('A page of records', <String, Object?>{
          'type': 'object',
          'properties': <String, Object?>{
            'records': <String, Object?>{'type': 'array', 'items': record},
            'meta': <String, Object?>{
              'type': 'object',
              'properties': <String, Object?>{
                'total': integer,
                'limit': integer,
                'offset': integer,
              },
            },
            'links': <String, Object?>{'type': 'object'},
          },
        }),
        '400': <String, Object?>{'description': 'The query cannot be answered'},
      },
    ));
    operations.add(DVOpenApiOperation(
      method: 'get',
      path: one,
      name: 'get$id',
      summary: 'One $name record',
      responses: <String, Object?>{'200': json('The record', record), '404': notFound},
    ));
    if (writes) {
      operations
        ..add(DVOpenApiOperation(
          method: 'post',
          path: collection,
          name: 'create$id',
          summary: 'Create a $name record',
          jsonBody: <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{'values': ref(name)},
          },
          responses: <String, Object?>{'201': json('Created', record)},
        ))
        ..add(DVOpenApiOperation(
          method: 'patch',
          path: one,
          name: 'update$id',
          summary: 'Change a $name record',
          jsonBody: <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{'values': ref(name), 'version': integer},
          },
          responses: <String, Object?>{
            '200': json('Changed', record),
            '404': notFound,
            '409': <String, Object?>{'description': 'Changed since it was read'},
          },
        ))
        ..add(DVOpenApiOperation(
          method: 'delete',
          path: one,
          name: 'delete$id',
          summary: 'Delete a $name record',
          parameters: <Map<String, Object?>>[
            <String, Object?>{'name': 'version', 'in': 'query', 'schema': integer},
          ],
          responses: <String, Object?>{
            '200': <String, Object?>{'description': 'Deleted'},
            '404': notFound,
          },
        ));
    }
  }
  return dvOpenApiDocument(
    title: 'Data models',
    version: '1',
    serverUrl: origin == null || origin.host.isEmpty
        ? base
        : origin.replace(path: base, query: '').toString().replaceFirst(RegExp(r'\?$'), ''),
    operations: operations,
    schemas: schemas,
    securitySchemes: <String, Object?>{
      'key': <String, Object?>{
        'type': 'http',
        'scheme': 'bearer',
        'description': 'A key made on Studio\'s API screen (dvk_...).',
      },
    },
    // A key, or nothing: a public model is read without one.
    security: <Object?>[
      <String, Object?>{'key': <Object?>[]},
      <String, Object?>{},
    ],
  );
}

/// Studio's API screen: `/__studio/api/data-api`, for a caller the admin
/// server already let in.
///
/// GET is the project's switch, every model's setting and the data
/// API's keys (never a secret). PUT `models/<Model>` stores a model's
/// setting. POST `keys` makes a key and answers its secret, once. DELETE
/// `keys/<id>` takes one back.
Future<Response> dvDataApiStudio(
  DVStudioApi api,
  Request request,
  String method,
  List<String> path,
) async {
  final DVDatabaseAdapter? database = api.database;
  Response reply(int status, Object? body) => Response(
        status,
        headers: Headers(_dvDataApiHeaders),
        body: Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      );
  Response refuse(int status, String code, String message) =>
      reply(status, <String, Object?>{'error': code, 'message': message});
  if (database == null) {
    return refuse(503, 'no_database', 'This process has no database, so there is nothing to show.');
  }
  Future<Map<String, Object?>> body() async {
    try {
      final Object? decoded = jsonDecode(await request.body.text());
      return decoded is Map ? decoded.cast<String, Object?>() : const <String, Object?>{};
    } on FormatException {
      return const <String, Object?>{};
    }
  }

  final DVDataApiConfig config = DVModelDataApi.installed?.config ?? DVDataApiConfig.off;
  final List<DVStudioModelSpec> all = await api.allModels();
  final List<String> ids = <String>[for (final DVStudioModelSpec m in all) m.id];
  final DVApiKeys keys = await dvDataApiKeys(database, ids);
  final String tenant = const DVTenants().currentTenant;
  final Map<String, DVApiRatePlan> ratePlans =
      DVPlatformApi.installed?.config.ratePlans ?? const <String, DVApiRatePlan>{};

  if (path.isEmpty) {
    if (method != 'GET') return refuse(405, 'method', 'Not answered here.');
    final Map<String, DVDataApiModelSetting> settings =
        await dvDataApiSettings(database, all, config);
    return reply(200, <String, Object?>{
      'enabled': config.enabled,
      'path': config.path,
      // The plans a key may be made on: dartvel.platformApi.ratePlans.
      'ratePlans': <String>[...ratePlans.keys]..sort(),
      'publicRateLimit': config.publicRateLimit,
      'models': <Object?>[
        for (final DVStudioModelSpec spec in all)
          <String, Object?>{
            ...settings[spec.id]!.toJson(),
            'origin': spec.origin.name,
          },
      ],
      'keys': <Object?>[
        for (final DVApiKey key in (await keys.forTenant(tenant)).reversed)
          if (DVDataApiScopes.owns(key.scopes)) _keyJson(key),
      ],
    });
  }
  if (path.first == 'models' && path.length == 2) {
    if (method != 'PUT') return refuse(405, 'method', 'Not answered here.');
    if (!ids.contains(path[1])) {
      return refuse(404, 'not_found', 'No data model named ${path[1]}.');
    }
    final Map<String, Object?> given = await body();
    final DVDataApiModelSetting setting = DVDataApiModelSetting(
      model: path[1],
      enabled: given['enabled'] == true,
      public: given['enabled'] == true && given['public'] == true,
      writes: given['enabled'] == true && given['writes'] == true,
      source: 'studio',
    );
    await dvSaveDataApiSetting(database, setting);
    return reply(200, setting.toJson());
  }
  if (path.first == 'keys' && path.length == 1) {
    if (method != 'POST') return refuse(405, 'method', 'Not answered here.');
    final Map<String, Object?> given = await body();
    final String name = '${given['name'] ?? ''}'.trim();
    if (name.isEmpty) return refuse(400, 'name', 'Give the key a name, such as the site that will use it.');
    final bool write = given['access'] == 'write';
    final List<String> chosen = <String>[
      for (final Object? model in (given['models'] as List?) ?? const <Object?>[]) '$model',
    ];
    for (final String model in chosen) {
      if (!ids.contains(model)) return refuse(400, 'models', 'No data model named $model.');
    }
    final String? plan = given['ratePlan'] == null ? null : '${given['ratePlan']}';
    if (plan != null && !ratePlans.containsKey(plan)) {
      return refuse(400, 'rate_plan', 'No rate plan named $plan is declared under dartvel.platformApi.ratePlans.');
    }
    // A key for a campaign or a contractor can be made to stop by itself.
    final Object? days = given['expiresInDays'];
    if (days != null && (days is! int || days < 1 || days > 3650)) {
      return refuse(400, 'expires', 'A key expires after 1 to 3650 days, or never.');
    }
    // With plans declared, every key is on one: the first, unless chosen.
    final String? onPlan = plan ?? ((ratePlans.keys.toList()..sort()).firstOrNull);
    final DVIssuedApiKey issued = await keys.issue(
      ratePlan: onPlan,
      scopes: chosen.isEmpty
          ? <String>[write ? DVDataApiScopes.write : DVDataApiScopes.read]
          : <String>[
              for (final String model in chosen)
                write ? DVDataApiScopes.writeOf(model) : DVDataApiScopes.readOf(model),
            ],
      name: name,
      tenant: tenant,
      actor: await dvStudioSessionUserId(request),
      expiresIn: days is int ? Duration(days: days) : null,
    );
    return reply(201, <String, Object?>{
      'key': _keyJson(issued.key),
      'secret': issued.secret,
    });
  }
  if (path.first == 'keys' && path.length == 2) {
    if (method != 'DELETE') return refuse(405, 'method', 'Not answered here.');
    final DVApiKey? key = await keys.find(path[1]);
    if (key == null || key.tenant != tenant || !DVDataApiScopes.owns(key.scopes)) {
      return refuse(404, 'not_found', 'No such key.');
    }
    await keys.revoke(path[1], actor: await dvStudioSessionUserId(request));
    return reply(200, <String, Object?>{'revoked': path[1]});
  }
  return refuse(404, 'not_found', 'No such Studio endpoint.');
}

Map<String, Object?> _keyJson(DVApiKey key) {
  final bool write = key.scopes.any((String s) => s.startsWith(DVDataApiScopes.write));
  final List<String> models = <String>[
    for (final String scope in key.scopes)
      if (scope.contains(':')) scope.substring(scope.indexOf(':') + 1),
  ];
  return <String, Object?>{
    'id': key.id,
    'name': key.name,
    'prefix': key.prefix,
    'access': write ? 'write' : 'read',
    'ratePlan': key.ratePlan,
    'models': models,
    'createdAt': key.createdAt.toIso8601String(),
    if (key.revokedAt != null) 'revokedAt': key.revokedAt!.toIso8601String(),
    if (key.expiresAt != null) 'expiresAt': key.expiresAt!.toUtc().toIso8601String(),
    if (key.expiresAt != null) 'expired': !key.expiresAt!.isAfter(DateTime.now()),
  };
}

const Map<String, String> _dvDataApiHeaders = <String, String>{
  'content-type': 'application/json; charset=utf-8',
  'cache-control': 'no-store',
};
