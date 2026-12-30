/// The model data API: every data model's records over HTTP.
///
/// `/_dartvel/data/<Model>` lists a model's records and takes a new one,
/// `/_dartvel/data/<Model>/<key>` is one record, and
/// `/_dartvel/data/<Model>/schema` its fields and rules, as a headless
/// content system serves them. A model designed in Studio is always here,
/// because a running server has no generator to give it a typed class. A
/// model written in code is here too once the project opens it to other
/// sites and apps.
///
/// Outside access is off until the project turns it on
/// (`dartvel.dataApi.enabled`). Then a data model opened in `pubspec.yaml`,
/// or with the switch on its settings in Studio, is also read with a key
/// made on Studio's API screen, and the same handler answers at a stable
/// alias, `/api/v1` by default. It is one API at two addresses, not two.
///
/// A list takes `limit` and `offset` (with `meta.total` and `links`), or
/// `cursor` (`meta.nextCursor`, which stays put when records are added
/// before it), `filter[field]=value` and `sort=field,-other`; without any of them at
/// `/_dartvel/data` it answers every record, as it always has. `openapi.json`
/// at either address describes what the caller may read.
///
/// Every write goes through the same checks Studio's own does -- the field
/// types, the rules, uniqueness, relations, the version it was read at --
/// because it is the same code. Who may do what is the model's access: the
/// rules its definition carries, unless the application registered a policy
/// for `<Model>.<action>` in code, which is then asked instead. A key does
/// what it was issued for, on an opened model, and writes only to a model
/// opened for writes. A read refused for any reason answers as a model that
/// is not there, so the API does not tell a stranger which models exist.
/// Sensitive fields are never sent, filtered on or sorted by.
library;

import 'dart:convert';

import '../annotations/model_access.dart';
import '../auth/api_keys.dart';
import '../auth/api_scopes.dart' show DVApiPrincipal;
import '../auth/model_authorization.dart';
import '../auth/platform_api.dart' show DVPlatformApi;
import '../auth/session_authentication.dart';
import '../config/data_api.dart';
import '../database/adapter.dart';
import '../database/records.dart' show DVCompare, DVFilter, DVSort;
import '../edge/rate_limiter.dart';
import '../http/client_address.dart' show DVClientAddress;
import '../http/wintercg.dart';
import '../middleware/middleware.dart'
    show Middleware, MiddlewareContext, dvWithRequestTenant;
import 'admin_server.dart' show dvAdminAuthorized;
import 'data_api_access.dart';
import 'studio_api.dart';

/// Where the data API answers.
const String dvModelDataPath = '/_dartvel/data';

/// Answers [dvModelDataPath], and [DVDataApiConfig.path] when outside
/// access is on.
class DVModelDataApi {
  DVModelDataApi({
    required DVDatabaseAdapter? Function() database,
    Future<bool> Function(Request request)? team,
    this.models = const <DVStudioModelSpec>[],
    this.config = DVDataApiConfig.off,
    DVRateLimiter? limiter,
  })  : _database = database,
        _team = team ?? dvAdminAuthorized,
        _limiter = limiter ?? DVRateLimiter.shared {
    installed = this;
  }

  /// The one this process serves, which Studio's API screen reads the
  /// project's outside-access configuration from.
  static DVModelDataApi? installed;

  final DVDatabaseAdapter? Function() _database;

  /// Whether the caller may open Studio: the `team` rule.
  final Future<bool> Function(Request request) _team;

  /// The data models compiled into this build. Served only once opened.
  final List<DVStudioModelSpec> models;

  /// Outside access: off unless the project turns it on.
  final DVDataApiConfig config;

  final DVRateLimiter _limiter;

  /// The largest page a caller may ask for, and the one it gets unasked.
  static const int maxLimit = 100;
  static const int defaultLimit = 20;

  static const Map<String, String> _headers = <String, String>{
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
  };

  /// Whether [path] is this API's, at either address.
  bool owns(String path) => _baseOf(path) != null;

  String? _baseOf(String path) {
    bool under(String base) => path == base || path.startsWith('$base/');
    if (under(dvModelDataPath)) return dvModelDataPath;
    if (config.enabled && under(config.path)) return config.path;
    return null;
  }

  /// The answer to [request], or null for a request that is not the data
  /// API's -- including one for a model that is not served, or that the
  /// caller may not read, which the application answers as any path it does
  /// not serve.
  Future<Response?> respond(Request request) async {
    final String path = request.url.path;
    final String? base = _baseOf(path);
    if (base == null) return null;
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
        return _reply(401, 'key', 'This key does not open the data API.');
      }
      final int? wait = await _wait(request, caller, database);
      if (wait == -1) {
        // A plan the key names and the declaration does not: refused rather
        // than let through unmetered, as the platform API refuses it.
        return _reply(403, 'rate_plan', 'This key\'s rate plan is not declared.');
      }
      if (wait != null) {
        return Response(
          429,
          headers: Headers(<String, String>{
            ..._headers,
            'retry-after': '$wait',
          }),
          body: Stream<List<int>>.value(utf8.encode(jsonEncode(<String, Object?>{
            'error': 'rate_limited',
            'message': 'Too many requests. Try again shortly.',
          }))),
        );
      }
      final DVStudioApi api = DVStudioApi(models: models, database: database);
      // A model written in code is served only once outside access is on
      // and it is opened; a model designed in Studio always is.
      final List<DVStudioModelSpec> all =
          config.enabled ? await api.allModels() : await api.storedModels();
      final Map<String, DVDataApiModelSetting> settings = config.enabled
          ? await dvDataApiSettings(database, all, config)
          : const <String, DVDataApiModelSetting>{};
      DVDataApiModelSetting settingOf(DVStudioModelSpec spec) =>
          settings[spec.id] ?? DVDataApiModelSetting(model: spec.id);
      bool served(DVStudioModelSpec spec) =>
          spec.origin == DVStudioModelOrigin.studio || settingOf(spec).enabled;
      final String method = request.method.toUpperCase();

      if (segments.isEmpty || segments.first == 'openapi.json') {
        if (method != 'GET' && method != 'HEAD') return null;
        final List<DVStudioModelSpec> readable = <DVStudioModelSpec>[
          for (final DVStudioModelSpec spec in all)
            if (served(spec) &&
                await _may(request, caller, spec, settingOf(spec), 'view'))
              spec,
        ];
        if (segments.isEmpty) {
          return _json(200, <String, Object?>{
            'models': <String>[for (final DVStudioModelSpec s in readable) s.id],
            'openapi': '$base/openapi.json',
          });
        }
        // What the caller may write is what the document says it may.
        final Map<String, DVDataApiModelSetting> described =
            <String, DVDataApiModelSetting>{
          for (final DVStudioModelSpec spec in readable)
            spec.id: DVDataApiModelSetting(
              model: spec.id,
              enabled: true,
              public: settingOf(spec).public,
              writes: _writesOpen(caller, spec, settingOf(spec)) &&
                  await _may(request, caller, spec, settingOf(spec), 'create'),
            ),
        };
        return _json(200,
            dvDataApiOpenApi(readable, described, base: base, origin: request.url));
      }

      final DVStudioModelSpec? spec =
          all.where((DVStudioModelSpec m) => m.id == segments.first).firstOrNull;
      if (spec == null || !served(spec)) return null;
      final DVDataApiModelSetting setting = settingOf(spec);
      final String action = switch (method) {
        'GET' || 'HEAD' => 'view',
        'POST' => 'create',
        'PUT' || 'PATCH' => 'update',
        'DELETE' => 'delete',
        _ => '',
      };
      if (action.isEmpty) return _reply(405, 'method', 'Not answered here.');
      // Refused reading is not found: a model's records are not enumerated
      // to somebody who may not see them, and neither is whether there are
      // any. To a key, and for a model written in code, that holds whatever
      // was asked, since a refused write would say that the model exists; a
      // model designed in Studio keeps the rules it always had, where a
      // model may take records from people who may not read them.
      if ((action == 'view' ||
              caller.key != null ||
              spec.origin != DVStudioModelOrigin.studio) &&
          !await _may(request, caller, spec, setting, 'view')) {
        return null;
      }
      if (action != 'view') {
        if (!_writesOpen(caller, spec, setting)) {
          return _reply(403, 'read_only', '${spec.id} is open for reading only.');
        }
        if (!await _may(request, caller, spec, setting, action)) {
          return caller.signedIn || caller.key != null
              ? _reply(403, 'forbidden', 'You may not $action ${spec.id} records.')
              : _reply(401, 'sign_in', 'Sign in to $action ${spec.id} records.');
        }
        // A session's cookie would otherwise let another site write; a key
        // is a header no other site can set.
        if (caller.key == null && !_carriesCsrf(request)) {
          return _reply(
            403,
            'csrf',
            'A write has to carry the x-dartvel-csrf-token header.',
          );
        }
      }
      if (segments.length == 2 && segments[1] == 'schema') {
        if (action != 'view') return _reply(405, 'method', 'Not answered here.');
        return _json(200, spec.toJson());
      }
      if (action == 'view' && segments.length == 1 && _paged(base, request.url)) {
        return _list(request, api, spec, base);
      }
      return api.respondRecords(
        request,
        spec,
        segments.sublist(1),
        method: method == 'PATCH'
            ? 'PUT'
            : method == 'HEAD'
                ? 'GET'
                : method,
      );
    });
  }

  /// Whether a list answers a page: always at the alias, and at
  /// [dvModelDataPath] when it asks for one, so a caller that never did
  /// still gets every record, as it always has.
  static bool _paged(String base, Uri url) =>
      base != dvModelDataPath ||
      url.queryParameters.keys.any((String name) =>
          name == 'limit' ||
          name == 'offset' ||
          name == 'sort' ||
          name.startsWith('filter['));

  /// Whether writes are open to [caller] on [spec] at all, before its rules
  /// are asked: a key writes only to a model opened for writes, and so does
  /// anybody to a model written in code. A model designed in Studio takes a
  /// signed-in write its rules allow, as it always has.
  static bool _writesOpen(
    _Caller caller,
    DVStudioModelSpec spec,
    DVDataApiModelSetting setting,
  ) =>
      (caller.key == null && spec.origin == DVStudioModelOrigin.studio) ||
      setting.writes;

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
        dvDataApiQuery(spec, request.url);
    if (read.problem != null) return _reply(400, 'query', read.problem!);
    // The key last, so every record has one place in the order and a cursor
    // names exactly where a page ended.
    final List<DVSort> order = <DVSort>[
      ...read.sort,
      if (!read.sort.any((DVSort s) => s.field == spec.key)) DVSort(spec.key),
    ];
    final bool byCursor = query.containsKey('cursor');
    final String cursorText = query['cursor'] ?? '';
    _DVDataCursor? cursor;
    if (cursorText.isNotEmpty) {
      cursor = _DVDataCursor.read(cursorText, order.length);
      if (cursor == null) {
        return _reply(400, 'cursor', 'cursor is the nextCursor of an earlier page of this list.');
      }
    }
    // One more than asked, to know whether there is a next page.
    final int from = cursor?.offset ?? offset;
    final ({List<Map<String, Object?>> records, int total}) page =
        await api.recordPage(spec,
            where: read.where,
            after: cursor?.values == null ? null : _after(order, cursor!.values!),
            orderBy: order,
            limit: limit + 1,
            offset: cursor?.values != null ? null : (from == 0 ? null : from));
    final bool more = page.records.length > limit;
    final List<Map<String, Object?>> records = page.records.take(limit).toList();
    final String? nextCursor = more
        ? _DVDataCursor.after(order, spec, records.last, from + limit)
        : null;
    String at(int start) => Uri(
          path: '$base/${Uri.encodeComponent(spec.id)}',
          queryParameters: <String, String>{
            ...query,
            'limit': '$limit',
            'offset': '$start',
          },
        ).toString();
    String next(String token) => Uri(
          path: '$base/${Uri.encodeComponent(spec.id)}',
          queryParameters: <String, String>{
            for (final MapEntry<String, String> e in query.entries)
              if (e.key != 'offset') e.key: e.value,
            'limit': '$limit',
            'cursor': token,
          },
        ).toString();
    return _json(200, <String, Object?>{
      'records': records,
      'meta': <String, Object?>{
        'total': page.total,
        'limit': limit,
        if (!byCursor) 'offset': offset,
        'nextCursor': nextCursor,
      },
      'links': <String, Object?>{
        if (nextCursor != null) 'next': byCursor ? next(nextCursor) : at(offset + limit),
        if (!byCursor && offset > 0) 'prev': at(offset - limit < 0 ? 0 : offset - limit),
      },
    });
  }

  /// The records after [values] in [order]: later in the first field, or
  /// level in it and later in the next, and so on. A field sorted from the
  /// largest puts records with no value last, so those are after too.
  static DVFilter _after(List<DVSort> order, List<Object?> values) {
    DVFilter level(int i) => DVFilter.compare(
        order[i].field, DVCompare.equal, values[i], numeric: order[i].numeric);
    return DVFilter.any(<DVFilter>[
      for (int i = 0; i < order.length; i++)
        DVFilter.all(<DVFilter>[
          for (int j = 0; j < i; j++) level(j),
          if (order[i].descending)
            DVFilter.any(<DVFilter>[
              DVFilter.compare(order[i].field, DVCompare.less, values[i],
                  numeric: order[i].numeric),
              DVFilter.isNull(order[i].field),
            ])
          else
            DVFilter.compare(order[i].field, DVCompare.greater, values[i],
                numeric: order[i].numeric),
        ]),
    ]);
  }

  /// Who is asking: a key, a session, or nobody. Null when a key was shown
  /// and does not authenticate. Keys count only while outside access is on;
  /// otherwise the header is not this API's to read, as it never was.
  Future<_Caller?> _caller(Request request, DVDatabaseAdapter database) async {
    final String? presented = config.enabled
        ? DVPlatformApi.credentialOf(request.headers.get('authorization'))
        : null;
    if (presented != null) {
      final DVApiKeys keys = await dvDataApiKeys(database, const <String>[]);
      final DVApiKeyCheck check = await keys.check(presented);
      final DVApiKey? key = check.key;
      if (check.principal == null || key == null || !DVDataApiScopes.owns(key.scopes)) {
        return null;
      }
      return _Caller(key: key, principal: check.principal, keys: keys);
    }
    final DVSessionAuthenticationResult session =
        await DVSessionAuthentication.ofRequest(request);
    return _Caller(signedIn: !session.refused && session.principal != null);
  }

  /// How many seconds [caller] has to wait, null when it need not, and -1
  /// when its key names a rate plan nobody declared.
  ///
  /// A key is limited by its rate plan, one of `dartvel.platformApi
  /// .ratePlans`, by the platform API keys' own limiter, as every platform
  /// key is. A visitor with neither key nor session has the visitor's
  /// allowance, once outside access is on. Signed-in callers are the
  /// application's own pages.
  Future<int?> _wait(
    Request request,
    _Caller caller,
    DVDatabaseAdapter database,
  ) async {
    final DVApiPrincipal? principal = caller.principal;
    final DVApiKeys? keys = caller.keys;
    if (principal != null && keys != null) {
      final Middleware limiter = _planLimits[database] ??= keys.rateLimit(
          DVPlatformApi.installed?.config.ratePlans ?? const <String, DVApiRatePlan>{});
      final MiddlewareContext context = MiddlewareContext()
        ..data[DVApiKeys.principalKey] = principal;
      await limiter(request, context);
      if (context.shouldContinue) return null;
      if (context.data['diagnostic'] != 'DV-APIKEY-006') return -1;
      final Object? after = context.data['retryAfter'];
      return after is int && after > 0 ? after : 1;
    }
    if (!config.enabled || caller.signedIn) return null;
    final String id = 'data-api:visitor:${DVClientAddress.sourceOf(request)}';
    final Duration wait = await _limiter.availableIn(id, config.visitorLimit);
    if (wait > Duration.zero) return (wait.inMilliseconds / 1000).ceil();
    await _limiter.hit(id, config.visitorLimit);
    return null;
  }

  /// One limiter per database, so a key's count carries across requests
  /// (each request reads its keys through a store of its own).
  final Expando<Middleware> _planLimits = Expando<Middleware>();

  /// Whether [caller] may [action] records of [spec].
  Future<bool> _may(
    Request request,
    _Caller caller,
    DVStudioModelSpec spec,
    DVDataApiModelSetting setting,
    String action,
  ) async {
    final DVApiKey? key = caller.key;
    if (key != null) {
      // A key reaches only an opened model, and there the grant a team
      // member made is the answer: what it covers, it may.
      if (!setting.enabled) return false;
      final Set<String> scopes = key.scopes.toSet();
      final bool reads = scopes.contains(DVDataApiScopes.read) ||
          scopes.contains(DVDataApiScopes.write) ||
          scopes.contains(DVDataApiScopes.readOf(spec.id)) ||
          scopes.contains(DVDataApiScopes.writeOf(spec.id));
      if (action == 'view') return reads;
      return scopes.contains(DVDataApiScopes.write) ||
          scopes.contains(DVDataApiScopes.writeOf(spec.id));
    }
    final bool code = spec.origin != DVStudioModelOrigin.studio;
    // A model written in code, to somebody with no key and no session: only
    // when its owner marked it public, and only to read.
    if (code && !caller.signedIn && !await _team(request)) {
      if (action != 'view' || !setting.public) return false;
    }
    return dvRequestModelActionAllowed(
      request,
      spec,
      action,
      team: _team,
      // A model written in code with no policy for this action: its records
      // are public when the owner marked the model public, as its pages are,
      // and the team's otherwise.
      undeclared: !code
          ? null
          : action == 'view' && setting.public
              ? DVAccess.anyone
              : DVAccess.team,
    );
  }

  static bool _carriesCsrf(Request request) =>
      (request.headers.get('x-dartvel-csrf-token') ?? '').trim().length >= 16;

  Response _json(int status, Object? body) => Response(
        status,
        headers: Headers(_headers),
        body: Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      );

  Response _reply(int status, String code, String message) =>
      _json(status, <String, Object?>{'error': code, 'message': message});
}

class _Caller {
  const _Caller({this.key, this.principal, this.keys, this.signedIn = false});

  final DVApiKey? key;
  final DVApiPrincipal? principal;
  final DVApiKeys? keys;
  final bool signedIn;
}

/// Whether the caller of [request] may [action] records of [spec]: the rule
/// every caller of the data API is asked by, Studio's own included.
///
/// The question GraphQL and the model's pages ask, [dvModelActionAllowed],
/// with the request's session as the caller and [team] as the team rule. A
/// model whose policies are written in code and registered none for
/// [action] has no access of its own: [undeclared] answers for it, the
/// team's by default.
Future<bool> dvRequestModelActionAllowed(
  Request request,
  DVStudioModelSpec spec,
  String action, {
  required Future<bool> Function(Request request) team,
  DVAccess? undeclared,
}) async {
  final DVSessionAuthenticationResult result =
      await DVSessionAuthentication.ofRequest(request);
  final Object? caller =
      result.refused ? null : (result.principal?.user ?? result.principal);
  final DVModelAccess access = spec.access ??
      (undeclared == null
          ? const DVModelAccess()
          : DVModelAccess(
              view: undeclared,
              create: undeclared,
              update: undeclared,
              delete: undeclared,
            ));
  return dvModelActionAllowed(
    spec.model,
    action,
    caller: caller,
    access: access,
    team: () => team(request),
  );
}

/// Where a page of a list ended: the last record's value in each field of
/// the order, or, where one of them is empty and a place cannot be named by
/// value, how many records came before the next page. Opaque to a caller,
/// who only hands it back; nothing in it is trusted beyond being compared.
class _DVDataCursor {
  const _DVDataCursor({this.values, this.offset});

  final List<Object?>? values;
  final int? offset;

  /// The cursor a caller sent, or null when it is not one of this list's.
  static _DVDataCursor? read(String text, int fields) {
    try {
      final Object? decoded =
          jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(text))));
      if (decoded is! Map) return null;
      final Object? values = decoded['v'];
      final Object? offset = decoded['o'];
      if (values is List && values.length == fields && !values.contains(null)) {
        return _DVDataCursor(values: values);
      }
      if (offset is int && offset >= 0) return _DVDataCursor(offset: offset);
    } on Object {
      // Not a cursor: refused by the caller in plain words.
    }
    return null;
  }

  /// The cursor for the page after [last], a record as the list sends it.
  static String after(List<DVSort> order, DVStudioModelSpec spec,
      Map<String, Object?> last, int nextOffset) {
    final Map<Object?, Object?> fields =
        (last['values'] as Map?) ?? const <Object?, Object?>{};
    final List<Object?> values = <Object?>[
      for (final DVSort sort in order)
        _stored(sort.field == spec.key && !fields.containsKey(sort.field)
            ? last['key']
            : fields[sort.field]),
    ];
    final Map<String, Object?> body = values.contains(null)
        ? <String, Object?>{'o': nextOffset}
        : <String, Object?>{'v': values};
    return base64Url.encode(utf8.encode(jsonEncode(body))).replaceAll('=', '');
  }

  /// A value as it is kept, to compare with: a flag is 1 or 0.
  static Object? _stored(Object? value) => value is bool ? (value ? '1' : '0') : value;
}
