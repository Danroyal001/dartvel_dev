/// The versioned content API: `/api/v1/<Model>`, for other sites and apps.
///
/// Off unless the project turns it on (`dartvel.contentApi.enabled`) AND a
/// data model is opened, in `pubspec.yaml` or with the switch on the model's
/// settings in Studio. A model written in code and one designed in Studio
/// are served the same way, through the same record layer Studio and the
/// data API at `/_dartvel/data` write through, so every check a write goes
/// through there it goes through here.
///
/// Who may read is decided as the data API decides it -- a policy the
/// application registered for `<Model>.view`, else the model's own access --
/// with two additions: a caller with no key and no session reads only a
/// model marked public, and a key reads only the models it was issued for.
/// A read refused for any reason answers exactly as a model nobody opened
/// does, so the API does not tell a stranger which models exist. Sensitive
/// fields are never sent, never filtered on and never sorted by.
///
/// Keys are made and taken back on Studio's API screen. They are platform
/// API keys (`dvk_`), stored as a hash and shown once.
library;

import 'dart:convert';

import '../annotations/model_access.dart';
import '../auth/api_keys.dart';
import '../auth/api_scopes.dart';
import '../auth/platform_api.dart' show DVPlatformApi;
import '../auth/session_authentication.dart';
import '../config/content_api.dart';
import '../database/adapter.dart';
import '../database/records.dart';
import '../edge/rate_limiter.dart';
import '../http/client_address.dart' show DVClientAddress;
import '../http/wintercg.dart';
import '../middleware/middleware.dart' show dvWithRequestTenant;
import '../tenancy/tenants.dart';
import 'admin_server.dart' show dvAdminAuthorized;
import 'model_data_api.dart' show dvModelActionAllowed;
import 'studio_api.dart';

/// Where each model's content API switch is stored, beside Studio's own
/// tables.
const String dvContentApiModelsTable = 'dv_content_api_models';

const DVRecordShape _settingsShape = DVRecordShape(
  collection: dvContentApiModelsTable,
  key: 'model',
  fields: <String, DVFieldType>{
    'model': DVFieldType.text,
    'enabled': DVFieldType.text,
    'public': DVFieldType.text,
    'writes': DVFieldType.text,
  },
);

/// What the content API offers for one model, and where that was said.
class DVContentApiModelSetting {
  const DVContentApiModelSetting({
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

/// The scopes a content API key carries.
abstract final class DVContentApiScopes {
  /// Read every opened model.
  static const String read = 'content.read';

  /// Read and write every opened model.
  static const String write = 'content.write';

  static String readOf(String model) => '$read:$model';
  static String writeOf(String model) => '$write:$model';

  /// Whether [scopes] belong to the content API.
  static bool owns(Iterable<String> scopes) =>
      scopes.isNotEmpty && scopes.every((String s) => s.startsWith('content.'));

  /// The declaration a key is issued against: the two broad scopes and one
  /// pair per model.
  static DVApiScopes declared(Iterable<String> models) {
    String safe(String model) => model.replaceAll('.', '_');
    return DVApiScopes(<String, List<String>>{
      read: const <String>['Content.view'],
      write: const <String>['Content.view', 'Content.write'],
      for (final String model in models) ...<String, List<String>>{
        readOf(model): <String>['${safe(model)}.view'],
        writeOf(model): <String>['${safe(model)}.view', '${safe(model)}.write'],
      },
    });
  }
}

/// Answers the content API.
class DVContentApi {
  DVContentApi({
    required DVDatabaseAdapter? Function() database,
    this.models = const <DVStudioModelSpec>[],
    this.config = const DVContentApiConfig(enabled: true),
    Future<bool> Function(Request request)? team,
    DVRateLimiter? limiter,
  })  : _database = database,
        _team = team ?? dvAdminAuthorized,
        _limiter = limiter ?? DVRateLimiter.shared {
    installed = this;
  }

  /// The one this process serves, which Studio's API screen reads its
  /// configuration from. Null when the process serves none.
  static DVContentApi? installed;

  final DVDatabaseAdapter? Function() _database;

  /// The models compiled into this build.
  final List<DVStudioModelSpec> models;

  final DVContentApiConfig config;
  final Future<bool> Function(Request request) _team;
  final DVRateLimiter _limiter;

  static const Map<String, String> _headers = <String, String>{
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
  };

  /// The largest page a caller may ask for.
  static const int maxLimit = 100;
  static const int defaultLimit = 20;

  /// The answer to [request], or null for a request that is not the content
  /// API's -- including a model nobody opened, or one the caller may not
  /// read, which the application answers as any path it does not serve.
  Future<Response?> respond(Request request) async {
    if (!config.enabled) return null;
    final String base = config.path;
    final String path = request.url.path;
    if (path != base && !path.startsWith('$base/')) return null;
    final List<String> segments = path
        .substring(base.length)
        .split('/')
        .where((String s) => s.isNotEmpty)
        .map(Uri.decodeComponent)
        .toList(growable: false);
    if (segments.length > 2) return null;
    final DVDatabaseAdapter? database = _database();
    if (database == null) return null;
    return dvWithRequestTenant(request, () async {
      final _Caller? caller = await _caller(request, database);
      if (caller == null) {
        // The same words for an unknown, revoked or expired key, and for one
        // on another tenant: a caller cannot probe which keys exist.
        return _reply(401, 'key', 'This key does not open the content API.');
      }
      final Duration wait = await _wait(request, caller);
      if (wait > Duration.zero) {
        return Response(
          429,
          headers: Headers(<String, String>{
            ..._headers,
            'retry-after': '${(wait.inMilliseconds / 1000).ceil()}',
          }),
          body: Stream<List<int>>.value(utf8.encode(jsonEncode(
              <String, Object?>{'error': 'rate_limited', 'message': 'Too many requests. Try again shortly.'}))),
        );
      }
      final DVStudioApi api = DVStudioApi(models: models, database: database);
      final List<DVStudioModelSpec> all = await api.allModels();
      final Map<String, DVContentApiModelSetting> settings =
          await dvContentApiSettings(database, all, config);
      final String method = request.method.toUpperCase();
      if (segments.isEmpty || segments.first == 'openapi.json') {
        if (method != 'GET' && method != 'HEAD') return null;
        final List<DVStudioModelSpec> readable = <DVStudioModelSpec>[
          for (final DVStudioModelSpec spec in all)
            if (settings[spec.id]?.enabled == true &&
                await _may(request, caller, spec, settings[spec.id]!, 'view'))
              spec,
        ];
        if (segments.isEmpty) {
          return _json(200, <String, Object?>{
            'models': <String>[for (final DVStudioModelSpec s in readable) s.id],
            'openapi': '$base/openapi.json',
          });
        }
        return _json(
            200, dvContentApiOpenApi(readable, settings, base: base, origin: request.url));
      }
      final DVStudioModelSpec? spec =
          all.where((DVStudioModelSpec m) => m.id == segments.first).firstOrNull;
      if (spec == null) return null;
      final DVContentApiModelSetting? setting = settings[spec.id];
      if (setting == null || !setting.enabled) return null;
      // A model the caller may not read is not there, whatever was asked of
      // it: a refused write would otherwise say that it exists.
      if (!await _may(request, caller, spec, setting, 'view')) return null;
      final String action = switch (method) {
        'GET' || 'HEAD' => 'view',
        'POST' => 'create',
        'PUT' || 'PATCH' => 'update',
        'DELETE' => 'delete',
        _ => '',
      };
      if (action.isEmpty) return _reply(405, 'method', 'Not answered here.');
      if (action != 'view') {
        if (!setting.writes) {
          return _reply(403, 'read_only', '${spec.id} is open for reading only.');
        }
        if (!await _may(request, caller, spec, setting, action)) {
          return caller.signedIn || caller.key != null
              ? _reply(403, 'forbidden', 'You may not $action ${spec.id} records.')
              : _reply(401, 'sign_in', 'A key with write access is needed to $action ${spec.id} records.');
        }
        // A session's cookie would otherwise let another site write; a key
        // is a header no other site can set.
        if (caller.key == null &&
            (request.headers.get('x-dartvel-csrf-token') ?? '').trim().length < 16) {
          return _reply(403, 'csrf', 'A write has to carry the x-dartvel-csrf-token header.');
        }
        if ((action == 'create') != (segments.length == 1)) {
          return _reply(405, 'method', 'Not answered here.');
        }
        return api.respondRecords(request, spec, segments.sublist(1),
            method: method == 'PATCH' ? 'PUT' : method);
      }
      if (segments.length == 2) {
        return api.respondRecords(request, spec, segments.sublist(1), method: 'GET');
      }
      return _list(request, api, spec, base);
    });
  }

  Future<Response> _list(
    Request request,
    DVStudioApi api,
    DVStudioModelSpec spec,
    String base,
  ) async {
    final Map<String, String> query = request.url.queryParameters;
    final int? limit = int.tryParse(query['limit'] ?? '$defaultLimit');
    final int? offset = int.tryParse(query['offset'] ?? '0');
    if (limit == null || limit < 1 || limit > maxLimit) {
      return _reply(400, 'limit', 'limit is a whole number from 1 to $maxLimit.');
    }
    if (offset == null || offset < 0) {
      return _reply(400, 'offset', 'offset is a whole number from 0.');
    }
    final ({DVFilter? where, List<DVSort> sort, String? problem}) read =
        dvContentApiQuery(spec, request.url);
    if (read.problem != null) return _reply(400, 'query', read.problem!);
    final ({List<Map<String, Object?>> records, int total}) page =
        await api.recordPage(spec,
            where: read.where, orderBy: read.sort, limit: limit, offset: offset);
    String at(int from) => Uri(
          path: '$base/${Uri.encodeComponent(spec.id)}',
          queryParameters: <String, String>{
            ...query,
            'limit': '$limit',
            'offset': '$from',
          },
        ).toString();
    return _json(200, <String, Object?>{
      'data': page.records,
      'meta': <String, Object?>{'total': page.total, 'limit': limit, 'offset': offset},
      'links': <String, Object?>{
        if (offset + limit < page.total) 'next': at(offset + limit),
        if (offset > 0) 'prev': at(offset - limit < 0 ? 0 : offset - limit),
      },
    });
  }

  /// Who is asking: a key, a session, or nobody. Null when a key was shown
  /// and does not authenticate.
  Future<_Caller?> _caller(Request request, DVDatabaseAdapter database) async {
    final String? presented =
        DVPlatformApi.credentialOf(request.headers.get('authorization'));
    if (presented != null) {
      final DVApiKeys keys = await dvContentApiKeys(database, const <String>[]);
      final DVApiKeyCheck check = await keys.check(presented);
      final DVApiKey? key = check.key;
      if (check.principal == null || key == null || !DVContentApiScopes.owns(key.scopes)) {
        return null;
      }
      return _Caller(key: key);
    }
    final DVSessionAuthenticationResult session =
        await DVSessionAuthentication.ofRequest(request);
    return _Caller(signedIn: !session.refused && session.principal != null);
  }

  Future<Duration> _wait(Request request, _Caller caller) async {
    final DVApiKey? key = caller.key;
    final (String id, DVRateLimit limit) = key != null
        ? ('content-api:key:${key.id}', config.keyLimit)
        : ('content-api:visitor:${DVClientAddress.sourceOf(request)}', config.visitorLimit);
    final Duration wait = await _limiter.availableIn(id, limit);
    if (wait > Duration.zero) return wait;
    await _limiter.hit(id, limit);
    return Duration.zero;
  }

  /// Whether [caller] may [action] records of [spec].
  Future<bool> _may(
    Request request,
    _Caller caller,
    DVStudioModelSpec spec,
    DVContentApiModelSetting setting,
    String action,
  ) async {
    final DVApiKey? key = caller.key;
    if (key != null) {
      // The key is the grant a team member made: what it covers, it may.
      final Set<String> scopes = key.scopes.toSet();
      final bool reads = scopes.contains(DVContentApiScopes.read) ||
          scopes.contains(DVContentApiScopes.write) ||
          scopes.contains(DVContentApiScopes.readOf(spec.id)) ||
          scopes.contains(DVContentApiScopes.writeOf(spec.id));
      if (action == 'view') return reads;
      return scopes.contains(DVContentApiScopes.write) ||
          scopes.contains(DVContentApiScopes.writeOf(spec.id));
    }
    // No key and no session: only a public model, and only to read.
    if (!caller.signedIn && !await _team(request)) {
      if (action != 'view' || !setting.public) return false;
    }
    return dvModelActionAllowed(
      request,
      spec,
      action,
      team: _team,
      // A model written in code with no policy for this action: its records
      // are public when the owner marked the model public, as its pages are,
      // and the team's otherwise.
      undeclared: action == 'view' && setting.public ? DVAccess.anyone : DVAccess.team,
    );
  }

  Response _json(int status, Object? body) => Response(
        status,
        headers: Headers(_headers),
        body: Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      );

  Response _reply(int status, String code, String message) =>
      _json(status, <String, Object?>{'error': code, 'message': message});
}

class _Caller {
  const _Caller({this.key, this.signedIn = false});

  final DVApiKey? key;
  final bool signedIn;
}

/// The content API's keys, over [database]: the platform API's keys, issued
/// with content scopes.
Future<DVApiKeys> dvContentApiKeys(
  DVDatabaseAdapter database,
  Iterable<String> models,
) async {
  final DVApiKeys keys = DVApiKeys(
    database: database,
    scopes: DVContentApiScopes.declared(models),
  );
  final Set<String> done = _keyTables[database] ??= <String>{};
  if (done.add('keys')) await keys.ensureSchema();
  return keys;
}

final Expando<Set<String>> _keyTables = Expando<Set<String>>();

/// Every model's setting: a switch made in Studio, else what `pubspec.yaml`
/// says, else closed.
Future<Map<String, DVContentApiModelSetting>> dvContentApiSettings(
  DVDatabaseAdapter database,
  List<DVStudioModelSpec> models,
  DVContentApiConfig config,
) async {
  final DVRecordAdapter records = DVRecordAdapter.over(database);
  await records.ensure(_settingsShape);
  final Map<String, Map<String, Object?>> stored = <String, Map<String, Object?>>{
    for (final Map<String, Object?> row
        in await records.find(dvContentApiModelsTable))
      '${row['model']}': row,
  };
  bool flag(Object? value) => value == true || value == 1 || value == '1' || value == 'true';
  return <String, DVContentApiModelSetting>{
    for (final DVStudioModelSpec spec in models)
      spec.id: switch ((stored[spec.id], config.models[spec.id])) {
        (final Map<String, Object?> row, _) => DVContentApiModelSetting(
            model: spec.id,
            enabled: flag(row['enabled']),
            public: flag(row['public']),
            writes: flag(row['writes']),
            source: 'studio',
          ),
        (null, final DVContentApiModelConfig declared) => DVContentApiModelSetting(
            model: spec.id,
            enabled: true,
            public: declared.public,
            writes: declared.writes,
            source: 'pubspec',
          ),
        _ => DVContentApiModelSetting(model: spec.id),
      },
  };
}

/// Stores [setting], made with the switch on a model's settings in Studio.
Future<void> dvSaveContentApiSetting(
  DVDatabaseAdapter database,
  DVContentApiModelSetting setting,
) async {
  final DVRecordAdapter records = DVRecordAdapter.over(database);
  await records.ensure(_settingsShape);
  final Map<String, Object?> row = <String, Object?>{
    'model': setting.model,
    'enabled': setting.enabled ? '1' : '0',
    'public': setting.public ? '1' : '0',
    'writes': setting.writes ? '1' : '0',
  };
  final DVFilter mine = DVFilter.equals('model', setting.model);
  if (await records.count(dvContentApiModelsTable, where: mine) == 0) {
    await records.insert(dvContentApiModelsTable, row);
  } else {
    await records.update(dvContentApiModelsTable, row, where: mine);
  }
}

/// The filter and order a list request asks for, or the reason it cannot
/// be answered.
///
/// `filter[field]=value` matches a value exactly; `filter[field][op]=value`
/// takes `ne`, `contains`, `startsWith`, `in` (comma separated), and `lt`,
/// `lte`, `gt`, `gte` on text and dates. `sort=field,-other` orders, a minus
/// for descending. A sensitive field is neither: filtering by a hidden value
/// would tell the caller what it is, a letter at a time.
({DVFilter? where, List<DVSort> sort, String? problem}) dvContentApiQuery(
  DVStudioModelSpec spec,
  Uri url,
) {
  ({DVFilter? where, List<DVSort> sort, String? problem}) refuse(String why) =>
      (where: null, sort: const <DVSort>[], problem: why);
  DVStudioFieldSpec? fieldOf(String name) => spec.fields
      .where((DVStudioFieldSpec f) => f.name == name && !f.sensitive)
      .firstOrNull;
  String base(DVStudioFieldSpec field) => field.type.replaceAll('?', '').trim();
  bool ordered(DVStudioFieldSpec field) =>
      field.options != null || const <String>{'String', 'DateTime', 'bool'}.contains(base(field));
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
        'lt' || 'lte' || 'gt' || 'gte' when ordered(field) => DVFilter.compare(
            field.name,
            switch (op) {
              'lt' => DVCompare.less,
              'lte' => DVCompare.lessOrEqual,
              'gt' => DVCompare.greater,
              _ => DVCompare.greaterOrEqual,
            },
            value,
          ),
        _ => null,
      };
      if (filter == null) {
        return refuse(const <String>{'lt', 'lte', 'gt', 'gte'}.contains(op)
            ? '${field.name} is a number; comparing numbers is not offered yet, only exact matches.'
            : '$op is not a filter. Use eq, ne, contains, startsWith, in, lt, lte, gt or gte.');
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
    if (!ordered(field) && field.name != spec.key) {
      return refuse('${field.name} is a number; sorting by numbers is not offered yet.');
    }
    sort.add(DVSort(field.name, descending: descending));
  }
  if (sort.isEmpty) sort.add(DVSort(spec.key));
  return (
    where: filters.isEmpty ? null : DVFilter.all(filters),
    sort: sort,
    problem: null,
  );
}

/// The OpenAPI 3.1 document for [models], each opened in [settings].
Map<String, Object?> dvContentApiOpenApi(
  List<DVStudioModelSpec> models,
  Map<String, DVContentApiModelSetting> settings, {
  required String base,
  Uri? origin,
}) {
  Map<String, Object?> typeOf(DVStudioFieldSpec field) {
    final bool nullable = field.type.trim().endsWith('?');
    final String t = field.type.replaceAll('?', '').trim();
    final Map<String, Object?> schema = field.options != null
        ? <String, Object?>{'type': 'string', 'enum': field.options}
        : switch (t) {
            'int' => <String, Object?>{'type': 'integer'},
            'double' || 'num' => <String, Object?>{'type': 'number'},
            'bool' => <String, Object?>{'type': 'boolean'},
            'DateTime' => <String, Object?>{'type': 'string', 'format': 'date-time'},
            _ when t.startsWith('List') => <String, Object?>{'type': 'array'},
            _ when t.startsWith('Map') => <String, Object?>{'type': 'object'},
            _ => <String, Object?>{'type': 'string'},
          };
    if (nullable && field.options == null) {
      schema['type'] = <String>['${schema['type']}', 'null'];
    }
    return schema;
  }

  Map<String, Object?> ref(String name) =>
      <String, Object?>{r'$ref': '#/components/schemas/$name'};
  Map<String, Object?> jsonBody(Map<String, Object?> schema) => <String, Object?>{
        'content': <String, Object?>{
          'application/json': <String, Object?>{'schema': schema},
        },
      };
  const Map<String, Object?> notFound = <String, Object?>{'description': 'Not found'};

  final Map<String, Object?> paths = <String, Object?>{};
  final Map<String, Object?> schemas = <String, Object?>{};
  for (final DVStudioModelSpec spec in models) {
    final String name = spec.id;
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
        'key': <String, Object?>{'type': 'string'},
        'version': <String, Object?>{'type': 'integer'},
        'values': ref(name),
      },
    };
    paths['/$name'] = <String, Object?>{
      'get': <String, Object?>{
        'summary': 'List $name records',
        'operationId': 'list${name.replaceAll('.', '_')}',
        'parameters': <Object?>[
          <String, Object?>{'name': 'limit', 'in': 'query', 'schema': <String, Object?>{'type': 'integer', 'minimum': 1, 'maximum': DVContentApi.maxLimit, 'default': DVContentApi.defaultLimit}},
          <String, Object?>{'name': 'offset', 'in': 'query', 'schema': <String, Object?>{'type': 'integer', 'minimum': 0, 'default': 0}},
          <String, Object?>{'name': 'sort', 'in': 'query', 'description': 'Fields, comma separated; a minus for descending.', 'schema': <String, Object?>{'type': 'string'}},
          <String, Object?>{'name': 'filter', 'in': 'query', 'style': 'deepObject', 'explode': true, 'description': 'filter[field]=value, or filter[field][op]=value with ne, contains, startsWith, in, lt, lte, gt, gte.', 'schema': <String, Object?>{'type': 'object'}},
        ],
        'responses': <String, Object?>{
          '200': <String, Object?>{
            'description': 'A page of records',
            ...jsonBody(<String, Object?>{
              'type': 'object',
              'properties': <String, Object?>{
                'data': <String, Object?>{'type': 'array', 'items': record},
                'meta': <String, Object?>{
                  'type': 'object',
                  'properties': <String, Object?>{
                    'total': <String, Object?>{'type': 'integer'},
                    'limit': <String, Object?>{'type': 'integer'},
                    'offset': <String, Object?>{'type': 'integer'},
                  },
                },
                'links': <String, Object?>{'type': 'object'},
              },
            }),
          },
          '400': <String, Object?>{'description': 'The query cannot be answered'},
        },
      },
      if (writes)
        'post': <String, Object?>{
          'summary': 'Create a $name record',
          'operationId': 'create${name.replaceAll('.', '_')}',
          'requestBody': jsonBody(<String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{'values': ref(name)},
          }),
          'responses': <String, Object?>{
            '201': <String, Object?>{'description': 'Created', ...jsonBody(record)},
          },
        },
    };
    final Map<String, Object?> key = <String, Object?>{
      'name': 'key',
      'in': 'path',
      'required': true,
      'schema': <String, Object?>{'type': 'string'},
    };
    paths['/$name/{key}'] = <String, Object?>{
      'parameters': <Object?>[key],
      'get': <String, Object?>{
        'summary': 'One $name record',
        'operationId': 'get${name.replaceAll('.', '_')}',
        'responses': <String, Object?>{
          '200': <String, Object?>{'description': 'The record', ...jsonBody(record)},
          '404': notFound,
        },
      },
      if (writes) ...<String, Object?>{
        'patch': <String, Object?>{
          'summary': 'Change a $name record',
          'operationId': 'update${name.replaceAll('.', '_')}',
          'requestBody': jsonBody(<String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{
              'values': ref(name),
              'version': <String, Object?>{'type': 'integer'},
            },
          }),
          'responses': <String, Object?>{
            '200': <String, Object?>{'description': 'Changed', ...jsonBody(record)},
            '404': notFound,
            '409': <String, Object?>{'description': 'Changed since it was read'},
          },
        },
        'delete': <String, Object?>{
          'summary': 'Delete a $name record',
          'operationId': 'delete${name.replaceAll('.', '_')}',
          'parameters': <Object?>[
            <String, Object?>{'name': 'version', 'in': 'query', 'schema': <String, Object?>{'type': 'integer'}},
          ],
          'responses': <String, Object?>{
            '200': <String, Object?>{'description': 'Deleted'},
            '404': notFound,
          },
        },
      },
    };
  }
  return <String, Object?>{
    'openapi': '3.1.0',
    'info': <String, Object?>{
      'title': 'Content API',
      'version': base.split('/').last,
    },
    'servers': <Object?>[
      <String, Object?>{
        'url': origin == null || origin.host.isEmpty
            ? base
            : origin.replace(path: base, query: '').toString().replaceFirst(RegExp(r'\?$'), ''),
      },
    ],
    'security': <Object?>[
      <String, Object?>{'key': <Object?>[]},
      <String, Object?>{},
    ],
    'paths': paths,
    'components': <String, Object?>{
      'schemas': schemas,
      'securitySchemes': <String, Object?>{
        'key': <String, Object?>{
          'type': 'http',
          'scheme': 'bearer',
          'description': 'A key made on Studio\'s API screen (dvk_...).',
        },
      },
    },
  };
}

/// Studio's API screen: `/__studio/api/content-api`, for a caller the admin
/// server already let in.
///
/// GET is the project's switch, every model's setting and the content
/// API's keys (never a secret). PUT `models/<Model>` stores a model's
/// setting. POST `keys` makes a key and answers its secret, once. DELETE
/// `keys/<id>` takes one back.
Future<Response> dvContentApiStudio(
  DVStudioApi api,
  Request request,
  String method,
  List<String> path,
) async {
  final DVDatabaseAdapter? database = api.database;
  Response reply(int status, Object? body) => Response(
        status,
        headers: Headers(DVContentApi._headers),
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

  final DVContentApiConfig config = DVContentApi.installed?.config ?? DVContentApiConfig.off;
  final List<DVStudioModelSpec> all = await api.allModels();
  final List<String> ids = <String>[for (final DVStudioModelSpec m in all) m.id];
  final DVApiKeys keys = await dvContentApiKeys(database, ids);
  final String tenant = const DVTenants().currentTenant;

  if (path.isEmpty) {
    if (method != 'GET') return refuse(405, 'method', 'Not answered here.');
    final Map<String, DVContentApiModelSetting> settings =
        await dvContentApiSettings(database, all, config);
    return reply(200, <String, Object?>{
      'enabled': config.enabled,
      'path': config.path,
      'rateLimit': config.rateLimit,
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
          if (DVContentApiScopes.owns(key.scopes)) _keyJson(key),
      ],
    });
  }
  if (path.first == 'models' && path.length == 2) {
    if (method != 'PUT') return refuse(405, 'method', 'Not answered here.');
    if (!ids.contains(path[1])) {
      return refuse(404, 'not_found', 'No data model named ${path[1]}.');
    }
    final Map<String, Object?> given = await body();
    final DVContentApiModelSetting setting = DVContentApiModelSetting(
      model: path[1],
      enabled: given['enabled'] == true,
      public: given['enabled'] == true && given['public'] == true,
      writes: given['enabled'] == true && given['writes'] == true,
      source: 'studio',
    );
    await dvSaveContentApiSetting(database, setting);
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
    final DVIssuedApiKey issued = await keys.issue(
      scopes: chosen.isEmpty
          ? <String>[write ? DVContentApiScopes.write : DVContentApiScopes.read]
          : <String>[
              for (final String model in chosen)
                write ? DVContentApiScopes.writeOf(model) : DVContentApiScopes.readOf(model),
            ],
      name: name,
      tenant: tenant,
      actor: await dvStudioSessionUserId(request),
    );
    return reply(201, <String, Object?>{
      'key': _keyJson(issued.key),
      'secret': issued.secret,
    });
  }
  if (path.first == 'keys' && path.length == 2) {
    if (method != 'DELETE') return refuse(405, 'method', 'Not answered here.');
    final DVApiKey? key = await keys.find(path[1]);
    if (key == null || key.tenant != tenant || !DVContentApiScopes.owns(key.scopes)) {
      return refuse(404, 'not_found', 'No such key.');
    }
    await keys.revoke(path[1], actor: await dvStudioSessionUserId(request));
    return reply(200, <String, Object?>{'revoked': path[1]});
  }
  return refuse(404, 'not_found', 'No such Studio endpoint.');
}

Map<String, Object?> _keyJson(DVApiKey key) {
  final bool write = key.scopes.any((String s) => s.startsWith(DVContentApiScopes.write));
  final List<String> models = <String>[
    for (final String scope in key.scopes)
      if (scope.contains(':')) scope.substring(scope.indexOf(':') + 1),
  ];
  return <String, Object?>{
    'id': key.id,
    'name': key.name,
    'prefix': key.prefix,
    'access': write ? 'write' : 'read',
    'models': models,
    'createdAt': key.createdAt.toIso8601String(),
    if (key.revokedAt != null) 'revokedAt': key.revokedAt!.toIso8601String(),
  };
}
