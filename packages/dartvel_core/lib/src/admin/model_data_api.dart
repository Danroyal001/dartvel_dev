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
/// A list takes `limit` and `offset` (with `meta.total` and `links`),
/// `filter[field]=value` and `sort=field,-other`; without any of them at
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

import '../../dartvel.dart' show DVAuthAuthorization;
import '../annotations/model_access.dart';
import '../auth/api_keys.dart';
import '../auth/api_scopes.dart' show DVApiScopes;
import '../auth/platform_api.dart' show DVPlatformApi;
import '../auth/session_authentication.dart';
import '../config/data_api.dart';
import '../database/adapter.dart';
import '../database/records.dart' show DVFilter, DVSort;
import '../edge/rate_limiter.dart';
import '../http/client_address.dart' show DVClientAddress;
import '../http/wintercg.dart';
import '../middleware/middleware.dart' show dvWithRequestTenant;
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
      final Duration wait = await _wait(request, caller);
      if (wait > Duration.zero) {
        return Response(
          429,
          headers: Headers(<String, String>{
            ..._headers,
            'retry-after': '${(wait.inMilliseconds / 1000).ceil()}',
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
      // any -- whatever was asked of it, since a refused write would say
      // that it exists.
      if (!await _may(request, caller, spec, setting, 'view')) return null;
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
      'records': page.records,
      'meta': <String, Object?>{'total': page.total, 'limit': limit, 'offset': offset},
      'links': <String, Object?>{
        if (offset + limit < page.total) 'next': at(offset + limit),
        if (offset > 0) 'prev': at(offset - limit < 0 ? 0 : offset - limit),
      },
    });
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
      return _Caller(key: key);
    }
    final DVSessionAuthenticationResult session =
        await DVSessionAuthentication.ofRequest(request);
    return _Caller(signedIn: !session.refused && session.principal != null);
  }

  /// How long [caller] has to wait. A key has its own allowance; a visitor
  /// with neither key nor session has the visitor's, once outside access is
  /// on. Signed-in callers are the application's own pages.
  Future<Duration> _wait(Request request, _Caller caller) async {
    final DVApiKey? key = caller.key;
    final (String, DVRateLimit)? bucket = key != null
        ? ('data-api:key:${key.id}', config.keyLimit)
        : config.enabled && !caller.signedIn
            ? ('data-api:visitor:${DVClientAddress.sourceOf(request)}', config.visitorLimit)
            : null;
    if (bucket == null) return Duration.zero;
    final Duration wait = await _limiter.availableIn(bucket.$1, bucket.$2);
    if (wait > Duration.zero) return wait;
    await _limiter.hit(bucket.$1, bucket.$2);
    return Duration.zero;
  }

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
    return dvModelActionAllowed(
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
  const _Caller({this.key, this.signedIn = false});

  final DVApiKey? key;
  final bool signedIn;
}

/// Whether the caller of [request] may [action] records of [spec]: the rule
/// every caller of the data API is asked by, Studio's own included.
///
/// A policy the application registered for `<Model>.<action>` answers
/// first; the model's own access answers otherwise. A model whose policies
/// are written in code and registered none for [action] has no access of its
/// own: [undeclared] answers for it, the team's by default.
Future<bool> dvModelActionAllowed(
  Request request,
  DVStudioModelSpec spec,
  String action, {
  required Future<bool> Function(Request request) team,
  DVAccess? undeclared,
}) async {
  Future<DVSessionAuthenticationResult> session() =>
      DVSessionAuthentication.ofRequest(request);
  Future<bool> signedIn() async {
    final DVSessionAuthenticationResult result = await session();
    return !result.refused && result.principal != null;
  }

  const DVAuthAuthorization authorization = DVAuthAuthorization();
  final String named = '${spec.model}.$action';
  if (authorization.registeredPolicies
      .contains(DVApiScopes.policyKeyOf(named))) {
    final DVSessionAuthenticationResult result = await session();
    final Object? caller = result.refused
        ? null
        : (result.principal?.user ?? result.principal);
    return authorization.canAction(caller, named);
  }
  final DVAccess rule = spec.access == null && undeclared != null
      ? undeclared
      : (spec.access ?? const DVModelAccess()).of(action);
  return switch (rule) {
    DVAccess.anyone => true,
    DVAccess.signedIn => signedIn(),
    DVAccess.team => team(request),
    DVAccess.nobody => false,
  };
}
