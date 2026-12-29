import 'dart:convert' show jsonDecode, jsonEncode, utf8;
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dartvel_core/dartvel.dart'
    show
        DVAnalyticsConfigurationError,
        DVAnalyticsSettings,
        DVCacheConfig,
        DVCacheConfigException,
        DVDataApiConfig,
        DVSessionsConfig,
        DVSessionsConfigException,
        DVBillingConfig,
        DVBillingConfigException,
        DVBackupSettings,
        DVCronSchedule,
        DVCrashConfig,
        DVCrashSinkChoice,
        DVHosts,
        DVInteractionSettings,
        DVHostsParse,
        DVSessionScope,
        DVSessionScopeResolution,
        DVLogConfig,
        DVOpenTelemetryConfig,
        DVFormsConfig,
        DVFormsConfigException,
        DVSmsCodeConfig,
        DVPlatformApiConfig,
        DVWebhooksConfig,
        DVWebhooksConfigException,
        DVMiddlewareToken,
        dvAddContentSecurityPolicySources,
        dvIsMiddlewareName,
        dvMiddlewareKeysAll,
        dvMiddlewareKeysAlwaysOn,
        dvMiddlewareKeysAtRequest,
        dvMiddlewareKeysBuilt,
        dvMiddlewareKeysUnbuiltReason,
        dvMiddlewareKeysWrapping,
        dvPageMiddlewareRefusal,
        dvPurchasesDeclared;

import 'account_generator.dart' show AccountGenerator, AuthApi;
import '../build/android_billing_bridge.dart'
    as android_billing
    show dvPurchasesPlayConfig;

// dartvel.capture, read with the parser the generated server reads it with.
import 'package:dartvel_core/framework.dart'
    show DVCaptureConfig, DVCaptureConfigError, DVSyncConfig, DVSyncConfigException;
import 'package:file/local.dart';

import 'model_names.dart';
import 'client_type_imports.dart';
import 'backend_parameter_types.dart';
import 'function_body.dart';
import 'raw_path.dart';
import 'validation_rules.dart';
import 'background_options.dart';
import 'job_generator.dart';
import 'middleware_config.dart';
import 'symbol_qualifier.dart';
import 'private_declarations.dart';
import 'client_generator.dart' show ClientGenerator, DVBootHook, dvModuleGetterName;

import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../build/document_slots.dart' show dvPageCspWithProjectSlots;
import '../config/dartvel_section.dart' show dvDartvelSection;
import '../build/graphql_options.dart';
import '../build/runtime_packages.dart';
import '../build/server_options.dart';
import '../build/cross_origin_isolation.dart' show dvCrossOriginIsolationBlockers;

export '../build/cross_origin_isolation.dart' show dvCrossOriginIsolationBlockers;
import '../updates/shorebird_config.dart';
import '../graph/module_mounts.dart';
import 'module_rpc_routes.dart';
import '../utils/helpers.dart';
import '../utils/logger.dart';
import 'asyncapi_generator.dart';
import 'openapi_generator.dart';
import 'page_policy.dart';
import '../analysis/dart_source_lexer.dart';
import 'annotation_args.dart';
import 'platform_api_generator.dart';
import 'policy_classes.dart';
import 'route_utils.dart';

/// Whether a `handler(...)` parameter list is a raw handler's: one positional
/// parameter that is the request, typed as one or left untyped.
bool _takesOnlyTheRequest(String parameters) {
  final String list = RouteUtils.stripComments(parameters)
      .trim()
      .replaceAll(RegExp(r',\s*$'), '');
  if (list.isEmpty || list.contains(RegExp(r'[{\[,]'))) return false;
  final List<String> tokens = list
      .split(RegExp(r'\s+'))
      .where((String t) => t.isNotEmpty)
      .toList();
  if (tokens.length == 1) return true;
  final String type = tokens.sublist(0, tokens.length - 1).join(' ');
  final String bare = type.replaceAll('?', '').split('.').last;
  return bare == 'Request' || bare == 'RequestType' || bare == 'dynamic';
}

class BackendGenerator {
  /// `dartvel.crashes`, read with the parser the runtime uses, so a value the
  /// runtime could not honour fails the build here too.
  static DVCrashConfig _dvCrashConfig(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return const DVCrashConfig();
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    try {
      return DVCrashConfig.parse(dartvel is Map ? dartvel['crashes'] : null);
    } on ArgumentError catch (error) {
      throw StateError(
        'pubspec.yaml ${error.name}: ${error.message} (got ${error.invalidValue})',
      );
    }
  }

  /// `dartvel.dataApi`, read with the parser the runtime uses. A value the
  /// runtime could not honour fails the build here.
  static DVDataApiConfig _dvDataApiConfig(String root) {
    try {
      return DVDataApiConfig.fromPubspec(
          dvDartvelSection(root).values[DVDataApiConfig.key]);
    } on ArgumentError catch (error) {
      throw StateError(
        'pubspec.yaml ${error.name}: ${error.message} (got ${error.invalidValue})',
      );
    }
  }

  /// `dartvel.openTelemetry`, read with the parser the runtime uses, with
  /// the service named after the package and versioned by its pubspec where
  /// the section does not say. A setting the runtime could not honour fails
  /// the build here.
  static DVOpenTelemetryConfig _dvOpenTelemetryConfig(String root, String pkgName) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return const DVOpenTelemetryConfig();
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    final Object? version = doc is Map ? doc['version'] : null;
    try {
      return DVOpenTelemetryConfig.parse(
              dartvel is Map ? _dvPlainYaml(dartvel['openTelemetry']) : null)
          .withServiceDefaults(name: pkgName, version: version == null ? null : '$version');
    } on ArgumentError catch (error) {
      throw StateError(
        'pubspec.yaml ${error.name}: ${error.message} (got ${error.invalidValue})',
      );
    }
  }

  /// The page Content-Security-Policy the server sends with its pages:
  /// `dartvel.security.pageCsp`, with the origins each mounted module's own
  /// scripts need, what the project's page-edge HTML loads
  /// (dartvel.platforms.web.document) and the captcha provider's hosts when
  /// dartvel.forms names one. Null when the project declares none: none is
  /// invented. The binary is generated with it and `dartvel dev --release`
  /// serves with it, so the two send the same policy.
  static String? pageContentSecurityPolicyFor(String root) {
    final String? declared = _dvSecurityString(root, 'pageCsp');
    if (declared == null) return null;
    return dvAddContentSecurityPolicySources(
        dvPageCspWithProjectSlots(root, dvPageCspWithModules(declared, dvDiscoverModuleMounts(root))),
        _dvFormsConfig(root).challenge?.cspSources ?? const <String, List<String>>{});
  }

  /// `dartvel.forms`, read with the parser the server uses.
  static DVFormsConfig _dvFormsConfig(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return const DVFormsConfig();
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    try {
      return DVFormsConfig.read(dartvel is Map ? _dvPlainYaml(dartvel['forms']) : null);
    } on DVFormsConfigException catch (error) {
      throw StateError('pubspec.yaml $error');
    }
  }

  /// `dartvel.smsCode`, read with the parser the server uses.
  static DVSmsCodeConfig _dvSmsCodeConfig(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return const DVSmsCodeConfig();
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    try {
      return DVSmsCodeConfig.read(dartvel is Map ? _dvPlainYaml(dartvel[DVSmsCodeConfig.key]) : null);
    } on ArgumentError catch (error) {
      throw StateError('pubspec.yaml ${error.name}: ${error.message}');
    }
  }

  static Object? _dvPlainYaml(Object? value) {
    if (value is Map) {
      return <String, Object?>{
        for (final MapEntry<Object?, Object?> entry in value.entries)
          '${entry.key}': _dvPlainYaml(entry.value),
      };
    }
    if (value is List) return <Object?>[for (final Object? item in value) _dvPlainYaml(item)];
    return value;
  }

  /// `dartvel.logging`, read with the parser the runtime uses.
  static DVLogConfig _dvLogConfig(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return const DVLogConfig();
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    try {
      return DVLogConfig.parse(dartvel is Map ? dartvel['logging'] : null);
    } on ArgumentError catch (error) {
      throw StateError(
        'pubspec.yaml ${error.name}: ${error.message} (got ${error.invalidValue})',
      );
    }
  }

  /// The route half of a background function: the call goes on the queue and
  /// the answer is 202 with the job's id. [e] is the route's entry.
  static String _backgroundDispatch(
    Map<String, String> e, {
    required List<String> tparams,
    required List<String> ttypes,
    required List<String> declaredModels,
  }) {
    final List<String> arguments = <String>[];
    for (int index = 0; index < tparams.length; index++) {
      final String name = tparams[index];
      final String declared = index < ttypes.length ? ttypes[index] : '';
      final String type = declared.replaceAll('?', '').trim();
      if (type.endsWith('Request') || type.endsWith('RequestType')) continue;
      final String value = declaredModels.contains(type)
          ? '((body is Map) ? (body["$name"] is Map ? body["$name"] : body) : null)'
          : RouteUtils.listElementRule(declared) != null
              ? RouteUtils.listValue(name)
              : RouteUtils.requestValue(name);
      arguments.add("'$name': $value");
    }
    final String queue = (e['bgQueue'] ?? '').isEmpty ? 'default' : e['bgQueue']!;
    final String backoff = (e['bgBackoff'] ?? '').isEmpty ? '' : ', backoff: ${e['bgBackoff']}';
    return '''final core.DVJobEnvelope<core.DVBackgroundCall> _dvJob;
      try {
        _dvJob = await core.DVBackgroundFunctions.dispatch('${_backgroundKey(e)}', <String, Object?>{${arguments.join(', ')}}, queue: '$queue', retries: ${e['bgRetries']}$backoff, durable: ${e['bgDurable'] == '1'});
      } on core.DVBackgroundUnavailable catch (unavailable) {
        return dv.Response(503,
            headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
            body: Stream<List<int>>.value(conv.utf8.encode(conv.jsonEncode(<String, String>{'error': unavailable.reason}))));
      }
      Object? result = dv.Response(202,
          headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
          body: Stream<List<int>>.value(conv.utf8.encode(conv.jsonEncode(<String, Object?>{'jobId': _dvJob.id, 'queue': _dvJob.queue}))));''';
  }

  /// The name a background function is registered under: its method and path.
  static String _backgroundKey(Map<String, String> e) =>
      "${(e['method'] ?? '').toUpperCase()} ${e['path'] ?? ''}".replaceAll("'", "\\'").replaceAll(r'$', r'\$');

  /// The worker half: the function's own call, with the arguments read back as
  /// the request carried them and the context a request would have had.
  static String _backgroundRegistration(
    Map<String, String> e, {
    required String invocation,
    required String callArgs,
    required String contextPrelude,
    required String contextDone,
    required String contextFailed,
  }) {
    final String timeout = (e['bgTimeout'] ?? '').isEmpty ? '' : ', timeout: ${e['bgTimeout']}';
    return '''  core.DVBackgroundFunctions.register('${_backgroundKey(e)}', (Map<String, Object?> arguments) async {
    final Object? body = arguments;
    final req = (params: const <String, String>{}, url: (queryParameters: const <String, String>{}));$contextPrelude
    try {
      await $invocation($callArgs);$contextDone
    } catch (_) {
$contextFailed
      rethrow;
    }
  }$timeout);''';
  }

  /// The validation a route makes before it calls its function, as source, or
  /// an empty string when there is nothing to check.
  ///
  /// What is checked is what the request carried for each parameter as it
  /// arrived, not what the coercion made of it: a missing number coerces to
  /// zero and a missing text to the empty string, and a rule has to see that
  /// the value was never there. A number parameter is checked for being one
  /// (`int` is `DVRule.integer`, `double` is `DVRule.numeric`) before the
  /// function's own rules, since a coercion that turns `abc` into 0 is how a
  /// bad request becomes a wrong answer.
  static String _validationGate({
    required List<String> tparams,
    required List<String> ttypes,
    required List<String> declaredModels,
    required Map<String, Map<String, Object?>> details,
    required String rules,
    required String messages,
    required String attributes,
    required bool injectsContext,
  }) {
    final List<String> inputs = <String>[];
    final List<String> typeRules = <String>[];
    final List<String> mustBeThere = <String>[];
    final List<String> mustBeGiven = <String>[];
    final List<String> models = <String>[];
    for (int index = 0; index < tparams.length; index++) {
      final String name = tparams[index];
      final String type = (index < ttypes.length ? ttypes[index] : '')
          .replaceAll('?', '')
          .trim();
      if (type.endsWith('Request') || type.endsWith('RequestType')) continue;
      final String? elementRule = RouteUtils.listElementRule(
        index < ttypes.length ? ttypes[index] : '',
      );
      inputs.add(
        elementRule != null
            ? "        '$name': ${RouteUtils.listValue(name)},"
            : "        '$name': ${RouteUtils.requestValue(name)},",
      );
      // What the parameter's type implies. A parameter the caller may leave
      // out (a nullable type, or a default) is checked only when it is sent;
      // one that may not is also refused when it is missing, where it used to
      // arrive as 0, "" or false.
      final bool optional = details[name]?['optional'] == true;
      switch (type) {
        case 'int':
          typeRules.add("        '$name': [core.DVRule.integer],");
          if (!optional) mustBeThere.add("'$name'");
        case 'double' || 'num':
          typeRules.add("        '$name': [core.DVRule.numeric],");
          if (!optional) mustBeThere.add("'$name'");
        case 'bool':
          typeRules.add("        '$name': [core.DVRule.flag],");
          if (!optional) mustBeThere.add("'$name'");
        case 'DateTime':
          typeRules.add("        '$name': [core.DVRule.date],");
          if (!optional) mustBeThere.add("'$name'");
        case 'String':
          typeRules.add("        '$name': [core.DVRule.text],");
          if (!optional) mustBeGiven.add("'$name'");
        default:
          if (elementRule != null) {
            typeRules.add("        '$name': [core.DVRule.list, core.DVRule.each([$elementRule])],");
          }
      }
      if (declaredModels.contains(type)) {
        models.add(
          '        if (body is Map) core.DVModelInput($type, '
          'Map<String, Object?>.from(body["$name"] is Map ? body["$name"] as Map : body), '
          'prefix: body["$name"] is Map ? "$name" : ""),',
        );
      }
    }
    if (rules.isEmpty && typeRules.isEmpty && models.isEmpty) return '';
    return '''

    try {
      await core.dvValidateRequest(
        <String, Object?>{
${inputs.join('\n')}
        },
        ${rules.isEmpty ? 'const <String, List<core.DVRule>>{}' : rules},${mustBeThere.isEmpty ? '' : '\n        required: const <String>[${mustBeThere.join(', ')}],'}${mustBeGiven.isEmpty ? '' : '\n        given: const <String>[${mustBeGiven.join(', ')}],'}${typeRules.isEmpty ? '' : '\n        typeRules: const <String, List<core.DVRule>>{\n${typeRules.join('\n')}\n        },'}${messages.isEmpty ? '' : '\n        messages: $messages,'}${attributes.isEmpty ? '' : '\n        attributes: $attributes,'}
        acceptLanguage: req.headers.get('accept-language'),${models.isEmpty ? '' : '\n        models: <core.DVModelInput>[\n${models.join('\n')}\n        ],'}
      );
    } on core.DVValidationFailed catch (refusal) {
      // Every refused field, as {"error": ..., "errors": {field: [messages]}}.
      // A form post is answered with a redirect back by the page that made it,
      // so what was typed and what was refused wait for it in the session.
      if (_dvHtmlPost) return await core.DVFormPosts.refused(req, body, errors: refusal.errors);
      final String _dvFormType = req.headers.get('content-type') ?? '';
      if (body is Map && (_dvFormType.contains('x-www-form-urlencoded') || _dvFormType.contains('multipart/form-data'))) {
        await core.dvFlashRefusedForm(refusal, Map<String, Object?>.from(body));
      }
      return dv.Response(refusal.responseStatus,
          headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
          body: Stream<List<int>>.value(conv.utf8.encode(refusal.responseBody)));
    }''';
  }

  /// The client-logs endpoint, for an application whose devices send their
  /// records to its own backend (`dartvel.logging.ship.enabled`). Like the
  /// crash endpoint: the body limit enforced where the body is read, an API
  /// key refused, nothing of a batch logged on a failure.
  static String _dvClientLogsRouteSource(DVLogConfig logging) =>
      '''
  // Log records from this application's devices: dartvel.logging.ship.
  router.post(cfg.apiBasePath + core.DVLogIngest.path, (dv.Request req) => _dvStaged(req, () async {
    if (core.DVApiPrincipal.current != null) {
      return _dvPolicyForbidden('no declared policy action');
    }
    core.DVLogIngestResult result;
    try {
      final core.DVLogIngest ingest = _dartvelLogIngest ??= core.DVLogIngest(
        perInstallPerHour: ${logging.ingestPerInstallPerHour},
        maxBytes: ${logging.ingestMaxBytes},
        forward: core.DVLogIngest.forwarderFrom(Platform.environment),
      );
      if (core.dvDeclaredTooLarge(contentLength: req.headers.get('content-length'), limit: ingest.maxBytes)) {
        result = const core.DVLogIngestResult(core.DVLogIngestOutcome.tooLarge);
      } else {
        final body = await core.dvReadCapped(req.body.stream, ingest.maxBytes);
        result = body == null
            ? const core.DVLogIngestResult(core.DVLogIngestOutcome.tooLarge)
            : await ingest.accept(body);
      }
    } on Object {
      result = const core.DVLogIngestResult(core.DVLogIngestOutcome.invalid);
    }
    return dv.Response(result.status,
        headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
        body: Stream<List<int>>.value(conv.utf8.encode(conv.jsonEncode(result.toJson()))));
  }), maxBodyBytes: ${logging.ingestMaxBytes});
''';

  /// `dartvel.analytics.interactions`, read with the runtime's parser, or
  /// null when the project does not count interactions.
  static DVInteractionSettings? _dvInteractionSettings(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    final Object? analytics = dartvel is Map ? dartvel['analytics'] : null;
    if (analytics is! Map) return null;
    try {
      return DVAnalyticsSettings.fromConfig(analytics).interactions;
    } on DVAnalyticsConfigurationError catch (error) {
      throw StateError(error.message);
    }
  }

  /// The interactions endpoint: the batches this application's pages send
  /// once a visitor consents, counted into daily totals in the application's
  /// own database. Public, like the page; the ingest takes a small body,
  /// cleans every event again, budgets each client source and keeps nothing
  /// from a request carrying Sec-GPC or DNT unless the application said so.
  static String _dvInteractionsRouteSource(DVInteractionSettings settings) =>
      '''
  // Interactions from this application's pages: dartvel.analytics.interactions.
  router.post(cfg.apiBasePath + core.DVInteractionIngest.path, (dv.Request req) => _dvStaged(req, () async {
    core.DVInteractionIngestResult result;
    try {
      final core.DVInteractionIngest ingest = _dartvelInteractionIngest ??= core.DVInteractionIngest(
        store: core.DVInteractionStore(
          records: const core.DVDatabase().records,
          retentionDays: ${settings.retentionDays},
          sampleCap: ${settings.sampleCap},
        ),
        respectDoNotTrack: ${settings.respectDoNotTrack},
      );
      if (core.dvDeclaredTooLarge(contentLength: req.headers.get('content-length'), limit: ingest.maxBytes)) {
        result = const core.DVInteractionIngestResult(413);
      } else {
        final body = await core.dvReadCapped(req.body.stream, ingest.maxBytes);
        result = body == null
            ? const core.DVInteractionIngestResult(413)
            : await ingest.accept(body,
                source: core.DVClientAddress.sourceOf(req),
                headers: <String, String>{
                  for (final String name in const <String>['sec-gpc', 'dnt'])
                    if (req.headers.get(name) case final String value) name: value,
                });
      }
    } on Object {
      result = const core.DVInteractionIngestResult(503);
    }
    return dv.Response(result.status,
        headers: dv.Headers({'cache-control': 'no-store'}),
        body: const Stream<List<int>>.empty());
  }), maxBodyBytes: 16384);
''';

  /// Whether pubspec.yaml turns Studio off outright (`dartvel.admin.enabled:
  /// false`). Then nothing of it is generated. Otherwise every reference is
  /// generated behind `dartvelStudio`, a `bool.fromEnvironment` the release
  /// build sets from the mount it resolved, so AOT drops Studio from a binary
  /// that does not serve it -- a debug build, where Studio is on by default,
  /// reads the same generated file.
  static bool _dvStudioDeclaredOff(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return false;
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    final Object? admin = dartvel is Map ? dartvel['admin'] : null;
    return admin is Map && admin['enabled'] == false;
  }

  /// `dartvel.capture`, with the runtime's own parser, or null when the
  /// pubspec declares none. A declaration it cannot honour stops generation
  /// (`DV-CDC-006`, `DV-CDC-007`).
  static DVCaptureConfig? _dvCaptureConfig(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    try {
      return DVCaptureConfig.parse(dartvel is Map ? dartvel['capture'] : null);
    } on DVCaptureConfigError catch (error) {
      throw StateError('pubspec.yaml: $error');
    }
  }

  /// Whether the pubspec declares `dartvel.purchases`, read with the rule the
  /// native builds use.
  static bool _dvServesPurchases(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return false;
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? section = doc is Map ? doc['dartvel'] : null;
    // Reads dartvel.purchases.play too, so a misspelt setting stops here.
    android_billing.dvPurchasesPlayConfig(section);
    return dvPurchasesDeclared(section);
  }

  /// The purchase endpoints, for an application that declares
  /// `dartvel.purchases`.
  ///
  /// The device's calls run behind the authentication stage, because each
  /// acts for the signed-in session, and every POST is CSRF-checked like
  /// the session endpoints: a forged cross-site POST must not spend a
  /// browser's session on a checkout. The store notifications run on the
  /// request's tenant and nothing else -- a store sends no session and no
  /// CSRF token, and each adapter checks its store's own signature.
  static String _dvPurchasesRouteSource() => '''
  // dartvel.purchases: receipts verified with the store, entitlements read
  // back, and the stores' server notifications.
  router.get(cfg.apiBasePath + core.DVHttpPurchaseBackend.accountTokenPath, (dv.Request req) => _dvStaged(req, () => core.DVPurchaseEndpoints.accountToken(req)));
  router.get(cfg.apiBasePath + core.DVHttpPurchaseBackend.entitlementsPath, (dv.Request req) => _dvStaged(req, () => core.DVPurchaseEndpoints.entitlements(req)));
  router.post(cfg.apiBasePath + core.DVHttpPurchaseBackend.verifyPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVPurchaseEndpoints.verify(req);
  }), maxBodyBytes: core.DVPurchaseEndpoints.deviceMaxBytes);
  router.post(cfg.apiBasePath + core.DVHttpPurchaseBackend.checkoutPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVPurchaseEndpoints.checkout(req);
  }));
  router.post(cfg.apiBasePath + core.DVHttpPurchaseBackend.invoicePath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVPurchaseEndpoints.invoice(req);
  }));
  router.post(cfg.apiBasePath + core.DVHttpPurchaseBackend.offerSignaturePath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVPurchaseEndpoints.offerSignature(req);
  }));
  router.post(cfg.apiBasePath + core.DVHttpPurchaseBackend.appleNotificationsPath, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVPurchaseEndpoints.notification(req, core.DVStore.appStore)), maxBodyBytes: core.DVPurchaseEndpoints.notificationMaxBytes);
  router.post(cfg.apiBasePath + core.DVHttpPurchaseBackend.playNotificationsPath, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVPurchaseEndpoints.notification(req, core.DVStore.play)), maxBodyBytes: core.DVPurchaseEndpoints.notificationMaxBytes);
  router.post(cfg.apiBasePath + core.DVHttpPurchaseBackend.telegramNotificationsPath, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVPurchaseEndpoints.notification(req, core.DVStore.telegram)), maxBodyBytes: core.DVPurchaseEndpoints.notificationMaxBytes);
''';

  /// The pubspec's version, or `unversioned` -- what the generated client
  /// names the release too.
  static String _dvCrashRelease(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return 'unversioned';
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? version = doc is Map ? doc['version'] : null;
    return version == null ? 'unversioned' : '$version';
  }

  /// The crash endpoint, for an application whose clients send reports to
  /// its own backend.
  ///
  /// The body limit is enforced where the body is read -- a limit checked
  /// after the read is not a limit -- and nothing a report carries is logged
  /// on any path, including a failure nobody anticipated, which answers a
  /// fixed 503. Each report is counted against the client's source as
  /// `DVClientAddress` resolves it, as well as against the install id the
  /// report names, because the install id is the client's to choose.
  static String _dvCrashRouteSource(DVCrashConfig crashes) =>
      '''
  // Crash reports from this application's clients: dartvel.crashes.sink is
  // dartvel.
  // On the request's tenant and behind the authentication stage: a key for
  // another tenant is refused as on every route, and a valid key is refused
  // too, because an install does not report with one and the endpoint
  // declares no action a scope could cover.
  router.post(cfg.apiBasePath + core.DVCrashIngest.path, (dv.Request req) => _dvStaged(req, () async {
    if (core.DVApiPrincipal.current != null) {
      return _dvPolicyForbidden('no declared policy action');
    }
    core.DVCrashIngestResult result;
    try {
      final core.DVCrashIngest ingest = _dartvelCrashIngest ??= core.DVCrashIngest(
        repository: core.DVDatabaseCrashReportRepository.application(),
        perInstallPerHour: ${crashes.ingestPerInstallPerHour},
        perSourcePerHour: ${crashes.ingestPerSourcePerHour},
        maxBytes: ${crashes.ingestMaxBytes},
        // Reports from a release build arrive in the compiler's names; the
        // release's uploaded symbols turn them back.
        symbolicator: _dartvelSymbolicator ??= core.DVRepositoryCrashSymbolicator(
          repository: _dartvelSymbolRepository(),
          dartDecoder: const symbols.DVNativeStackSymbolizer(),
        ),
      );
      if (core.dvDeclaredTooLarge(contentLength: req.headers.get('content-length'), limit: ingest.maxBytes)) {
        result = const core.DVCrashIngestResult(core.DVCrashIngestOutcome.tooLarge);
      } else {
        final body = await core.dvReadCapped(req.body.stream, ingest.maxBytes);
        result = body == null
            ? const core.DVCrashIngestResult(core.DVCrashIngestOutcome.tooLarge)
            : await ingest.accept(body, source: core.DVClientAddress.sourceOf(req));
      }
    } on Object {
      result = const core.DVCrashIngestResult(core.DVCrashIngestOutcome.unavailable);
    }
    return dv.Response(result.status,
        headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
        body: Stream<List<int>>.value(conv.utf8.encode(conv.jsonEncode(result.toJson()))));
    // The ingest's own limit, registered with the server: below it a report
    // is refused before it is read, and above the server's limit it is not
    // refused before the ingest can answer it.
  }), maxBodyBytes: ${crashes.ingestMaxBytes});
''';

  /// The symbols endpoint, for an application whose crash reports come to it.
  ///
  /// Not behind the authentication stage, for the reason the OAuth routes are
  /// not: the caller is a build machine presenting a bearer token of its own
  /// (DARTVEL_SYMBOLS_TOKEN), which the stage would read as an API key and
  /// refuse. With no token set the route answers 404 to everybody, so a
  /// backend that never opted in exposes nothing.
  static String _dvSymbolsRouteSource(DVCrashConfig crashes) => '''
  // Symbols for crash reports: dartvel.crashes.sink is dartvel.
  router.put(cfg.apiBasePath + core.DVSymbolEndpoints.pattern, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVSymbolEndpoints.put(req, _dartvelSymbolIngest ??= core.DVSymbolIngest(repository: _dartvelSymbolRepository()))), maxBodyBytes: core.DVSymbolIngest.defaultMaxFileBytes);
''';

  /// The OAuth provider's endpoints, for an application that declares
  /// `dartvel.platformApi.oauth`.
  ///
  /// Each runs on the request's tenant and none sits behind the
  /// authentication stage, because each authenticates its caller its own way.
  /// A method an endpoint does not serve is a 405 naming the ones it does --
  /// a code exchange sent as GET is refused rather than falling through to a
  /// 404 that reads as a wrong path -- and a CORS preflight is answered only
  /// where a browser-based client needs one.
  static String _dvOAuthRouteSource() => '''
  // dartvel.platformApi.oauth: this application is an OAuth 2.1 provider.
  router.get(cfg.apiBasePath + core.DVOAuthEndpoints.authorizePath, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVOAuthEndpoints.authorize(req)));
  router.post(cfg.apiBasePath + core.DVOAuthEndpoints.authorizePath, (dv.Request req) => core.dvWithRequestTenant(req, () async {
    // The consent answer is a state-changing POST from a signed-in person.
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVOAuthEndpoints.approve(req);
  }));
  router.any(cfg.apiBasePath + core.DVOAuthEndpoints.authorizePath, (dv.Request req) async => core.DVOAuthEndpoints.otherMethod(req, allow: 'GET, POST'));
  router.get(cfg.apiBasePath + core.DVOAuthEndpoints.authorizationRequestPath, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVOAuthEndpoints.authorizationRequest(req)));
  router.post(cfg.apiBasePath + core.DVOAuthEndpoints.tokenPath, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVOAuthEndpoints.token(req)));
  router.any(cfg.apiBasePath + core.DVOAuthEndpoints.tokenPath, (dv.Request req) async => core.DVOAuthEndpoints.otherMethod(req, allow: 'POST', crossOrigin: true));
  router.post(cfg.apiBasePath + core.DVOAuthEndpoints.introspectionPath, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVOAuthEndpoints.introspect(req)));
  router.any(cfg.apiBasePath + core.DVOAuthEndpoints.introspectionPath, (dv.Request req) async => core.DVOAuthEndpoints.otherMethod(req, allow: 'POST'));
  router.post(cfg.apiBasePath + core.DVOAuthEndpoints.revocationPath, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVOAuthEndpoints.revoke(req)));
  router.any(cfg.apiBasePath + core.DVOAuthEndpoints.revocationPath, (dv.Request req) async => core.DVOAuthEndpoints.otherMethod(req, allow: 'POST', crossOrigin: true));
  router.get(core.DVOAuthEndpoints.metadataPath, (dv.Request req) => core.DVOAuthEndpoints.metadata(req, apiBasePath: cfg.apiBasePath));
  router.any(core.DVOAuthEndpoints.metadataPath, (dv.Request req) async => core.DVOAuthEndpoints.otherMethod(req, allow: 'GET', crossOrigin: true));
''';

  /// The application's own sign-in endpoints, on every generated backend.
  ///
  /// Registered before any backend function, so a catch-all route cannot
  /// shadow them; a function declaring one of their exact paths stops the
  /// build instead. Each runs on the request's tenant. Sign-up, sign-in, the
  /// second factor and sign-out judge the session they are given themselves
  /// -- one waiting for its second factor is refused by the authentication
  /// stage, and it is the session those endpoints finish or end -- while the
  /// sessions endpoints run behind the stage and answer for the person it
  /// authenticated. Every POST is CSRF-checked, sign-in included: a login
  /// CSRF signs a victim's browser into the attacker's account.
  ///
  /// [api] is what `dartvel.auth` leaves served. An application with no
  /// accounts (`auth: false`) gets none of these routes, so each answers 404:
  /// the provider Studio signs in through is installed whenever there is a
  /// database, and before this a public sign-up opened an account on an
  /// application that has none. `auth.signUp: false` leaves sign-up out.
  static String _dvAuthRouteSource(AuthApi api) {
    if (!api.accounts) {
      return '  // dartvel.auth: false -- no accounts, so no auth endpoint is served.\n';
    }
    return '''
  // The application's own sign-in. Answers 503 naming DVAuthEndpoints.install
  // until the application installs its auth provider.
${api.signUp ? '''  router.post(cfg.apiBasePath + core.DVAuthEndpoints.signUpPath, (dv.Request req) => core.dvWithRequestTenant(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    // The sign-up form's honeypot, stamp and challenge: required of a browser.
    final dv.Response? spam = await core.DVFormProtection.guard(req, required: true, action: 'sign-up');
    if (spam != null) return spam;
    return core.DVAuthEndpoints.signUp(req);
  }));
''' : '  // dartvel.auth.signUp: false -- accounts are not opened here.\n'}  router.post(cfg.apiBasePath + core.DVAuthEndpoints.signInPath, (dv.Request req) => core.dvWithRequestTenant(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    // The sign-in form's proof, checked when it is sent; no minimum time,
    // because a password manager fills and submits in under a second.
    final dv.Response? spam = await core.DVFormProtection.guard(req, required: false, timing: false, action: 'sign-in');
    if (spam != null) return spam;
    return core.DVAuthEndpoints.signIn(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.secondFactorPath, (dv.Request req) => core.dvWithRequestTenant(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.secondFactor(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.signOutPath, (dv.Request req) => core.dvWithRequestTenant(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.signOut(req);
  }));
  // Confirming an address: the page the mailed link opens posts here, and a
  // person who lost the mail asks for another. Neither needs a session; both
  // answer 404 when dartvel.auth.emailVerification is off.
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.verifyEmailPath, (dv.Request req) => core.dvWithRequestTenant(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.verifyEmail(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.resendVerificationPath, (dv.Request req) => core.dvWithRequestTenant(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.resendVerification(req);
  }));
  // A forgotten password: ask for a link, and spend it with a new password.
  // Neither needs a session (the person cannot sign in); both answer 404 when
  // dartvel.auth.passwordReset is false.
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.forgotPasswordPath, (dv.Request req) => core.dvWithRequestTenant(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.forgotPassword(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.resetPasswordPath, (dv.Request req) => core.dvWithRequestTenant(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.resetPassword(req);
  }));
  // Sign-in with an external OAuth 2.0 provider the application registered
  // (DVExternalSignIn.register in a @DVBoot step): browser navigations, so
  // outside the API base path, where the callback URL registered with the
  // provider cannot move with it. GETs that change nothing on their own: the
  // callback signs in only with this browser's state cookie and a code the
  // provider issued for it. An id nobody registered is 404.
  router.get(core.DVExternalSignIn.listPath, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVExternalSignIn.list(req)));
  router.get(core.DVExternalSignIn.startPattern, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVExternalSignIn.start(req, Uri.decodeComponent(req.params['provider'] ?? ''))));
  router.get(core.DVExternalSignIn.callbackPattern, (dv.Request req) => core.dvWithRequestTenant(req, () => core.DVExternalSignIn.callback(req, Uri.decodeComponent(req.params['provider'] ?? ''))));
  router.get(cfg.apiBasePath + core.DVAuthEndpoints.sessionPath, (dv.Request req) => _dvStaged(req, () => core.DVAuthEndpoints.session(req)));
  router.get(cfg.apiBasePath + core.DVAuthEndpoints.sessionsPath, (dv.Request req) => _dvStaged(req, () => core.DVAuthEndpoints.sessions(req)));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.revokePath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.revoke(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.revokeOthersPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.revokeOthers(req);
  }));
  // The signed-in person's second factors: behind the stage, so a session
  // still waiting for its own second factor changes none of them.
  router.get(cfg.apiBasePath + core.DVAuthEndpoints.factorsPath, (dv.Request req) => _dvStaged(req, () => core.DVAuthEndpoints.factors(req)));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.totpPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.beginTotp(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.totpConfirmPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.confirmTotp(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.recoveryCodesPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.recoveryCodes(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.removeFactorPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.removeFactor(req);
  }));
  // The signed-in person's account: an address change that waits for the new
  // address, and deletion behind the password, the second factor and explicit
  // confirmation.
  router.get(cfg.apiBasePath + core.DVAuthEndpoints.accountPath, (dv.Request req) => _dvStaged(req, () => core.DVAuthEndpoints.account(req)));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.emailChangePath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.requestEmailChange(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.emailVerifyPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.verifyEmailChange(req);
  }));
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.deleteAccountPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.deleteAccount(req);
  }));
  // A password change, behind the current password and a fresh second factor;
  // it rotates this session and revokes every other one.
  router.post(cfg.apiBasePath + core.DVAuthEndpoints.passwordPath, (dv.Request req) => _dvStaged(req, () async {
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    return core.DVAuthEndpoints.changePassword(req);
  }));
''';
  }

  /// The paths [_dvAuthRouteSource] serves, below the API base path. Kept
  /// beside it: a function declaring one would be shadowed and never run.
  static const List<String> dvReservedAuthPaths = <String>[
    '/auth/sign-up',
    '/auth/sign-in',
    '/auth/second-factor',
    '/auth/sign-out',
    '/auth/session',
    '/auth/sessions',
    '/auth/sessions/revoke',
    '/auth/sessions/revoke-others',
    '/auth/factors',
    '/auth/factors/totp',
    '/auth/factors/totp/confirm',
    '/auth/factors/recovery-codes',
    '/auth/factors/remove',
    '/auth/account',
    '/auth/account/email',
    '/auth/account/email/verify',
    '/auth/account/delete',
    '/auth/account/password',
  ];

  static Future<void> generate({
    required String root,
    required String backendDir,
    required String pkgName,

    /// Accepted and not written anywhere. A build id in generated files
    /// rewrote every file on every build.
    String? buildId,
    required String backendHost,
    required int backendPort,
    required String apiBasePath,
  }) async {
    final backendOut = Directory(p.join(root, '.dart_tool'));
    final libClientDir = Directory(p.join(root, 'lib', 'dartvel_client'));
    final List<String> declaredModels = dvDeclaredModelNames(root);
    // dartvel.middleware (global list, groups) and the application's own
    // middleware, read before anything is written: a route naming a group or a
    // middleware nobody declared stops the build here.
    final DVMiddlewareConfig middlewareConfig = dvReadMiddlewareConfig(root);
    final List<_DVMiddlewareDefinition> middlewareDefinitions =
        _discoverMiddlewareDefinitions(root, backendDir);
    await _validateMiddlewareAnnotations(
      root,
      config: middlewareConfig,
      defined: <String>{for (final _DVMiddlewareDefinition d in middlewareDefinitions) d.name},
    );
    // dartvel.webhooks and the declared webhook events, read before anything
    // is written: a block the runtime could not honour (DV-WEBHOOK-009) or an
    // event the AsyncAPI document could not list (DV-WEBHOOK-010) stops here.
    final DVWebhooksConfig webhooks = _dvWebhooksConfig(root, pkgName);
    // dartvel.billing, read with the reader the server reads it with: a
    // block it refuses (DV-BILLING-001) stops here, before anything is
    // written.
    final DVBillingConfig? billing = _dvBillingConfig(root);
    final String backupConfiguration = _dvBackupConfiguration(root);
    // Module calls carried to the backend, refused here when one names no
    // policy (DV-MODULE-021), before anything is written.
    final List<DVModuleRpcRoute> moduleRpcRoutes = dvModuleRpcRoutes(root);
    final List<String> webhookEvents = discoverWebhookEvents(
      dvMergedLibSources(root, pkgName, backendDir),
    );
    backendOut.createSync(recursive: true);
    libClientDir.createSync(recursive: true);
    // One library per lowered function, numbered by position: a function
    // removed since the last generation must not leave a file behind that
    // the next one could be mistaken for.
    for (final FileSystemEntity stale in backendOut.listSync()) {
      if (stale is File &&
          RegExp(r'^dartvel_backend_(?:fn|mw)\d+\.g\.dart$')
              .hasMatch(p.basename(stale.path))) {
        stale.deleteSync();
      }
    }

    // The application's own middleware, each in a library of its own with its
    // source file's imports, as a backend function is.
    for (int j = 0; j < middlewareDefinitions.length; j++) {
      final _DVMiddlewareDefinition definition = middlewareDefinitions[j];
      File(p.join(backendOut.path, 'dartvel_backend_mw$j.g.dart'))
          .writeAsStringSync(
            _loweredFunctionLibrary(
              source: definition.source,
              sourcePath: definition.absolutePath,
              relative: definition.relative,
              packageName: pkgName,
              sourceImport: definition.importPath(pkgName),
              qualified: definition.qualified,
              function: definition.function(j),
              outDir: backendOut.path,
            ),
          );
    }

    // Backend routes (functions): the application's own, and every mounted
    // module whose functions this backend is the one that answers them.
    final List<_DVBackendFunctionFile> fnFiles = <_DVBackendFunctionFile>[
      ..._functionFilesIn(
        projectRoot: root,
        backendDir: backendDir,
        packageName: pkgName,
        owner: null,
      ),
      ..._moduleFunctionFiles(root),
    ];
    _refuseShadowedRoutes(fnFiles);

    final methodSet = {
      'get',
      'post',
      'put',
      'patch',
      'delete',
      'head',
      'options',
    };

    final backendImports = <String>[];
    final backendEntries = <Map<String, String>>[]; // {i, method, path}
    // The body of each background function a worker runs, filled in as the routes are written.
    final List<String> backgroundRegistrations = <String>[];

    for (var i = 0; i < fnFiles.length; i++) {
      final abs = fnFiles[i].file.path;
      // Relative to the project the file belongs to, which for a mounted
      // module is the module: its import and its route are its own, and
      // measuring either from the parent would name a package that does not
      // contain it and a path its client never asks for.
      final rel = fnFiles[i].relative;
      final pathRel = rel;
      // detect method from filename
      final base = p.basenameWithoutExtension(rel); // removes .dart
      final dot = base.lastIndexOf('.');
      // Allow filenames without explicit method suffix; default to POST
      var method = (dot != -1) ? base.substring(dot + 1).toLowerCase() : '';
      if (!methodSet.contains(method)) {
        method = 'post';
      }
      final importPath = rel.replaceFirst(
        RegExp(r'^lib/'),
        'package:${fnFiles[i].packageName}/',
      );
      final urlPath = RouteUtils.routeFromRel(pathRel, fnFiles[i].backendDir);
      // Detect typed function name from file (based on sanitized base name)
      final src = await File(abs).readAsString();
      final privateExpression = _privateBackendExpression(src, rel);
      final sourceSymbols = _topLevelPublicSourceSymbols(src);
      // Symbols that stayed in the source file are reached through its
      // import; the body itself moves into a generated library of its own.
      final String privateBodySource = privateExpression == null
          ? ''
          : (privateExpression.body.isBlock
                ? privateExpression.body.statements!
                : privateExpression.body.expression!);
      final qualifiedPrivateExpression = privateExpression == null
          ? ''
          : _qualifySourceSymbols(
              privateBodySource,
              _dvSourcePrefix,
              sourceSymbols,
            );
      if (privateExpression == null) {
        backendImports.add("import '$importPath' as f$i;");
      }
      // Prefer explicit handler(RequestType/Request) for compatibility
      // The body modifier has to be allowed for. `Future<T> f() async => v;`
      // is how most of these are written, and a pattern that goes straight
      // from the parameter list to `=>` does not match it -- so the function
      // was not found, the file fell through to the handler shape, and the
      // generated router called f0.handler on a file that has no handler.
      final regHandler = RegExp(
        r'^\s*(?:[A-Za-z_][\w<>, ?]*\s+)?handler\s*\(([^)]*)\)\s*'
        r'(?:async\*?|sync\*)?\s*(?:=>|\{)',
        multiLine: true,
      );
      // Only a handler that takes the request is one: the router calls it
      // with the request. `handler()` and `handler({name, email})` were
      // taken for raw handlers too, and the routes called `f0.handler(req)`,
      // which does not compile. Those fall through to the typed search below
      // and are called with their arguments.
      final RegExpMatch? handlerMatch = regHandler.firstMatch(src);
      final hasHandler =
          handlerMatch != null &&
          _takesOnlyTheRequest(handlerMatch.group(1) ?? '');
      final baseWhole = p.basenameWithoutExtension(rel); // e.g., hello.get
      final baseNameOnly = baseWhole.contains('.')
          ? baseWhole.substring(0, baseWhole.lastIndexOf('.'))
          : baseWhole; // hello or [id] or last_read_date_[date]
      final funcCandidate = baseNameOnly.replaceAll(
        RegExp(r'[^A-Za-z0-9_]'),
        '',
      );
      String typedName = '';
      String typedParams = '';
      String typedTypes = '';
      String tnamed = '0';
      String rtype = '';
      String invocation = '';
      // Whether the function's first parameter is a DVContext.
      //
      // The public API rules say such a parameter is injected and is not a
      // client-supplied argument. The generator had never heard of the type
      // -- DVContext appeared nowhere in the CLI -- so it was decoded from
      // the request like any other parameter: the client supplied the
      // context, and context.lifecycle.request threw for want of a signal
      // nothing built.
      bool injectsContext = false;
      var parameterIndex = 0;
      // Whether the caller may leave each parameter out, and the default the
      // function gives it, as the parameter list wrote them.
      final Map<String, Map<String, Object?>> parameterDetails = <String, Map<String, Object?>>{};
      ({bool optional, String? defaultSource}) pendingDetail = (optional: false, defaultSource: null);
      void detail(String n, bool optional, String? defaultSource) =>
          pendingDetail = (optional: optional, defaultSource: defaultSource);
      void collect(String n, String t) {
        final String bare = t.trim().replaceAll('?', '');
        if (parameterIndex == 0 &&
            (bare == 'DVContext' || bare.endsWith('.DVContext'))) {
          injectsContext = true;
          parameterIndex++;
          return;
        }
        parameterIndex++;
        parameterDetails[n] = <String, Object?>{
          'optional': pendingDetail.optional,
          if (pendingDetail.defaultSource != null) 'default': pendingDetail.defaultSource,
        };
        if (typedParams.isNotEmpty) {
          typedParams += ',';
          typedTypes += ',';
        }
        typedParams += n;
        typedTypes += t;
      }

      if (privateExpression != null) {
        typedName = privateExpression.publicName;
        rtype = privateExpression.returnType;
        invocation = 'bf$i.dvBackendFn$i';
        RouteUtils.extractParams(
          privateExpression.parameters,
          collect,
          onNamed: (v) => tnamed = v,
          onDetail: detail,
        );
        final String modifier = privateExpression.body.modifier == null
            ? ''
            : ' ${privateExpression.body.modifier}';
        // In a library of its own that imports what the source file imports.
        // Lowered into the routes file, which imports nothing of the
        // application's, the first jsonEncode, relative helper or `as` prefix
        // a body used stopped the whole backend compiling. With the source's
        // own imports the parameters and the body mean what they meant where
        // they were written, DVContext included. A block keeps its braces,
        // and `async` is kept: without it the function returns a value where
        // the route awaits a Future.
        final String function = privateExpression.body.isBlock
            ? '${privateExpression.returnType} dvBackendFn$i(${privateExpression.parameters})$modifier {\n$qualifiedPrivateExpression\n}'
            : '${privateExpression.returnType} dvBackendFn$i(${privateExpression.parameters})$modifier => $qualifiedPrivateExpression;';
        File(p.join(backendOut.path, 'dartvel_backend_fn$i.g.dart'))
            .writeAsStringSync(
              _loweredFunctionLibrary(
                source: src,
                sourcePath: abs,
                relative: rel,
                packageName: fnFiles[i].packageName,
                sourceImport: importPath,
                qualified: qualifiedPrivateExpression != privateBodySource,
                function: function,
                outDir: backendOut.path,
              ),
            );
        backendImports.add("import 'dartvel_backend_fn$i.g.dart' as bf$i;");
      } else {
        // 1) Try to find a function whose name matches the sanitized filename
        final regCandidate = RegExp(
          r'^\s*(?:[A-Za-z_][\w<>, ?]*\s+)?' +
              RegExp.escape(funcCandidate) +
              r'\s*\(([^)]*)\)\s*(?:async\*?|sync\*)?\s*(?:=>|\{)',
          multiLine: true,
        );
        final RegExpMatch? mm = regCandidate.firstMatch(src);
        // Try also to capture return type for typed API generation
        try {
          final regCandidateTyped = RegExp(
            r'^\s*([A-Za-z_][\w<>, ?]*)\s+' +
                RegExp.escape(funcCandidate) +
                r'\s*\(([^)]*)\)',
            multiLine: true,
          );
          final mt = regCandidateTyped.firstMatch(src);
          if (mt != null) {
            rtype = (mt.group(1) ?? '').trim();
          }
        } catch (_) {}

        if (mm != null) {
          typedName = funcCandidate;
          RouteUtils.extractParams(
            mm.group(1) ?? '',
            collect,
            onNamed: (v) => tnamed = v,
            onDetail: detail,
          );
        } else if (hasHandler) {
          // Defer to `handler(...)` style; leave untyped so router uses fN.handler
          typedName = '';
        } else {
          // 2) Fallback: detect the first top-level function declaration in the file (skip keywords)
          final regAnyFn = RegExp(
            r'^\s*(?:[A-Za-z_][\w<>, ?]*\s+)?([A-Za-z_]\w*)\s*\(([^)]*)\)\s*'
            r'(?:async\*?|sync\*)?\s*(?:=>|\{)',
            multiLine: true,
          );
          const reserved = {
            'if',
            'for',
            'while',
            'switch',
            'case',
            'default',
            'return',
            'try',
            'catch',
            'on',
            'do',
            'else',
          };
          for (final m2 in regAnyFn.allMatches(src)) {
            final name = (m2.group(1) ?? '').trim();
            if (name.isEmpty || reserved.contains(name)) continue;
            typedName = name;
            RouteUtils.extractParams(
              m2.group(2) ?? '',
              collect,
              onNamed: (v) => tnamed = v,
              onDetail: detail,
            );
            break;
          }
          // Fallback return type, if not captured yet
          if (rtype.isEmpty) {
            final regAnyTyped = RegExp(
              r'^\s*([A-Za-z_][\w<>, ?]*)?\s+([A-Za-z_]\w*)\s*\(([^)]*)\)\s*'
              r'(?:async\*?|sync\*)?\s*(?:=>|\{)',
              multiLine: true,
            );
            final m = regAnyTyped.firstMatch(src);
            if (m != null) rtype = (m.group(1) ?? 'dynamic').trim();
          }
        }
        if (typedName.isNotEmpty) {
          invocation = 'f$i.$typedName';
        }
      }
      if (dvReservedAuthPaths.contains(urlPath)) {
        throw StateError(
          '$rel declares ${method.toUpperCase()} '
          '$urlPath, which the generated backend serves for signing in. The '
          'function would never run. Move it, or install your provider with '
          'DVAuthEndpoints.install and use the generated endpoint.',
        );
      }
      final DVRawPath raw = dvRawPathFromSource(src, rel: rel);
      if (raw.rawPathSuffix != null &&
          dvReservedAuthPaths.contains('$urlPath${raw.rawPathSuffix}')) {
        throw StateError(
          '$rel declares ${method.toUpperCase()} '
          '$urlPath${raw.rawPathSuffix}, which the generated backend serves '
          'for signing in. The function would never run. Choose another '
          'rawPathSuffix.',
        );
      }
      // The rules the function declares for its inputs, refused here when they
      // name an input it does not have.
      final DVFunctionValidation validation = dvBackendValidationFromSource(
        src,
        rel: rel,
        parameters: typedParams.isEmpty ? const <String>[] : typedParams.split(','),
      );
      // Whether the function runs in the request or on a worker, refused here
      // when it asks for something the build cannot give.
      final List<String> declaredTypes = RouteUtils.splitTopLevel(typedTypes);
      final DVBackgroundOptions backgroundOptions = dvBackgroundOptionsFromSource(
        src,
        rel: rel,
        returnType: rtype,
        raw: typedName.isEmpty ||
            (declaredTypes.length == 1 &&
                !tnamed.contains('1') &&
                const <String>['Request', 'RequestType', 'dv.Request', 'core.Request']
                    .contains(declaredTypes.first.trim())),
        parameterTypes: declaredTypes,
      );
      // Whether the call is kept on the device when the server cannot be
      // reached, refused here when it could not be.
      final bool offlineFunction = dvOfflineFunctionFromSource(
        src,
        rel: rel,
        method: method,
        returnType: rtype,
        raw: typedName.isEmpty ||
            (declaredTypes.length == 1 &&
                !tnamed.contains('1') &&
                const <String>['Request', 'RequestType', 'dv.Request', 'core.Request']
                    .contains(declaredTypes.first.trim())),
        parameterTypes: declaredTypes,
      );
      // The generated client function takes its own query, body and headers
      // arguments; a parameter with one of those names would be declared
      // twice there, and the compile error would point into a generated file.
      for (final String reserved in const <String>['query', 'body', 'headers']) {
        if (typedParams.split(',').map((String n) => n.trim()).contains(reserved)) {
          throw StateError(
            '$rel: the parameter "$reserved" of $typedName clashes with the '
            'generated client\'s own "$reserved" argument. Rename the parameter '
            '(for example to "${reserved}Text").',
          );
        }
      }
      backendEntries.add({
        'i': '$i',
        'method': method,
        'path': urlPath,
        // The module this function came from, so the route answers not found
        // while that module is switched off.
        'owner': fnFiles[i].owner ?? '',
        // Where the function is served when that is not its generated path:
        // rawPath outside the API base path, rawPathSuffix after the
        // generated path. The generated path still names the client function.
        'rawPath': raw.rawPath ?? '',
        'rawPathSuffix': raw.rawPathSuffix ?? '',
        'typed': typedName,
        'tparams': typedParams,
        'ttypes': typedTypes,
        'tmeta': jsonEncode(parameterDetails),
        'tnamed': tnamed,
        'rtype': rtype,
        'src': src,
        'invocation': invocation,
        // The policy the function declares. Read here so the handler can
        // refuse before it runs: the specification asks backend functions to
        // enforce policies even if the UI guard is bypassed, and until now
        // neither side enforced anything.
        'policy': dvBackendPolicyFromSource(src) ?? '',
        // Whether that policy is a quoted Resource.action the registry
        // answers, rather than a name only the application's decide can.
        'policyAction': dvBackendPolicyIsAction(src) ? '1' : '0',
        // The second factor the function declares, as the expression the
        // gate evaluates. An mfa: this cannot read stops the build.
        'mfa':
            dvMfaFromSource(src, annotation: 'DVBackendFunction', rel: rel) ??
            '',
        // Where it was declared, for a refusal that has to name the file.
        'rel': rel,
        // And where that is on disk, in which package, so the client can
        // import the types the function names from the files that declare
        // them.
        'abs': abs,
        'pkg': fnFiles[i].packageName,
        // The middleware the function declares, in declaration order. Read
        // here for the same reason: @DVUseMiddleware had one reader in the
        // repository and it was a spelling check, so nineteen keys were
        // accepted and dropped.
        'middleware': dvMiddlewareKeysFromSource(src, config: middlewareConfig, backend: true).join(' '),
        // Whether to build a DVContext and pass it first.
        'ctx': injectsContext ? '1' : '0',
        // What it declares for the validation of its inputs, as source.
        'valRules': validation.rules,
        'valMessages': validation.messages,
        'valAttributes': validation.attributes,
        // Background: the call goes on the queue and a worker runs it.
        'bg': backgroundOptions.background ? '1' : '',
        'bgDurable': backgroundOptions.durable ? '1' : '',
        'bgRetries': '${backgroundOptions.retries}',
        'bgQueue': backgroundOptions.queue ?? '',
        'bgBackoff': backgroundOptions.backoff ?? '',
        'bgTimeout': backgroundOptions.timeout ?? '',
        // offline: true -- the route answers an idempotency key once.
        'offline': offlineFunction ? '1' : '',
        // formProof: whether a call must carry a Dartvel form's signed proof.
        'formProof': dvFormCheckFromSource(src, rel: rel, rawExposure: (raw.rawPath ?? raw.rawPathSuffix) != null),
      });
    }

    // Two functions served at one address. A raw path can land on another
    // function's, and one router answers with only one of them: the other is
    // a 404, or someone else's answer.
    final Map<String, String> servedAt = <String, String>{};
    for (final Map<String, String> e in backendEntries) {
      final String served = (e['rawPath'] ?? '').isNotEmpty
          ? e['rawPath']!
          : '<api>${e['path']}${e['rawPathSuffix'] ?? ''}';
      final String key = '${e['method']!.toUpperCase()} $served';
      final String? first = servedAt[key];
      if (first != null) {
        throw StateError(
          'dartvel: ${e['rel']} and $first are both served at $key. Change '
          'one rawPath or rawPathSuffix.',
        );
      }
      servedAt[key] = e['rel'] ?? '';
    }

    // @DVPolicy classes in the application and the modules it merges: which
    // ones the server can load, and whether each route's declared action is
    // answered by one of them. Refused here rather than left to the request,
    // where a route whose policy nobody wrote could only refuse everybody --
    // or, with an application decide that says yes, nobody.
    final List<_DVFoundPolicy> policies = await _discoverPolicies(
      root: root,
      pkgName: pkgName,
      backendDir: backendDir,
    );
    _refuseUnanswerableRoutePolicies(backendEntries, policies);
    // The application middleware a route names, each of which must be
    // defined before the first request, as a route's policy must be.
    final List<String> middlewareNames = <String>{
      for (final Map<String, String> e in backendEntries)
        for (final String token in (e['middleware'] ?? '').split(' '))
          if (token.isNotEmpty &&
              !dvMiddlewareKeysAll.contains(DVMiddlewareToken.parse(token).name))
            DVMiddlewareToken.parse(token).name,
    }.toList()..sort();
    // Nothing is emitted for an application that defines and uses none, so
    // its generated router is the one it had.
    final List<String> middlewareImports = <String>[
      for (int j = 0; j < middlewareDefinitions.length; j++)
        "import 'dartvel_backend_mw$j.g.dart' as mw$j;",
    ];
    final String middlewareRegistration = middlewareDefinitions.isEmpty
        ? ''
        : 'bool _dvMiddlewareRegistered = false;\n\n'
              "/// Registers the application's own middleware once, however many routers are\n"
              '/// built.\n'
              'void _dvRegisterApplicationMiddleware() {\n'
              '  if (_dvMiddlewareRegistered) return;\n'
              '  _dvMiddlewareRegistered = true;\n'
              '${<String>[for (int j = 0; j < middlewareDefinitions.length; j++) "  core.DVMiddlewareRegistry.define(\'${middlewareDefinitions[j].name}\', mw$j.dvMiddlewareFn$j);"].join('\n')}\n'
              '}\n\n';
    final String middlewareVerification =
        (middlewareDefinitions.isEmpty ? '' : '\n  _dvRegisterApplicationMiddleware();') +
        (middlewareNames.isEmpty
            ? ''
            : "\n  core.DVMiddlewareRegistry.verifyDefined(const <String>[${middlewareNames.map((String n) => "'$n'").join(', ')}]);");
    final List<String> routeActions = <String>{
      for (final Map<String, String> e in backendEntries)
        if (e['policyAction'] == '1') e['policy']!,
    }.toList()..sort();
    File(p.join(libClientDir.path, 'backend_policies.g.dart'))
        .writeAsStringSync(
          _registrationsSource(
            library: 'dartvel_client_backend_policies',
            function: 'dartvelRegisterBackendPolicies',
            registration: 'registerDeclared',
            withResources: true,
            policies: <_DVFoundPolicy>[
              for (final _DVFoundPolicy found in policies)
                if (found.clientOnlyBecause == null) found,
            ],
          ),
        );
    for (final _DVFoundPolicy found in policies) {
      if (found.clientOnlyBecause == null) continue;
      stderr.writeln(
        'dartvel: @DVPolicy(${found.policy.resource}) '
        '${found.policy.className} in ${found.shownPath} is registered in the '
        'client only: that file reaches Flutter through '
        '${found.clientOnlyBecause}. The generated server cannot import it, so '
        'it answers ${found.policy.resource}\'s actions by default-deny; write '
        'the policy against dartvel_core, without the generated client, to '
        'enforce it on the server.',
      );
    }

    // OpenAPI: derived entirely from the discovered functions, per the spec's
    // "no manual openapi configs" rule. Written into the client so apps can
    // read it, and served by the generated backend at /openapi.json.
    final pubspecVersion = () {
      final pubspecFile = File(p.join(root, 'pubspec.yaml'));
      if (!pubspecFile.existsSync()) return '0.0.0';
      final parsed = loadYaml(pubspecFile.readAsStringSync());
      return parsed is YamlMap ? '${parsed['version'] ?? '0.0.0'}' : '0.0.0';
    }();
    final openApiDocument = buildOpenApiDocument(
      title: pkgName,
      version: pubspecVersion,
      apiBasePath: apiBasePath,
      operations: <OpenApiOperation>[
        for (final e in backendEntries)
          OpenApiOperation(
            method: e['method']!,
            path: (e['rawPath'] ?? '').isNotEmpty
                ? e['rawPath']!
                : '${e['path']!}${e['rawPathSuffix'] ?? ''}',
            outsideApiBase: (e['rawPath'] ?? '').isNotEmpty,
            name: e['typed'] ?? '',
            parameterNames: (e['tparams'] ?? '')
                .split(',')
                .where((String s) => s.isNotEmpty)
                .toList(),
            parameterTypes: RouteUtils.splitTopLevel(e['ttypes'] ?? '')
                .where((String s) => s.isNotEmpty)
                .toList(),
            returnType: e['rtype'] ?? '',
          ),
      ],
    );
    final openApiJson = encodeOpenApiDocument(openApiDocument);
    // The models' tables, as the model generator wrote them down, for the
    // server to make on SQLite before it serves. Carried in the generated
    // source because a compiled server has no project beside it to read.
    // With the tables of every mounted module that shares this database.
    final String schemaTablesJson = jsonEncode(dvServerSchemaTables(root));
    // AsyncAPI: the outbound webhook events, from the same DVWebhookEvent
    // declarations DV.Webhooks.emit refuses to send without, in the envelope
    // and with the signature dartvel.webhooks selects. Written into the
    // client and served at /asyncapi.json, as OpenAPI is.
    final String asyncApiJson = encodeAsyncApiDocument(
      buildAsyncApiDocument(
        title: pkgName,
        version: pubspecVersion,
        events: webhookEvents,
        config: webhooks,
      ),
    );
    File(p.join(libClientDir.path, 'asyncapi.g.dart')).writeAsStringSync('''
// GENERATED – do not edit.
library dartvel_client_asyncapi;

/// The generated AsyncAPI 3.0 document for the webhook events this
/// application sends, as JSON. Served by the generated backend at
/// `<apiBasePath>/asyncapi.json`.
const String dartvelAsyncApiJson = r\'\'\'
$asyncApiJson\'\'\';
''');
    final String webhooksConfiguration = _dvWebhooksConfiguration(webhooks);
    final String billingConfiguration = _dvBillingConfiguration(billing);
    File(p.join(libClientDir.path, 'openapi.g.dart')).writeAsStringSync('''
// GENERATED – do not edit.
library dartvel_client_openapi;

/// The generated OpenAPI 3.1 document for this application's backend
/// functions, as JSON. Served by the generated backend at
/// `<apiBasePath>/openapi.json`.
const String dartvelOpenApiJson = r\'\'\'
$openApiJson\'\'\';
''');

    // The Content-Security-Policy this application sends, handed to the
    // runtime where the server starts. Emitted only when the project set
    // one: a route declaring the key without it never gets this far, because
    // the middleware validator refuses that build.
    // dartvel.server: the CORS policy this application answers with and
    // whether responses are compressed. Both are decided once, where the
    // server starts, which is why declaring either as a route middleware is
    // refused -- and until now the refusal pointed at a serve call the
    // application does not write.
    // dartvel.seo.favicon: what a model page wears when neither the model
    // nor its module named one. Null emits null, which leaves the shell's.
    final String? seoFavicon = _dvSeoFavicon(root);
    final String applicationFavicon = seoFavicon == null
        ? 'null'
        : "'${esc(seoFavicon)}'";
    final DVServerOptions server = dvServerOptions(root);
    // dartvel.api.graphql: the budgets, introspection policy and
    // persisted-query mode /graphql answers under, installed in
    // buildBackendRouter so a mounted router gets them too. Nothing is
    // emitted when the project declares none, which leaves whatever the
    // application set on DVGraphQL in code.
    final DVGraphQLApiOptions? graphqlOptions = dvGraphQLApiOptions(root);
    // dartvel.crashes, with the runtime's own parser: whether this backend
    // serves the crash endpoint, and what it accepts there.
    final DVCrashConfig crashes = _dvCrashConfig(root);
    final bool servesCrashes = crashes.sink == DVCrashSinkChoice.dartvel;
    // dartvel.analytics.interactions: whether this backend counts its pages'
    // interactions, and how long it keeps them.
    final DVInteractionSettings? interactions = _dvInteractionSettings(root);
    // dartvel.logging: whether this backend receives its devices' records.
    final DVLogConfig logging = _dvLogConfig(root);
    // dartvel.openTelemetry: embedded as the build read it, so the server
    // installs export with no code; OTEL_* on the deployment wins over it.
    final String openTelemetryDeclaration = jsonEncode(jsonEncode(
            _dvOpenTelemetryConfig(root, pkgName).toDeclaration()))
        .replaceAll(r'$', r'\$');
    final bool servesClientLogs = logging.ship;
    // dartvel.dataApi: the model data API opened to other sites and apps.
    // Off, nothing of it is generated: /_dartvel/data serves Studio's models
    // as it always has, and /api/v1 is a path like any other.
    final DVDataApiConfig dataApi = _dvDataApiConfig(root);
    final String dataApiDeclaration = jsonEncode(jsonEncode(dataApi.toPubspec()))
        .replaceAll(r'$', r'\$');
    // dartvel.forms: the spam protection every form has, embedded as the
    // build read it. A block Dartvel cannot honour, or a captcha secret
    // written out, fails the build here.
    final String formsDeclaration = jsonEncode(jsonEncode(_dvFormsConfig(root).toPubspec()))
        .replaceAll(r'$', r'\$');
    // dartvel.smsCode: how a texted one-time code is written, embedded as
    // the build read it. A block Dartvel cannot honour fails the build here.
    final String smsCodeDeclaration = jsonEncode(jsonEncode(_dvSmsCodeConfig(root).toPubspec()))
        .replaceAll(r'$', r'\$');
    // dartvel.purchases: the device's purchase calls and the stores'
    // notifications. Absent, nothing is registered and the routes 404.
    final bool servesPurchases = _dvServesPurchases(root);
    // The release a server's crash report names: the pubspec version, as the
    // client's does, so one release's reports from both ends group together.
    final String crashRelease = _dvCrashRelease(root);
    // dartvel.capture, carried into the server as the build checked it. The
    // server configures capture where it declares destinations or a data
    // model is captured, so a captured model's log is pruned to a retention
    // even with no destination.
    final DVCaptureConfig? capture = _dvCaptureConfig(root);
    final String captureDeclaration = capture == null
        ? 'null'
        : jsonEncode(jsonEncode(capture.toJson())).replaceAll(r'$', r'\$');
    // dartvel.platformApi: whether every route authenticates API keys and
    // OAuth tokens, and whether this backend is an OAuth provider. Read with
    // the parser the registry is generated from.
    final DVPlatformApiConfig? platformApi = () {
      final File pubspec = File(p.join(root, 'pubspec.yaml'));
      if (!pubspec.existsSync()) return null;
      final Object? doc = loadYaml(pubspec.readAsStringSync());
      final Object? dartvel = doc is Map ? doc['dartvel'] : null;
      return dartvel is Map ? PlatformApiGenerator.read(dartvel) : null;
    }();
    // dartvel.auth: which of the application's own auth endpoints are
    // served. auth: false (no accounts) serves none of them, and
    // auth.signUp: false no sign-up; read by the reader the client's pages
    // are, so a page and the endpoint it posts to cannot disagree.
    final AuthApi authApi = () {
      final File pubspec = File(p.join(root, 'pubspec.yaml'));
      if (!pubspec.existsSync()) return const AuthApi();
      final Object? doc = loadYaml(pubspec.readAsStringSync());
      final Object? dartvel = doc is Map ? doc['dartvel'] : null;
      return dartvel is Map ? AccountGenerator.readApi(dartvel) : const AuthApi();
    }();
    // dartvel.telegram: install the Telegram sign-in provider. Refused here,
    // as the client generator refuses it, when it names a server secret.
    final Object? telegramSection = () {
      final File pubspec = File(p.join(root, 'pubspec.yaml'));
      if (!pubspec.existsSync()) return null;
      final Object? doc = loadYaml(pubspec.readAsStringSync());
      final Object? dartvel = doc is Map ? doc['dartvel'] : null;
      return dartvel is Map ? dartvel['telegram'] : null;
    }();
    // The runtime package that supplies the sign-in provider for a configured
    // section (the Telegram runtime is a paid package). A section nobody
    // supplies a provider for is refused, not skipped into a server that
    // signs nobody in.
    final bool telegram = telegramSection != null;
    if (telegram) dvReadRuntimeSection('telegram', telegramSection);
    final DVRuntimePackage? telegramProvider = !telegram
        ? null
        : dvRuntimePackages(root)
              .where(
                (DVRuntimePackage package) =>
                    package.serverImport != null &&
                    package.authProviders.containsKey('telegram'),
              )
              .firstOrNull;
    if (telegram && !authApi.accounts) {
      // Telegram sign-in is an account: it signs in through the endpoints
      // auth: false removes.
      throw const FormatException('pubspec.yaml sets dartvel.telegram and '
          'dartvel.auth: false. Telegram sign-in needs accounts; remove one.');
    }
    if (telegram && telegramProvider == null) {
      throw FormatException(
        dvRuntimeRefusal(
          'telegram',
          because: 'pubspec.yaml sets dartvel.telegram',
        ),
      );
    }
    final bool authenticates = platformApi != null;
    // dartvel.hosts and dartvel.auth: which of the application's hosts share
    // one browser session. A domain that is a public suffix, or not a parent
    // of every host, is refused here, before anything is built.
    final String sessionScopeSource = _dvSessionScopeSource(root);
    final bool studioOff = _dvStudioDeclaredOff(root);
    final String? corsSource = server.corsSource;
    final String corsConstant = corsSource ?? 'null';
    final String compressionLiteral = server.compression ? 'true' : 'false';
    // dartvel.tenancy: which isolation strategy, where the tenant is read
    // from, and whether a request naming none is refused. Emitted where the
    // server starts, which is the only place an application has that runs
    // before anything is served.
    final String tenancyConfiguration = _dvTenancyConfiguration(root);
    // dartvel.cache: the store DV.Cache keeps its entries in, opened by
    // every role before it serves, works or ticks anything.
    final String cacheInstaller = _dvCacheInstaller(root);
    // dartvel.sync: how model changes and presence reach the other instances.
    final String syncInstaller = _dvSyncInstaller(root);
    // dartvel.sessions: where the sessions that authenticate every route live.
    final String sessionStoreOpener = _dvSessionStoreOpener(root);
    final String? csp = _dvContentSecurityPolicy(root);
    // shorebird.yaml: a base_url naming anything but Shorebird's service
    // says the patches come from this application's own server.
    final String? patchSourcePrefix = dvPatchSourcePrefix(root);
    final String patchSourceLiteral = patchSourcePrefix == null
        ? 'null'
        : "'${esc(patchSourcePrefix)}'";
    final String cspAssignment = csp == null
        ? ''
        : "\n  core.DVMiddlewareSettings.contentSecurityPolicy = "
              "'${esc(csp)}';";
    // dartvel.security.pageCsp: the policy sent with the server's own pages,
    // its 'inline-scripts' source filled in per page by serve().
    // With the origins each mounted module's own scripts need, so mounting
    // one that loads an analytics tag is not also a policy to edit by hand.
    // Only into a policy the application declared: none is invented.
    final String? pageCsp = pageContentSecurityPolicyFor(root);
    final String pageCspLiteral = pageCsp == null ? 'null' : "'${esc(pageCsp)}'";

    // Every mounted module's models, for Studio beside the application's:
    // embedded and backend-only modules, whose data this backend serves, and
    // only once the module's own client is generated.
    final List<(String, String)> studioModules = <(String, String)>[
      for (final (int i, DVModuleMount mount) in dvDiscoverModuleMounts(
        root,
      ).indexed)
        if (mount.mounted &&
            (mount.deployment == DVModuleDeployment.embedded ||
                mount.deployment == DVModuleDeployment.backendOnly) &&
            File(
              p.join(
                root,
                mount.sourcePath,
                'lib',
                'dartvel_client',
                'model_pages.g.dart',
              ),
            ).existsSync())
          (mount.packageName, 'dvStudioModule$i'),
    ];
    // The @DVBoot functions this server runs: every one whose entries
    // include the server and whose file a pure-Dart process can load. One
    // that asks for the server from a file importing Flutter is refused.
    final List<DVBootHook> serverBoot = <DVBootHook>[];
    for (final DVBootHook hook in ClientGenerator.bootHooks(root: root, pkgName: pkgName, aliasPrefix: 'boot')) {
      if (hook.uiBound) {
        if (hook.entries.contains('server')) {
          throw StateError('DV-RUN-008: the @DVBoot function in ${hook.rel} names the server entry, but its file imports Flutter, which a server cannot load. Move it to a file that imports only package:dartvel_core.');
        }
        continue;
      }
      if (hook.runsIn('server')) serverBoot.add(hook);
    }
    File(p.join(backendOut.path, 'dartvel_backend_boot.g.dart')).writeAsStringSync('''
// GENERATED – do not edit.
// ignore_for_file: unused_import
import 'package:dartvel_core/dartvel.dart' as core;
import 'package:dartvel_core/framework.dart' as framework;
${(serverBoot.expand((DVBootHook hook) => hook.imports).toSet().toList()..sort()).join('\n')}

/// The @DVBoot functions this server runs, in path then declaration order.
final List<framework.DVBootStep> dartvelBootSteps = <framework.DVBootStep>[
${serverBoot.map((DVBootHook hook) => '  ${hook.step},').join('\n')}
];
''');
    // An application's own request-time page data: route patterns and the
    // functions that resolve them, in lib/<backend>/page_data/index.dart.
    // That file is compiled into the server, so it must not import Flutter.
    final File pageHooks = File(p.join(root, backendDir, 'page_data', 'index.dart'));
    final String? pageHooksImport = pageHooks.existsSync()
        ? "import 'package:$pkgName/${p.relative(pageHooks.path, from: p.join(root, 'lib')).replaceAll(r'\\', '/')}' as app_page_data;"
        : null;
    // models_server.g.dart registers every model; the server registers them
    // once, however many times its router is built.
    final bool serverModels = File(p.join(root, 'lib', 'dartvel_client', 'models_server.g.dart')).existsSync() &&
        File(p.join(root, 'lib', 'dartvel_client', 'models_server.g.dart')).readAsStringSync().contains('void registerDartvelModels(');
    // A mounted module's models register on this server too: their rules,
    // codecs and probes, without which Studio and the data API could not
    // hold a module's records to the rules its models declare.
    final List<(String, String)> moduleServerModels = <(String, String)>[
      for (final (int i, DVModuleMount mount) in dvDiscoverModuleMounts(root).indexed)
        if (studioModules.contains((mount.packageName, 'dvStudioModule$i')) &&
            (File(p.join(root, mount.sourcePath, 'lib', 'dartvel_client', 'models_server.g.dart'))
                    .existsSync() &&
                File(p.join(root, mount.sourcePath, 'lib', 'dartvel_client', 'models_server.g.dart'))
                    .readAsStringSync()
                    .contains('void registerDartvelModels(')))
          (mount.packageName, 'dvServerModule$i'),
    ];
    if (pageHooksImport != null && RegExp(r'''import\s+['"]package:flutter/''').hasMatch(pageHooks.readAsStringSync())) {
      throw StateError('DV-PAGE-010: ${p.relative(pageHooks.path, from: root)} imports Flutter, but it is compiled into the server. Read data with package:dartvel_core and the generated server models only.');
    }
    // Each embedded module's own request-time page data, under its mount:
    // (module id, mount, import alias). The module writes its resolvers
    // against its own addresses; dvMountedPageData puts them where the
    // parent serves its pages.
    final List<(String, String, String)> modulePageHooks = <(String, String, String)>[];
    final List<String> modulePageHookImports = <String>[];
    // The pages written after the build each page_data adds to /sitemap.xml
    // (`dartvelSitemapEntries`), a module's under its mount.
    final List<String> sitemapSources = <String>[];
    for (final (int i, DVModuleMount mount) in dvDiscoverModuleMounts(root).indexed) {
      if (!mount.mounted || mount.deployment != DVModuleDeployment.embedded) continue;
      final String projectRoot = p.join(root, mount.sourcePath);
      final String moduleBackend = dvProjectBackendDir(projectRoot);
      final File hooks = File(p.join(projectRoot, moduleBackend, 'page_data', 'index.dart'));
      if (!hooks.existsSync()) continue;
      if (RegExp(r'''import\s+['"]package:flutter/''').hasMatch(hooks.readAsStringSync())) {
        throw StateError('DV-PAGE-010: module ${mount.id}: ${p.relative(hooks.path, from: projectRoot)} imports Flutter, but it is compiled into the server. Read data with package:dartvel_core and the generated server models only.');
      }
      final String alias = 'module_page_data$i';
      modulePageHookImports.add(
        "import 'package:${mount.packageName}/${p.relative(hooks.path, from: p.join(projectRoot, 'lib')).replaceAll(r'\\', '/')}' as $alias;",
      );
      modulePageHooks.add((mount.id, mount.mount, alias));
      if (_dvDeclaresSitemapEntries(hooks.readAsStringSync())) {
        sitemapSources.add("core.dvMountedSitemap('${mount.id}', '${mount.mount}', $alias.dartvelSitemapEntries)");
      }
    }
    if (pageHooksImport != null && _dvDeclaresSitemapEntries(pageHooks.readAsStringSync())) {
      sitemapSources.add('app_page_data.dartvelSitemapEntries');
    }
    // The application's and every module's resolvers, as the one map
    // dvRoutePageResolver takes; the application's last, so a page it wrote
    // at a module's address is the one it meant. Null when there are none.
    final String? routePageDataMap = pageHooksImport == null && modulePageHooks.isEmpty
        ? null
        : modulePageHooks.isEmpty
            ? 'app_page_data.dartvelRoutePageData'
            : '<String, core.DVPageDataResolver>{${modulePageHooks.map(((String, String, String) m) => "...core.dvMountedPageData('${m.$1}', '${m.$2}', ${m.$3}.dartvelRoutePageData)").join(', ')}${pageHooksImport == null ? '' : ', ...app_page_data.dartvelRoutePageData'}}';
    // The application's own classes the functions take as parameters, with
    // the alias each is imported under, so a route can decode the argument
    // with the class's fromJson.
    final Map<String, Map<String, String>> parameterClassAliases =
        <String, Map<String, String>>{};
    final Set<String> parameterClassImports = <String>{};
    for (final Map<String, String> entry in backendEntries) {
      final String abs = entry['abs'] ?? '';
      final String rel = entry['rel'] ?? '';
      if (abs.isEmpty || rel.isEmpty) continue;
      final String pkg = entry['pkg'] ?? pkgName;
      final Map<String, String> classes = dvBackendParameterClassImports(
        source: entry['src'] ?? '',
        sourcePath: abs,
        selfImport: rel.replaceFirst(RegExp(r'^lib/'), 'package:$pkg/'),
        projectRoot: abs.substring(0, abs.length - rel.length),
        packageName: pkg,
        types: RouteUtils.splitTopLevel(entry['ttypes'] ?? ''),
        alreadyDecoded: declaredModels.toSet(),
      );
      if (classes.isEmpty) continue;
      final Map<String, String> aliases = <String, String>{};
      var aliasIndex = 0;
      classes.forEach((String name, String uri) {
        final String alias = 'dvp${entry['i']}_${aliasIndex++}';
        aliases[name] = alias;
        parameterClassImports.add("import '$uri' as $alias;");
      });
      parameterClassAliases[entry['i']!] = aliases;
    }
    final backendRoutes =
        '''
// GENERATED – do not edit.
// ignore_for_file: unused_element
import 'dart:async';
import 'dart:convert' as conv;
import 'dart:io';
import 'dart:typed_data';
import 'package:dartvel_core/dartvel.dart' as core;
import 'package:dartvel_core/dv.dart' as dvapi;
// The replay route's handler, which applies writes a device made offline.
// It is deliberately not in the barrel an application imports: only the
// generated backend should be able to hand a table writes from outside.
import 'package:dartvel_core/framework.dart' as framework;
import 'package:dartvel_shelf/dartvel_shelf.dart' as dv;
${telegramProvider?.serverImport == null ? '' : "import '${telegramProvider!.serverImport}' as ${telegramProvider.name};\n"}${servesCrashes ? "import 'package:dartvel_shelf/symbols.dart' as symbols;\n" : ''}import 'package:mime/mime.dart';
import 'dartvel_backend.g.dart' as cfg;
import 'dartvel_backend_boot.g.dart' as boot;
import 'package:$pkgName/dartvel_client/model_pages.g.dart' show dartvelModelPages, dartvelStudioModels;
${pageHooksImport ?? ''}
${modulePageHookImports.join('\n')}
${serverModels ? "import 'package:$pkgName/dartvel_client/models_server.g.dart' as dv_server_models;" : ''}
${moduleServerModels.map(((String, String) m) => "import 'package:${m.$1}/dartvel_client/models_server.g.dart' as ${m.$2} show registerDartvelModels;\n").join()}${studioModules.map(((String, String) m) => "import 'package:${m.$1}/dartvel_client/model_pages.g.dart' as ${m.$2} show dartvelStudioModels;\n").join()}import 'package:$pkgName/dartvel_client/modules_data.g.dart' show registerDartvelModules;
import 'package:$pkgName/dartvel_client/studio_documents.g.dart' show dartvelStudioDocuments;
import 'package:$pkgName/dartvel_client/schedules.g.dart' show dartvelBackendCronEntries, dartvelStartBackendSchedules;
import 'package:$pkgName/dartvel_client/ai_tools.g.dart' show registerDartvelAITools;
import 'package:$pkgName/dartvel_client/analytics.g.dart' show configureDartvelAnalytics;
import 'package:$pkgName/dartvel_client/http.g.dart' show configureDartvelHttp;
import 'package:$pkgName/dartvel_client/account.g.dart' show configureDartvelBackendAccounts, configureDartvelBackendLimits, configureDartvelBackendSigning, dartvelStartAccountDeletionSweep, dartvelVelocityStore;
import 'package:$pkgName/dartvel_client/privacy.g.dart' show configureDartvelBackendPrivacy;
import 'package:$pkgName/dartvel_client/jobs.g.dart' show dartvelClientOnlyJobHandlers, registerDartvelJobs;
import 'package:$pkgName/dartvel_client/backend_policies.g.dart' show dartvelRegisterBackendPolicies, dartvelOfflineResources;
${authenticates ? "import 'package:$pkgName/dartvel_client/platform_api.g.dart' show dartvelPlatformApi;\n" : ''}${backendImports.join('\n')}${middlewareImports.isEmpty ? '' : '\n${middlewareImports.join('\n')}'}
${parameterClassImports.join('\n')}
${declaredModels.isEmpty ? '' : "import 'package:$pkgName/dartvel_client/models.g.dart';\n"}${dvModuleRpcImports(moduleRpcRoutes)}

// The generated OpenAPI document, served at cfg.apiBasePath + '/openapi.json'.
const String _dvOpenApiJson = r\'\'\'
$openApiJson\'\'\';

// The generated AsyncAPI document, served at cfg.apiBasePath + '/asyncapi.json'.
const String _dvAsyncApiJson = r\'\'\'
$asyncApiJson\'\'\';

// The generated models' tables: each statement and its columns.
const String _dvSchemaTablesJson = r\'\'\'
$schemaTablesJson\'\'\';

/// dartvel.capture as the build checked it, or null where the pubspec
/// declares none.
const String? _dvCaptureDeclaration = $captureDeclaration;

/// Change capture over [database], the application's own: the log every
/// @DVModel(capture: true) data model records to, with the declared
/// retention, and delivery to each destination dartvel.capture declares.
/// Configured where the pubspec declares capture or a data model is
/// captured, and before DV.Privacy, whose registration of a captured model
/// names the log configured here.
void _dartvelConfigureCapture(core.DVDatabaseAdapter? database) {
  final List<core.DVStudioModelSpec> models = ${studioModules.isEmpty ? 'dartvelStudioModels' : '<core.DVStudioModelSpec>[...dartvelStudioModels, ${studioModules.map(((String, String) m) => '...${m.$2}.dartvelStudioModels').join(', ')}]'};
  final String? declared = _dvCaptureDeclaration;
  if (declared == null && !models.any((core.DVStudioModelSpec m) => m.capture)) return;
  if (database == null) {
    stderr.writeln('dartvel: change capture is declared and this process has no database (DATABASE_URL is not set), so nothing is captured or delivered from it.');
    return;
  }
  framework.DVCaptureRuntime.configure(
    config: declared == null
        ? const framework.DVCaptureConfig()
        : framework.DVCaptureConfig.parse(conv.jsonDecode(declared))!,
    database: database,
    models: models,
  );
}

/// The capture schedule this process started, so a stopped process stops it.
Timer? _dartvelCaptureTimer;

/// The database this process shares, made ready before anything uses it.
///
/// DV.Database is that database when the application configured none: a
/// backend function or a model with nothing configured otherwise threw on
/// its first query. On SQLite the models' tables are made, and the columns a
/// table from an earlier release is missing are added -- a web-server
/// binary's first run creates the file and everything in it. PostgreSQL and
/// MySQL are migrated with `dartvel db migrate`, where a blocking change is
/// gated rather than run by whichever instance starts first.
Future<void> _dartvelPrepareDatabase(core.DVProcessStores stores) async {
  final core.DVDatabaseAdapter? database = stores.database;
  if (database == null) return;
  if (const core.DVDatabase().configuredAdapter == null) {
    const core.DVDatabase().configure(database);
  }
  if (stores.connection?.engine != core.DVDatabaseEngine.sqlite) return;
  final List<Map<String, Object?>> tables = <Map<String, Object?>>[
    for (final Object? table in conv.jsonDecode(_dvSchemaTablesJson) as List<Object?>)
      (table! as Map<Object?, Object?>).cast<String, Object?>(),
  ];
  final core.DVGeneratedSchemaReport report = await core.dvApplyGeneratedSchema(
    database,
    tables,
    engine: core.DVDatabaseEngine.sqlite,
  );
  for (final String table in report.created) {
    stdout.writeln('dartvel: created table \$table');
  }
  for (final String column in report.added) {
    stdout.writeln('dartvel: added column \$column');
  }
  for (final String table in report.needsTenant) {
    stderr.writeln('dartvel: \$table has rows and no tenant column; run dartvel db migrate --tenant to say whose they are.');
  }
  for (final String index in report.indexes) {
    stdout.writeln('dartvel: created index \$index');
  }
  for (final String failure in report.failedIndexes) {
    stderr.writeln('dartvel: index not created: \$failure');
  }
  if (report.typeMismatches.isNotEmpty) {
    stderr.writeln('dartvel: \${report.typeMismatches.join(', ')} are numbers stored as text; run dartvel db migrate --upgrade-column-types so they order and compare as numbers.');
  }
}


$cacheInstaller
$syncInstaller
$sessionStoreOpener
$webhooksConfiguration
$billingConfiguration
$backupConfiguration
// Multipart structures and parser (bytes): collects text fields and files
class DvMultipartFile {
  final String name;
  final String filename;
  final String contentType;
  final Uint8List bytes;
  DvMultipartFile(this.name, this.filename, this.contentType, this.bytes);
}

Future<Map<String, Object?>> _parseMultipart(
    Stream<List<int>> stream, String contentType) async {
  final boundary = RegExp(r'boundary=([^;]+)').firstMatch(contentType)?.group(1)?.replaceAll('"', '') ?? '';
  if (boundary.isEmpty) return {};
  final transformer = MimeMultipartTransformer(boundary);
  final parts = stream.transform(transformer);
  final out = <String, Object?>{};
  await for (final part in parts) {
    final headers = part.headers;
    final cd = headers['content-disposition'] ?? '';
    final name = RegExp(r'name="([^"]+)"').firstMatch(cd)?.group(1) ?? '';
    final filename = RegExp(r'filename="([^"]*)"').firstMatch(cd)?.group(1);
    if (filename != null) {
      final bytes = await part.toList().then((chunks) => chunks.expand((x) => x).toList());
      out[name] = DvMultipartFile(name, filename, headers['content-type'] ?? '', Uint8List.fromList(bytes));
    } else if (headers['content-type'] == core.dvFlatContentType) {
      // A field packed as a binary flat buffer. Decoded as text it would reach
      // a typed parameter as the bytes that spell it, and an int parameter
      // would quietly become 0 while the request returned 200.
      final bytes = await part.toList().then((chunks) => chunks.expand((x) => x).toList());
      out[name] = core.dvFlatDecode(Uint8List.fromList(bytes));
    } else {
      final content = await conv.utf8.decodeStream(part);
      out[name] = content;
    }
  }
  return out;
}

bool _dvValidateCsrf(dv.Request req, Object? body) {
  final bool tokenValid = const core.DVCSRF().validateRequest(
    method: req.method,
    headerToken: req.headers.get(core.DVCSRF.headerName),
    bodyToken: body is Map ? body[core.DVCSRF.fieldName]?.toString() : null,
  );
  if (!tokenValid) return false;
  if (!const core.DVCSRF().requiresValidation(req.method)) return true;
  // Where dartvel.hosts declares the application's hosts, a state-changing
  // request from any other origin is refused -- a sibling somebody else runs
  // under the same domain is same-site, and SameSite does not stop it. The
  // origins dartvel.server.cors names are the application's to allow.
  return dartvelSessionScope.allowsOrigin(
    req.headers.get('origin'),
    host: core.DVSessionScope.requestHost(req),
    secure: core.DVSessionScope.requestSecure(req),
    alsoAllowed: dartvelConfiguredCors?.origins ?? const <String>[],
  );
}

/// Whether this request may run a function guarded by [policy].
///
/// Asks the same default-deny surface every other policy in the application
/// is answered by: can() returns false for a policy nobody registered, which
/// is the right answer to a question the application never taught it.
Future<bool> _dvAllowed(String policy, dv.Request req) =>
    core.DVBackendPolicy.allows(policy, req.url.path);

$dvModuleRpcHelpers
dv.Response _dvPolicyForbidden(String policy) => dv.Response(403,
    headers: dv.Headers({'content-type': 'text/plain; charset=utf-8'}),
    body: Stream<List<int>>.value(
        conv.utf8.encode('Not authorized (\$policy)')));

/// Nobody authenticated, on a route whose policy needs a caller. 401 rather
/// than the 403 a refused caller gets: signing in is the answer, and a client
/// told so can send the person to sign in instead of to a page saying they
/// may not.
dv.Response _dvUnauthenticated() => dv.Response(401,
    headers: dv.Headers({
      'content-type': 'text/plain; charset=utf-8',
      'cache-control': 'no-store',
      'www-authenticate': 'Bearer',
    }),
    body: Stream<List<int>>.value(conv.utf8.encode('Unauthorized')));

/// The authentication stage.${authenticates ? r'''
/// An API key or OAuth access token on the request becomes
/// core.DVApiPrincipal.current for the rest of it, checked against the
/// tenant the request resolved to.''' : ''}
/// The application's own session -- a `Bearer dvs_` token or the session
/// cookie -- becomes core.DVSessionPrincipal.current, on the tenant it was
/// issued on and with the user read again for this request, so a route policy
/// is asked about the person signed in rather than about nobody. A request
/// carrying none of these runs unchanged. A refusal is fixed text with nothing
/// of the credential in it, and is never cached; a session that does not
/// authenticate is refused on every route, because a revoked session fails its
/// next request rather than being read as an anonymous one.
///
/// A raw path passes [cookies] false: it is called by other servers, and a
/// cookie is the credential a browser attaches to a cross-site request on its
/// own. Not reading it is what lets a raw path take a POST without a CSRF
/// token and still give a forged one no session to act as.
/// Runs [run] while the module [id] is switched on, and answers 404 while it
/// is off: a switched-off module's functions are paths nobody serves, as its
/// pages are.
Future<dv.Response> _dvModuleOn(
  String id,
  Future<dv.Response> Function() run,
) async {
  if (core.dvModuleRegistry.isEnabled(id)) return run();
  return dv.Response(404,
      headers: dv.Headers({
        'content-type': 'text/plain; charset=utf-8',
        'cache-control': 'no-store',
      }),
      body: Stream<List<int>>.value(conv.utf8.encode('Not found')));
}

Future<dv.Response> _dvAuthenticated(
  dv.Request req,
  Future<dv.Response> Function() run, {
  bool cookies = true,
}) async {${authenticates ? r'''
  final core.DVApiAuthentication auth =
      await core.DVPlatformApi.authenticateRequest(req.headers.get('authorization'));
  if (auth.refused) {
    return dv.Response(auth.status!,
        headers: dv.Headers({
          'content-type': 'text/plain; charset=utf-8',
          'cache-control': 'no-store',
          if (auth.challenge != null) 'www-authenticate': auth.challenge!,
        }),
        body: Stream<List<int>>.value(conv.utf8.encode(auth.message!)));
  }
  final core.DVApiPrincipal? principal = auth.principal;
  if (principal != null) return core.DVApiPrincipal.actingAs(principal, run);''' : ''}
  final core.DVSessionAuthenticationResult session =
      await core.DVSessionAuthentication.ofRequest(req, cookies: cookies);
  if (session.refused) {
    return dv.Response(session.status!,
        headers: dv.Headers({
          'content-type': 'text/plain; charset=utf-8',
          'cache-control': 'no-store',
          if (session.challenge != null) 'www-authenticate': session.challenge!,
          if (session.setCookies.isNotEmpty) 'set-cookie': session.setCookies,
        }),
        body: Stream<List<int>>.value(conv.utf8.encode(session.message!)));
  }
  final core.DVSessionPrincipal? signedIn = session.principal;
  if (signedIn == null) return run();
  final dv.Response response = await core.DVSessionPrincipal.actingAs(signedIn, run);
  // A person on the old __Host- cookie, on a host whose session is now
  // shared, moves to the shared cookie with this response.
  if (session.setCookies.isNotEmpty) {
    for (final String moved in session.setCookies) {
      response.headers.append('set-cookie', moved);
    }
    // The response now carries the session token: no cache may keep it.
    response.headers.set('cache-control', 'no-store');
  }
  return response;
}

/// The tenant scope, the request's privacy signal and the authentication
/// stage for a route that is not a backend function: GraphQL, the crash
/// endpoint, OpenAPI and health.
///
/// Each was registered bare, so a key for another tenant was refused with a
/// 401 on a function's route and not looked at here -- where a GraphQL
/// mutation then ran with nothing checked. A credential is judged here exactly
/// as it is there, and refused with the same answer.
Future<dv.Response> _dvStaged(
  dv.Request req,
  Future<dv.Response> Function() run,
) =>
    core.dvWithRequestTenant(
      req,
      () => core.dvWithRequestPrivacy(req, () => _dvAuthenticated(req, run)),
    );

/// Runs a route's declared middleware around its handler.
///
/// Both halves of this were missing. A refusal has to answer before the
/// function runs -- a rate limit that arrives after the charge went through
/// is not a rate limit -- and the headers the chain resolves have to reach a
/// response, which they never did while securityHeaders wrote them into a
/// map nothing downstream read.
Future<dv.Response> _dvGuarded(
  dv.Request req,
  List<String> keys,
  Future<dv.Response> Function() run,
) async {
  final core.DVMiddlewareResult mw = await core.dvRunMiddlewares(keys, req);
  if (!mw.allowed) {
    // The message is fixed text chosen by the runtime. Nothing from the
    // request is echoed back into it.
    return dv.Response(mw.status,
        headers: dv.Headers({'content-type': 'text/plain; charset=utf-8', for (final MapEntry<String, String> h in mw.headers.entries) h.key: h.value}),
        body: Stream<List<int>>.value(conv.utf8.encode(mw.message)));
  }
  final dv.Response response = await run();
  mw.headers.forEach(response.headers.set);
  if (mw.afterHooks.isEmpty) return response;
  return _dvAfterMiddleware(mw, response);
}

/// Puts the cookie of the request's session on the answer, when the route
/// used DV.Session and so made one.
void _dvSetSessionCookie(Object? result, String cookie) {
  if (result is dv.Response) result.headers.append('set-cookie', cookie);
}


/// Runs the response stage of the application middleware a route declared.
///
/// A hook sees the status, the headers and, if it replaces it, the body. A
/// response nobody changed is returned as it was, so a stream the function is
/// still writing is not buffered to be looked at.
Future<dv.Response> _dvAfterMiddleware(
  core.DVMiddlewareResult mw,
  dv.Response response,
) async {
  final core.DVMiddlewareResponse view = core.DVMiddlewareResponse(
    status: response.status,
    headers: response.headers.singleValueMap,
  );
  final Map<String, String> before = Map<String, String>.of(view.headers);
  await mw.runAfter(view);
  final List<int>? replaced = view.replacementBody;
  if (view.status == response.status && replaced == null) {
    for (final String name in before.keys) {
      if (!view.headers.containsKey(name)) response.headers.delete(name);
    }
    view.headers.forEach((String name, String value) {
      if (before[name] != value) response.headers.set(name, value);
    });
    return response;
  }
  final dv.Headers headers = dv.Headers(view.headers);
  if (replaced != null) {
    headers.delete('content-length');
    return dv.Response.bytes(view.status, Uint8List.fromList(replaced), headers: headers);
  }
  final dv.Body? kept = response.body;
  return dv.Response(view.status,
      headers: headers, body: kept?.stream, isStream: response.isStream);
}

/// A body bigger than the route said it would read.
///
/// 413 with the number in it. A refusal that does not say what would have
/// been accepted leaves the caller guessing, and the limit is the contract
/// rather than a secret.
dv.Response _dvTooLarge(int limit) => dv.Response(413,
    headers: dv.Headers({'content-type': 'text/plain; charset=utf-8'}),
    body: Stream<List<int>>.value(
        conv.utf8.encode(core.dvTooLargeMessage(limit))));

/// A file a backend function returned, answered as that file.
///
/// The bytes are the body and nothing wraps them; the content type is the
/// export's own and the name goes in an RFC 6266 content-disposition, which
/// a cross-origin client may read. Metadata does not travel: it can name a
/// tenant, and a header is no place for that.
dv.Response _dvExportResponse(core.DVExportResult export) => dv.Response(200,
    headers: dv.Headers({
      'content-type': export.contentType,
      'content-disposition': core.dvContentDisposition(export.fileName),
      'access-control-expose-headers': 'content-disposition',
      'x-content-type-options': 'nosniff',
    }),
    body: Stream<List<int>>.value(export.bytes));

${servesCrashes ? '/// The crash endpoint\'s ingest, built on the first report.\ncore.DVCrashIngest? _dartvelCrashIngest;\n\n/// Reads a report with the symbols uploaded for its release.\ncore.DVRepositoryCrashSymbolicator? _dartvelSymbolicator;\n\n/// The symbols endpoint\'s ingest, built on the first upload.\ncore.DVSymbolIngest? _dartvelSymbolIngest;\n\n/// Where this process keeps symbols: DARTVEL_SYMBOLS_DIR, else beside the\n/// application (.dartvel/symbols), which survives the restart a deploy causes.\ncore.DVSymbolRepository _dartvelSymbolRepository() => core.DVDirectorySymbolRepository(\n  core.dvServerSymbolsDirectoryFor(\n    appId: \'$pkgName\',\n    environment: Platform.environment,\n    currentDirectory: Directory.current.path,\n    tempDirectory: Directory.systemTemp.path,\n  ),\n);\n\n' : ''}${servesClientLogs ? '/// The client-logs endpoint\'s ingest, built on the first batch.\ncore.DVLogIngest? _dartvelLogIngest;\n\n' : ''}${interactions != null ? '/// The interactions endpoint\'s ingest, built on the first batch.\ncore.DVInteractionIngest? _dartvelInteractionIngest;\n\n' : ''}dv.Response _dvCsrfForbidden() => dv.Response(403,
    headers: dv.Headers({'content-type': 'text/plain; charset=utf-8'}),
    body: Stream<List<int>>.value(conv.utf8.encode('CSRF token missing')));

$middlewareRegistration${serverModels ? "bool _dvServerModelsRegistered = false;\n\n/// Registers the application's models once, however many routers are built.\nvoid dartvelRegisterServerModels() {\n  if (_dvServerModelsRegistered) return;\n  _dvServerModelsRegistered = true;\n  dv_server_models.registerDartvelModels();\n${moduleServerModels.map(((String, String) m) => '  ${m.$2}.registerDartvelModels();\n').join()}}\n" : ''}
dv.Router buildBackendRouter() {
  // The application's models, so a function returning one encodes through
  // its serializer (core.dvToEncodable) the way the client decodes it.
  ${serverModels ? 'dartvelRegisterServerModels();' : ''}
  // Every @DVPolicy class this server can load, from the application and the
  // modules it merges, registered before a single route exists -- so no
  // request can be answered by an empty registry, whether the router is
  // served by startBackend or mounted by somebody else's server. Then every
  // Resource.action a route declares must be registered, or nothing is
  // served: the build has already refused an action no policy class defines,
  // and what is left is a framework action the application registers itself.
  dartvelRegisterBackendPolicies();
  core.DVBackendPolicy.verifyRegistered(const <String>[${routeActions.map((String a) => "'$a'").join(', ')}]);$middlewareVerification
${graphqlOptions?.installSource ?? ''}  final router = dv.Router();
  // Every form asks for its stamp here when it is drawn (dartvel.forms),
  // with accounts or without: a contact form is a form too.
  router.get(cfg.apiBasePath + core.DVFormProtection.stampPath, (dv.Request req) async =>
      core.DVFormProtection.installed?.stampResponse() ?? dv.Response(404));
${_dvAuthRouteSource(authApi)}  bool _hasHealth = false;
${backendEntries.map((e) {
          final path = esc(e['path'] ?? '');
          // The address the route is registered at: a rawPath as written, outside
          // the API base path, or the generated path with any suffix.
          final String rawPath = e['rawPath'] ?? '';
          // Raw HTTP exposure, for callers that are not this application's
          // pages: no session cookie is read and no CSRF token is asked for.
          final bool rawExposure = rawPath.isNotEmpty || (e['rawPathSuffix'] ?? '').isNotEmpty;
          final String routeTarget = rawPath.isNotEmpty ? "'${esc(rawPath)}'" : "cfg.apiBasePath + '$path${esc(e['rawPathSuffix'] ?? '')}'";
          final method = e['method']!;
          final i = e['i']!;
          final typed = e['typed'] ?? '';
          final invocation = e['invocation'] ?? 'f$i.$typed';

          // The declared middleware, wrapped around the handler rather than
          // emitted inside it: a refusal has to answer before the function runs,
          // and the headers securityHeaders resolves have to reach a response
          // that exists, which they never did while the chain put them in a map
          // nothing downstream read.
          final List<String> middlewareKeys = (e['middleware'] ?? '').split(' ').where((String key) => key.isNotEmpty).toList(growable: false);
          // Tracing wraps everything, including the chain. A request refused by
          // a rate limit is still a request, and a trace that only covers the
          // ones that got through is a latency graph with the slow half missing.
          //
          // The helper existed, was tested, and was wired to nothing -- the key
          // named it and the generator had never heard of either.
          final bool traces = middlewareKeys.contains('tracing');
          final List<String> chainKeys = middlewareKeys.where((String key) => key != 'tracing').toList(growable: false);

          // Built rather than written out for each combination: a miscounted
          // bracket here is a generated file that does not parse, and the error
          // names a line nobody wrote.
          //
          // The innermost closure is always the handler body. Each wrapper adds
          // one `)` to the close, and the router call adds the last one. The
          // traced closure takes the request again under the same name, so the
          // body reads `req` whether it is traced or not.
          final StringBuffer open = StringBuffer('(dv.Request req) => ');
          int wrappers = 0;
          // The tenant this request named, current for everything below --
          // the chain, the policy gate and the handler.
          //
          // On every route, not only the ones that listed
          // DVMiddlewares.tenant, because a tenant-scoped model does not care
          // what the route declared. And outermost, because the chain is async
          // too: the locale middleware asks this tenant for its default
          // language.
          //
          // What this replaced was a write to a process-wide field. A server
          // has more than one request in flight and Dart hands the isolate over
          // at every await, so the next request to arrive decided what this
          // handler read from there -- and the query still returned rows, of
          // somebody else's tenant.
          //
          // Each layer is a call taking the next as a closure, outermost first,
          // and the last closure is the handler body. The authentication stage
          // sits inside tracing, so a refused credential is still a traced
          // request, and outside the declared chain, so a route's middleware
          // runs knowing who is calling.
          final String owner = e['owner'] ?? '';
          final List<(String, String)> layers = <(String, String)>[
            // A function of a module switched off at runtime answers as a
            // path nobody serves, before anything else runs.
            if (owner.isNotEmpty) ("_dvModuleOn('$owner', ", '()'),
            ('core.dvWithRequestTenant(req, ', '()'),
            // The request's Sec-GPC header, read once here rather than wherever
            // somebody remembers to ask. It is an opt-out of sale and sharing
            // that a business has to honour without asking again, and a route
            // that never opens the scope answers normally, collects normally,
            // and shows no symptom at all.
            ('core.dvWithRequestPrivacy(req, ', '()'),
            // The request's session (DV.Session): values, flash data and old
            // input. A scope and nothing else until a route touches it; the
            // cookie is set only then.
            ('core.dvWithRequestSession(req, onCookie: _dvSetSessionCookie, ', '()'),
            if (traces) ('core.dvTraced(dvapi.DV.ObservabilityAndLogging.tracer, req, ', '(dv.Request req)'),
            // On every route, with or without dartvel.platformApi: the
            // application's own sessions authenticate here too.
            (rawExposure ? '_dvAuthenticated(req, cookies: false, ' : '_dvAuthenticated(req, ', '()'),
            if (chainKeys.isNotEmpty) ('_dvGuarded(req, const <String>['
                  "${chainKeys.map((String k) => "'$k'").join(', ')}"
                  '], ', '()'),
            // offline: true: a key this route has answered is answered again
            // with that answer, and the function is not run a second time.
            // Inside authentication, so a key is scoped to who is calling.
            if (e['offline'] == '1') ('core.dvIdempotentCall(req, ', '()'),
          ];
          for (int layer = 0; layer < layers.length; layer++) {
            final (String call, String parameters) = layers[layer];
            open
              ..write(call)
              ..write(parameters)
              ..write(layer == layers.length - 1 ? ' async {' : ' => ');
            wrappers++;
          }

          // Always at least the tenant scope, so there is no unwrapped form of
          // a route left to fall back to.
          final String handlerOpen = open.toString();
          final String handlerClose = '  }${')' * wrappers});';

          // The declared body limits, read once where the router is built and
          // handed to the native server as well as to the check in the handler.
          //
          // The native server reads the body before any Dart runs, so a limit
          // only the handler knows is checked after the whole body is already in
          // memory. Registered on the route, the server refuses past it without
          // buffering, and an upload route reads past the server's limit without
          // every route doing so. Read once rather than per request, so the two
          // cannot disagree: a DVBodyLimits changed after the backend starts
          // would otherwise be checked in Dart and not by the server.
          final bool limitsBody = middlewareKeys.contains('bodyLimit');
          final bool limitsUpload = middlewareKeys.contains('uploadLimit');
          final String limitDeclarations = <String>[if (limitsBody) '  final int _dvBodyLimit$i = core.DVBodyLimits.body;\n', if (limitsUpload) '  final int _dvUploadLimit$i = core.DVBodyLimits.upload;\n'].join();
          // Both declared is the larger for the server; the check below still
          // holds a body that is not multipart to the smaller.
          final String routeLimit = limitsBody && limitsUpload
              ? '_dvUploadLimit$i > _dvBodyLimit$i ? _dvUploadLimit$i : _dvBodyLimit$i'
              : limitsUpload
              ? '_dvUploadLimit$i'
              : limitsBody
              ? '_dvBodyLimit$i'
              : '';
          final String routeClose = routeLimit.isEmpty ? handlerClose : '  }${')' * wrappers}, maxBodyBytes: $routeLimit);';

          final String policy = e['policy'] ?? '';
          // The declared second factor, asked before the policy: whether the
          // session proves enough is an authentication question, and a policy is
          // asked about a caller once that is settled.
          final String mfa = e['mfa'] ?? '';
          final String mfaGate = mfa.isEmpty ? '' : '\n    {'
                    '\n      final _dvStepUp = core.DVAuthEndpoints.requireMfa($mfa);'
                    '\n      if (_dvStepUp != null) return _dvStepUp;'
                    '\n    }';
          // A route that declares no policy action is one no scope can cover, so
          // a request authenticated with an API key or OAuth token is refused
          // there rather than run with a caller nothing checked.
          final String policyGate = policy.isEmpty
              ? (authenticates ? '\n    if (core.DVApiPrincipal.current != null) '
                          "return _dvPolicyForbidden('no declared policy action');" : '')
              // A Resource.action is asked of the registry the @DVPolicy classes
              // were registered in; a reference names no action, so only the
              // application's decide can answer it.
              : e['policyAction'] == '1'
              // 401 when nobody authenticated and the policy needs a caller,
              // 403 for every other refusal.
              ? "\n    switch (await core.DVBackendPolicy.checkAction('$policy', req.url.path)) {"
                    '\n      case core.DVPolicyDecision.allowed:'
                    '\n        break;'
                    '\n      case core.DVPolicyDecision.unauthenticated:'
                    '\n        return _dvUnauthenticated();'
                    '\n      case core.DVPolicyDecision.forbidden:'
                    "\n        return _dvPolicyForbidden('$policy');"
                    '\n    }'
              : "\n    if (!await _dvAllowed('$policy', req)) "
                    "return _dvPolicyForbidden('$policy');";

          final tparams = (e['tparams'] ?? '').split(',').where((s) => s.isNotEmpty).toList();
          final ttypes = RouteUtils.splitTopLevel(e['ttypes'] ?? '');
          final tnamed = e['tnamed'] == '1';
          final Map<String, Map<String, Object?>> details = <String, Map<String, Object?>>{
            for (final MapEntry<String, Object?> entry in (jsonDecode(e['tmeta'] ?? '{}') as Map<String, Object?>).entries)
              entry.key: (entry.value! as Map).cast<String, Object?>(),
          };

          final argList = <String>[];
          for (var idx = 0; idx < tparams.length; idx++) {
            final pn = tparams[idx];
            final pt = idx < ttypes.length ? ttypes[idx] : '';
            final Map<String, Object?> detail = details[pn] ?? const <String, Object?>{};
            final expr = RouteUtils.coerce(pn, pt, declaredModels: declaredModels, classAliases: parameterClassAliases[e['i']] ?? const <String, String>{}, optional: detail['optional'] == true, defaultSource: detail['default'] as String?);
            argList.add(tnamed ? ('$pn: $expr') : expr);
          }
          // The injected context, first and positional, ahead of whatever the
          // client supplied.
          final bool injectsContext = e['ctx'] == '1';
          final callArgs = (injectsContext ? <String>['_dvCtx', ...argList] : argList).join(', ');
          // Built per request, because the lifecycle it carries is this
          // request's. Only where a function asked: a context nothing reads is a
          // cost on every request for the functions that did not.
          String ctxPreludeWith(String request) => injectsContext ? '\n    final _dvLifecycle = '
                    'core.DVMutableLifecycleSignal<core.DVRequestLifecycle>('
                    'core.DVRequestLifecycle.received);'
                    '\n    final _dvCtx = core.DVContext(requestLifecycle: '
                    '_dvLifecycle$request);'
                    '\n    _dvLifecycle.set(core.DVRequestLifecycle.executing);'
                    '\n    var _dvCommitted = false;' : '';
          final String ctxPrelude = ctxPreludeWith('');
          // After the function returns and before the response is encoded. Not
          // completed: the body may be a stream this handler no longer owns, and
          // reporting a request complete while it is still sending would be a
          // state that lies rather than one that is missing.
          final String ctxDone = injectsContext ? '\n      _dvLifecycle.set('
                    'core.DVRequestLifecycle.preparingResponse);'
                    // The hooks the function registered on its context. The context
                    // is per request and not a DV.transaction, so without this
                    // afterCommit and compensate filled lists nothing read. Marked
                    // committed first: after-commit work that throws cannot undo a
                    // function that already succeeded.
                    '\n      _dvCommitted = true;'
                    '\n      await core.dvCommitContext(_dvCtx);' : '';
          final String ctxFailed = injectsContext ? '      _dvLifecycle.set(core.DVRequestLifecycle.failed);'
                    '\n      if (!_dvCommitted) {'
                    '\n        for (final _dvFailure in await core.dvCompensateContext(_dvCtx)) {'
                    "\n          stderr.writeln('[dartvel backend] compensation failed: \$_dvFailure');"
                    '\n        }'
                    '\n      }' : '';
          // A background function runs from the queue, not in this request: its
          // context is the worker's, built in the registered body below, and
          // the route has nothing to commit or compensate.
          final bool background = e['bg'] == '1';
          final bool takesOnlyRequest = tparams.length == 1 && !tnamed && (ttypes[0].trim() == 'Request' || ttypes[0].trim() == 'RequestType' || ttypes[0].trim() == 'dv.Request' || ttypes[0].trim() == 'core.Request');
          final bool isRawHandler = typed.isEmpty || takesOnlyRequest;
          // The request as it arrived, for context.request: what a webhook's
          // signature is checked against. The bytes are the ones the body was
          // read into below, so the function and the decoder see the same
          // body. A raw handler streams its own body, so there are none.
          final String contextPrelude = background
              ? ''
              : ctxPreludeWith(isRawHandler
                  ? ', request: core.DVBackendRequest.from(req)'
                  : ', request: core.DVBackendRequest.from(req, rawBody: _dvRawBody ?? Uint8List(0))');
          final String contextDone = background ? '' : ctxDone;
          final String contextFailed = background ? '' : ctxFailed;

          // The check on what the request carried, before the function and before
          // its context exists: the rules the function declared, a number
          // parameter being a number, and each model parameter held to that
          // model's own rules. Its own response, like the policy gate: the
          // route's try block starts after the context is built.
          final String validationGate = _validationGate(
            tparams: tparams,
            ttypes: ttypes,
            declaredModels: declaredModels,
            details: details,
            rules: e['valRules'] ?? '',
            messages: e['valMessages'] ?? '',
            attributes: e['valAttributes'] ?? '',
            injectsContext: injectsContext,
          );

          final String callStatement = background
              ? _backgroundDispatch(e, tparams: tparams, ttypes: ttypes, declaredModels: declaredModels)
              // A function that returns nothing cannot be assigned: `Object? result =
              // await f()` does not compile when f is Future<void>, so a void
              // function was a backend that did not build. Its answer is null.
              : const <String>['Future<void>', 'void'].contains((e['rtype'] ?? '').replaceAll(RegExp(r'\s+'), ''))
              ? 'await $invocation($callArgs);\n      Object? result;'
              : 'Object? result = await $invocation($callArgs);';
          if (background) {
            backgroundRegistrations.add(_backgroundRegistration(
              e,
              invocation: invocation,
              callArgs: callArgs,
              contextPrelude: ctxPrelude,
              contextDone: ctxDone,
              contextFailed: ctxFailed,
            ));
          }

          if (isRawHandler) {
            // A raw handler owns the request, so there is no body prelude and no
            // argument to decode. It still has to be guarded: a policy declared
            // on one of these was read, recorded and never emitted, so
            // @DVBackendFunction(policy: ...) on a raw handler was a route
            // anybody could call.
            // No shortcut for the plainest raw handler any more. It used to be
            // registered bare, which meant the one kind of route that reads the
            // request itself ran with no tenant scope around it.
            final String rawCall = typed.isEmpty ? 'await f$i.handler(req)' : 'await $invocation($callArgs)';
            return '''$limitDeclarations  router.$method($routeTarget, $handlerOpen$mfaGate$policyGate$contextPrelude
    try {
      // Object?, as the other routes: typed as the handler's own Future<Response>,
      // the file check below no longer compiled.
      final Object? result = $rawCall;$contextDone
      if (result is dv.Response) return result;
      if (result is core.DVExportResult) return _dvExportResponse(result);
      return dv.Response(200, body: Stream<List<int>>.value(conv.utf8.encode(result.toString())));
    } on core.DVRefusal catch (refusal) {
$contextFailed
      // A refusal is the function saying no with a reason for the reader:
      // its own status and {"error": message}. Not a crash, so not recorded.
      return dv.Response(refusal.responseStatus,
          headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
          body: Stream<List<int>>.value(conv.utf8.encode(refusal.responseBody)));
    } catch (e, st) {
$contextFailed
      core.DVServerCrashes.record(e, st);
      stderr.writeln('[dartvel backend] ERROR in ${method.toUpperCase()} $path: \${e.toString()}');
      stderr.writeln(st);
      return dv.Response(500, body: Stream<List<int>>.value(conv.utf8.encode('Internal Server Error')));
    }
$routeClose''';
          }
          // The declared body limit, enforced where the body is read.
          //
          // bodyLimit and uploadLimit cannot be middleware in the ordinary
          // sense: the chain runs around the handler, and by the time it has
          // anything to say the body is already in memory. A limit that arrives
          // after the read is not a limit. So the check is emitted here, and
          // only for a route that asked -- one on every route would refuse the
          // upload endpoint nobody limited.
          // Declaring both means each shape gets its own number, which is the
          // point of there being two: a JSON body of several megabytes is a
          // mistake, and an upload of several megabytes is the feature. The
          // numbers are the ones registered with the server above.
          final String limitExpr = limitsBody && limitsUpload
              ? "ct.contains('multipart/form-data') "
                    '? _dvUploadLimit$i : _dvBodyLimit$i'
              : limitsUpload
              ? '_dvUploadLimit$i'
              : '_dvBodyLimit$i';
          final String readBody = limitsBody || limitsUpload ? '''        final _dvLimit = $limitExpr;
        if (core.dvDeclaredTooLarge(
            contentLength: req.headers.get('content-length'),
            limit: _dvLimit)) {
          return _dvTooLarge(_dvLimit);
        }
        final _dvBody = await core.dvReadCapped(req.body.stream, _dvLimit);
        if (_dvBody == null) return _dvTooLarge(_dvLimit);${injectsContext ? '\n        _dvRawBody = _dvBody;' : ''}
        if (ct.contains('multipart/form-data')) {
          body = await _parseMultipart(Stream<List<int>>.value(_dvBody), ct);
        } else {
          final raw = conv.utf8.decode(_dvBody, allowMalformed: true);''' : injectsContext
              // Read whole, once: context.request.rawBody is these bytes, and
              // the parameters are decoded from them. Decoded strictly, as
              // req.body.text() did, so a body that is not UTF-8 still decodes
              // to no parameters while the function has every byte of it.
              ? '''        final _dvBody = await req.body.bytesU8();
        _dvRawBody = _dvBody;
        if (ct.contains('multipart/form-data')) {
          body = await _parseMultipart(Stream<List<int>>.value(_dvBody), ct);
        } else {
          final raw = conv.utf8.decode(_dvBody);''' : '''        if (ct.contains('multipart/form-data')) {
          body = await _parseMultipart(req.body.stream, ct);
        } else {
          final raw = await req.body.text();''';

          final requestPrelude = '''    Object? body;${injectsContext ? '\n    Uint8List? _dvRawBody;' : ''}
    try {
      if (req.method != 'GET' && req.method != 'HEAD') {
        final ct = req.headers.get('content-type') ?? '';
$readBody
          if (ct.contains('application/json')) {
            body = raw.isEmpty ? null : conv.jsonDecode(raw);
          } else if (ct.contains('application/x-www-form-urlencoded')) {
            try { body = Uri.splitQueryString(raw); } catch (_) { body = <String,String>{}; }
          } else {
            body = raw;
          }
        }
      }
    } catch (e) { /* ignore body read errors */ }${rawExposure ? '\n    const bool _dvHtmlPost = false;' : "\n    // A server-rendered form posted with scripting off (DVDocumentBlock.form):\n    // no header a script adds, so the browser's word that it came from this\n    // site stands in for the CSRF header, its proof is in its own fields, and\n    // the answer is a redirect (DVFormPosts).\n    final bool _dvHtmlPost = core.DVFormPosts.isFormPost(req, body);\n    if (_dvHtmlPost ? !core.DVFormPosts.sameOrigin(req) : (${authenticates ? 'core.DVApiPrincipal.current == null && ' : ''}!_dvValidateCsrf(req, body))) return _dvCsrfForbidden();"}${rawExposure || e['formProof'] == 'off' ? '' : e['formProof'] == 'required' ? "\n    { final dv.Response? spam = await core.DVFormProtection.guard(req, required: true, anyCaller: true, action: 'form', fields: body); if (spam != null) return _dvHtmlPost ? await core.DVFormPosts.refused(req, body, message: core.DVFormProtection.retryMessage) : spam; }" : "\n    { final dv.Response? spam = await core.DVFormProtection.guard(req, required: false, fields: body); if (spam != null) return _dvHtmlPost ? await core.DVFormPosts.refused(req, body, message: core.DVFormProtection.retryMessage) : spam; }"}''';

          // The policy gate, after the body is read so CSRF still runs first and
          // before the function is called. Emitted per route rather than wrapped
          // around the router, because a policy belongs to one function and a
          // middleware that guessed which would be the same silence again.
          if (path == '/health' && method.toLowerCase() == 'get') {
            return "  _hasHealth = true;\n"
                '''$limitDeclarations  router.$method($routeTarget, $handlerOpen
$requestPrelude$mfaGate$policyGate$validationGate$contextPrelude
    try {
      Object? result = await $invocation($callArgs);$contextDone
      if (_dvHtmlPost && result is! dv.Response) return await core.DVFormPosts.answer(req, body, result);
      if (result is dv.Response) return result;
      // The file is the answer, not a JSON description of it.
      if (result is core.DVExportResult) return _dvExportResponse(result);
      if (result is Stream<List<int>>) return dv.Response(200, body: result);
      if (result is Stream) {
        return dv.Response(200,
            headers: dv.Headers({
              'content-type': 'text/event-stream; charset=utf-8',
              'cache-control': 'no-cache',
              'connection': 'keep-alive',
            }),
            // One JSON value per event, which is what the generated client
            // decodes. toString() sent an object as "Instance of ...", and a
            // newline split one value into two events; JSON has neither.
            body: result.map((e) => 'data: \${conv.jsonEncode(core.dvToEncodable(e))}\\n\\n').map(conv.utf8.encode),
            isStream: true);
      }
      if (result is String) return dv.Response.text(result);
      return dv.Response(200,
          headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
          body: Stream<List<int>>.value(conv.utf8.encode(conv.jsonEncode(core.dvToEncodable(result)))));
    } on core.DVRefusal catch (refusal) {
$contextFailed
      if (_dvHtmlPost) return await core.DVFormPosts.refused(req, body, message: refusal.message);
      // A refusal is the function saying no with a reason for the reader:
      // its own status and {"error": message}. Not a crash, so not recorded.
      return dv.Response(refusal.responseStatus,
          headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
          body: Stream<List<int>>.value(conv.utf8.encode(refusal.responseBody)));
    } catch (e, st) {
$contextFailed
      // Written before anything else in the error path, and never throws.
      core.DVServerCrashes.record(e, st);
      stderr.writeln('[dartvel backend] ERROR in ${method.toUpperCase()} $path: \${e.toString()}');
      stderr.writeln(st);
      return dv.Response(500, body: Stream<List<int>>.value(conv.utf8.encode('Internal Server Error')));
    }
$routeClose''';
          }
          return '''$limitDeclarations  router.$method($routeTarget, $handlerOpen
$requestPrelude$mfaGate$policyGate$validationGate$contextPrelude
    try {
      $callStatement$contextDone
      if (_dvHtmlPost && result is! dv.Response) return await core.DVFormPosts.answer(req, body, result);
      if (result is dv.Response) return result;
      // The file is the answer, not a JSON description of it.
      if (result is core.DVExportResult) return _dvExportResponse(result);
      if (result is Stream<List<int>>) return dv.Response(200, body: result);
      if (result is Stream) {
        return dv.Response(200,
            headers: dv.Headers({
              'content-type': 'text/event-stream; charset=utf-8',
              'cache-control': 'no-cache',
              'connection': 'keep-alive',
            }),
            // One JSON value per event, which is what the generated client
            // decodes. toString() sent an object as "Instance of ...", and a
            // newline split one value into two events; JSON has neither.
            body: result.map((e) => 'data: \${conv.jsonEncode(core.dvToEncodable(e))}\\n\\n').map(conv.utf8.encode),
            isStream: true);
      }
      if (result is String) return dv.Response.text(result);
      return dv.Response(200,
          headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
          body: Stream<List<int>>.value(conv.utf8.encode(conv.jsonEncode(core.dvToEncodable(result)))));
    } on core.DVRefusal catch (refusal) {
$contextFailed
      if (_dvHtmlPost) return await core.DVFormPosts.refused(req, body, message: refusal.message);
      // A refusal is the function saying no with a reason for the reader:
      // its own status and {"error": message}. Not a crash, so not recorded.
      return dv.Response(refusal.responseStatus,
          headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
          body: Stream<List<int>>.value(conv.utf8.encode(refusal.responseBody)));
    } catch (e, st) {
$contextFailed
      // Written before anything else in the error path, and never throws.
      core.DVServerCrashes.record(e, st);
      stderr.writeln('[dartvel backend] ERROR in ${method.toUpperCase()} $path: \${e.toString()}');
      stderr.writeln(st);
      return dv.Response(500, body: Stream<List<int>>.value(conv.utf8.encode('Internal Server Error')));
    }
$routeClose''';
        }).join('\n')}
  if (!_hasHealth) {
    // Public, because a load balancer asks it with no credential. A credential
    // that is presented is still judged, so a bad one is refused here as it is
    // everywhere else rather than read as a sign this route checks nothing.
    router.get(cfg.apiBasePath + '/health', (dv.Request req) => _dvStaged(req, () async => dv.Response.text('ok')));
  }
${dvModuleRpcRegistrations(moduleRpcRoutes)}  // Writes a device made while it could not reach this server, replayed.
  //
  // Behind the authentication stage like every other route, and refused
  // outright without a session: a queue belongs to somebody, and applying
  // one for nobody is applying one for anybody. CSRF is validated because a
  // browser is one of the clients that replays. The registry holds only the
  // models that declared offline:, so the route can write to those tables
  // and no others, and each mutation is put to that model's policy before
  // anything is written.
  // Which modules are switched on, for a client to mirror: its router sends
  // a switched-off module's pages to not found and its menus leave them out.
  // Whether a module is on is not a secret; its settings stay here.
  router.get(cfg.apiBasePath + core.dvModuleStatePath, (dv.Request req) async {
    return dv.Response(200,
        headers: dv.Headers({
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'no-store',
        }),
        body: Stream<List<int>>.value(
            conv.utf8.encode(conv.jsonEncode(core.dvModuleRegistry.publicStates()))));
  });
  router.post(cfg.apiBasePath + framework.DVOfflineReplay.path, (dv.Request req) => _dvStaged(req, () async {
    if (core.DVSessionPrincipal.current == null) {
      return dv.Response(401,
          headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
          body: Stream<List<int>>.value(conv.utf8.encode(conv.jsonEncode(
              const <String, Object?>{'message': 'sign in to replay'}))));
    }
    if (!_dvValidateCsrf(req, null)) return _dvCsrfForbidden();
    Object? decoded;
    try {
      final text = await req.body.text();
      decoded = text.isEmpty ? null : conv.jsonDecode(text);
    } on Object {
      // Not JSON is not a replay request, and is refused as one rather than
      // reported as this server being broken.
      decoded = null;
    }
    // Resolved per request rather than captured at start, so the route uses
    // whatever this process configured and refuses honestly when nothing
    // has: a replay applied to no database would answer that it worked.
    final database = const core.DVDatabase().configuredAdapter;
    if (database == null) {
      return dv.Response(503,
          headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
          body: Stream<List<int>>.value(conv.utf8.encode(conv.jsonEncode(
              const <String, Object?>{'message': 'no database configured'}))));
    }
    final result = await framework.DVOfflineReplay.forSpecs(
      dartvelStudioModels,
      database: database,
      // The class each server-side policy takes, built from the record,
      // so a policy written against the model is asked about the model.
      resources: dartvelOfflineResources,
    ).handle(decoded);
    return dv.Response(result.status,
        headers: dv.Headers({'content-type': 'application/json; charset=utf-8'}),
        body: Stream<List<int>>.value(conv.utf8.encode(conv.jsonEncode(
            <String, Object?>{'message': result.message, ...result.body}))));
  }));

  // GraphQL: whatever the application registered on DVGraphQL, served on
  // the spec-shaped POST body {query, variables, operationName}, on the
  // request's tenant and behind the authentication stage. Each field declaring
  // a policy is asked it as its backend function's route asks it, so a key's
  // scopes apply to a mutation as they do to the function it resolves through.
  // The SDL document at /graphql/schema is the machine-readable schema.
  router.post(cfg.apiBasePath + '/graphql', (dv.Request req) => _dvStaged(req, () async {
    final text = await req.body.text();
    final decoded = text.isEmpty ? const <String, Object?>{} : conv.jsonDecode(text);
    // The whole body, so the persisted-query hash at
    // extensions.persistedQuery.sha256Hash reaches the manifest.
    final result = await core.DVGraphQL.executeRequest(
      decoded,
      authenticated: core.DVApiPrincipal.current != null || core.DVSessionPrincipal.current != null,
    );
    return dv.Response.json(result);
  }));
  router.get(cfg.apiBasePath + '/graphql/schema', (dv.Request req) => _dvStaged(req, () async =>
      dv.Response.text(core.DVGraphQL.toSdl())));
  // Subscriptions over Server-Sent Events. The server has no WebSocket, and
  // SSE is a standard GraphQL transport, so a subscription is reachable
  // today rather than waiting on one.
  router.post(cfg.apiBasePath + '/graphql/stream', (dv.Request req) => _dvStaged(req, () async {
    final text = await req.body.text();
    final decoded = text.isEmpty ? const <String, Object?>{} : conv.jsonDecode(text);
    // Subscribed here, inside the request's tenant and authentication, which
    // is who the subscription runs as: the stream below is written from
    // wherever the server calls it.
    final events = core.DVGraphQL.subscribeRequest(
      decoded,
      authenticated: core.DVApiPrincipal.current != null || core.DVSessionPrincipal.current != null,
    );
    return dv.Response.stream(
      (sink) {
        late StreamSubscription<Map<String, Object?>> sub;
        sub = events.listen(
          (event) => sink.add(conv.utf8.encode(
              'data: \${conv.jsonEncode(event)}\\n\\n')),
          onDone: () {
            sink.close();
          },
          onError: (Object error) {
            sink.add(conv.utf8.encode(
                'data: \${conv.jsonEncode(<String, Object?>{'errors': <Object?>[<String, Object?>{'message': '\$error'}]})}\\n\\n'));
            sink.close();
          },
        );
        // Nothing else cancels it: when the response sink closes, the
        // subscription must go with it or the producer runs forever.
        sink.done.whenComplete(sub.cancel);
      },
      headers: dv.Headers({
        'content-type': 'text/event-stream; charset=utf-8',
        'cache-control': 'no-cache',
      }),
    );
  }));
${platformApi?.oauth != null ? _dvOAuthRouteSource() : ''}${servesCrashes ? _dvCrashRouteSource(crashes) : ''}${servesCrashes ? _dvSymbolsRouteSource(crashes) : ''}${servesClientLogs ? _dvClientLogsRouteSource(logging) : ''}${interactions != null ? _dvInteractionsRouteSource(interactions) : ''}${servesPurchases ? _dvPurchasesRouteSource() : ''}  // The API reference is public documentation, so a partner's tooling that
  // sends its key with every request is answered; a bad credential is not.
  router.get(cfg.apiBasePath + '/openapi.json', (dv.Request req) => _dvStaged(req, () async =>
      dv.Response(200,
          headers: dv.Headers({'content-type': 'application/json'}),
          body: Stream<List<int>>.value(conv.utf8.encode(_dvOpenApiJson)))));
  // The webhook catalog is published to the application's customers, so it
  // is answered like the API reference beside it.
  router.get(cfg.apiBasePath + '/asyncapi.json', (dv.Request req) => _dvStaged(req, () async =>
      dv.Response(200,
          headers: dv.Headers({'content-type': 'application/json'}),
          body: Stream<List<int>>.value(conv.utf8.encode(_dvAsyncApiJson)))));
  return router;
}

/// The background functions a worker can run, registered by the process that
/// takes their calls and by the one that runs them.
void _dvRegisterBackgroundFunctions() {
${backgroundRegistrations.join('\n')}
}

/// The queues the background functions declared.
const List<String> _dvBackgroundQueues = <String>[${backendEntries.where((Map<String, String> e) => e['bg'] == '1').map((Map<String, String> e) => (e['bgQueue'] ?? '').isEmpty ? 'default' : e['bgQueue']!).toSet().map((String q) => "'$q'").join(', ')}];

Timer? _dartvelBackgroundTimer;

/// Publishes and withdraws the records of `@DVModel(workflow: true)` models
/// whose scheduled slot has come. Null where no served model has the workflow.
Timer? _dartvelWorkflowTimer;

/// Works the queues of the background functions in this process, for a server
/// given no role: it is the whole deployment, and no worker process exists to
/// run what it took. With a role declared the worker process does.
Timer? _dvStartBackgroundWorker({required bool work}) {
  if (!work || _dvBackgroundQueues.isEmpty) return null;
  bool busy = false;
  return Timer.periodic(const Duration(seconds: 1), (Timer timer) async {
    if (busy) return;
    busy = true;
    try {
      for (final String queue in _dvBackgroundQueues) {
        await const core.DVQueues().work(queue: queue, maxJobs: 50);
      }
    } catch (error, stackTrace) {
      core.DVServerCrashes.record(error, stackTrace);
    } finally {
      busy = false;
    }
  });
}

dv.Router buildBackend() => buildBackendRouter();

/// A public model page's data on request: the row named by the route's
/// parameter, read from the application's database.
/// Pages written after the build, added to /sitemap.xml by the server.
final List<core.DVSitemapSource> dartvelSitemapEntries = <core.DVSitemapSource>[${sitemapSources.join(', ')}];

final core.DVPageDataResolver dartvelPageData = ${routePageDataMap == null ? '' : 'core.dvRoutePageResolver($routePageDataMap, fallback: '}core.dvModelPageResolver(
  dartvelModelPages,
  (String sql, List<Object?> params) => const core.DVDatabase().query(sql, params),
  // The last of the specification's three fallbacks -- model, module,
  // application. The first two are already in the spec each model carries,
  // because a module's models are generated from the module's own project.
  applicationFavicon: $applicationFavicon,
)${routePageDataMap == null ? '' : ')'};

/// The CORS policy `dartvel.server.cors` configures, or null when the
/// project named none -- which means no CORS headers rather than "allow
/// everything". A server that answers every origin is the single setting
/// most likely to be wrong, and defaulting to it would put it on every
/// application that never thought about the question.
const dv.CorsOptions? dartvelConfiguredCors = $corsConstant;

/// Which of this application's hosts share one browser session, from
/// `dartvel.hosts` and `dartvel.auth`: hosts on one registrable domain share
/// `__Secure-dv_session` for that domain unless `sessionScope: host` says
/// otherwise, and every other host keeps its own `__Host-` cookie. A
/// state-changing request from a host not listed here is refused.
const core.DVSessionScope dartvelSessionScope = $sessionScopeSource;

/// Whether responses are compressed, from `dartvel.server.compression`.
const bool dartvelCompression = $compressionLiteral;

/// The headers every response carries unless its handler set its own: the
/// runtime's defaults, plus COOP and COEP when `dartvel.web.crossOriginIsolated`
/// asks for them.
const Map<String, String> dartvelSecurityHeaders = ${server.securityHeadersSource};

/// The Content-Security-Policy sent with the server's own HTML pages, from
/// `dartvel.security.pageCsp`; its 'inline-scripts' source becomes the hashes
/// of each page's own inline scripts. Null sends none.
const String? dartvelPageContentSecurityPolicy = $pageCspLiteral;
/// Whether Studio is compiled into this backend. A build that does not serve
/// it passes -Ddartvel.studio=false, and AOT drops every branch behind this.
const bool dartvelStudio = ${studioOff ? 'false' : "bool.fromEnvironment('dartvel.studio', defaultValue: true)"};

/// The proxies whose forwarded client address is believed, from
/// `dartvel.server.trustedProxies`; a deployment adds more with
/// DARTVEL_TRUSTED_PROXIES. Empty trusts none, and every per-source limit
/// counts the connection's peer.
const List<String> dartvelTrustedProxies = ${server.trustedProxiesSource};

/// The header those proxies write, from `dartvel.server.forwardedHeader`.
const String? dartvelForwardedHeader = ${server.forwardedHeaderSource};

/// How many leading bits of an IPv6 client address are one source for every
/// per-source limit, from `dartvel.server.ipv6SourcePrefix`. IPv4 is counted
/// per address.
const int dartvelIpv6SourcePrefix = ${server.ipv6SourcePrefix};

/// The largest request body the server reads for a route that declares no
/// limit of its own, from `dartvel.server.maxBodyBytes`. A route declaring
/// bodyLimit or uploadLimit, and the crash endpoint, register their own.
const int dartvelMaxBodyBytes = ${server.maxBodyBytes};

/// How long one request may take, in seconds, from
/// `dartvel.server.requestTimeoutSeconds`; null is the runtime's 60.
const int? dartvelRequestTimeoutSeconds = ${server.requestTimeoutSeconds ?? 'null'};

/// Where this server answers the Shorebird updater, from the path of
/// shorebird.yaml's base_url, or null when the project's patches do not come
/// from its own server. `dartvel updates patch --patch-source` publishes here.
const String? dartvelPatchSourcePrefix = $patchSourceLiteral;

/// Starts the backend. With [spaRoot], the built site is served beside the
/// API and each page assembled on request from the web-server manifest and
/// the model's data. With [pageStore] -- any cache adapter, so Redis where
/// the deployment has one -- the assembled pages are kept there rather than
/// in this process, and a second instance serves what the first resolved.
///
/// [cors] and [compression] override the configuration for a caller that
/// passes them; a generated entrypoint passes neither, so what an
/// application gets is what `dartvel.server` says.
///
/// [previewMembership] answers whether a request belongs to the deployment's
/// organization, for a preview deployed with `visibility: members`. Core has
/// no request-layer user or organization to ask, so without one a members
/// preview refuses to start rather than admitting everybody.
///
/// [process] is what this process was told to be; read from DARTVEL_ROLE and
/// DARTVEL_PORT when null. Only a web process serves, and only one that
/// ticks the schedules starts them -- with [scheduleLease] claimed per
/// occurrence, [scheduleClock] as the time and [scheduleTick] as the cadence.
/// [port] wins over DARTVEL_PORT, which wins over the generated port.
///
/// [maxBodyBytes] overrides `dartvel.server.maxBodyBytes`. Each route's own
/// limit is read from `DVBodyLimits` when the router is built here, so set
/// those before calling this.
///
/// [updatesRoot] is where the Shorebird patch source keeps patches when
/// [dartvelPatchSourcePrefix] is set: DARTVEL_UPDATES_DIR when null, else
/// .dartvel/updates. It publishes only with DARTVEL_UPDATES_TOKEN set.
///
/// With [admin] and [adminRoot], Studio is served at the mount: its pages,
/// rendered from [spaRoot]'s shell like every page, and its API over the data
/// in [adminRoot], to a session with the Studio grant when the mount requires
/// one, and to nobody else. [studioParts] is Studio's code, which the
/// web-server binary hands over in memory and the server serves only to that
/// same session.
///
/// With [docs] and [docsRoot], the documentation site in [docsRoot] is served
/// at its mount: to anybody with `access: public`, and otherwise exactly as
/// Studio is, behind [admin]'s sign-in and the Studio grant.
Future<dv.ServerHandle> startBackend({String? host, int? port, dv.TlsConfig? tls, bool h2c = false, dv.CorsOptions? cors, String? spaRoot, core.DVCacheAdapter? pageStore, bool? compression, core.DVPreviewMembership? previewMembership, core.DVProcessConfiguration? process, core.DVScheduleLease? scheduleLease, DateTime Function()? scheduleClock, Duration scheduleTick = const Duration(seconds: 20), int? maxBodyBytes, core.DVDatabaseConnection? defaultDatabase, String? updatesRoot, core.DVAdminMount? admin, String? adminRoot, Map<String, Uint8List> studioParts = const <String, Uint8List>{}, core.DVDocsMount? docs, String? docsRoot, core.DVStudioDevGrant? studioDevGrant, String? studioSourceRoot, String? studioStructureRoot}) async {
  // Branch deployments, before anything else runs. In a process deployed
  // as a preview this captures mail and notifications, puts every queue
  // under the preview's namespace and points DV.Database at the preview's
  // own database -- and refuses to start at all when any of that cannot be
  // established, because a preview that starts as production mails real
  // people and consumes production's jobs. In any other environment it
  // returns without touching anything. serve() installs the same preview's
  // access gate around everything it answers.
  core.DVPreviewServer.start(Platform.environment, membership: previewMembership);
  // The built site this process serves, for backend code that reads its
  // pages with DVSitePages.load(): a site search, an llms.txt. Null when it
  // serves none, which has no pages.
  core.DVSitePages.webRoot = spaRoot;
  // What this process was told to be, validated: a DARTVEL_PORT that is not
  // a port refuses the start rather than binding the generated one, and a
  // worker or cron process refuses to serve the application as well.
  final core.DVProcessConfiguration processConfiguration = process ??
      core.DVProcessConfiguration.resolve(environment: Platform.environment, generatedPort: cfg.backendPort);
  if (!processConfiguration.servesHttp) {
    throw StateError('This process is DARTVEL_ROLE=\${processConfiguration.role.name}, which serves no HTTP, so startBackend will not serve the application from it. dartvelMain starts what each role runs.');
  }
  // Every @DVJob codec and every handler a server can run, and the store this
  // deployment's processes share -- the database DATABASE_URL names. Without
  // them a job a backend function dispatched went on a queue inside this
  // process, which no worker could see.
  // Crash reporting, labelled with this process's role, before anything
  // that can fail a request.
  _dartvelInstallServerCrashes(processConfiguration.role);
  // OpenTelemetry, before the first request, query or job can happen.
  _dartvelInstallOpenTelemetry();
  // The hosts dartvel.http declares, before a backend function, a job or a
  // webhook can send: the same declaration the client runtime installs.
  configureDartvelHttp();
  // dartvel.webhooks: the envelope and signature deliveries go out in.
  _dartvelConfigureWebhooks();
  // dartvel.billing: the provider DV.Billing builds at first use.
  _dartvelConfigureBilling();
  registerDartvelJobs();
  _dvRegisterBackgroundFunctions();
  // Every @DVPolicy class, before the first await below. The router registers
  // them again when it is built; nothing that runs while the database is
  // made ready -- a job, a preview check -- may meet an empty registry.
  dartvelRegisterBackendPolicies();
  // dartvel.backup, and a restore Studio staged switched in before anything
  // opens the database: a database file cannot be swapped under a process
  // that has it open.
  _dartvelConfigureBackups();
  if (core.DVPreviewServer.current == null) {
    await core.DVBackupRuntime.finishPendingRestore(connection: core.DVProcessStores.connectionFor(fallback: defaultDatabase));
  }
  // [defaultDatabase] when DATABASE_URL is not set: a web-server binary's
  // SQLite file, created here on its first run.
  final core.DVProcessStores stores = core.DVProcessStores.install(fallback: defaultDatabase);
  core.DVBackupRuntime.install(connection: stores.connection, database: stores.database);
  await _dartvelPrepareDatabase(stores);
  // The store dartvel.cache names, before anything reads or writes DV.Cache.
  await _dartvelInstallCache(stores.database);
  // How changes reach the other instances, before anything is saved.
  await _dartvelInstallSync();
  if (processConfiguration.roleDeclared && !const core.DVQueues().adapterConfigured) {
    stderr.writeln('dartvel: DARTVEL_ROLE=web and DATABASE_URL is not set, so a job dispatched here goes on a queue inside this process and no DARTVEL_ROLE=worker process will run it.');
  }
  // The modules this application mounts, before anything is served. The
  // registry decides where a schema-isolated module's tables are and which
  // database its models use, and a backend that registered nothing saw
  // every module as unmounted: its models resolved the plain table name in
  // a database where nothing had created it. Backend functions are where
  // model queries actually run.
  registerDartvelModules();$tenancyConfiguration$cspAssignment
  // The application's @DVBoot functions, after the providers and modules
  // and before anything is served.
  await framework.dvRunBoot(boot.dartvelBootSteps, core.DVBoot(entry: const core.DVEntry.server(role: core.DVServerRole.web), args: _dartvelArguments));
  // Modules switched on and off at runtime: their saved state, from the
  // framework database, with install and upgrade hooks run here, in the
  // process that serves, once the application's own boot has configured
  // what a hook may use. Before the first request, so a switched-off
  // module's pages and functions are never served.
  await core.dvModuleRegistry.boot(core.DVModuleStateStore.forServer(const core.DVDatabase().configuredAdapter ?? stores.database));
  // DV.Analytics and DV.Privacy over the application's database, when this
  // process has one. Analytics first, so its adapters are in the privacy
  // walk; DV.Privacy is configured only where DARTVEL_PRIVACY_KEY is set.
  final core.DVDatabaseAdapter? dartvelDatabase = const core.DVDatabase().configuredAdapter ?? stores.database;
  if (dartvelDatabase != null) configureDartvelAnalytics(database: () => dartvelDatabase);
  // Change capture from dartvel.capture: its log, its jobs and its
  // destinations. Before DV.Privacy, whose registration of a captured data
  // model names the log, and awaited, so no delivery is dispatched before
  // its handler is registered.
  _dartvelConfigureCapture(dartvelDatabase);
  await framework.DVCaptureRuntime.start();
  configureDartvelBackendPrivacy(database: dartvelDatabase, environment: Platform.environment);
  // The walk's own tables, and its erasure and retention jobs on the queue.
  // Awaited before serving: a request for an erasure before its tables
  // exist fails. Nothing, where DV.Privacy is not configured.
  final Future<bool> dartvelPrivacyStarted = core.DVPrivacyRuntime.start();
  // The account endpoints send an address change's code through
  // DV.Notifications.mail in the generated template, and delete an account
  // through the DV.Privacy just configured -- each refused, naming what to
  // configure, where this process has no mail or no DARTVEL_PRIVACY_KEY.
  configureDartvelBackendAccounts();
  // The keys signed links -- verification, reset, one-time -- are made with, and
  // where single-use links are recorded as spent. Before the first request.
  await configureDartvelBackendSigning(database: dartvelDatabase, environment: Platform.environment);
  // dartvel.forms: the honeypot, the signed stamp and the captcha every form
  // has, signed with the keys just installed. A captcha whose secret is not in
  // the environment stops the start rather than serve its forms unprotected.
  core.DVFormProtection.configure(core.DVFormsConfig.read(conv.jsonDecode($formsDeclaration)), environment: Platform.environment);
  // dartvel.smsCode: a texted code ends with the @host line for this site,
  // or this tenant, and the Android app hash when the project names one.
  core.DVSmsCode.configure(core.DVSmsCodeConfig.read(conv.jsonDecode($smsCodeDeclaration)));
  // Where a server-rendered form posts (DVDocumentBlock.form).
  core.DVFormPosts.apiBasePath = cfg.apiBasePath;
  // DV.RateLimiter counts in the same database as the sign-in limits.
  configureDartvelBackendLimits(dartvelDatabase);
  // The application's own sessions authenticate on every route. In the store
  // dartvel.sessions names; with no block, over this process's database when
  // it has one, so a session outlives a restart and is seen by every web
  // process, and in memory otherwise. An application that
  // installed its own stage first -- to resolve its user -- keeps it.
  if (core.DVSessionAuthentication.installed == null) {
    core.DVSessionAuthentication.install(
      sessions: core.DVSessions(store: await _dartvelOpenSessionStore(dartvelDatabase)),
      development: Platform.environment['DARTVEL_ENVIRONMENT'] == 'development',
      cookie: const core.DVSessionCookie(scope: dartvelSessionScope),
    );
  }
  // Who may open Studio: a person granted Studio.access with `dartvel admin
  // grant`, read from this process's database, and nobody else unless the
  // application registered its own Studio.access policy, which is asked
  // instead. A signed-in customer is not an operator. With no database there
  // is nowhere a grant could be, so nobody is.
${studioOff ? '  // Studio is off (dartvel.admin.enabled: false): no grants to read, nothing made in it to seed.' : '''  if (dartvelStudio && dartvelDatabase != null) core.DVStudioGrants(dartvelDatabase).install();
  // What was made in Studio and committed, into this server's store: a
  // release started on an empty database has the pages the repository holds.
  if (dartvelStudio && dartvelDatabase != null) {
    try {
      await core.dvSeedStudioDocuments(dartvelDatabase, dartvelStudioDocuments);
    } on Object {
      // Not the error itself: a store's error can carry what it was writing,
      // and nothing sensitive goes into a log line.
      stderr.writeln('dartvel: could not seed the documents made in Studio into the database.');
    }
  }'''}
  // Somebody to grant. Sign-up and sign-in authenticate through the provider
  // the application installed before this, and a web-server binary runs no
  // application code before this, so with nothing installed every one of
  // them answered 503 and no account could ever open Studio. Accounts go in
  // this process's database, so they outlive a restart and every web process
  // sees them. An application that installed its own provider keeps it; with
  // no database there is nowhere to keep an account, and none is installed.
${telegramProvider == null ? '' : '''  if (!core.DVAuthEndpoints.installed) {
    core.DVAuthEndpoints.install(credentials: core.DVCredentialGuard(
      provider: ${telegramProvider.name}.${telegramProvider.authProviders['telegram']}));
  }'''}
  if (dartvelDatabase != null && !core.DVAuthEndpoints.installed) {
    core.DVAuthEndpoints.install(credentials: core.DVCredentialGuard(
      provider: core.DVDatabaseAuthProvider(dartvelDatabase),
      // Counted in the database: a limit that lived in each process's memory
      // would be doubled by a second instance and reset by a restart.
      velocity: core.DVVelocityLimiter(store: dartvelVelocityStore(dartvelDatabase))));
  }
  // Where external sign-ins keep their links and pending starts, and where
  // starts are counted: this process's database, shared by every instance.
  if (dartvelDatabase != null && !core.DVExternalSignIn.storeInstalled) {
    core.DVExternalSignIn.useStore(core.DVDatabaseExternalIdentityStore(dartvelDatabase));
    core.DVExternalSignIn.useStartCounter(dartvelVelocityStore(dartvelDatabase));
  }${authenticates ? '''
  // dartvel.platformApi: API keys and OAuth tokens authenticate on every
  // route, over the database this process resolves on the first request
  // that presents one -- an application may configure DV.Database after
  // the server starts.
  core.DVPlatformApi.install(dartvelPlatformApi!, database: () => const core.DVDatabase().configuredAdapter ?? stores.database);''' : ''}
  // Every @DVBackendCron schedule, registered and ticking. Nothing did this
  // before: the schedules were generated into a list and the only thing that
  // ever built a DVScheduler was the scheduler's own unit test, so a job
  // declared on a function never ran once in a served application. Returns
  // without starting a timer when there are no schedules.
  // Every @DVAITool, registered so a provider can call one. The generated
  // list carried a name, a description and a file path and nothing else,
  // which is a catalogue rather than a tool: an assistant could read that a
  // function existed and had no way to run it.
  registerDartvelAITools();
  // Only in a process that ticks them: one given no role, which is the whole
  // deployment. A declared web process is one of several, and every one of
  // them ticking would fire each schedule once per instance.
  if (processConfiguration.ticksSchedules) {
    _dartvelScheduleTimer?.cancel();
    // Claimed in the shared database when there is one: a whole deployment
    // scaled to two instances is two processes ticking.
    _dartvelScheduleTimer = dartvelStartBackendSchedules(every: scheduleTick, clock: scheduleClock, lease: scheduleLease ?? stores.scheduleLeaseFor(processConfiguration));
    // Accounts whose deletion window has closed, erased through DVQueues.
    // Ticks with no window declared too: a deletion scheduled under one the
    // project has since removed still falls due.
    _dartvelAccountSweepTimer?.cancel();
    _dartvelAccountSweepTimer = dartvelStartAccountDeletionSweep(every: scheduleTick);
    // Retention swept daily and open erasures run before their deadline,
    // each occurrence claimed like the application's schedules. Null where
    // DV.Privacy is not configured.
    _dartvelPrivacyTimer?.cancel();
    _dartvelPrivacyTimer = core.DVPrivacyRuntime.startSchedules(every: scheduleTick, clock: scheduleClock, lease: scheduleLease ?? stores.scheduleLeaseFor(processConfiguration), onFailure: core.DVServerCrashes.recordScheduled);
    // dartvel.backup: the scheduled backup, claimed like the schedules.
    _dartvelBackupTimer?.cancel();
    _dartvelBackupTimer = core.DVBackupRuntime.startSchedules(every: scheduleTick, clock: scheduleClock, lease: scheduleLease ?? stores.scheduleLeaseFor(processConfiguration));
    // Change capture's pass: backfill a destination never copied to,
    // dispatch what is pending, measure lag, prune the log. A process given
    // no role is the whole deployment and runs those jobs itself; with roles
    // declared, the worker does. Null where capture is not configured.
    _dartvelCaptureTimer?.cancel();
    _dartvelCaptureTimer = framework.DVCaptureRuntime.startSchedules(every: scheduleTick, work: !processConfiguration.roleDeclared);
    // Background functions: with no role declared this process runs the calls it takes.
    _dartvelBackgroundTimer?.cancel();
    _dartvelBackgroundTimer = _dvStartBackgroundWorker(work: !processConfiguration.roleDeclared);
  } else if (dartvelBackendCronEntries.isNotEmpty) {
    stdout.writeln('dartvel: DARTVEL_ROLE=web, so this process does not tick the \${dartvelBackendCronEntries.length} backend schedule(s); the DARTVEL_ROLE=cron process runs them.');
  }
  // Who each request came from, for every per-source limit: the peer, or the
  // client a trusted proxy reports. Before the router, so no request is
  // counted by the default that trusts no proxy; a range in
  // DARTVEL_TRUSTED_PROXIES that does not parse refuses the start.
  core.DVClientAddress.install(core.DVClientAddress.fromConfiguration(trustedProxies: dartvelTrustedProxies, forwardedHeader: dartvelForwardedHeader, ipv6SourcePrefix: dartvelIpv6SourcePrefix, environment: Platform.environment));
  final router = buildBackendRouter();
  final bindHost = host ?? cfg.backendHost;
  final bindPort = port ?? processConfiguration.port;
  // A caller's argument wins over the configuration, so a test or a
  // second entrypoint can still override either; the configuration is
  // what an application gets when it says nothing here, which is what
  // every generated entrypoint does.
  await dartvelPrivacyStarted;
  // The Shorebird patch source, ahead of the application's routes, when
  // shorebird.yaml says patches come from this server. A request that is not
  // the updater's or a publish falls through to the application unread.
  final String? patchPrefix = dartvelPatchSourcePrefix;
  final core.DVShorebirdPatchSource? patchSource = patchPrefix == null
      ? null
      : core.DVShorebirdPatchSource(
          updatesRoot ?? Platform.environment['DARTVEL_UPDATES_DIR'] ?? '.dartvel\${Platform.pathSeparator}updates',
          publishToken: Platform.environment['DARTVEL_UPDATES_TOKEN'],
        );
  final Future<dv.Response> Function(dv.Request) application = patchSource == null
      ? router.call
      : (dv.Request request) async => await patchSource.respond(request, prefix: patchPrefix!) ?? await router.call(request);
  // The admin dashboard, at its mount, from files that are not under
  // [spaRoot] -- every file there is served to anybody. A caller who may not
  // see it falls through to the application, which answers the path exactly
  // as it answers any route it does not serve.
${studioOff ? '''  // Studio is off (dartvel.admin.enabled: false): no dashboard, no published
  // pages, no data API of models designed in it. Nothing of it is compiled in,
  // and its mount is a path like any other the application does not serve.
  // Nothing is published without Studio, and the web app still asks on
  // every page: an empty list, not a 404 in every visitor's console.
  final core.DVPublishedPages noPublishedPages = core.DVPublishedPages(database: () => null);
  final Future<dv.Response> Function(dv.Request) handler =
      (dv.Request request) async => await noPublishedPages.respond(request) ?? await application(request);
  const core.DVPublishedPages? publishedPages = null;''' : '''  // Studio is behind dartvelStudio, which a release build without it sets
  // false: AOT then compiles none of what follows into the binary.
  final core.DVAdminServer? adminServer = !dartvelStudio || admin == null || adminRoot == null
      ? null
      : core.DVAdminServer(mount: admin, root: adminRoot, models: ${studioModules.isEmpty ? 'dartvelStudioModels' : '<core.DVStudioModelSpec>[...dartvelStudioModels, ${studioModules.map(((String, String) m) => '...${m.$2}.dartvelStudioModels').join(', ')}]'}, database: dartvelDatabase, devGrant: studioDevGrant, sourceRoot: studioSourceRoot, structureRoot: studioStructureRoot, webRoot: spaRoot, title: '${esc('Studio · $pkgName')}', studioParts: studioParts);
  // A fresh deployment has no Studio owner: print a one-time setup code to
  // this log, keeping only its hash, so the first person who can read it
  // claims Studio at <mount>/setup. Says nothing once anybody holds a grant,
  // and nothing on a development server, whose grant already opens Studio.
  try {
    await adminServer?.announceSetupCode();
  } on Object {
    stderr.writeln('dartvel: could not prepare the Studio setup code. Print one with dartvel admin setup-code.');
  }
  // @DVModel(workflow: true): a scheduled publish or withdrawal runs at its
  // slot. Safe in several processes: each schedule is claimed once.
  _dartvelWorkflowTimer?.cancel();
  _dartvelWorkflowTimer = adminServer?.api.startWorkflowSchedules();
  final Future<dv.Response> Function(dv.Request) withAdmin = adminServer == null
      ? application
      : (dv.Request request) async => await adminServer.respond(request) ?? await application(request);
  // The page documents Studio published, which the web app reads to let a
  // stored page take over its route without a rebuild. Public: a published
  // page is what the site shows anybody.
  final core.DVPublishedPages? publishedPages = !dartvelStudio ? null : core.DVPublishedPages(database: () => const core.DVDatabase().configuredAdapter ?? dartvelDatabase);
  // The redirects saved in Studio: read by the page fallback through a
  // cache a Studio write clears, so a redirect saved there is answered with
  // no rebuild. A build without Studio stores none and reads none.
  if (dartvelStudio) core.DVStoredRedirects.install(() => const core.DVDatabase().configuredAdapter ?? dartvelDatabase);
  // The data API of the models designed in Studio: their records, read and
  // written through the same checks Studio's own writes go through, for the
  // callers each model's access allows.
${dataApi.enabled ? '  // Served by modelData ahead of the application, below: outside access is on.' : '  final core.DVModelDataApi? modelData = !dartvelStudio ? null : core.DVModelDataApi(database: () => const core.DVDatabase().configuredAdapter ?? dartvelDatabase);'}
  // Interface text changed in Studio's Translations screen: applied to every
  // page this serves, and one JSON per language at /_dartvel/i18n for the app.
  final core.DVInterfaceText? interfaceText = adminServer?.api.interfaceText;
  core.DVInterfaceText.served = interfaceText;
  // A release with Studio compiled out publishes nothing, and the web app
  // still asks on every page: an empty list, not a 404.
  final core.DVPublishedPages noPublishedPages = core.DVPublishedPages(database: () => null);
  final Future<dv.Response> Function(dv.Request) handler = publishedPages == null${dataApi.enabled ? '' : ' || modelData == null'}
      ? (dv.Request request) async => await noPublishedPages.respond(request) ?? await withAdmin(request)
      : (dv.Request request) async => await publishedPages.respond(request) ?? ${dataApi.enabled ? '' : 'await modelData.respond(request) ?? '}await interfaceText?.respond(request) ?? await withAdmin(request);'''}
  // The documentation site, when the build carries one: its mount is its own,
  // ahead of everything else, and what it hides falls through to the
  // application like any path nobody serves. Independent of Studio.
${!dataApi.enabled ? '  final Future<dv.Response> Function(dv.Request) dataHandler = handler;' : '''  // The model data API (dartvel.dataApi): every data model's records at
  // /_dartvel/data, and at its stable alias ${dataApi.path} for other sites
  // and apps -- one handler at two addresses, ahead of the application's
  // routes. A path it does not answer falls through unread.
  final core.DVModelDataApi modelData = core.DVModelDataApi(database: () => const core.DVDatabase().configuredAdapter ?? dartvelDatabase, models: ${studioModules.isEmpty ? 'dartvelStudioModels' : '<core.DVStudioModelSpec>[...dartvelStudioModels, ${studioModules.map(((String, String) m) => '...${m.$2}.dartvelStudioModels').join(', ')}]'}, config: core.DVDataApiConfig.fromPubspec(conv.jsonDecode($dataApiDeclaration)));
  final Future<dv.Response> Function(dv.Request) dataHandler =
      (dv.Request request) async => await modelData.respond(request) ?? await handler(request);'''}
  final core.DVDocsServer? docsServer = docs == null || docsRoot == null || !docs.enabled
      ? null
      : core.DVDocsServer(mount: docs, root: docsRoot, adminMount: admin ?? const core.DVAdminMount(path: '/__studio', enabled: true, requiresAuth: true));
  final Future<dv.Response> Function(dv.Request) siteHandler = docsServer == null
      ? dataHandler
      : (dv.Request request) async => await docsServer.respond(request) ?? await dataHandler(request);
  return dv.serve(siteHandler, host: bindHost, port: bindPort, tls: tls, h2c: h2c, cors: cors ?? dartvelConfiguredCors, spaRoot: spaRoot, pageData: dartvelPageData, sitemapEntries: dartvelSitemapEntries, pageStore: pageStore, publishedRoutes: publishedPages?.routes, compression: compression ?? dartvelCompression, securityHeaders: dartvelSecurityHeaders, pageContentSecurityPolicy: dartvelPageContentSecurityPolicy, previewMembership: previewMembership, requestTimeout: dartvelRequestTimeoutSeconds == null ? const Duration(seconds: 60) : Duration(seconds: dartvelRequestTimeoutSeconds!), maxBodyBytes: maxBodyBytes ?? dartvelMaxBodyBytes, routeBodyLimits: <dv.DVRouteBodyLimit>[
    // A patch is larger than a request body usually is.
    if (patchPrefix != null) dv.DVRouteBodyLimit('POST', '\$patchPrefix/_dartvel/publish', $dvPatchPublishMaxBytes),
    ...router.bodyLimits,
  ]);
}

/// The schedule timer this process started, so a stopped process stops it.
Timer? _dartvelScheduleTimer;

/// The account deletion sweep this process started, likewise.
Timer? _dartvelAccountSweepTimer;

/// The retention sweep and erasure deadline schedules, likewise.
Timer? _dartvelPrivacyTimer;

/// The scheduled backup, likewise.
Timer? _dartvelBackupTimer;

/// Configures DV.Analytics and DV.Privacy in a worker or cron process over
/// the database it shares, as a web process does, and starts the privacy
/// walk: its tables, and its erasure and retention jobs.
Future<void> _dartvelStartBackendPrivacy(core.DVProcessStores stores) async {
  final core.DVDatabaseAdapter? database = const core.DVDatabase().configuredAdapter ?? stores.database;
  if (database != null) configureDartvelAnalytics(database: () => database);
  configureDartvelBackendPrivacy(database: database, environment: Platform.environment);
  await core.DVPrivacyRuntime.start();
}

/// OpenTelemetry export from `dartvel.openTelemetry`, with the standard
/// OTEL_* environment variables over it: traces, metrics and logs to any
/// OTLP collector, with no code. Off unless the section enables it or the
/// deployment names an endpoint. A process that cannot install it says so
/// and serves anyway: telemetry is not a reason to be down.
void _dartvelInstallOpenTelemetry() {
  try {
    core.DVOpenTelemetry.install(
      core.DVOpenTelemetryConfig.parse(conv.jsonDecode($openTelemetryDeclaration)),
      environment: Platform.environment,
    );
  } on Object catch (error) {
    stderr.writeln('dartvel: OpenTelemetry export is off: \$error');
  }
}

bool _dartvelServerCrashesInstalled = false;

/// Installs crash reporting in this server process, as [role].
///
/// Records go in DARTVEL_CRASH_DIR, else `crashes` in DARTVEL_DATA_DIR, else `.dartvel/crashes` beside the
/// application, and the server's install id is kept beside them. A request
/// that answers 500, a schedule that throws and a job dead-lettered after its
/// last attempt are each recorded as unhandled. A process that cannot install
/// it says so and serves anyway: crash reporting is not a reason to be down.
void _dartvelInstallServerCrashes(core.DVProcessRole role) {
  if (_dartvelServerCrashesInstalled) return;
  _dartvelServerCrashesInstalled = true;
  try {
    final String directory = core.dvServerCrashDirectoryFor(
      appId: '$pkgName',
      environment: Platform.environment,
      currentDirectory: Directory.current.path,
      tempDirectory: Directory.systemTemp.path,
    );
    final File idFile = File('\$directory/install-id');
    String installId = idFile.existsSync() ? idFile.readAsStringSync().trim() : '';
    if (!RegExp(r'^[0-9a-f]{32}\$').hasMatch(installId)) {
      installId = core.dvAnalyticsRandomId();
      Directory(directory).createSync(recursive: true);
      idFile.writeAsStringSync(installId, flush: true);
    }
    core.DVServerCrashes.install(
      appId: '$pkgName',
      release: '${esc(crashRelease)}',
      role: role,
      store: core.DVFileCrashStore(directory),
      installId: installId,
      // dartvel.crashes, as the build checked it.
      config: core.DVCrashConfig.parse(conv.jsonDecode(r'${jsonEncode(crashes.toDeclaration())}')),
      ${servesCrashes ? '// Kept in this application\'s own table, as its clients\' reports are.\n      sink: core.DVCrashSink.repository(core.DVDatabaseCrashReportRepository.application()),' : '// No sink declared: reports are kept here and nowhere else.'}
      platform: Platform.operatingSystem,
    );
    core.DVQueues.onJobDeadLettered = core.DVServerCrashes.record;
  } on Object catch (error) {
    stderr.writeln('dartvel: crash reporting could not be installed in this process (\${error.runtimeType}); its unhandled errors are not recorded.');
  }
}

/// Runs the backend as what this process was told to be.
///
/// The one entry point every deployment starts: `.dart_tool/dartvel_server.dart`
/// calls it, and a provisioned unit or a container runs the same binary under
/// a different DARTVEL_ROLE (or `--role` in [arguments]):
///
///  * `web`, and a process given no role: serves on DARTVEL_PORT, else the
///    generated port. Given no role it is the whole deployment and ticks the
///    schedules; declared `web` it leaves them to the cron process.
///  * `worker`: works the DVQueues jobs in DARTVEL_QUEUE on the database
///    DATABASE_URL names, with every @DVJob handler a server can run, and
///    serves nothing. It refuses to start with no DATABASE_URL, where it
///    could never receive a job, and with no handler it can run. `--max-jobs`
///    returns once that many completed.
///  * `cron`: ticks the schedules, claiming each occurrence in that database
///    (or through [scheduleLease]), and serves nothing. It refuses to start
///    with no DATABASE_URL, where a second cron process would fire every
///    schedule again, unless DARTVEL_SCHEDULE_LEASE=none says it is alone.
///
/// A worker or cron process given DARTVEL_HEALTH_PORT answers GET /healthz
/// there, and nothing else.
///
/// Throws core.DVProcessConfigurationError, before anything starts, for a
/// role, port or queue it cannot honour. Returns when [until] completes.
/// The arguments this process was started with, for the boot functions.
List<String> _dartvelArguments = const <String>[];

Future<void> dartvelMain(List<String> arguments, {Future<void>? until, core.DVPreviewMembership? previewMembership, core.DVScheduleLease? scheduleLease, DateTime Function()? scheduleClock, Duration scheduleTick = const Duration(seconds: 20), String? webRoot, core.DVDatabaseConnection? defaultDatabase, String? updatesRoot, core.DVAdminMount? admin, String? adminRoot, Map<String, Uint8List> studioParts = const <String, Uint8List>{}, core.DVDocsMount? docs, String? docsRoot}) async {
  _dartvelArguments = arguments;
  final core.DVProcessConfiguration process = core.DVProcessConfiguration.resolve(environment: Platform.environment, arguments: arguments, generatedPort: cfg.backendPort);
  final Future<void> stopped = until ?? Completer<void>().future;
  switch (process.role) {
    case core.DVProcessRole.web:
      final handle = await startBackend(previewMembership: previewMembership, process: process, scheduleLease: scheduleLease, scheduleClock: scheduleClock, scheduleTick: scheduleTick, spaRoot: webRoot, defaultDatabase: defaultDatabase, updatesRoot: updatesRoot, admin: admin, adminRoot: adminRoot, studioParts: studioParts, docs: docs, docsRoot: docsRoot);
      stdout.writeln('dartvel backend listening on http://\${handle.host}:\${handle.port}\${cfg.apiBasePath}');
      await stopped;
      _dartvelScheduleTimer?.cancel();
      _dartvelAccountSweepTimer?.cancel();
      _dartvelBackupTimer?.cancel();
      _dartvelPrivacyTimer?.cancel();
      _dartvelCaptureTimer?.cancel();
      _dartvelBackgroundTimer?.cancel();
      await handle.stop();
      // What is still queued for the collector, before the process goes.
      await core.DVOpenTelemetry.shutdown();
    case core.DVProcessRole.worker:
      // The same start a web process makes, less what only serving needs: a
      // preview's worker must consume the preview's queues, and a module's
      // models resolve their tables the same way in a job as in a request.
      core.DVPreviewServer.start(Platform.environment, membership: previewMembership);
      // A job that fails until it is dead-lettered is this worker's crash.
      _dartvelInstallServerCrashes(process.role);
      _dartvelInstallOpenTelemetry();
      configureDartvelHttp();
      // dartvel.webhooks: the envelope and signature deliveries go out in.
      _dartvelConfigureWebhooks();
      // dartvel.billing: the provider DV.Billing builds at first use.
      _dartvelConfigureBilling();
      registerDartvelModules();$tenancyConfiguration
      // The module state the serving process keeps, mirrored: a switched-off
      // module's jobs and schedules see it off here too. No hook runs in this
      // process; the serving one runs them.
      try {
        core.dvModuleRegistry.adopt(await core.DVModuleStateStore.forServer(null).load());
      } on Object catch (error) {
        stderr.writeln('dartvel: module state could not be read, so every module counts as on: \$error');
      }
      registerDartvelAITools();
      // The codecs and the handlers a server can run, and the queue this
      // deployment's processes share. Neither was here, because the jobs
      // file imported dartvel_flutter, so every worker refused to start.
      registerDartvelJobs();
      _dvRegisterBackgroundFunctions();
      // The account erasure job, for a worker given its queue.
      configureDartvelBackendAccounts();
      final core.DVProcessStores workerStores = core.DVProcessStores.install(fallback: defaultDatabase);
      await _dartvelPrepareDatabase(workerStores);
      await _dartvelInstallCache(workerStores.database);
      await _dartvelInstallSync();
      await configureDartvelBackendSigning(database: workerStores.database, environment: Platform.environment);
      configureDartvelBackendLimits(workerStores.database);
      await framework.dvRunBoot(boot.dartvelBootSteps, core.DVBoot(entry: const core.DVEntry.server(role: core.DVServerRole.worker), args: arguments));
      // DV.Privacy, so an erasure or a retention sweep queued elsewhere runs
      // here -- the account erasure job included.
      // Change capture, so the delivery and backfill jobs the schedule
      // dispatches run here, on each destination's own queue.
      _dartvelConfigureCapture(const core.DVDatabase().configuredAdapter ?? workerStores.database);
      await framework.DVCaptureRuntime.start();
      await _dartvelStartBackendPrivacy(workerStores);
      if (!const core.DVQueues().adapterConfigured) {
        throw const core.DVProcessConfigurationError('DARTVEL_ROLE=worker has no queue adapter: DATABASE_URL is not set, so no queue is shared with the processes that dispatch jobs, and this worker would never receive one.');
      }
      for (final MapEntry<String, String> skipped in dartvelClientOnlyJobHandlers.entries) {
        stderr.writeln('dartvel worker: \${skipped.key} jobs cannot run in this process: \${skipped.value}.');
      }
      if (!const core.DVQueues().hasHandlers) {
        throw const core.DVProcessConfigurationError('DARTVEL_ROLE=worker and no @DVJob.handler this server can run is registered, so every job it reserved would be dead-lettered.');
      }
      final core.DVProcessHealth? workerHealth = await _dartvelServeHealth(process);
      stdout.writeln('dartvel worker working \${process.queues.join(', ')}');
      try {
        final int done = await core.DVQueueWorker(queues: <String>[...process.queues, ...framework.DVCaptureRuntime.queues]).run(until: stopped, maxJobs: process.maxJobs);
        if (process.maxJobs != null) {
          stdout.writeln('Processed \$done job(s) from \${process.queues.join(', ')}.');
        }
      } finally {
        await workerHealth?.close();
        await core.DVOpenTelemetry.shutdown();
      }
    case core.DVProcessRole.cron:
      core.DVPreviewServer.start(Platform.environment, membership: previewMembership);
      // A schedule that throws is this cron process's crash.
      _dartvelInstallServerCrashes(process.role);
      _dartvelInstallOpenTelemetry();
      configureDartvelHttp();
      // dartvel.webhooks: the envelope and signature deliveries go out in.
      _dartvelConfigureWebhooks();
      // dartvel.billing: the provider DV.Billing builds at first use.
      _dartvelConfigureBilling();
      registerDartvelModules();$tenancyConfiguration
      // The module state the serving process keeps, mirrored: a switched-off
      // module's jobs and schedules see it off here too. No hook runs in this
      // process; the serving one runs them.
      try {
        core.dvModuleRegistry.adopt(await core.DVModuleStateStore.forServer(null).load());
      } on Object catch (error) {
        stderr.writeln('dartvel: module state could not be read, so every module counts as on: \$error');
      }
      registerDartvelAITools();
      // A schedule may dispatch a job, and that job has to reach the worker.
      registerDartvelJobs();
      _dvRegisterBackgroundFunctions();
      // The account deletion sweep ticks where the schedules do.
      configureDartvelBackendAccounts();
      _dartvelConfigureBackups();
      final core.DVProcessStores stores = core.DVProcessStores.install(fallback: defaultDatabase);
      core.DVBackupRuntime.install(connection: stores.connection, database: stores.database);
      await _dartvelPrepareDatabase(stores);
      await _dartvelInstallCache(stores.database);
      await _dartvelInstallSync();
      await configureDartvelBackendSigning(database: stores.database, environment: Platform.environment);
      configureDartvelBackendLimits(stores.database);
      await framework.dvRunBoot(boot.dartvelBootSteps, core.DVBoot(entry: const core.DVEntry.server(role: core.DVServerRole.cron), args: arguments));
      // Each occurrence claimed in the shared database, so a second cron
      // process fires nothing twice. With none shared this throws rather than
      // start, unless DARTVEL_SCHEDULE_LEASE=none says this one is alone.
      final core.DVScheduleLease? lease = scheduleLease ?? stores.scheduleLeaseFor(process);
      if (lease == null) {
        stdout.writeln('dartvel cron: DARTVEL_SCHEDULE_LEASE=none, so no occurrence is claimed; a second cron process would fire every schedule again.');
      } else if (stores.connection?.engine == core.DVDatabaseEngine.sqlite) {
        stdout.writeln('dartvel cron: occurrences are claimed in a SQLite file, which only the processes of this host share.');
      }
      final core.DVProcessHealth? cronHealth = await _dartvelServeHealth(process);
      final Timer? timer = dartvelStartBackendSchedules(every: scheduleTick, clock: scheduleClock, lease: lease);
      final Timer? accountSweep = dartvelStartAccountDeletionSweep(every: scheduleTick);
      // Retention and erasure deadlines, claimed through the same lease.
      _dartvelConfigureCapture(const core.DVDatabase().configuredAdapter ?? stores.database);
      await framework.DVCaptureRuntime.start();
      await _dartvelStartBackendPrivacy(stores);
      final Timer? privacySchedules = core.DVPrivacyRuntime.startSchedules(every: scheduleTick, clock: scheduleClock, lease: lease, onFailure: core.DVServerCrashes.recordScheduled);
      // dartvel.backup, claimed through the same lease.
      final Timer? backupSchedule = core.DVBackupRuntime.startSchedules(every: scheduleTick, clock: scheduleClock, lease: lease);
      // Capture's pass, dispatching to the worker.
      final Timer? captureSchedules = framework.DVCaptureRuntime.startSchedules(every: scheduleTick);
      stdout.writeln(timer == null ? 'dartvel cron: this application declares no backend schedule' : 'dartvel cron ticking \${dartvelBackendCronEntries.length} backend schedule(s)');
      await stopped;
      timer?.cancel();
      accountSweep?.cancel();
      privacySchedules?.cancel();
      backupSchedule?.cancel();
      captureSchedules?.cancel();
      await cronHealth?.close();
      await core.DVOpenTelemetry.shutdown();

  }
}

/// A worker or cron process's health endpoint, on DARTVEL_HEALTH_PORT when
/// it was given one. Off by default: a port nobody asked for is a port
/// somebody has to firewall.
Future<core.DVProcessHealth?> _dartvelServeHealth(core.DVProcessConfiguration process) async {
  final int? port = process.healthPort;
  if (port == null) return null;
  final core.DVProcessHealth health = await core.DVProcessHealth.serve(host: cfg.backendHost, port: port, role: process.role);
  stdout.writeln('dartvel \${process.role.name} health on http://\${cfg.backendHost}:\${health.port}/healthz');
  return health;
}
''';
    // models.g.dart imports Flutter, which a pure-Dart server cannot resolve.
    // Import it only when a backend function actually names a data model.
    final String modelsImport = "import 'package:$pkgName/dartvel_client/models.g.dart';\n";
    final String routesBody = backendRoutes.replaceFirst(modelsImport, '');
    // Masked: a model's name inside a string (the schema JSON, a capture
    // declaration) is data, not a reference to the type.
    final String routesCode = dvDartSourceView(routesBody).masked;
    final bool namesAModel = declaredModels.any((String model) => RegExp('\\b${RegExp.escape(model)}\\b').hasMatch(routesCode));
    File(p.join(backendOut.path, 'dartvel_backend_routes.g.dart'))
        .writeAsStringSync(namesAModel ? backendRoutes : routesBody);

    // The binary a deployment runs. Every unit dartvel infra renders and the
    // image dartvel deploy writes start this one program and tell it its role
    // and port through the environment; before it there was no entry point
    // but the dev server's, which bound the generated port and nothing else.
    File(p.join(backendOut.path, 'dartvel_server.dart')).writeAsStringSync('''
// GENERATED – do not edit.
//
// The backend's entry point, compiled with
//   dart compile exe .dart_tool/dartvel_server.dart -o server
// One binary, run as the web server, a queue worker or the schedules:
// DARTVEL_ROLE (or --role) is web, worker or cron, DARTVEL_PORT is the port a
// web process binds, and DARTVEL_QUEUE the queues a worker works. DATABASE_URL
// is what the processes share: the queue, and the claim on each schedule
// occurrence. DARTVEL_HEALTH_PORT gives a worker or cron process /healthz.
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' as core;

import 'dartvel_backend_routes.g.dart' as gen;

Future<void> main(List<String> arguments) async {
  try {
    await gen.dartvelMain(arguments);
  } on core.DVProcessConfigurationError catch (error) {
    // EX_CONFIG: a supervisor restarting this will not fix it.
    stderr.writeln('dartvel: \$error');
    exit(78);
  }
}
''');

    // Backend bind config. `dartvel dev` prints dvGenBuildId when the backend
    // starts, to say which generated backend is the one running. That was a
    // wall-clock stamp, which changed on every build whether or not the
    // backend had; a hash of the routes the server runs changes exactly when
    // they do.
    final String backendHash = sha256
        .convert(utf8.encode(backendRoutes))
        .toString()
        .substring(0, 16);
    File(p.join(backendOut.path, 'dartvel_backend.g.dart'))
        .writeAsStringSync('''
// GENERATED – do not edit.
library dartvel_backend_config;
const String backendHost = '${esc(backendHost)}';
const int    backendPort = $backendPort;
const String apiBasePath = '${esc(apiBasePath)}';
/// A hash of the generated backend routes, not a time.
const String dvGenBuildId = '$backendHash';
''');

    // Client function-style API (tRPC-like): generate convenient call helpers
    final sbClient = StringBuffer();
    sbClient.writeln('// GENERATED – do not edit.');
    sbClient.writeln('// ignore_for_file: unused_element');
    sbClient.writeln('library dartvel_client_functions;');
    sbClient.writeln("import 'dart:convert';");
    sbClient.writeln("import 'dart:math' as math;");
    sbClient.writeln("import 'package:dartvel_core/dartvel.dart';");
    // The device queue an offline: true function is sent through.
    sbClient.writeln("import 'package:dartvel_core/framework.dart' show DVOfflineCalls;");
    // What a form's submission adds to every request it makes (dartvel.forms).
    sbClient.writeln("import 'package:dartvel_core/framework.dart' as dv_form show dvFormProofHeaders;");
    // The runtime import is decided after the body is written; see below.
    sbClient.writeln('''
/// Multipart fields for a generated POST. Modelled here rather than taken
/// from an HTTP package, so a generated client imposes no client library on
/// the application.
class DartvelFormData {
  final Map<String, String> fields;
  DartvelFormData(this.fields);

  factory DartvelFormData.fromMap(Map<Object?, Object?> map) =>
      DartvelFormData(<String, String>{
        for (final entry in map.entries)
          if (entry.key != null) '\${entry.key}': '\${entry.value ?? ''}',
      });
}
''');
    sbClient.writeln('''
/// Shared generated client state for auth and custom request headers.
class DartvelClient {
  static Map<String, String> defaultHeaders = <String, String>{};

  static void setAuthToken(String token, {String scheme = 'Bearer'}) {
    defaultHeaders['Authorization'] = token.isEmpty ? '' : '\$scheme \$token';
    if (defaultHeaders['Authorization']!.isEmpty) {
      defaultHeaders.remove('Authorization');
    }
  }
}
''');
    sbClient.writeln(
      "final String _dvCsrfToken = (() { try { return const DVCSRF().token(); } catch (_) { final random = math.Random.secure(); const alphabet = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'; return String.fromCharCodes(List<int>.generate(32, (_) => alphabet.codeUnitAt(random.nextInt(alphabet.length)))); } })();",
    );
    sbClient.writeln(
      'bool _dvRequiresCsrf(String method) => const DVCSRF().requiresValidation(method);',
    );
    sbClient.writeln(
      'Map<String, String> _dvHeadersWithCsrf(String method, Map<String, String> headers) { if (!_dvRequiresCsrf(method)) return headers; return {...headers, ...dv_form.dvFormProofHeaders(), DVCSRF.headerName: headers[DVCSRF.headerName] ?? _dvCsrfToken}; }',
    );
    sbClient.writeln(
      'Object? _dvPayloadWithCsrf(String method, Object? payload) { if (!_dvRequiresCsrf(method)) return payload; if (payload is DartvelFormData) { payload.fields.putIfAbsent(DVCSRF.fieldName, () => _dvCsrfToken); return payload; } if (payload is Map<Object?, Object?>) { final copy = Map<String, Object?>.from(payload); copy.putIfAbsent(DVCSRF.fieldName, () => _dvCsrfToken); return copy; } return payload; }',
    );
    sbClient.writeln('''
/// Encodes a payload for the wire, and reports the content type it used.
///
/// The shape decides the encoding: multipart for a form, urlencoded when the
/// caller asked for it, JSON otherwise. An explicit content-type header from
/// the caller wins, because it is the caller who knows what the endpoint
/// expects.
({List<int> body, String? contentType}) _dvEncodeBody(
    Object? payload, String? declaredType) {
  if (payload == null) return (body: const <int>[], contentType: null);
  if (payload is DartvelFormData) {
    final boundary = dvGenerateMultipartBoundary();
    return (
      body: dvEncodeMultipartFields(boundary: boundary, fields: payload.fields),
      contentType: 'multipart/form-data; boundary=\$boundary',
    );
  }
  if (payload is List<int>) return (body: payload, contentType: declaredType);
  if (payload is String) {
    return (body: utf8.encode(payload), contentType: declaredType);
  }
  final type = (declaredType ?? '').toLowerCase();
  if (payload is Map && type.contains('application/x-www-form-urlencoded')) {
    final fields = <String, String>{};
    payload.forEach((Object? k, Object? v) {
      if (k == null || v == null) return;
      fields['\$k'] = v is List
          ? v.map((Object? e) => e?.toString() ?? '').join(',')
          : v.toString();
    });
    return (
      body: dvEncodeFormBody(<(String, String)>[\n        for (final e in fields.entries) (e.key, e.value),\n      ]),
      contentType: declaredType,
    );
  }
  return (
    body: utf8.encode(jsonEncode(payload)),
    contentType: declaredType ?? 'application/json; charset=utf-8',
  );
}

Map<String, String> _dvPrepareHeaders(
    String methodUpper, Map<String, String>? headers) {
  final merged = <String, String>{
    ...DartvelClient.defaultHeaders,
    ...(headers ?? const <String, String>{}),
  };
  return _dvHeadersWithCsrf(methodUpper, merged);
}

/// Sends a generated call. A function declaring `mfa:` answers a session
/// without a recent second factor with a step-up refusal; DVStepUp presents
/// the challenge the runtime installed and sends the call once more. The
/// headers are prepared per send, because a completed challenge rotates the
/// session token they carry.
Future<DVHttpResponse> _dvRequest(String method, Uri uri,
    {Object? data, Map<String, String>? headers}) {
  final methodUpper = method.toUpperCase();
  return DVStepUp.send(() {
    final hdrs = _dvPrepareHeaders(methodUpper, headers);
    final payload = _dvPayloadWithCsrf(methodUpper, data);
    final declared = hdrs['content-type'] ?? hdrs['Content-Type'];
    final encoded = _dvEncodeBody(payload, declared);
    if (encoded.contentType != null) hdrs['content-type'] = encoded.contentType!;
    return dvSendHttpRequest(DVHttpRequest(
      url: uri,
      method: methodUpper,
      headers: hdrs,
      body: encoded.body,
    ));
  });
}

/// Sends a module call carried to the backend: installed as
/// DVModuleRpc.transport, so it goes through the same request path as a
/// backend function -- session, CSRF token and step-up included.
Future<Object?> dvModuleRpcSend(String path, Map<String, Object?> arguments) async {
  final r = await _dvRequest('post', DartvelRuntime.api(path),
      data: arguments, headers: <String, String>{'content-type': 'application/json'});
  final Object? data = r.data;
  return data is Map ? data['result'] : null;
}

/// Sends a call the device kept for an offline: true backend function:
/// installed as DVOfflineCalls' sender, so the queue a previous session
/// left goes with the session and CSRF token of this one.
Future<DVHttpResponse> dvQueuedCallSend(String method, Uri uri,
        {Object? data, Map<String, String>? headers}) =>
    _dvRequest(method, uri, data: data, headers: headers);

/// Reads which modules the server has switched on and mirrors it here.
/// Installed as DV.Modules.refreshFromServer. A client that cannot reach
/// the server keeps what it had: every module counts as on until told
/// otherwise, and the server still refuses a switched-off module's calls.
Future<void> dvModuleStateRefresh() async {
  try {
    final r = await _dvRequest('get', DartvelRuntime.api(dvModuleStatePath));
    final Object? data = r.data;
    if (data is Map) dvModuleRegistry.adoptPublic(data.cast<String, Object?>());
  } on Object catch (_) {
    // Offline, or a server built before modules could be switched off.
  }
}

Stream<T> _dvStream<T>(Uri uri, T Function(Object?) fromJson,
    {String method = "GET", Object? data, Map<String, String>? headers}) async* {
  final methodUpper = method.toUpperCase();
  final hdrs = _dvPrepareHeaders(methodUpper, headers);
  final payload = _dvPayloadWithCsrf(methodUpper, data);
  final declared = hdrs['content-type'] ?? hdrs['Content-Type'];
  final encoded = _dvEncodeBody(payload, declared);
  if (encoded.contentType != null) hdrs['content-type'] = encoded.contentType!;
  final response = await dvStreamHttpRequest(DVHttpRequest(
    url: uri,
    method: methodUpper,
    headers: hdrs,
    body: encoded.body,
  ));
  final bodyStream = response.body;
''');

    sbClient.writeln("  String buffer = '';");
    sbClient.writeln('  await for (final chunk in bodyStream) {');
    sbClient.writeln('    buffer += utf8.decode(chunk);');
    sbClient.writeln('    while (true) {');
    sbClient.writeln('      final lineEnd = buffer.indexOf("\\n");');
    sbClient.writeln('      if (lineEnd == -1) break;');
    sbClient.writeln('      final line = buffer.substring(0, lineEnd).trim();');
    sbClient.writeln('      buffer = buffer.substring(lineEnd + 1);');
    sbClient.writeln('      if (line.startsWith("data:")) {');
    sbClient.writeln('        final payload = line.substring(5).trim();');
    sbClient.writeln('        if (payload.isNotEmpty) {');
    sbClient.writeln('          try {');
    sbClient.writeln('            final json = jsonDecode(payload);');
    sbClient.writeln('            yield fromJson(json);');
    sbClient.writeln('          } catch (_) {');
    sbClient.writeln('            if ("" is T) {');
    sbClient.writeln('              yield payload as T;');
    sbClient.writeln('            }');
    sbClient.writeln('          }');
    sbClient.writeln('        }');
    sbClient.writeln('      }');
    sbClient.writeln('    }');
    sbClient.writeln('  }');
    sbClient.writeln('}');

    // Every route's own client function, so a typed wrapper cannot take a
    // name one of them already has: two declarations of one name is a
    // compile error inside a generated file, pointing at nothing.
    //
    // Per namespace. The application's own functions are top-level, as they
    // always were; each mounted module's are members of a class of its own,
    // reached as DV.Modules.<id>Functions. Two modules each listing their
    // own records with `_list` -- at /rooms/list and /bookings/list -- put
    // two top-level `list` functions in this file, and the application
    // stopped compiling at the end of a web build. A module's own pages call
    // the client generated in the module, so nothing it ships changes.
    final List<String> clientOwners = <String>{
      '',
      for (final e in backendEntries) e['owner'] ?? '',
    }.toList();
    final List<Map<String, String>> clientEntries = <Map<String, String>>[
      for (final String owner in clientOwners)
        ...backendEntries.where((e) => (e['owner'] ?? '') == owner),
    ];
    final Map<String, Map<String, String>> routeFunctionNamesByOwner =
        <String, Map<String, String>>{
          for (final String owner in clientOwners)
            owner: <String, String>{
              for (final e in backendEntries)
                if ((e['owner'] ?? '') == owner)
                  RouteUtils.funcNameForFromUrl(e['method']!, e['path']!):
                      '${e['method']!.toUpperCase()} ${e['path']!}',
            },
        };
    // The names written in each namespace, for the forwarders below.
    final Map<String, List<String>> clientNamesByOwner =
        <String, List<String>>{};
    String moduleFunctionsClass(String owner) => _dvModuleFunctionsClass(owner);

    // The application's types the typed wrappers below name.
    final Set<String> clientTypeImports = <String>{};
    // The data models they name, which come from models.g.dart. A model is
    // declared nowhere an application file imports -- it is generated -- so
    // the imports above never find one, and a function returning Post
    // compiled against dartvel_core's @Post annotation instead.

    final Set<String> clientModelTypes = <String>{};
    String openOwner = '';
    for (final e in clientEntries) {
      final String owner = e['owner'] ?? '';
      if (owner != openOwner) {
        if (openOwner.isNotEmpty) sbClient.writeln('}\n');
        final String className = moduleFunctionsClass(owner);
        sbClient
          ..writeln('/// The `$owner` module\'s backend functions, as this')
          ..writeln('/// application calls them: DV.Modules.'
              '${dvModuleGetterName(owner)}Functions.')
          ..writeln('class $className {')
          ..writeln('  const $className();')
          ..writeln();
        openOwner = owner;
      }
      final Map<String, String> routeFunctionNames =
          routeFunctionNamesByOwner[owner]!;
      final List<String> clientNames = clientNamesByOwner.putIfAbsent(
        owner,
        () => <String>[],
      );
      final method = e['method']!;
      final urlPath = e['path']!;
      final colon = RouteUtils.toColonPath(urlPath);
      final fname = RouteUtils.funcNameForFromUrl(method, urlPath);
      // Where the client sends the call: the rawPath from the host root, or
      // the generated path and its suffix under the API base path.
      final String clientRawPath = e['rawPath'] ?? '';
      final String clientPath = clientRawPath.isNotEmpty
          ? clientRawPath
          : RouteUtils.toColonPath('$urlPath${e['rawPathSuffix'] ?? ''}');
      final String runtimeUrl = clientRawPath.isNotEmpty
          ? 'DartvelRuntime.raw'
          : 'DartvelRuntime.api';
      final paramSig = RouteUtils.paramsListFor(colon);
      final hasParams = paramSig.isNotEmpty;
      final sig =
          '{ ${hasParams ? ('$paramSig, ') : ''}Map<String, Object?>? query, Object? body, Map<String, String>? headers }';
      final names = RegExp(r':([a-zA-Z0-9_]+)')
          .allMatches(colon)
          .map((m) => m.group(1)!)
          .toList();
      final paramMap = hasParams
          ? ('{ ${names.map((n) => "'$n': $n").join(', ')} }')
          : 'const <String, Object?>{}';
      final argsNamed =
          '${hasParams ? ('${names.map((n) => '$n: $n').join(', ')}, ') : ''}query: query, body: body, headers: headers';

      sbClient.writeln('Future<DVHttpResponse> $fname($sig) async {');
      sbClient.writeln("  String routePath = '${esc(clientPath)}';");
      sbClient.writeln('  final Map<String, Object?> pp = $paramMap;');
      sbClient.writeln(
        "  pp.forEach((k, v) { final rep = (v is List) ? v.map((e)=>e.toString()).join('/') : ((v?.toString()) ?? ''); routePath = routePath.replaceAll(':\$k', Uri.encodeComponent(rep)); });",
      );
      sbClient.writeln('  final base = $runtimeUrl(routePath);');
      if (method == 'get' || method == 'head') {
        sbClient.writeln('  final q = <String, String>{};');
        sbClient.writeln(
          '  if (query != null) { query.forEach((k, v) { q[k] = v?.toString() ?? ""; }); }',
        );
        sbClient.writeln('  final uri = base.replace(queryParameters: q);');
        sbClient.writeln(
          "  return _dvRequest('$method', uri, data: body, headers: headers);",
        );
      } else {
        sbClient.writeln('  final fb = <String, Object?>{};');
        sbClient.writeln(
          '  if (query != null) { query.forEach((k, v) { fb[k] = v; }); }',
        );
        sbClient.writeln('  final uri = base;');
        sbClient.writeln(
          '  final reqHeaders = <String,String>{...(headers ?? const {})};',
        );
        if (method == 'post') {
          // Enforce multipart form-data for all generated POST endpoints
          sbClient.writeln(
            '  final reqPayload = (body is DartvelFormData) ? body : (body == null ? DartvelFormData.fromMap(fb) : (body is Map<Object?, Object?> ? DartvelFormData.fromMap(Map<String, Object?>.from(body)) : body));',
          );
        } else {
          // Other non-GET methods: honor provided payload, fall back to simple map
          sbClient.writeln(
            '  final reqPayload = (body is DartvelFormData) ? body : (body ?? fb);',
          );
        }
        sbClient.writeln(
          "  return _dvRequest('$method', uri, data: reqPayload, headers: reqHeaders);",
        );
      }
      sbClient.writeln('}');
      sbClient.writeln('');

      clientNames.addAll(<String>[fname, '${fname}Data', '${fname}As']);

      // Data-only variant
      sbClient.writeln('Future<Object?> ${fname}Data($sig) async {');
      sbClient.writeln('  final r = await $fname($argsNamed);');
      sbClient.writeln('  return r.data;');
      sbClient.writeln('}');
      sbClient.writeln('');

      // Typed variant using a mapper
      sbClient.writeln(
        'Future<T> ${fname}As<T>(T Function(Object?) fromJson, $sig) async {',
      );
      sbClient.writeln('  final r = await $fname($argsNamed);');
      sbClient.writeln('  return fromJson(r.data);');
      sbClient.writeln('}');
      sbClient.writeln('');

      // API-style typed wrapper returning backend return type, using typed function params
      final declaredParams = (e['tparams'] ?? '')
          .split(',')
          .where((s) => s.isNotEmpty)
          .toList();
      final declaredTypes = RouteUtils.splitTopLevel(e['ttypes'] ?? '');
      // Only what the caller supplies. The request (and a DVContext) is the
      // server's own: the client asked for a `Request` it cannot have, and
      // sent its toString as an argument nobody reads.
      final tparams = <String>[];
      final ttypes = <String>[];
      for (var i2 = 0; i2 < declaredParams.length; i2++) {
        final String type = i2 < declaredTypes.length ? declaredTypes[i2] : '';
        if (RouteUtils.injectedByServer(type)) continue;
        tparams.add(declaredParams[i2]);
        ttypes.add(type);
      }
      final rtype = (e['rtype'] ?? '').trim();
      final clientReturnType = _clientReturnType(rtype);
      if (rtype.isNotEmpty &&
          rtype.toLowerCase() != 'responsetype' &&
          rtype.toLowerCase() != 'response') {
        // build typed signature
        final bufSig = StringBuffer();
        bufSig.write('{ ');
        for (var i2 = 0; i2 < tparams.length; i2++) {
          final tn = tparams[i2];
          final tt = (i2 < ttypes.length && ttypes[i2].trim().isNotEmpty)
              ? ttypes[i2].trim()
              : 'String';
          bufSig.write('required $tt $tn');
          if (i2 != tparams.length - 1) bufSig.write(', ');
        }
        if (tparams.isNotEmpty) bufSig.write(', ');
        bufSig.write(
          'Map<String, Object?>? query, Object? body, Map<String, String>? headers }',
        );
        final sigApi = bufSig.toString();

        // Determine which typed params are dynamic path segments.
        final colonNames = names.toSet();
        // Build the path parameter map from dynamic path segments.
        final ppPairs = tparams
            .where((p) => colonNames.contains(p))
            .map((p) => "'$p': $p")
            .join(', ');
        final ppExpr = (ppPairs.isEmpty)
            ? 'const <String, Object?>{}'
            : '{ $ppPairs }';
        // build form body map merging provided query + typed params not in path (for non-GET)
        final qpLines = <String>[];
        for (var j = 0; j < tparams.length; j++) {
          final pName = tparams[j];
          if (colonNames.contains(pName)) continue;
          final pType = (j < ttypes.length ? ttypes[j] : '').trim();
          if (pType.startsWith('List<String')) {
            qpLines.add(
              "qq['$pName'] = ($pName).map((e)=>e.toString()).join(',');",
            );
          } else {
            qpLines.add("qq['$pName'] = ($pName).toString();");
          }
        }
        final qpAdd = qpLines.join('\n  ');

        final String abs = e['abs'] ?? '';
        final String rel = e['rel'] ?? '';
        if ((e['pkg'] ?? pkgName) == pkgName) {
          for (final String type in <String>[
            clientReturnType,
            for (var i2 = 0; i2 < tparams.length; i2++)
              if (i2 < ttypes.length) ttypes[i2],
          ]) {
            for (final RegExpMatch m in RegExp(
              r'[A-Za-z_$][\w$]*',
            ).allMatches(type)) {
              if (declaredModels.contains(m.group(0))) {
                clientModelTypes.add(m.group(0)!);
              }
            }
          }
        }
        if (abs.isNotEmpty && rel.isNotEmpty) {
          clientTypeImports.addAll(
            dvClientTypeImports(
              source: e['src'] ?? '',
              sourcePath: abs,
              projectRoot: abs.substring(0, abs.length - rel.length),
              packageName: e['pkg'] ?? pkgName,
              types: <String>[
                clientReturnType,
                for (var i2 = 0; i2 < tparams.length; i2++)
                  if (i2 < ttypes.length) ttypes[i2],
              ],
              // Imported from models.g.dart (clientModelTypes above).
              alreadyImported: (e['pkg'] ?? pkgName) == pkgName
                  ? declaredModels.toSet()
                  : const <String>{},
            ),
          );
        }

        final hasDvBackendFn =
            (e['src'] ?? '').contains('@DVBackendFunction') ||
            (e['src'] ?? '').contains('@dvBackendFunction');
        final fnameApi = (hasDvBackendFn && e['typed']!.isNotEmpty)
            ? e['typed']!
            : '${fname}Api';
        final String? clash = routeFunctionNames[fnameApi];
        if (clash != null) {
          final String bare = fnameApi.replaceFirst(
            RegExp(r'^(get|post|put|patch|delete|head|options)'),
            '',
          );
          final String suggestion = bare.isEmpty
              ? '${fnameApi}Value'
              : '${bare[0].toLowerCase()}${bare.substring(1)}';
          throw StateError(
            'The backend function _$fnameApi generates $fnameApi, which is also '
            'the client function for $clash. Rename it, for example to '
            '_$suggestion.',
          );
        }

        clientNames.add(fnameApi);

        final isStreamType = clientReturnType.startsWith('Stream<');

        if (isStreamType) {
          String innerType = 'Object?';
          final match = RegExp(r'^Stream<(.+)>$').firstMatch(clientReturnType);
          if (match != null) {
            innerType = match.group(1)!.trim();
          }

          String convStream(String t) {
            final tt = t.replaceAll(' ', '');
            if (tt == 'String') return '(v) => v as String';
            if (tt == 'int') {
              return "(v) => (v is int) ? (v as int) : (int.tryParse(v?.toString() ?? '') ?? 0)";
            }
            if (tt == 'double') {
              return "(v) => (v is double) ? (v as double) : (double.tryParse(v?.toString() ?? '') ?? 0.0)";
            }
            if (tt == 'num') {
              return "(v) => (v is num) ? (v as num) : (num.tryParse(v?.toString() ?? '') ?? 0)";
            }
            if (tt == 'bool') {
              return "(v) => (v is bool) ? (v as bool) : ((v?.toString().toLowerCase() ?? '') == 'true')";
            }
            final bare = tt.replaceAll('?', '');
            if (declaredModels.contains(bare)) {
              if (tt.endsWith('?')) {
                return "(v) => v == null ? null : ${bare}Parser.fromJson(Map<String, Object?>.from(v as Map))";
              }
              return "(v) => ${bare}Parser.fromJson(Map<String, Object?>.from(v as Map))";
            }
            if (tt.startsWith('List<') && tt.endsWith('>')) {
              final inner = tt.substring(5, tt.length - 1).replaceAll('?', '');
              if (declaredModels.contains(inner)) {
                return "(v) => (v as List).map((e) => ${inner}Parser.fromJson(Map<String, Object?>.from(e as Map))).toList() as $t";
              }
            }
            return '';
          }

          final convExprStream = convStream(innerType);
          if (convExprStream.isEmpty) {
            final sigApiMapper = sigApi.replaceFirst(
              ' }',
              ', required $innerType Function(Object?) fromJson }',
            );
            sbClient.writeln('Stream<$innerType> $fnameApi($sigApiMapper) {');
          } else {
            sbClient.writeln('Stream<$innerType> $fnameApi($sigApi) {');
          }

          sbClient.writeln("  String routePath = '${esc(clientPath)}';");
          sbClient.writeln('  final Map<String, Object?> pp = $ppExpr;');
          sbClient.writeln(
            "  pp.forEach((k, v) { final rep = (v is List) ? v.map((e)=>e.toString()).join('/') : ((v?.toString()) ?? ''); routePath = routePath.replaceAll(':\$k', Uri.encodeComponent(rep)); });",
          );
          sbClient.writeln('  final base = $runtimeUrl(routePath);');
          final qp = StringBuffer();
          qp.writeln('  final qq = <String, String>{};');
          qp.writeln(
            "  if (query != null) { query.forEach((k, v) { qq[k] = v?.toString() ?? ''; }); }",
          );
          if (qpAdd.isNotEmpty) qp.writeln('  $qpAdd');
          sbClient.writeln(qp.toString());
          sbClient.writeln('  final fb = <String, Object?>{};');
          for (var j = 0; j < tparams.length; j++) {
            final pName = tparams[j];
            if (!names.contains(pName)) {
              sbClient.writeln("  fb['$pName'] = $pName;");
            }
          }
          sbClient.writeln(
            '  if (query != null) { query.forEach((k, v) { fb[k] = v; }); }',
          );
          final isGetOrHead =
              method.toUpperCase() == 'GET' || method.toUpperCase() == 'HEAD';
          sbClient.writeln(
            "  final uri = ${isGetOrHead ? 'base.replace(queryParameters: qq)' : 'base'};",
          );
          sbClient.writeln(
            '  final reqHeaders = headers ?? const <String, String>{};',
          );
          if (isGetOrHead) {
            sbClient.writeln('  final reqPayload = body;');
          } else {
            sbClient.writeln('  final reqPayload = body ?? fb;');
          }
          if (convExprStream.isEmpty) {
            sbClient.writeln(
              "  return _dvStream<$innerType>(uri, fromJson, method: '$method', data: reqPayload, headers: reqHeaders);",
            );
          } else {
            sbClient.writeln(
              "  return _dvStream<$innerType>(uri, $convExprStream, method: '$method', data: reqPayload, headers: reqHeaders);",
            );
          }
          sbClient.writeln('}');
          sbClient.writeln('');
        } else {
          // Future types
          String conv(String t) {
            final tt = t.replaceAll(' ', '');
            // The server answers a String as text (Response.text), so the
            // client reads the text. `r.data` would JSON-decode it, and a
            // String that holds JSON would arrive as a Map.
            if (tt == 'String') return 'r.body';
            // The server answers a DVExportResult with the file itself, so the
            // caller gets the file back -- bytes, type and name read from the
            // response, an error answer thrown -- and there is no JSON to map.
            if (tt == 'DVExportResult') {
              final String fallback = clientPath
                  .split('/')
                  .lastWhere(
                    (String segment) =>
                        segment.isNotEmpty && !segment.startsWith(':'),
                    orElse: () => 'download',
                  );
              return "DVExportResult.fromHttpResponse(r, fallbackFileName: '${esc(fallback)}')";
            }
            if (tt == 'int') {
              return "(r.data is int) ? (r.data as int) : (int.tryParse(r.data?.toString() ?? '') ?? 0)";
            }
            if (tt == 'double') {
              return "(r.data is double) ? (r.data as double) : (double.tryParse(r.data?.toString() ?? '') ?? 0.0)";
            }
            if (tt == 'num') {
              return "(r.data is num) ? (r.data as num) : (num.tryParse(r.data?.toString() ?? '') ?? 0)";
            }
            if (tt == 'bool') {
              return "(r.data is bool) ? (r.data as bool) : ((r.data?.toString().toLowerCase() ?? '') == 'true')";
            }
            if (tt.startsWith('List<String')) {
              return '(r.data as List).map((e)=>e.toString()).toList() as $t';
            }
            if (tt.startsWith('List<int')) {
              return "(r.data as List).map((e){ if (e is int) return e; return int.tryParse(e?.toString() ?? '') ?? 0; }).toList() as $t";
            }
            if (tt.startsWith('List<double')) {
              return "(r.data as List).map((e){ if (e is double) return e; return double.tryParse(e?.toString() ?? '') ?? 0.0; }).toList() as $t";
            }
            if (tt.startsWith('List<bool')) {
              return "(r.data as List).map((e)=> (e is bool) ? e : ((e?.toString().toLowerCase() ?? '') == 'true')).toList() as $t";
            }
            if (tt.startsWith('List<Map<String,dynamic') ||
                tt.startsWith('List<Map<String,Object')) {
              return '(r.data as List).map((entry) => Map<String, Object?>.from(entry as Map<Object?, Object?>)).toList(growable: false)';
            }
            if (tt.startsWith('Map<String,dynamic') ||
                tt.startsWith('Map<String,Object')) {
              return 'Map<String, Object?>.from(r.data as Map<Object?, Object?>)';
            }
            final bare = tt.replaceAll('?', '');
            if (declaredModels.contains(bare)) {
              if (tt.endsWith('?')) {
                return "r.data == null ? null : ${bare}Parser.fromJson(Map<String, Object?>.from(r.data as Map))";
              }
              return "${bare}Parser.fromJson(Map<String, Object?>.from(r.data as Map))";
            }
            if (tt.startsWith('List<') && tt.endsWith('>')) {
              final inner = tt.substring(5, tt.length - 1).replaceAll('?', '');
              if (declaredModels.contains(inner)) {
                return "(r.data as List).map((e) => ${inner}Parser.fromJson(Map<String, Object?>.from(e as Map))).toList() as $t";
              }
            }
            // Fallback: require a mapper
            return '';
          }

          // The type the client sees, with the Future taken off.
          final convExpr = conv(clientReturnType);
          if (convExpr.isEmpty) {
            // Custom type – require a mapper
            final sigApiMapper = sigApi.replaceFirst(
              ' }',
              ', required $clientReturnType Function(Object?) fromJson }',
            );
            sbClient.writeln(
              'Future<$clientReturnType> $fnameApi($sigApiMapper) async {',
            );
          } else {
            sbClient.writeln(
              'Future<$clientReturnType> $fnameApi($sigApi) async {',
            );
          }
          sbClient.writeln("  String routePath = '${esc(clientPath)}';");
          sbClient.writeln('  final Map<String, Object?> pp = $ppExpr;');
          sbClient.writeln(
            "  pp.forEach((k, v) { final rep = (v is List) ? v.map((e)=>e.toString()).join('/') : ((v?.toString()) ?? ''); routePath = routePath.replaceAll(':\$k', Uri.encodeComponent(rep)); });",
          );
          sbClient.writeln('  final base = $runtimeUrl(routePath);');
          // Build both query and form bodies; choose at runtime per method
          final qp = StringBuffer();
          qp.writeln('  final qq = <String, String>{};');
          qp.writeln(
            "  if (query != null) { query.forEach((k, v) { qq[k] = v?.toString() ?? ''; }); }",
          );
          if (qpAdd.isNotEmpty) qp.writeln('  $qpAdd');
          sbClient.writeln(qp.toString());
          sbClient.writeln('  final fb = <String, Object?>{};');
          for (var j = 0; j < tparams.length; j++) {
            final pName = tparams[j];
            if (!names.contains(pName)) {
              sbClient.writeln("  fb['$pName'] = $pName;");
            }
          }
          sbClient.writeln(
            '  if (query != null) { query.forEach((k, v) { fb[k] = v; }); }',
          );
          final isGetOrHead =
              method.toUpperCase() == 'GET' || method.toUpperCase() == 'HEAD';
          sbClient.writeln(
            "  final uri = ${isGetOrHead ? 'base.replace(queryParameters: qq)' : 'base'};",
          );
          sbClient.writeln(
            '  final reqHeaders = headers ?? const <String, String>{};',
          );
          if (isGetOrHead) {
            sbClient.writeln('  final reqPayload = body;');
          } else {
            sbClient.writeln('  final reqPayload = body ?? fb;');
          }
          if (e['offline'] == '1') {
            // offline: true -- sent with an idempotency key, or kept on the
            // device when the server cannot be reached and DVCallQueued thrown.
            sbClient.writeln(
              "  final r = await DVOfflineCalls.call('$fnameApi', '$method', uri, data: reqPayload, headers: reqHeaders, send: _dvRequest);",
            );
          } else {
            sbClient.writeln(
              "  final r = await _dvRequest('$method', uri, data: reqPayload, headers: reqHeaders);",
            );
          }
          // A failure is thrown, never decoded as the result: the error page's
          // text came back as a String result (Payseal opened
          // /tip/Internal%20Server%20Error) and a Map result failed a type
          // check. DVExportResult checks the answer itself.
          if (clientReturnType.replaceAll(' ', '') != 'DVExportResult') {
            sbClient.writeln('  DVBackendFunctionException.throwUnlessSuccess(r);');
          }
          if (convExpr.isEmpty) {
            sbClient.writeln('  return fromJson(r.data);');
          } else {
            sbClient.writeln('  return $convExpr;');
          }
          sbClient.writeln('}');
          sbClient.writeln('');
        }
      }
    }
    if (openOwner.isNotEmpty) sbClient.writeln('}\n');

    final List<String> moduleOwners = <String>[
      for (final String owner in clientOwners)
        if (owner.isNotEmpty) owner,
    ];
    if (moduleOwners.isNotEmpty) {
      sbClient
        ..writeln('/// The backend functions of each module this application')
        ..writeln('/// mounts, by module: DV.Modules.<id>Functions.<name>(...).')
        ..writeln('extension DartvelModuleFunctions on DVModuleRegistry {');
      for (final String owner in moduleOwners) {
        final String className = moduleFunctionsClass(owner);
        sbClient
          ..writeln('  /// The `$owner` module\'s backend functions.')
          ..writeln('  $className get ${dvModuleGetterName(owner)}Functions =>')
          ..writeln('      const $className();')
          ..writeln();
      }
      sbClient.writeln('}\n');

      // Module functions used to be top-level here. One whose name nothing
      // else in this file takes stays reachable there, deprecated, so an
      // application that called it keeps compiling for a release; one whose
      // name is taken never compiled, so it has nothing to keep.
      final Set<String> ownNames = <String>{...?clientNamesByOwner['']};
      final Map<String, int> moduleNameCounts = <String, int>{};
      for (final String owner in moduleOwners) {
        for (final String name in clientNamesByOwner[owner] ?? <String>[]) {
          moduleNameCounts[name] = (moduleNameCounts[name] ?? 0) + 1;
        }
      }
      for (final String owner in moduleOwners) {
        final String getter = dvModuleGetterName(owner);
        for (final String name in clientNamesByOwner[owner] ?? <String>[]) {
          if (ownNames.contains(name) || moduleNameCounts[name] != 1) continue;
          sbClient
            ..writeln("@Deprecated('Use DV.Modules.${getter}Functions.$name.')")
            ..writeln('final $name = const ${moduleFunctionsClass(owner)}().$name;')
            ..writeln();
        }
      }
    }

    // Emitted only when the body actually uses it. An unconditional import
    // warns on every project whose backend functions happen not to need the
    // runtime, and a warning in generated code is one nobody can fix.
    const String coreImport = "import 'package:dartvel_core/dartvel.dart';";
    // A model the signatures name is the application's, so it is hidden from
    // the framework import and taken from the models.
    final List<String> modelTypes = clientModelTypes.toList()..sort();
    String clientBody = sbClient.toString().replaceFirst(
      coreImport,
      (modelTypes.isEmpty
              ? coreImport
              : "import 'package:dartvel_core/dartvel.dart'"
                    "${dvHideModelNames(modelTypes)};\n"
                    "import 'models.g.dart' show ${modelTypes.map((m) => '$m, ${m}Parser').join(', ')};") +
          (clientTypeImports.toList()..sort())
              .map((String uri) => "\nimport '$uri';")
              .join(),
    );
    // The queue's import only where an offline: true function uses it.
    if (!clientBody.contains('DVOfflineCalls.call(')) {
      clientBody = clientBody.replaceFirst(
        "import 'package:dartvel_core/framework.dart' show DVOfflineCalls;\n",
        '',
      );
    }
    if (modelTypes.isNotEmpty) {
      clientBody = clientBody.replaceFirst(
        '// ignore_for_file: unused_element',
        '// ignore_for_file: unused_element, $dvUndefinedHiddenName',
      );
    }
    const runtimeSymbols = <String>[
      'DartvelRuntime',
      'dartvelBaseUrl',
      'dartvelApiBase',
      'DartvelConfigRuntime',
    ];
    final needsRuntime = runtimeSymbols.any(
      (String symbol) => clientBody.contains(symbol),
    );
    final clientSource = needsRuntime
        ? clientBody.replaceFirst(
            "import 'dart:convert';",
            "import 'dart:convert';\nimport 'dartvel_runtime.dart';",
          )
        : clientBody;
    File(p.join(libClientDir.path, 'functions.g.dart'))
        .writeAsStringSync(clientSource);
    File(p.join(libClientDir.path, 'schedules.g.dart')).writeAsStringSync(
      await _generateSchedules(
        root: root,
        pkgName: pkgName,
        backendDir: backendDir,
      ),
    );
    File(p.join(libClientDir.path, 'policies.g.dart')).writeAsStringSync(
      _registrationsSource(
        library: 'dartvel_client_policies',
        function: 'dartvelRegisterPolicies',
        // Declared, as on the server: an application's own register for the
        // same action and resource wins on both sides, whichever ran first, so
        // the client never shows an action the server refuses.
        registration: 'registerDeclared',
        policies: policies,
      ),
    );
    // The client half is a separate file because the generated backend
    // imports the one above, and a client schedule declared on a page would
    // pull Flutter into a server with no dart:ui.
    File(p.join(libClientDir.path, 'client_schedules.g.dart'))
        .writeAsStringSync(
          await _generateClientSchedules(
            root: root,
            pkgName: pkgName,
            backendDir: backendDir,
          ),
        );
    File(p.join(libClientDir.path, 'ai_tools.g.dart')).writeAsStringSync(
      await _generateAITools(
        root: root,
        pkgName: pkgName,
        backendDir: backendDir,
      ),
    );
    File(p.join(libClientDir.path, 'web_mcp.g.dart')).writeAsStringSync(
      _webMcpSource(
        await _aiToolEntries(
            root: root, pkgName: pkgName, backendDir: backendDir),
        moduleOfPackage: <String, String>{
          for (final _DVBackendFunctionFile file in _moduleFunctionFiles(root))
            file.packageName: file.owner!,
        },
      ),
    );

    // Update .gitignore to exclude generated files (idempotent)
    final gitignore = File(p.join(root, '.gitignore'));
    final desired = <String>{
      '/lib/dartvel_client/',
      '/.dartvel/',
      '/.dart_tool/dartvel_backend.g.dart',
      '/.dart_tool/dartvel_backend_routes.g.dart',
    };
    try {
      final lines = gitignore.existsSync()
          ? gitignore.readAsLinesSync()
          : <String>[];
      final set = {...lines};
      var changed = false;
      for (final l in desired) {
        if (!set.contains(l)) {
          lines.add(l);
          changed = true;
        }
      }
      if (changed) gitignore.writeAsStringSync('${lines.join('\n')}\n');
    } catch (_) {}

    log(
      'dartvel: generated lib/dartvel_client/* and .dart_tool/dartvel_backend*.g.dart',
    );
  }

  /// The client half, in its own file.
  ///
  /// Separate from schedules.g.dart because the generated backend imports
  /// that one, and a client schedule declared on a page would pull Flutter
  /// into a server with no dart:ui. A show clause does not help: the whole
  /// library is still compiled.
  static Future<String> _generateClientSchedules({
    required String root,
    required String pkgName,
    required String backendDir,
  }) async {
    final entries = await _cronEntries(
      root: root,
      pkgName: pkgName,
      backendDir: backendDir,
    );
    final List<_CronEntry> clientCron = entries
        .where((entry) => entry.target == 'DVCronTarget.client')
        .toList(growable: false);
    _refusePrivateCron(clientCron, 'DVClientCron');
    final Map<String, String> aliasByImport = <String, String>{};
    for (final _CronEntry entry in clientCron) {
      aliasByImport.putIfAbsent(
        entry.importUri,
        () => 'cron${aliasByImport.length}',
      );
    }

    final sb = StringBuffer()
      ..writeln('// GENERATED – do not edit.')
      // unused_import as well: an application with no client schedule gets
      // a starter that starts nothing, so dart:async and the core barrel are
      // there for the file's shape rather than for its body.
      ..writeln(
        '// ignore_for_file: unused_element, unused_import, directives_ordering',
      )
      ..writeln('library dartvel_client_client_schedules;')
      ..writeln()
      ..writeln("import 'dart:async';")
      ..writeln()
      ..writeln("import 'package:dartvel_core/dartvel.dart';")
      ..writeln("import 'schedules.g.dart' show dartvelClientCronEntries;");
    if (clientCron.isNotEmpty) {
      // The application lifecycle, which only this half can reach: DV lives
      // in dartvel_flutter, and importing it is exactly why the client
      // schedules are a file of their own rather than lines in the one the
      // generated server reads.
      sb.writeln(
        "import 'package:dartvel_flutter/dartvel_flutter.dart' "
        "show DV, DVAppLifecycle, DVShowingPages;",
      );
    }
    for (final MapEntry<String, String> import in aliasByImport.entries) {
      sb.writeln("import '${esc(import.key)}' as ${import.value};");
    }
    sb
      ..writeln()
      ..writeln('/// The function behind each client schedule.')
      ..writeln('///')
      ..writeln('/// registerAll refuses an entry with no handler rather')
      ..writeln('/// than skipping it, so a name here that does not match an')
      ..writeln('/// entry is a startup failure and not a job that quietly')
      ..writeln('/// never runs.');
    if (clientCron.isEmpty) {
      sb.writeln(
        'const Map<String, Future<void> Function()> '
        'dartvelClientCronHandlers = '
        '<String, Future<void> Function()>{};',
      );
    } else {
      sb.writeln(
        'final Map<String, Future<void> Function()> '
        'dartvelClientCronHandlers = '
        '<String, Future<void> Function()>{',
      );
      for (final _CronEntry entry in clientCron) {
        final String alias = aliasByImport[entry.importUri]!;
        sb.writeln(
          "  '${esc(entry.name)}': () async { "
          '${entry.returnsPlainVoid ? '' : 'await '}'
          '$alias.${entry.name}(); },',
        );
      }
      sb.writeln('};');
    }
    sb
      ..writeln()
      ..writeln('/// Registers every client schedule and starts ticking.')
      ..writeln('///')
      ..writeln('/// Starts nothing when the application declares none: a')
      ..writeln('/// timer firing in every application that has no schedule')
      ..writeln('/// is a cost nobody asked for.');
    if (clientCron.isEmpty) {
      // Nothing to start, and nothing to listen to. A lifecycle subscription
      // in every application that declares no schedule is the same cost as
      // the timer this file already refuses to start.
      sb
        ..writeln('void dartvelStartClientSchedules({')
        ..writeln('  Duration every = const Duration(seconds: 20),')
        ..writeln('  bool catchUp = false,')
        ..writeln('}) {')
        ..writeln('  // The application declares no client schedule.')
        ..writeln('}');
      return sb.toString();
    }
    sb
      ..writeln('/// Ticks only while the application is in front of')
      ..writeln('/// somebody. On a phone a tick is a wakeup as well as a')
      ..writeln('/// tick: a timer firing every twenty seconds from a')
      ..writeln('/// pocket wakes the device for a schedule that could have')
      ..writeln('/// waited, and the system suspends the timer anyway -- so')
      ..writeln('/// the periods that pass while the application is away')
      ..writeln('/// arrived whenever it happened to fire next.')
      ..writeln('///')
      ..writeln('/// Coming back ticks once straight away, because whatever')
      ..writeln('/// came due while it was away is due now rather than up to')
      ..writeln('/// `every` from now, and that wait is the whole of what')
      ..writeln('/// somebody who just opened the application is waiting on.')
      ..writeln('void dartvelStartClientSchedules({')
      ..writeln('  Duration every = const Duration(seconds: 20),')
      ..writeln('  bool catchUp = false,')
      ..writeln('}) {')
      ..writeln('  final DVScheduler scheduler = DVScheduler()')
      ..writeln('    ..registerAll(')
      ..writeln('      dartvelClientCronEntries,')
      ..writeln('      handlers: dartvelClientCronHandlers,')
      ..writeln('      catchUp: catchUp,')
      ..writeln('    );')
      ..writeln('  Timer? timer;')
      ..writeln('  StreamSubscription<DVAppLifecycle>? lifecycle;')
      ..writeln('  void tickEvery() {')
      ..writeln(
        '    timer ??= Timer.periodic(every, (Timer _) => scheduler.tick());',
      )
      ..writeln('  }')
      ..writeln('  void pause() {')
      ..writeln('    timer?.cancel();')
      ..writeln('    timer = null;')
      ..writeln('  }')
      // Owned by the pages on screen rather than started here. Started here,
      // nothing ever stopped it: a second router ran every schedule twice,
      // and a widget test that built the router ended with the timer still
      // running.
      ..writeln('  // Runs while a page is on screen. Registering again -- a')
      ..writeln(
        '  // second router -- replaces this rather than adding a second',
      )
      ..writeln('  // timer, so no schedule runs twice.')
      ..writeln("  DVShowingPages.run('dartvel.clientSchedules', start: () {")
      ..writeln('    tickEvery();')
      ..writeln(
        '    lifecycle ??= DV.lifecycle.app.listen((DVAppLifecycle state) {',
      )
      ..writeln('      switch (state) {')
      ..writeln('        case DVAppLifecycle.ready:')
      ..writeln('        case DVAppLifecycle.resuming:')
      ..writeln('          scheduler.tick();')
      ..writeln('          tickEvery();')
      ..writeln('        case DVAppLifecycle.backgrounded:')
      ..writeln('        case DVAppLifecycle.suspended:')
      ..writeln('        case DVAppLifecycle.shuttingDown:')
      ..writeln('        case DVAppLifecycle.stopped:')
      ..writeln('          pause();')
      ..writeln('        default:')
      ..writeln('          break;')
      ..writeln('      }')
      ..writeln('    });')
      ..writeln('  }, stop: () {')
      ..writeln('    pause();')
      ..writeln('    unawaited(lifecycle?.cancel());')
      ..writeln('    lifecycle = null;')
      ..writeln('  });')
      ..writeln('}');
    return sb.toString();
  }

  /// Every cron entry the project declares, backend and client.
  /// Every `@DVBackendCron` and `@DVClientCron` this application runs, as
  /// the schedule generators read them.
  ///
  /// Public for the documentation site, so the schedules it lists are the
  /// ones registered rather than a second reading of the source that could
  /// disagree with this one. [file] is relative to [root], including for a
  /// schedule a mounted module contributes.
  static Future<
    List<({String name, String cron, bool client, String file, bool? catchUp})>
  >
  cronSchedules({required String root, required String pkgName}) async {
    final String backendDir = dvProjectBackendDir(root);
    final Map<String, String> projectRoots = <String, String>{
      for (final project in _mergedProjects(root, pkgName, backendDir))
        project.packageName: project.root,
    };
    final entries = await _cronEntries(
      root: root,
      pkgName: pkgName,
      backendDir: backendDir,
    );
    return <
      ({String name, String cron, bool client, String file, bool? catchUp})
    >[
      for (final _CronEntry entry in entries)
        (
          name: entry.name,
          cron: entry.cron,
          client: entry.target == 'DVCronTarget.client',
          file: p
              .relative(
                p.join(
                  projectRoots[Uri.parse(entry.importUri).pathSegments.first] ??
                      root,
                  entry.relativePath,
                ),
                from: root,
              )
              .replaceAll(r'\', '/'),
          catchUp: entry.catchUp,
        ),
    ];
  }

  static Future<List<_CronEntry>> _cronEntries({
    required String root,
    required String pkgName,
    required String backendDir,
  }) async {
    final entries = <_CronEntry>[];
    for (final (project, file) in _mergedLibFiles(root, pkgName, backendDir)) {
      final source = await file.readAsString();
      final relativePath = p
          .relative(file.path, from: project.root)
          .replaceAll('\\', '/');
      final importUri = relativePath.replaceFirst(
        RegExp(r'^lib/'),
        'package:${project.packageName}/',
      );
      _collectCronEntries(
        source: source,
        relativePath: relativePath,
        importUri: importUri,
        annotationName: 'DVBackendCron',
        target: 'DVCronTarget.backend',
        entries: entries,
      );
      _collectCronEntries(
        source: source,
        relativePath: relativePath,
        importUri: importUri,
        annotationName: 'DVClientCron',
        target: 'DVCronTarget.client',
        entries: entries,
      );
    }
    return entries;
  }

  /// Every `@DVPolicy(Resource)` class in the application and the modules it
  /// merges, with whether the generated server can load it.
  ///
  /// The client registers every one. The server registers those whose file
  /// does not reach Flutter: a policy written against the generated models
  /// reaches them through the `dartvel_client.dart` barrel, which exports the
  /// router and the generated widgets, and importing that into a process with
  /// no dart:ui is what once stopped the server registering policies at all.
  /// A show clause does not prevent it, because the whole library is still
  /// compiled.
  static Future<List<_DVFoundPolicy>> _discoverPolicies({
    required String root,
    required String pkgName,
    required String backendDir,
  }) async {
    final List<_DVFoundPolicy> found = <_DVFoundPolicy>[];
    for (final (project, file) in _mergedLibFiles(root, pkgName, backendDir)) {
      final String source = await file.readAsString();
      if (!source.contains('@DVPolicy(')) continue;
      final String relativePath = p
          .relative(file.path, from: project.root)
          .replaceAll('\\', '/');
      final String importUri = relativePath.replaceFirst(
        RegExp(r'^lib/'),
        'package:${project.packageName}/',
      );
      final List<DVPolicyClass> classes = dvPolicyClassesIn(
        source,
        relativePath,
      );
      if (classes.isEmpty) continue;
      final String? reached = JobGenerator.flutterReachedFrom(
        file.path,
        root: project.root,
        pkgName: project.packageName,
      );
      for (final DVPolicyClass policy in classes) {
        found.add(
          _DVFoundPolicy(
            importUri: importUri,
            resourceShape: dvResourceShapeIn(source, policy.resource),
            shownPath: p.relative(file.path, from: root).replaceAll('\\', '/'),
            policy: policy,
            clientOnlyBecause: reached,
          ),
        );
      }
    }
    return found;
  }

  /// Stops the build on a route whose `Resource.action` no policy class the
  /// server registers defines.
  ///
  /// An action on a framework resource -- a name starting `DV`, such as
  /// `DVApiKeyResource.viewAny` -- is left alone: the application answers it
  /// by registering it, which the build cannot see, and the generated server
  /// refuses to start when it has not.
  static void _refuseUnanswerableRoutePolicies(
    List<Map<String, String>> entries,
    List<_DVFoundPolicy> policies,
  ) {
    final Map<String, _DVFoundPolicy> server = <String, _DVFoundPolicy>{};
    final Map<String, _DVFoundPolicy> clientOnly = <String, _DVFoundPolicy>{};
    for (final _DVFoundPolicy found in policies) {
      for (final DVPolicyMethod method in found.policy.methods) {
        (found.clientOnlyBecause == null ? server : clientOnly).putIfAbsent(
          '${found.policy.resource}.${method.action}',
          () => found,
        );
      }
    }
    for (final Map<String, String> entry in entries) {
      if (entry['policyAction'] != '1') continue;
      final String action = entry['policy']!;
      if (server.containsKey(action) || action.startsWith('DV')) continue;
      final String declared =
          "@DVBackendFunction(policy: '$action') in ${entry['rel']}";
      final _DVFoundPolicy? client = clientOnly[action];
      final int dot = action.indexOf('.');
      if (client == null) {
        throw StateError(
          '$declared names an action no @DVPolicy class defines, so the '
          'route could never be allowed by a policy -- only refused, or opened '
          'by a DVBackendPolicy.decide saying yes to a policy nobody wrote. '
          'Write ${action.substring(dot + 1)} on a '
          '@DVPolicy(${action.substring(0, dot)}) class; policy methods are '
          '${dvPolicyActions.join(', ')}.',
        );
      }
      throw StateError(
        '$declared is defined by ${client.policy.className} in '
        '${client.shownPath}, which the generated server cannot load: that '
        'file reaches Flutter through ${client.clientOnlyBecause}. The route '
        'would be refused on every request. Write the policy the server '
        'enforces against dartvel_core, without importing the generated '
        'client.',
      );
    }
  }

  /// A file registering [policies] with `DV.Auth.authorization` as the
  /// declared answers, which the application's own registration wins over.
  ///
  /// The registration tears the method off rather than wrapping it, so Dart
  /// infers the user and resource types from the policy's own signature. That
  /// is what makes the registry key the type the policy actually takes: a
  /// string this generator assembled could be assembled wrongly, and the
  /// symptom would be a policy that is registered under a name nothing asks
  /// about, which looks exactly like a policy that denies.
  static String _registrationsSource({
    required String library,
    required String function,
    required List<_DVFoundPolicy> policies,
    required String registration,
    bool withResources = false,
  }) {
    final Map<String, String> aliasByImport = <String, String>{};
    for (final _DVFoundPolicy found in policies) {
      aliasByImport.putIfAbsent(
        found.importUri,
        () => 'pol${aliasByImport.length}',
      );
    }

    final StringBuffer sb = StringBuffer()
      ..writeln('// GENERATED – do not edit.')
      ..writeln(
        '// ignore_for_file: unused_import, unused_element, directives_ordering',
      )
      ..writeln('library $library;')
      ..writeln()
      ..writeln("import 'package:dartvel_core/dartvel.dart';");
    for (final MapEntry<String, String> import in aliasByImport.entries) {
      sb.writeln("import '${esc(import.key)}' as ${import.value};");
    }
    sb
      ..writeln()
      ..writeln('/// Puts every policy the application declares into the')
      ..writeln('/// authorization registry.')
      ..writeln('///')
      ..writeln('/// Called before anything can ask a question of it. A')
      ..writeln('/// policy nobody registered is answered false, so the cost')
      ..writeln('/// of calling this late is a check that denies for a while')
      ..writeln('/// rather than one that throws.')
      ..writeln('void $function() {');
    if (policies.isEmpty) {
      sb.writeln('  // The application declares no @DVPolicy class.');
    }
    int index = 0;
    for (final _DVFoundPolicy found in policies) {
      final DVPolicyClass policy = found.policy;
      final String alias = aliasByImport[found.importUri]!;
      final String variable = 'policy$index';
      index++;
      if (policy.methods.isEmpty) {
        // A policy class with no conventional method is not an error: it may
        // be a work in progress, and refusing the build over it would stop
        // somebody halfway through writing one.
        sb.writeln('  // ${policy.className} declares no policy action yet.');
        continue;
      }
      sb.writeln(
        '  final $alias.${policy.className} $variable = '
        '$alias.${policy.className}();',
      );
      for (final DVPolicyMethod method in policy.methods) {
        sb.writeln(
          "  const DVAuthAuthorization()"
          ".$registration('${esc(method.action)}', $variable.${method.action});",
        );
      }
    }
    sb.writeln('}');
    if (withResources) _writeOfflineResources(sb, policies, aliasByImport);
    return sb.toString();
  }

  /// `dartvelOfflineResources`: for each resource a server-side policy is
  /// written against, how the replay route builds it from a record's values.
  ///
  /// The route is handed values and the policy takes the application's own
  /// class; asked with a map, a typed policy refuses, and every replayed
  /// write with it. Built by the constructor the application wrote, one
  /// field per parameter. A value that cannot become the field's type
  /// throws, and the route refuses the write.
  static void _writeOfflineResources(
    StringBuffer sb,
    List<_DVFoundPolicy> policies,
    Map<String, String> aliasByImport,
  ) {
    final Map<String, String> builders = <String, String>{};
    for (final _DVFoundPolicy found in policies) {
      final DVResourceShape? shape = found.resourceShape;
      if (shape == null) continue;
      final String alias = aliasByImport[found.importUri]!;
      final String arguments = shape.parameters
          .map((DVResourceParameter p) {
            final String read = _dvResourceRead(p);
            return p.named ? '${p.name}: $read' : read;
          })
          .join(', ');
      builders.putIfAbsent(
        found.policy.resource,
        () => '$alias.${found.policy.resource}($arguments)',
      );
    }
    sb
      ..writeln()
      ..writeln('/// How the offline replay route builds the class each')
      ..writeln('/// server-side policy takes from a record\'s values, so the')
      ..writeln('/// policy is asked about the model rather than a map.')
      ..writeln('final Map<String, Object? Function(Map<String, Object?>)>')
      ..writeln('    dartvelOfflineResources =')
      ..writeln('    <String, Object? Function(Map<String, Object?>)>{');
    for (final MapEntry<String, String> builder in builders.entries) {
      sb.writeln("  '${esc(builder.key)}': (Map<String, Object?> values) =>");
      sb.writeln('      ${builder.value},');
    }
    sb
      ..writeln('};')
      ..writeln()
      ..writeln(
        r"String _dvString(Object? v) => v is String ? v : v == null ? throw ArgumentError.notNull('value') : '$v';",
      )
      ..writeln(
        r"int _dvInt(Object? v) => v is int ? v : v is num ? v.toInt() : int.parse('$v');",
      )
      ..writeln(
        r"double _dvDouble(Object? v) => v is num ? v.toDouble() : double.parse('$v');",
      )
      ..writeln(
        "bool _dvBool(Object? v) => v == true || v == 1 || v == '1' || v == 'true';",
      )
      ..writeln(
        r"DateTime _dvDateTime(Object? v) => v is DateTime ? v : DateTime.parse('$v');",
      );
  }

  static String _dvResourceRead(DVResourceParameter parameter) {
    final bool nullable = parameter.type.endsWith('?');
    final String base = parameter.type.replaceFirst(RegExp(r'\?$'), '');
    final String value = "values['${parameter.name}']";
    final String? convert = switch (base) {
      'String' => '_dvString',
      'int' => '_dvInt',
      'double' => '_dvDouble',
      'num' => '_dvDouble',
      'bool' => '_dvBool',
      'DateTime' => '_dvDateTime',
      _ => null,
    };
    final String read = convert == null
        ? '$value as ${parameter.type}'
        : '$convert($value)';
    if (convert == null || !nullable) return read;
    return '$value == null ? null : $read';
  }

  static Future<String> _generateSchedules({
    required String root,
    required String pkgName,
    required String backendDir,
  }) async {
    final entries = <_CronEntry>[];
    for (final (project, file) in _mergedLibFiles(root, pkgName, backendDir)) {
      final source = await file.readAsString();
      final relativePath = p
          .relative(file.path, from: project.root)
          .replaceAll('\\', '/');
      final importUri = relativePath.replaceFirst(
        RegExp(r'^lib/'),
        'package:${project.packageName}/',
      );
      _collectCronEntries(
        source: source,
        relativePath: relativePath,
        importUri: importUri,
        annotationName: 'DVBackendCron',
        target: 'DVCronTarget.backend',
        entries: entries,
      );
      _collectCronEntries(
        source: source,
        relativePath: relativePath,
        importUri: importUri,
        annotationName: 'DVClientCron',
        target: 'DVCronTarget.client',
        entries: entries,
      );
    }

    // The half that was missing. The entries below were generated correctly
    // and read by nothing: DVScheduler was instantiated in one place in the
    // repository and that place was its own unit test, so a schedule
    // travelled from the annotation into the list and stopped there while
    // the section recorded it as running.
    final List<_CronEntry> backendCron = entries
        .where((entry) => entry.target == 'DVCronTarget.backend')
        .toList(growable: false);
    _refusePrivateCron(backendCron, 'DVBackendCron');
    final Map<String, String> cronAliasByImport = <String, String>{};
    for (final _CronEntry entry in backendCron) {
      cronAliasByImport.putIfAbsent(
        entry.importUri,
        () => 'cron${cronAliasByImport.length}',
      );
    }

    final sb = StringBuffer()
      ..writeln('// GENERATED – do not edit.')
      ..writeln('// ignore_for_file: unused_element, directives_ordering')
      ..writeln('library dartvel_client_schedules;')
      ..writeln()
      ..writeln("import 'dart:async';")
      ..writeln()
      ..writeln("import 'package:dartvel_core/dartvel.dart';");
    for (final MapEntry<String, String> import in cronAliasByImport.entries) {
      sb.writeln("import '${esc(import.key)}' as ${import.value};");
    }
    sb
      ..writeln()
      ..writeln('const List<DVCronEntry> dartvelCronEntries = <DVCronEntry>[');
    for (final entry in entries) {
      sb
        ..writeln('  DVCronEntry(')
        ..writeln("    name: '${esc(entry.name)}',")
        ..writeln("    cron: '${esc(entry.cron)}',")
        ..writeln('    target: ${entry.target},')
        ..writeln("    importUri: '${esc(entry.importUri)}',")
        ..writeln("    filePath: '${esc(entry.relativePath)}',");
      if (entry.catchUp != null) {
        sb.writeln('    catchUp: ${entry.catchUp},');
      }
      sb.writeln('  ),');
    }
    sb
      ..writeln('];')
      ..writeln()
      ..writeln(
        'final List<DVCronEntry> dartvelBackendCronEntries = List<DVCronEntry>.unmodifiable(',
      )
      ..writeln(
        '  dartvelCronEntries.where((entry) => entry.target == DVCronTarget.backend),',
      )
      ..writeln(');')
      ..writeln()
      ..writeln(
        'final List<DVCronEntry> dartvelClientCronEntries = List<DVCronEntry>.unmodifiable(',
      )
      ..writeln(
        '  dartvelCronEntries.where((entry) => entry.target == DVCronTarget.client),',
      )
      ..writeln(');');

    sb
      ..writeln()
      ..writeln('/// The function behind each backend schedule.')
      ..writeln('///')
      ..writeln('/// registerAll refuses an entry with no handler rather than')
      ..writeln('/// skipping it, so a name here that does not match an entry')
      ..writeln('/// is a startup failure and not a job that quietly never')
      ..writeln('/// runs.');
    if (backendCron.isEmpty) {
      sb.writeln(
        'const Map<String, Future<void> Function()> '
        'dartvelBackendCronHandlers = '
        '<String, Future<void> Function()>{};',
      );
    } else {
      sb.writeln(
        'final Map<String, Future<void> Function()> '
        'dartvelBackendCronHandlers = '
        '<String, Future<void> Function()>{',
      );
      for (final _CronEntry entry in backendCron) {
        final String alias = cronAliasByImport[entry.importUri]!;
        sb.writeln(
          "  '${esc(entry.name)}': () async { "
          '${entry.returnsPlainVoid ? '' : 'await '}'
          '$alias.${entry.name}(); },',
        );
      }
      sb.writeln('};');
    }
    sb
      ..writeln()
      ..writeln('/// Registers every backend schedule and starts ticking.')
      ..writeln('///')
      ..writeln('/// Returns null when the application declares no backend')
      ..writeln('/// schedule: a timer firing in every application that has')
      ..writeln('/// none is a cost nobody asked for.')
      ..writeln('///')
      ..writeln('/// The tick interval is shorter than a minute because the')
      ..writeln('/// finest cron granularity is a minute, and a tick landing')
      ..writeln('/// a little after the boundary is what keeps a minute')
      ..writeln('/// schedule from skipping one. Ticking often is safe: a')
      ..writeln('/// task is keyed to the occurrence it last ran for.')
      ..writeln('///')
      ..writeln('/// [lease] is claimed for each occurrence before it runs, so')
      ..writeln('/// several processes sharing its store run it once between')
      ..writeln('/// them. [clock] is the time the schedules are read against.')
      ..writeln('Timer? dartvelStartBackendSchedules({')
      ..writeln('  Duration every = const Duration(seconds: 20),')
      ..writeln('  bool catchUp = false,')
      ..writeln('  DateTime Function()? clock,')
      ..writeln('  DVScheduleLease? lease,')
      ..writeln('}) {');
    if (backendCron.isEmpty) {
      // No scheduler at all rather than one behind an isEmpty guard. The
      // guard made it a no-op at run time, but a module's generated files
      // are read for the capabilities it uses, and a scheduler written into
      // the file read as cron -- so mounting a module that schedules nothing
      // was refused for a grant nobody needed.
      sb
        ..writeln('  // The application declares no backend schedule.')
        ..writeln('  return null;')
        ..writeln('}');
      return sb.toString();
    }
    sb
      ..writeln('  if (dartvelBackendCronEntries.isEmpty) return null;')
      // A schedule that throws is recorded as the cron process's crash, not
      // only appended to a list nothing in a served process reads.
      ..writeln(
        '  final DVScheduler scheduler = DVScheduler(clock: clock, lease: lease, onFailure: DVServerCrashes.recordScheduled)',
      )
      ..writeln('    ..registerAll(')
      ..writeln('      dartvelBackendCronEntries,')
      ..writeln('      handlers: dartvelBackendCronHandlers,')
      ..writeln('      catchUp: catchUp,')
      ..writeln('    );')
      ..writeln(
        '  return Timer.periodic(every, (Timer _) => scheduler.tick());',
      )
      ..writeln('}');
    return sb.toString();
  }

  /// Every @DVAITool and AI-tool backend function in the project, by name.
  /// One collection for the backend registry and the browser's WebMCP
  /// registration, so the two cannot disagree about what is a tool.
  static Future<List<_AIToolEntry>> _aiToolEntries({
    required String root,
    required String pkgName,
    required String backendDir,
  }) async {
    final exposeBackendFunctions = _shouldExposeBackendFunctionsAsAITools(root);
    final entriesByName = <String, _AIToolEntry>{};
    for (final (project, file) in _mergedLibFiles(root, pkgName, backendDir)) {
      final source = await file.readAsString();
      final relativePath = p
          .relative(file.path, from: project.root)
          .replaceAll('\\', '/');
      final importUri = relativePath.replaceFirst(
        RegExp(r'^lib/'),
        'package:${project.packageName}/',
      );
      _collectAIToolEntries(
        source: source,
        relativePath: relativePath,
        importUri: importUri,
        entriesByName: entriesByName,
      );
      if (relativePath.startsWith('${project.backendDir}/')) {
        _collectBackendFunctionAIToolEntries(
          source: source,
          relativePath: relativePath,
          importUri: importUri,
          entriesByName: entriesByName,
          exposeBackendFunctions: exposeBackendFunctions,
        );
      }
    }
    return entriesByName.values.toList(growable: false)
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  static Future<String> _generateAITools({
    required String root,
    required String pkgName,
    required String backendDir,
  }) async {
    final List<_AIToolEntry> entries = await _aiToolEntries(
        root: root, pkgName: pkgName, backendDir: backendDir);

    // Which entries this file can generate a handler for.
    //
    // The registration is called from the generated backend, so importing a
    // tool declared in a page would pull Flutter into a server that has no
    // dart:ui -- the whole application would stop compiling for the sake of
    // one tool the backend could never have called anyway. And a private
    // declaration has no public symbol in its file, so a handler written
    // against the catalogue's public name would not compile either.
    bool registrable(_AIToolEntry entry) =>
        !entry.declaredName.startsWith('_') &&
        entry.relativePath.startsWith('$backendDir/');

    // Aliases for the files the handlers call into. The entries used to
    // carry a name, a description and a file path and nothing else, which is
    // a catalogue rather than a set of tools: an assistant could read that a
    // function existed and had no way to run it.
    final Map<String, String> toolAliasByImport = <String, String>{};
    for (final _AIToolEntry entry in entries) {
      // Only the ones a handler will be generated for, or the import is
      // unused and the generated file carries an analyzer warning nobody
      // can act on.
      if (!registrable(entry)) continue;
      toolAliasByImport.putIfAbsent(
        entry.importUri,
        () => 'tool${toolAliasByImport.length}',
      );
    }

    final sb = StringBuffer()
      ..writeln('// GENERATED – do not edit.')
      ..writeln('// ignore_for_file: unused_element, directives_ordering')
      ..writeln('library dartvel_client_ai_tools;')
      ..writeln()
      ..writeln("import 'package:dartvel_core/dartvel.dart';");
    for (final MapEntry<String, String> import in toolAliasByImport.entries) {
      sb.writeln("import '${esc(import.key)}' as ${import.value};");
    }
    sb
      ..writeln()
      ..writeln('const List<DVAIToolEntry> dartvelAITools = <DVAIToolEntry>[');
    for (final entry in entries) {
      sb
        ..writeln('  DVAIToolEntry(')
        ..writeln("    name: '${esc(entry.name)}',")
        ..writeln("    description: '${esc(entry.description)}',")
        ..writeln("    importUri: '${esc(entry.importUri)}',")
        ..writeln("    filePath: '${esc(entry.relativePath)}',")
        ..writeln('  ),');
    }
    sb.writeln('];');

    // The half that was missing: something an assistant can actually call.
    //
    // A JSON Schema per tool, because every provider requires one, and a
    // handler that reads the arguments out of the input object and calls the
    // function. A value of the wrong type is refused by name rather than
    // coerced: a tool that quietly received 0 for a number it could not read
    // would run and be wrong.
    sb
      ..writeln()
      ..writeln('/// Registers every generated tool so a provider can call')
      ..writeln('/// them. Idempotent -- the registry overwrites by name.')
      ..writeln('void registerDartvelAITools() {');
    if (entries.isEmpty) {
      sb.writeln('  // This application declares no @DVAITool inputs.');
    } else {
      sb.writeln('  const registry = DVAIToolRegistry();');
    }
    for (final _AIToolEntry entry in entries) {
      // Listed, not registered, and said so where somebody reading the
      // generated file will see it rather than wondering why their tool is
      // never called.
      if (!registrable(entry)) {
        final String why = entry.declaredName.startsWith('_')
            ? 'it is declared as ${entry.declaredName}, which is private to '
                  'its own file'
            : 'it is declared in ${entry.relativePath}, outside the backend '
                  'this registration runs in';
        sb.writeln(
          "  // '${esc(entry.name)}' is listed and not registered: $why.",
        );
        continue;
      }
      final String alias = toolAliasByImport[entry.importUri]!;
      final String schema = entry.parameterNames.isEmpty
          ? "const <String, DVJsonValue>{}"
          // One const on the map, none inside it: a const on one value and not
          // its siblings is two lints in every application that declares a
          // tool, and generated code has to pass the analyzer its users run.
          : 'const <String, DVJsonValue>{\n'
                "        'type': DVJsonString('object'),\n"
                "        'properties': DVJsonMap(<String, DVJsonValue>{\n"
                '${[for (var i = 0; i < entry.parameterNames.length; i++) "          '${esc(entry.parameterNames[i])}': "
                      'DVJsonMap(<String, DVJsonValue>{'
                      "'type': DVJsonString('"
                      "${_dvJsonSchemaType(entry.parameterTypes[i])}')}),"].join('\n')}\n'
                '        }),\n'
                '      }';
      final List<String> args = <String>[
        for (var i = 0; i < entry.parameterNames.length; i++)
          '${entry.named ? '${entry.parameterNames[i]}: ' : ''}'
              '_dvToolArg(args, \'${esc(entry.parameterNames[i])}\', '
              "'${esc(entry.parameterTypes[i])}') "
              'as ${entry.parameterTypes[i]}',
      ];
      sb
        ..writeln("  registry.register('${esc(entry.name)}',")
        ..writeln('      (DVJsonObject input) async {')
        ..writeln('    final args = DVJsonCodec.toJsonObject(input);');
      if (entry.returnsVoid) {
        // Awaited only when there is a Future to await. `await f()` on a
        // plain void is an error, not a no-op.
        sb
          ..writeln(
            '    ${entry.returnsPlainVoid ? '' : 'await '}'
            '$alias.${entry.name}(${args.join(', ')});',
          )
          ..writeln('    return const DVJsonNull();');
      } else {
        sb
          ..writeln(
            '    final result = await $alias.${entry.name}('
            '${args.join(', ')});',
          )
          ..writeln('    return DVJsonCodec.fromJson(result);');
      }
      sb
        ..writeln('  },')
        ..writeln("      description: '${esc(entry.description)}',")
        ..writeln('      parameters: $schema);');
    }
    sb.writeln('}');

    if (entries.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('/// One argument, refused by name rather than coerced.')
        ..writeln('///')
        ..writeln('/// A tool that quietly received 0 for a number it could')
        ..writeln('/// not read would run and be wrong, which is the failure')
        ..writeln('/// a schema exists to prevent.')
        ..writeln(
          'Object? _dvToolArg('
          'Map<String, Object?> args, String name, String type) {',
        )
        ..writeln('  final value = args[name];')
        ..writeln("  if (value == null && !type.endsWith('?')) {")
        ..writeln('    throw ArgumentError.value(')
        ..writeln(
          '        name, name, '
          "'is required by this tool and was not supplied');",
        )
        ..writeln('  }')
        ..writeln('  if (value == null) return null;')
        ..writeln("  final base = type.replaceAll('?', '');")
        ..writeln("  if (base == 'int' && value is num) return value.toInt();")
        ..writeln("  if (base == 'double' && value is num) {")
        ..writeln('    return value.toDouble();')
        ..writeln('  }')
        ..writeln("  if (base == 'String') return value.toString();")
        ..writeln('  return value;')
        ..writeln('}');
    }
    return sb.toString();
  }

  /// The JSON Schema type a Dart parameter type advertises.
  ///
  /// Anything this does not recognise is advertised as a string rather than
  /// omitted, because a provider requires a type on every property and a
  /// missing one is a tool it will not call.
  /// `web_mcp.g.dart`: every AI-tool backend function, registered with the
  /// browser's WebMCP (`document.modelContext`) where the browser offers it.
  ///
  /// Each tool calls the generated client function the application itself
  /// calls, so the function's route -- its policy, CSRF and rate limits -- is
  /// the one way in, as for a person pressing a button. `@DVAITool` on a
  /// function that is not a backend function runs only in the backend's
  /// registry, since nothing in the browser can call it.
  ///
  /// [moduleOfPackage] names the module whose client functions a package's
  /// tools are: those are members of its DV.Modules.<id>Functions class, not
  /// top-level functions of the client.
  static String _webMcpSource(
    List<_AIToolEntry> all, {
    Map<String, String> moduleOfPackage = const <String, String>{},
  }) {
    final List<_AIToolEntry> tools = <_AIToolEntry>[
      for (final _AIToolEntry entry in all)
        if (entry.backendFunction) entry,
    ];
    final StringBuffer sb = StringBuffer()
      ..writeln('// GENERATED – do not edit.')
      ..writeln('// ignore_for_file: unused_import, directives_ordering')
      ..writeln('library dartvel_client_web_mcp;')
      ..writeln()
      ..writeln("import 'dart:convert';")
      ..writeln()
      ..writeln("import 'package:dartvel_flutter/dartvel_flutter.dart' show DVWebMcp, DVWebMcpTool;")
      ..writeln()
      ..writeln("import 'functions.g.dart' as client;")
      ..writeln()
      ..writeln('/// Registers this application''s AI tools with the browser''s agent, when')
      ..writeln('/// the browser has WebMCP. Does nothing elsewhere.');
    if (tools.isEmpty) {
      sb.writeln('void registerDartvelWebMcpTools() {}');
      return sb.toString();
    }
    sb
      ..writeln('void registerDartvelWebMcpTools() {')
      ..writeln('  DVWebMcp.register(<DVWebMcpTool>[');
    for (final _AIToolEntry tool in tools) {
      final List<int> args = <int>[
        for (var i = 0; i < tool.parameterNames.length; i++)
          // What the server injects is not the client function's to take.
          if (!RouteUtils.injectedByServer(tool.parameterTypes[i])) i,
      ];
      final String properties = args
          .map((int i) =>
              "'${esc(tool.parameterNames[i])}': <String, Object?>{'type': '${_dvJsonSchemaType(tool.parameterTypes[i])}'}")
          .join(', ');
      final String required = args
          .where((int i) => !tool.parameterTypes[i].trim().endsWith('?'))
          .map((int i) => "'${esc(tool.parameterNames[i])}'")
          .join(', ');
      final String? module = moduleOfPackage[
          Uri.parse(tool.importUri).pathSegments.first];
      final String callee = module == null
          ? 'client.${tool.name}'
          : 'const client.${_dvModuleFunctionsClass(module)}().${tool.name}';
      final String call = '$callee(' +
          args
              .map((int i) =>
                  "${tool.parameterNames[i]}: _dvWebToolArg(input, '${esc(tool.parameterNames[i])}', '${esc(tool.parameterTypes[i])}') as ${tool.parameterTypes[i]}")
              .join(', ') +
          ')';
      sb
        ..writeln('    DVWebMcpTool(')
        ..writeln("      name: '${esc(tool.name)}',")
        ..writeln("      description: '${esc(tool.description)}',")
        ..writeln("      inputSchema: <String, Object?>{'type': 'object', 'properties': <String, Object?>{$properties}, 'required': <String>[$required]},")
        ..writeln('      execute: (Map<String, Object?> input) async {');
      if (tool.returnsVoid) {
        sb
          ..writeln('        await $call;')
          ..writeln('        return null;');
      } else {
        // Through JSON, so a data model or a record reaches the agent as the
        // same JSON the route answered with.
        sb.writeln('        return jsonDecode(jsonEncode(await $call));');
      }
      sb
        ..writeln('      },')
        ..writeln('    ),');
    }
    sb
      ..writeln('  ]);')
      ..writeln('}')
      ..writeln()
      ..writeln('/// One argument, refused by name rather than coerced, as the backend''s')
      ..writeln('/// registry refuses it.')
      ..writeln('Object? _dvWebToolArg(Map<String, Object?> input, String name, String type) {')
      ..writeln('  final Object? value = input[name];')
      ..writeln("  if (value == null && !type.endsWith('?')) {")
      ..writeln("    throw ArgumentError.value(name, name, 'is required by this tool and was not supplied');")
      ..writeln('  }')
      ..writeln('  if (value == null) return null;')
      ..writeln("  final String base = type.replaceAll('?', '');")
      ..writeln("  if (base == 'int' && value is num) return value.toInt();")
      ..writeln("  if (base == 'double' && value is num) return value.toDouble();")
      ..writeln('  return value;')
      ..writeln('}');
    return sb.toString();
  }

  static String _dvJsonSchemaType(String type) {
    final String base = type.replaceAll('?', '').trim();
    if (base == 'int') return 'integer';
    if (base == 'double' || base == 'num') return 'number';
    if (base == 'bool') return 'boolean';
    if (base.startsWith('List')) return 'array';
    if (base.startsWith('Map')) return 'object';
    return 'string';
  }

  /// The prefix a lowered body reaches its own file's public names through.
  static const String _dvSourcePrefix = 'dvSource';

  static final RegExp _importDirective = RegExp(
    r'''^\s*import\s+(['"])([^'"]+)\1([^;]*);''',
    multiLine: true,
  );

  /// A lowered backend function, in a library whose imports are its source
  /// file's.
  ///
  /// Relative imports are rewritten for where this library is. An import
  /// that reaches Flutter is left out: a server cannot compile it, and a body
  /// that did not use it compiled before imports were carried.
  static String _loweredFunctionLibrary({
    required String source,
    required String sourcePath,
    required String relative,
    required String packageName,
    required String sourceImport,
    required bool qualified,
    required String function,
    required String outDir,
  }) {
    final String projectRoot = p.normalize(
      sourcePath.substring(0, sourcePath.length - relative.length),
    );
    final String lib = p.join(projectRoot, 'lib');
    final StringBuffer out = StringBuffer()
      ..writeln('// GENERATED – do not edit.')
      ..writeln('//')
      ..writeln(
        "// The backend function in $relative, with that file's imports.",
      )
      ..writeln(
        '// ignore_for_file: unused_import, directives_ordering, '
        'duplicate_import, unnecessary_import',
      )
      ..writeln();
    for (final RegExpMatch match in _importDirective.allMatches(source)) {
      final String uri = match.group(2)!;
      if (JobGenerator.flutterReachedThrough(
            uri,
            from: sourcePath,
            root: projectRoot,
            pkgName: packageName,
          ) !=
          null) {
        continue;
      }
      String target = uri;
      if (!uri.startsWith('dart:') && !uri.startsWith('package:')) {
        final String resolved = p.normalize(p.join(p.dirname(sourcePath), uri));
        target = p.isWithin(lib, resolved)
            ? 'package:$packageName/'
                  '${p.relative(resolved, from: lib).replaceAll(r'\', '/')}'
            : p.relative(resolved, from: outDir).replaceAll(r'\', '/');
      }
      out.writeln("import '$target'${match.group(3)};");
    }
    // The private declarations the function reaches go with it (see
    // private_declarations.dart); public names they use are reached through
    // the source file, as the body's are.
    final String carried = dvCarriedPrivateDeclarations(
      source: source,
      reaching: function,
      relative: relative,
    );
    final String carriedQualified = _qualifySourceSymbols(
      carried,
      _dvSourcePrefix,
      _topLevelPublicSourceSymbols(source),
    );
    if (qualified || carriedQualified != carried) {
      out.writeln("import '$sourceImport' as $_dvSourcePrefix;");
    }
    out.writeln();
    if (carriedQualified.isNotEmpty) out..writeln(carriedQualified)..writeln();
    out.writeln(function);
    return out.toString();
  }

  static ({
    String sourceName,
    String publicName,
    String returnType,
    String parameters,
    DVFunctionBody body,
  })?
  _privateBackendExpression(
    String source,
    String rel, {
    String annotationName = '@DVBackendFunction',
  }) {
    // Scanned over indices rather than lines. The old extractor matched a
    // single line, so a block body was refused and a multi-line expression
    // body was refused with it.
    final RegExp declaration = RegExp(
      r'(Future<[^>]+>|Future|Stream<[^>]+>|[A-Za-z_][A-Za-z0-9_<>, ?]*)'
      r'\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(',
    );

    int cursor = 0;
    while (true) {
      final int annotation = source.indexOf(annotationName, cursor);
      if (annotation == -1) return null;

      // Step past the annotation's own argument list, then any further
      // annotations or pragmas sitting between it and the declaration. The
      // argument list is stepped over by counting parentheses: a formatter
      // wraps `@DVBackendFunction(mfa: DVMfa.recent(Duration(minutes: 15)))`
      // across lines, and reading the next line as the declaration missed
      // the function, so its route called a name that did not exist.
      int argsEnd = annotation + annotationName.length;
      final int open = _firstNonSpace(source, argsEnd);
      if (open < source.length && source[open] == '(') {
        final int close = _matchingParen(source, open);
        if (close == -1) return null;
        argsEnd = close + 1;
      }
      int at = source.indexOf('\n', argsEnd);
      if (at == -1) return null;
      while (at < source.length) {
        final int lineEnd = source.indexOf('\n', at + 1) == -1
            ? source.length
            : source.indexOf('\n', at + 1);
        final String line = source.substring(at, lineEnd).trim();
        if (line.isEmpty || line.startsWith('@')) {
          at = lineEnd;
          continue;
        }
        break;
      }
      if (at >= source.length) return null;

      final Match? match = declaration.matchAsPrefix(
        source,
        _firstNonSpace(source, at),
      );
      if (match == null) {
        cursor = annotation + 1;
        continue;
      }

      final String name = match.group(2)!;
      final int openParen = match.end - 1;
      final int closeParen = _matchingParen(source, openParen);
      if (closeParen == -1) {
        cursor = annotation + 1;
        continue;
      }

      if (!name.startsWith('_')) return null;

      final DVFunctionBody? body = dvFunctionBodyAfter(source, closeParen);
      if (body == null) {
        throw StateError(
          'Dartvel private backend function input $name in $rel has no body. '
          'It is a function that returns a value, either '
          'Future<String> $name(String input) async => input or with a block.',
        );
      }

      return (
        sourceName: name,
        publicName: name.substring(1),
        returnType: match.group(1)!.trim(),
        parameters: source.substring(openParen + 1, closeParen).trim(),
        body: body,
      );
    }
  }

  static int _firstNonSpace(String source, int start) {
    int at = start;
    while (at < source.length && source[at].trim().isEmpty) {
      at += 1;
    }
    return at;
  }

  static int _matchingParen(String source, int openParen) {
    int depth = 0;
    for (int index = openParen; index < source.length; index++) {
      final String char = source[index];
      if (char == '(') depth++;
      if (char == ')') {
        depth--;
        if (depth == 0) return index;
      }
    }
    return -1;
  }

  static Set<String> _topLevelPublicSourceSymbols(String source) {
    final symbols = <String>{};
    final declarations = RegExp(
      r'^(?:final|const|var)\s+(?:(?:[A-Za-z_][A-Za-z0-9_<>, ?]*)\s+)?([A-Za-z][A-Za-z0-9_]*)\s*=',
      multiLine: true,
    );
    for (final match in declarations.allMatches(source)) {
      symbols.add(match.group(1)!);
    }
    final functions = RegExp(
      r'^(?:[A-Za-z_][A-Za-z0-9_<>, ?]*\s+)+([A-Za-z][A-Za-z0-9_]*)\s*\(',
      multiLine: true,
    );
    for (final match in functions.allMatches(source)) {
      symbols.add(match.group(1)!);
    }
    return symbols;
  }

  static String _qualifySourceSymbols(
    String expression,
    String alias,
    Set<String> symbols,
  ) => dvQualifySourceSymbols(expression, alias, symbols);

  /// Every `@DVMiddleware.define('name')` function in
  /// `<backendDir>/middleware/`, one per file, in path order.
  ///
  /// Refused here, with the file named, when the function is not private, takes
  /// anything but one DVMiddlewareCall, has no body, or shares a built-in
  /// key's name: defining `auth` would shadow nothing and a route naming it
  /// would run the built-in, so the definition could never be reached.
  static List<_DVMiddlewareDefinition> _discoverMiddlewareDefinitions(
    String root,
    String backendDir,
  ) {
    final Directory directory = Directory(p.join(root, backendDir, 'middleware'));
    if (!directory.existsSync()) return const <_DVMiddlewareDefinition>[];
    final List<File> files = directory
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((File file) => file.path.endsWith('.dart'))
        .toList()
      ..sort((File a, File b) => a.path.compareTo(b.path));
    final RegExp definition = RegExp(
      "@DVMiddleware\\.define\\(\\s*(['\"])([^'\"]*)\\1\\s*\\)",
    );
    final List<_DVMiddlewareDefinition> found = <_DVMiddlewareDefinition>[];
    final Set<String> names = <String>{};
    for (final File file in files) {
      final String source = file.readAsStringSync();
      final String relative = p.relative(file.path, from: root).replaceAll(r'\', '/');
      final RegExpMatch? declared = definition.firstMatch(source);
      if (declared == null) continue;
      final String name = declared.group(2)!;
      if (!dvIsMiddlewareName(name)) {
        throw StateError(
          "dartvel: @DVMiddleware.define('$name') in $relative is not a "
          'middleware name. It starts with a lower case letter and holds '
          'letters, digits and underscores.',
        );
      }
      if (dvMiddlewareKeysAll.contains(name)) {
        throw StateError(
          "dartvel: @DVMiddleware.define('$name') in $relative has the name "
          'of a built-in middleware (DVMiddlewares.$name). A route naming it '
          'runs the built-in, so this definition could never run. Choose '
          'another name.',
        );
      }
      if (!names.add(name)) {
        throw StateError(
          "dartvel: the middleware '$name' is defined twice; the second is in "
          '$relative.',
        );
      }
      final privateExpression = _privateBackendExpression(
        source,
        relative,
        annotationName: '@DVMiddleware.define',
      );
      if (privateExpression == null) {
        throw StateError(
          "dartvel: @DVMiddleware.define('$name') in $relative has to sit on a "
          'private function with a body, like '
          'Future<void> _$name(DVMiddlewareCall call) async { ... }.',
        );
      }
      if (!RegExp(
        r'^(?:[A-Za-z_][A-Za-z0-9_]*\.)?DVMiddlewareCall\s+[A-Za-z_][A-Za-z0-9_]*$',
      ).hasMatch(privateExpression.parameters.trim())) {
        throw StateError(
          "dartvel: the middleware '$name' in $relative takes "
          '(${privateExpression.parameters}). It takes exactly one '
          'DVMiddlewareCall, which carries the request, the arguments and '
          'refuse(...).',
        );
      }
      final Set<String> symbols = _topLevelPublicSourceSymbols(source);
      final String bodySource = privateExpression.body.isBlock
          ? privateExpression.body.statements!
          : privateExpression.body.expression!;
      final String qualifiedBody = _qualifySourceSymbols(bodySource, _dvSourcePrefix, symbols);
      found.add(
        _DVMiddlewareDefinition(
          name: name,
          source: source,
          absolutePath: file.path,
          relative: relative,
          returnType: privateExpression.returnType,
          parameters: privateExpression.parameters,
          isBlock: privateExpression.body.isBlock,
          modifier: privateExpression.body.modifier,
          body: qualifiedBody,
          qualified: qualifiedBody != bodySource,
        ),
      );
    }
    return found;
  }

  static Future<void> _validateMiddlewareAnnotations(
    String root, {
    required DVMiddlewareConfig config,
    required Set<String> defined,
  }) async {
    // The whitelist used to be the whole story: nineteen names, checked for
    // spelling and then dropped. Every one of them changed nothing, so a
    // developer who wrote bodyLimit got a green build and no limit.
    //
    // The sets come from the runtime, so the check and the behaviour cannot
    // drift apart -- a key the runtime learns to run stops being a build
    // error in the same commit.
    final Set<String> supported = <String>{
      ...dvMiddlewareKeysBuilt,
      ...dvMiddlewareKeysAlwaysOn,
      ...dvMiddlewareKeysAtRequest,
      ...dvMiddlewareKeysWrapping,
      ...dvMiddlewareKeysUnbuiltReason.keys,
    };

    /// One declaration's resolved tokens, judged in its scope.
    void judge(
      List<String> tokens, {
      required bool isPage,
      required String where,
      required String root,
    }) {
      for (final String token in tokens) {
        final DVMiddlewareToken parsed = DVMiddlewareToken.parse(token);
        final String name = parsed.name;
        if (!supported.contains(name)) {
          // Not a built-in key: an application's own, or a misspelling.
          if (defined.contains(name)) {
            if (isPage) {
              throw StateError(
                'dartvel: the application middleware "$name" in $where is '
                'declared on a page. Application middleware is written on the '
                'server and runs around a backend function, and a page runs '
                'only the built-in page keys (auth, maintenance) before its '
                'route activates. Declare "$name" on the @DVBackendFunction '
                'the page calls, or guard the page with @DVPage(policy: ...).',
              );
            }
            continue;
          }
          if (parsed.arguments.isNotEmpty) {
            throw StateError(
              'dartvel: the middleware "$name" in $where is defined by '
              'nothing. Write it as a private function under '
              'lib/backend/middleware/: '
              "@DVMiddleware.define('$name') "
              'Future<void> _$name(DVMiddlewareCall call) async { ... }.',
            );
          }
          throw StateError(
            'dartvel: unsupported middleware "DVMiddlewares.$name" in '
            '$where. Supported middleware: ${supported.join(', ')}. If "$name" '
            'is an application middleware, define it with '
            "@DVMiddleware.define('$name') in lib/backend/middleware/ and name "
            "it with DVMiddlewares.use('$name').",
          );
        }
        if (isPage) {
          final String? refusal = dvPageMiddlewareRefusal(name);
          if (refusal != null) {
            // Refused rather than accepted and dropped. Somebody who wrote
            // bodyLimit on a page believes something is being capped, and
            // nothing is: a route activation reads no body. The message
            // carries somewhere to put it instead, because a build that only
            // says no leaves them with a green tree and no feature.
            throw StateError(
              'dartvel: DVMiddlewares.$name in $where cannot be page '
              'middleware. $refusal',
            );
          }
          continue;
        }
        if (name == 'csp' && _dvContentSecurityPolicy(root) == null) {
          // A policy is a statement about one application's own scripts and
          // origins. There is no default that could be right, and sending no
          // header while the key says one is sent is the silence this whole
          // set exists to end.
          throw StateError(
            'dartvel: DVMiddlewares.csp in $where needs a policy. Set '
            'dartvel.security.csp in pubspec.yaml to the '
            'Content-Security-Policy this application should send. There is '
            'no default: a policy permissive enough to suit every '
            'application would protect none of them.',
          );
        }
        final String? unbuilt = dvMiddlewareKeysUnbuiltReason[name];
        if (unbuilt != null) {
          // Refused rather than ignored. Somebody who declared bodyLimit has
          // decided large bodies are rejected, and serving them is not a
          // smaller failure for having been quiet about it.
          throw StateError(
            'dartvel: DVMiddlewares.$name in $where is declared and not '
            'implemented. $unbuilt',
          );
        }
      }
    }

    // The project's global list, judged as a backend function's.
    if (config.global.isNotEmpty) {
      judge(
        dvResolveMiddleware(const <DVMiddlewareEntry>[], config, global: true, where: 'dartvel.middleware.global'),
        isPage: false,
        where: 'dartvel.middleware.global in pubspec.yaml',
        root: root,
      );
    }

    final fs = const LocalFileSystem();
    for (final entity in Glob(
      'lib/**.dart',
    ).listFileSystemSync(fs, root: root, followLinks: false)) {
      if (entity is! File) continue;
      final path = entity.path.replaceAll('\\', '/');
      if (path.contains('/lib/dartvel_client/')) continue;
      final source = await File(entity.path).readAsString();
      final relativePath = p
          .relative(entity.path, from: root)
          .replaceAll('\\', '/');
      final annotations = dvMiddlewareDeclarations(source);
      // A layout is a `_layout.dart` by convention, and layout-scoped
      // middleware is in the specification and implemented nowhere -- the
      // layout generator has never read this annotation. Accepting the key
      // is the worst answer available: every page under that folder looks
      // guarded and none of them is.
      if (annotations.isNotEmpty && p.basename(path) == '_layout.dart') {
        throw StateError(
          'dartvel: @DVUseMiddleware in $relativePath is layout middleware, '
          'which nothing runs. The layout is wrapped around the pages under '
          'it and its annotations are not read. Declare the keys on each '
          '@DVPage in that folder until a layout scope exists.',
        );
      }
      for (final annotation in annotations) {
        // Which scope this declaration is in. The sets differ: this loop
        // walks every file under lib/, pages included, and a page's keys are
        // not the HTTP chain's.
        final bool isPage = annotation.isPage;
        final List<String> tokens = dvResolveMiddleware(
          dvParseMiddlewareList(annotation.body, where: relativePath),
          config,
          global: !isPage,
          where: relativePath,
        );
        judge(tokens, isPage: isPage, where: relativePath, root: root);
      }
    }
  }

  static void _collectCronEntries({
    required String source,
    required String relativePath,
    required String importUri,
    required String annotationName,
    required String target,
    required List<_CronEntry> entries,
  }) {
    // The expression is not the whole of the annotation any more. It used to
    // be, and an argument after it did not make the schedule wrong -- it made
    // it invisible, because the pattern stopped matching and the function
    // stopped being a schedule. That is the failure worth guarding: a build
    // that says nothing and an application that quietly runs nothing.
    final pattern = RegExp(
      "@$annotationName\\(\\s*(['\"])(.*?)\\1\\s*(,[^)]*)?\\)\\s*"
      r'(?:Future<[^>]+>|Future|Stream<[^>]+>|[A-Za-z_][A-Za-z0-9_<>, ?]*)\s+'
      r'([A-Za-z_][A-Za-z0-9_]*)\s*\(',
      dotAll: true,
    );
    for (final match in pattern.allMatches(source)) {
      entries.add(
        _CronEntry(
          name: match.group(4)!,
          returnsPlainVoid: _dvReturnsPlainVoid(
            match.group(0) ?? '',
            match.group(4)!,
          ),
          cron: match.group(2)!,
          catchUp: _cronCatchUp(
            match.group(3),
            annotationName: annotationName,
            relativePath: relativePath,
          ),
          target: target,
          importUri: importUri,
          relativePath: relativePath,
        ),
      );
    }
  }

  /// What the arguments after a cron expression say about catch-up.
  ///
  /// Null when nothing was said, which is not the same as false: false is a
  /// schedule refusing catch-up, and it has to outrank the blanket setting a
  /// starter is called with.
  ///
  /// A value that is not a literal stops the build. Somebody who wrote
  /// catchUp has decided something about missed periods, and a generator that
  /// silently produced a schedule ignoring it would be the quiet half of the
  /// same failure the pattern above guards against.
  static bool? _cronCatchUp(
    String? args, {
    required String annotationName,
    required String relativePath,
  }) {
    if (args == null) return null;
    if (!RegExp(r'\bcatchUp\s*:').hasMatch(args)) return null;
    final RegExpMatch? literal = RegExp(r'\bcatchUp\s*:\s*(true|false)\b')
        .firstMatch(args);
    if (literal == null) {
      throw StateError(
        'The @$annotationName in $relativePath writes catchUp as something '
        'this generator cannot read. It must be written as true or false in '
        'the annotation itself, because the generated schedule carries the '
        'value rather than evaluating it.',
      );
    }
    return literal.group(1) == 'true';
  }

  static void _collectAIToolEntries({
    required String source,
    required String relativePath,
    required String importUri,
    required Map<String, _AIToolEntry> entriesByName,
  }) {
    final pattern = RegExp(
      r"""@DVAITool\s*\(\s*(?:description\s*:\s*(['"])(.*?)\1\s*)?\)\s*"""
      r'(?:@[A-Za-z_][A-Za-z0-9_]*(?:\([^)]*\))?\s*)*'
      r'(?:Future<[^>]+>|Future|Stream<[^>]+>|[A-Za-z_][A-Za-z0-9_<>, ?]*)\s+'
      r'([A-Za-z_][A-Za-z0-9_]*)\s*\(([^)]*)\)',
      dotAll: true,
    );
    for (final match in pattern.allMatches(source)) {
      final name = match.group(3)!;
      if (name.startsWith('_')) {
        throw StateError(
          'Dartvel AI tool inputs are private in the spec, but this generator '
          'still needs public tool source while private wrappers are being '
          'implemented. Rename $name to ${name.substring(1)} for this build, '
          'and reference only generated tool APIs from '
          'dartvel_client/dartvel_client.dart.',
        );
      }
      final parameterNames = <String>[];
      final parameterTypes = <String>[];
      var named = '0';
      RouteUtils.extractParams(match.group(4) ?? '', (n, t) {
        parameterNames.add(n);
        parameterTypes.add(t);
      }, onNamed: (v) => named = v);
      entriesByName[name] = _AIToolEntry(
        name: name,
        returnsVoid: _dvReturnsNothing(match.group(0) ?? '', name),
        returnsPlainVoid: _dvReturnsPlainVoid(match.group(0) ?? '', name),
        description: match.group(2) ?? '',
        importUri: importUri,
        relativePath: relativePath,
        parameterNames: parameterNames,
        parameterTypes: parameterTypes,
        named: named == '1',
      );
    }
  }

  static void _collectBackendFunctionAIToolEntries({
    required String source,
    required String relativePath,
    required String importUri,
    required Map<String, _AIToolEntry> entriesByName,
    bool exposeBackendFunctions = false,
  }) {
    // Annotations are scanned with balanced brackets, not a regular
    // expression: `aiTool: DVAITool(description: 'Find a product (by id)')`
    // nests brackets inside a string inside a call, which a pattern with a
    // fixed nesting depth silently skips -- and a skipped function is a tool
    // that never appears, with nothing saying why.
    final signature = RegExp(
      r'(?:Future<[^>]+>|Future|Stream<[^>]+>|[A-Za-z_][A-Za-z0-9_<>, ?]*)\s+'
      r'([A-Za-z_][A-Za-z0-9_]*)\s*\(([^)]*)\)',
    );
    for (
      int annotationAt = source.indexOf('@DVBackendFunction');
      annotationAt >= 0;
      annotationAt = source.indexOf('@DVBackendFunction', annotationAt + 1)
    ) {
      final int afterName = annotationAt + '@DVBackendFunction'.length;
      if (afterName < source.length &&
          RegExp(r'[A-Za-z0-9_]').hasMatch(source[afterName])) {
        continue; // a longer identifier, such as @DVBackendFunctionGroup
      }
      int cursor = _dvSkipAnnotationArguments(source, afterName);
      // Any further annotations between this one and the declaration.
      while (true) {
        final Match? next = RegExp(r'\s*@[A-Za-z_][A-Za-z0-9_.]*')
            .matchAsPrefix(source, cursor);
        if (next == null) break;
        cursor = _dvSkipAnnotationArguments(source, next.end);
      }
      final Match? match = signature.matchAsPrefix(
        source,
        _dvSkipSpace(source, cursor),
      );
      if (match == null) continue;
      // The declaration runs from the end of whatever came before it, so an
      // annotation written above @DVBackendFunction (such as @DVAIHidden) is
      // part of it.
      final int previousEnd =
          source.lastIndexOf(RegExp(r'[;}]'), annotationAt) + 1;
      final String declaration = source.substring(previousEnd, match.end);
      final name = match.group(1)!;
      final publicName = name.startsWith('_') ? name.substring(1) : name;
      final hasExplicitAITool = declaration.contains('aiTool');
      String description = '';
      if (hasExplicitAITool) {
        // The description is the string literal after `description:` inside
        // `aiTool: DVAITool(...)`, read as a literal so a ')' in it is text.
        final aiToolStart = declaration.indexOf('aiTool');
        final descriptionMatch = RegExp(
          r'''description\s*:\s*(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)")''',
        ).firstMatch(declaration.substring(aiToolStart));
        description =
            descriptionMatch?.group(1) ?? descriptionMatch?.group(2) ?? '';
      }
      if (!hasExplicitAITool && !exposeBackendFunctions) {
        continue;
      }
      final finalDescription = description.isNotEmpty
          ? description
          : (exposeBackendFunctions ? 'Backend function $name' : '');
      if (declaration.contains('@DVAIHidden') ||
          entriesByName.containsKey(publicName)) {
        continue;
      }
      final parameterNames = <String>[];
      final parameterTypes = <String>[];
      var named = '0';
      RouteUtils.extractParams(match.group(2) ?? '', (n, t) {
        parameterNames.add(n);
        parameterTypes.add(t);
      }, onNamed: (v) => named = v);
      entriesByName[publicName] = _AIToolEntry(
        name: publicName,
        returnsVoid: _dvReturnsNothing(declaration, name),
        returnsPlainVoid: _dvReturnsPlainVoid(declaration, name),
        description: finalDescription,
        importUri: importUri,
        relativePath: relativePath,
        parameterNames: parameterNames,
        parameterTypes: parameterTypes,
        named: named == '1',
        declaredName: name,
        backendFunction: true,
      );
    }
  }

  /// The index just past an annotation's argument list starting at [from], or
  /// [from] itself when no `(` follows. String literals are skipped whole, so a
  /// bracket inside a description does not end the list.
  static int _dvSkipAnnotationArguments(String source, int from) {
    final int open = _dvSkipSpace(source, from);
    if (open >= source.length || source[open] != '(') return from;
    int depth = 0;
    for (int index = open; index < source.length; index++) {
      final String character = source[index];
      if (character == "'" || character == '"') {
        index++;
        while (index < source.length && source[index] != character) {
          if (source[index] == '\\') index++;
          index++;
        }
      } else if (character == '(') {
        depth++;
      } else if (character == ')') {
        depth--;
        if (depth == 0) return index + 1;
      }
    }
    return source.length;
  }

  static int _dvSkipSpace(String source, int from) {
    int index = from;
    while (index < source.length && source[index].trim().isEmpty) {
      index++;
    }
    return index;
  }

  static bool _shouldExposeBackendFunctionsAsAITools(String root) {
    final pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return false;
    final parsed = loadYaml(pubspec.readAsStringSync());
    if (parsed is! YamlMap) return false;
    final dartvel = parsed['dartvel'];
    if (dartvel is! YamlMap) return false;
    final ai = dartvel['ai'];
    if (ai is! YamlMap) return false;
    return ai['exposeBackendFunctionsAsTools'] == true;
  }

  static String _clientReturnType(String type) {
    final trimmed = type.trim();
    if (trimmed.isEmpty) return trimmed;
    final compact = trimmed.replaceAll(' ', '');
    if (compact == 'Map<String,dynamic>' || compact == 'Map<String,Object?>') {
      return 'Map<String, Object?>';
    }
    if (compact == 'List<Map<String,dynamic>>' ||
        compact == 'List<Map<String,Object?>>') {
      return 'List<Map<String, Object?>>';
    }
    final streamMatch = RegExp(r'^Stream<(.+)>$').firstMatch(trimmed);
    if (streamMatch != null) {
      return 'Stream<${_clientReturnType(streamMatch.group(1)!)}>';
    }
    final futureMatch = RegExp(r'^Future<(.+)>$').firstMatch(trimmed);
    if (futureMatch != null) {
      return _clientReturnType(futureMatch.group(1)!);
    }
    return trimmed;
  }
}

class _CronEntry {
  final String name;
  final String cron;
  final String target;
  final String importUri;
  final String relativePath;

  /// Whether the function returns a plain `void`.
  ///
  /// `await f()` on one of those is an error -- "this expression has type
  /// void and can't be used" -- and a @DVClientCron is usually written
  /// `void refresh() {}`, so the generated handler would not compile. A
  /// Future<void> is different: awaiting it as a statement is fine.
  final bool returnsPlainVoid;

  /// What the annotation said about catch-up, or null if it said nothing.
  final bool? catchUp;

  const _CronEntry({
    required this.name,
    required this.cron,
    required this.target,
    required this.importUri,
    required this.relativePath,
    this.returnsPlainVoid = false,
    this.catchUp,
  });
}

class _AIToolEntry {
  final String name;
  final String description;
  final String importUri;
  final String relativePath;

  /// What the tool takes, so the generated handler can call it.
  ///
  /// The entries used to carry a name, a description and a file path and
  /// nothing else, which is a catalogue rather than a tool: an assistant
  /// could read that a function existed and had no way to run it.
  final List<String> parameterNames;
  final List<String> parameterTypes;

  /// Whether the parameters are named. A tool declared with named
  /// parameters has to be called with them.
  final bool named;

  /// Whether the function returns nothing.
  ///
  /// `await f()` on a void or Future<void> function produces void, and
  /// assigning that to a variable does not compile. A generated handler that
  /// did would be a server that will not build, from a tool that sends an
  /// email and returns nothing -- an ordinary thing for a tool to be.
  final bool returnsVoid;

  /// Whether it returns a plain `void` rather than a Future of one.
  ///
  /// `await f()` on a plain void is an error. This is the difference
  /// between a handler that compiles and one that does not.
  final bool returnsPlainVoid;

  /// The name the function is actually declared under.
  ///
  /// A backend function input is private by the spec, and the catalogue
  /// lists it under the public name the generated client exposes. There is
  /// no public symbol in the source file to call, so a handler written
  /// against the public name would be generated code that does not compile.
  final String declaredName;

  /// Whether it is a `@DVBackendFunction`, so the browser can reach it through
  /// its generated client function (and so through its route and policy).
  final bool backendFunction;

  const _AIToolEntry({
    required this.name,
    required this.description,
    required this.importUri,
    required this.relativePath,
    this.parameterNames = const <String>[],
    this.parameterTypes = const <String>[],
    this.named = false,
    this.returnsVoid = false,
    this.returnsPlainVoid = false,
    this.backendFunction = false,
    String? declaredName,
  }) : declaredName = declaredName ?? name;
}

/// A backend function file, with the project it belongs to.
///
/// The application's own functions and a mounted module's are generated into
/// one router, and everything about a file that the generator needs -- the
/// package that imports it, the backend directory its route is measured from
/// -- is its own project's rather than the parent's.
/// One `@DVMiddleware.define` function, read from its source file.
class _DVMiddlewareDefinition {
  _DVMiddlewareDefinition({
    required this.name,
    required this.source,
    required this.absolutePath,
    required this.relative,
    required this.returnType,
    required this.parameters,
    required this.isBlock,
    required this.modifier,
    required this.body,
    required this.qualified,
  });

  final String name;
  final String source;
  final String absolutePath;
  final String relative;
  final String returnType;
  final String parameters;
  final bool isBlock;
  final String? modifier;

  /// The body, with the source file's own public names reached through the
  /// prefix the lowered library imports it under.
  final String body;
  final bool qualified;

  String importPath(String packageName) =>
      relative.replaceFirst(RegExp(r'^lib/'), 'package:$packageName/');

  /// The function as the lowered library declares it.
  String function(int index) {
    final String suffix = modifier == null ? '' : ' $modifier';
    return isBlock
        ? '$returnType dvMiddlewareFn$index($parameters)$suffix {\n$body\n}'
        : '$returnType dvMiddlewareFn$index($parameters)$suffix => $body;';
  }
}

class _DVBackendFunctionFile {
  const _DVBackendFunctionFile({
    required this.file,
    required this.relative,
    required this.packageName,
    required this.backendDir,
    required this.owner,
  });

  final File file;

  /// The path from its own project root, with forward slashes.
  final String relative;

  final String packageName;
  final String backendDir;

  /// The module id this came from, or null for the application's own.
  final String? owner;
}

List<_DVBackendFunctionFile> _functionFilesIn({
  required String projectRoot,
  required String backendDir,
  required String packageName,
  required String? owner,
}) {
  final Directory functions = Directory(
    p.join(projectRoot, backendDir, 'functions'),
  );
  if (!functions.existsSync()) return const <_DVBackendFunctionFile>[];
  final List<File> files =
      functions
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((File file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((File a, File b) => a.path.compareTo(b.path));
  return <_DVBackendFunctionFile>[
    for (final File file in files)
      _DVBackendFunctionFile(
        file: file,
        relative: p
            .relative(file.path, from: projectRoot)
            .replaceAll(r'\', '/'),
        packageName: packageName,
        backendDir: backendDir,
        owner: owner,
      ),
  ];
}

/// The functions of every module this application's backend answers for.
///
/// Embedded and backend-only: both run inside the parent, so the parent is
/// what serves them. Not split-backend or federated, whose functions are
/// deployed as their own service -- building a second copy from the source
/// beside the parent would answer with something nobody deployed, and would
/// go on answering after the deployed one moved on.
List<_DVBackendFunctionFile> _moduleFunctionFiles(String root) {
  final List<_DVBackendFunctionFile> files = <_DVBackendFunctionFile>[];
  for (final DVModuleMount mount in dvDiscoverModuleMounts(root)) {
    if (!mount.mounted) continue;
    // A module that wrote exports.functions: false keeps them. The block was
    // read by nothing before, so a module that had written down exactly what
    // it shares contributed every function to the parent's router anyway.
    if (!mount.exportsFunctions) continue;
    if (mount.deployment != DVModuleDeployment.embedded &&
        mount.deployment != DVModuleDeployment.backendOnly) {
      continue;
    }
    final String projectRoot = p.join(root, mount.sourcePath);
    files.addAll(
      _functionFilesIn(
        projectRoot: projectRoot,
        backendDir: dvProjectBackendDir(projectRoot),
        packageName: mount.packageName,
        owner: mount.id,
      ),
    );
  }
  return files;
}

/// The class a mounted module's backend functions are generated into in the
/// application's client, reached as DV.Modules.<id>Functions.
String _dvModuleFunctionsClass(String id) {
  final String getter = dvModuleGetterName(id);
  return '${getter[0].toUpperCase()}${getter.substring(1)}ModuleFunctions';
}

/// Refuses two functions that would answer the same request.
///
/// A module's client asks for the module's own paths, because it was
/// generated against its own project and knows nothing about a mount, so a
/// module and the parent can both claim `/reindex`. One router can only have
/// one of them: whichever lost would be a 404, or -- worse, because nothing
/// looks wrong -- the other application's answer.
void _refuseShadowedRoutes(List<_DVBackendFunctionFile> files) {
  final Map<String, _DVBackendFunctionFile> claimed =
      <String, _DVBackendFunctionFile>{};
  for (final _DVBackendFunctionFile file in files) {
    final String base = p.basenameWithoutExtension(file.relative);
    final int dot = base.lastIndexOf('.');
    final String method = dot == -1
        ? 'post'
        : base.substring(dot + 1).toLowerCase();
    final String path = RouteUtils.routeFromRel(file.relative, file.backendDir);
    final String key = '$method $path';
    final _DVBackendFunctionFile? first = claimed[key];
    if (first == null) {
      claimed[key] = file;
      continue;
    }
    String name(_DVBackendFunctionFile f) =>
        f.owner == null ? 'the application' : 'module ${f.owner}';
    throw StateError(
      'dartvel: ${name(first)} and ${name(file)} both answer '
      '${method.toUpperCase()} $path. A mounted module keeps its own paths, '
      'so one of them has to move: rename the function, or give the module '
      'a route base of its own.',
    );
  }
}

/// The backend directory a project declares, or the default.
String dvProjectBackendDir(String projectRoot) {
  final File pubspec = File(p.join(projectRoot, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return 'lib/backend';
  try {
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    final Object? declared = dartvel is Map ? dartvel['backendDir'] : null;
    if (declared == null || '$declared'.trim().isEmpty) return 'lib/backend';
    return '$declared'.trim();
  } catch (_) {
    return 'lib/backend';
  }
}

/// One `@DVPolicy` class, where it is, and why only the client can load it.
class _DVFoundPolicy {
  const _DVFoundPolicy({
    required this.importUri,
    this.resourceShape,
    required this.shownPath,
    required this.policy,
    required this.clientOnlyBecause,
  });

  final String importUri;

  /// Relative to the application, so a module's file names the module.
  final String shownPath;

  final DVPolicyClass policy;

  /// The import through which its file reaches Flutter, or null when the
  /// generated server can load it.
  final String? clientOnlyBecause;

  /// How the replay route builds the resource class from a record's
  /// values, or null when its constructor does more than set fields.
  final DVResourceShape? resourceShape;
}

/// A project whose `lib` this application's generated schedule, AI tools and
/// backend router are built from: its own, and every module it merges.
class _DVMergedProject {
  const _DVMergedProject(this.root, this.packageName, this.backendDir);

  final String root;
  final String packageName;
  final String backendDir;
}

/// The application's own project, then every module it merges.
///
/// Embedded and backend-only run inside the parent, so what they contribute
/// is the parent's to run. A split-backend or federated module runs its own,
/// in its own deployment: running its schedule here as well would do the
/// night's work twice.
List<_DVMergedProject> _mergedProjects(
  String root,
  String pkgName,
  String backendDir,
) {
  final List<_DVMergedProject> projects = <_DVMergedProject>[
    _DVMergedProject(root, pkgName, backendDir),
  ];
  for (final DVModuleMount mount in dvDiscoverModuleMounts(root)) {
    if (!mount.mounted) continue;
    if (mount.deployment != DVModuleDeployment.embedded &&
        mount.deployment != DVModuleDeployment.backendOnly) {
      continue;
    }
    final String projectRoot = p.join(root, mount.sourcePath);
    projects.add(
      _DVMergedProject(
        projectRoot,
        mount.packageName,
        dvProjectBackendDir(projectRoot),
      ),
    );
  }
  return projects;
}

/// Every mergeable project's lib files, each with the project it came from.
List<(_DVMergedProject, File)> _mergedLibFiles(
  String root,
  String pkgName,
  String backendDir,
) => <(_DVMergedProject, File)>[
  for (final project in _mergedProjects(root, pkgName, backendDir))
    for (final file in _libFilesOf(project.root)) (project, file),
];

/// Every mergeable project's lib files as (project-relative path, source).
///
/// The same set the policy registrations are generated from, so a check
/// against the application's policies sees exactly the policies it registers.
List<(String, String)> dvMergedLibSources(
  String root,
  String pkgName,
  String backendDir,
) => <(String, String)>[
  for (final (project, file) in _mergedLibFiles(root, pkgName, backendDir))
    (
      p.relative(file.path, from: project.root).replaceAll('\\', '/'),
      file.readAsStringSync(),
    ),
];

/// Every Dart file under a project's `lib`, minus its own generated client.
List<File> _libFilesOf(String projectRoot) {
  const LocalFileSystem fs = LocalFileSystem();
  final List<File> files = <File>[];
  for (final entity in Glob(
    'lib/**.dart',
  ).listFileSystemSync(fs, root: projectRoot, followLinks: false)) {
    if (entity is! File) continue;
    if (entity.path.replaceAll(r'\', '/').contains('/lib/dartvel_client/')) {
      continue;
    }
    files.add(File(entity.path));
  }
  return files..sort((File a, File b) => a.path.compareTo(b.path));
}

/// Whether [declaration] declares [name] as returning nothing.
///
/// void and Future<void> both make `await f()` a void, which cannot be
/// assigned. A tool that sends an email and returns nothing is an ordinary
/// tool, and a generated handler that assigned its result would be a server
/// that does not build.
bool _dvReturnsNothing(String declaration, String name) => RegExp(
  r'(?:^|[^A-Za-z0-9_])(?:void|Future<void>|FutureOr<void>)\s+'
  '${RegExp.escape(name)}'
  r'\s*\(',
).hasMatch(declaration);

/// Whether [declaration] declares [name] as returning a plain `void`.
///
/// `Future<void> f(` puts a `>` between the word and the name, so this
/// matches only the bare one -- which is the case `await` cannot be used on.
bool _dvReturnsPlainVoid(String declaration, String name) => RegExp(
  r'(?:^|[^A-Za-z0-9_])void\s+'
  '${RegExp.escape(name)}'
  r'\s*\(',
).hasMatch(declaration);

/// Refuses a schedule on a private function.
///
/// Dropping it silently is not available: the entry list is what
/// registerAll reads, and it refuses an entry with no handler, so a
/// schedule left in the list without one is a server that will not start.
/// Filtering it out of both would be a schedule that is declared and never
/// runs, which is the failure this whole path was fixed to end.
///
/// So it is a build error, naming the file. A private function has no symbol
/// another library can call, and the generated handler lives in another
/// library.
void _refusePrivateCron(List<_CronEntry> entries, String annotation) {
  for (final _CronEntry entry in entries) {
    if (!entry.name.startsWith('_')) continue;
    throw StateError(
      'dartvel: @$annotation is declared on ${entry.name} in '
      '${entry.relativePath}, which is private to that file. The generated '
      'schedule calls it from another library and cannot see it. Make it '
      'public.',
    );
  }
}

/// The generated `_dartvelInstallCache`, from `dartvel.cache`.
///
/// Every role calls it once its shared database is ready, before it serves,
/// works or ticks anything. With no block it does nothing and `DV.Cache`
/// stays in memory. With one, the block is carried as the map it was written
/// as and read again at startup by the reader that checked it here, so the
/// build and the process cannot disagree about a key. A block the reader
/// refuses (DV-CACHE-001 to 003) fails the build.
String _dvCacheInstaller(String root) {
  const String none = '''
/// `dartvel.cache` names no store, so DV.Cache keeps its entries in this
/// process's memory.
Future<void> _dartvelInstallCache(core.DVDatabaseAdapter? database) async {}
''';
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return none;
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  if (parsed is! YamlMap) return none;
  final Object? dartvel = parsed['dartvel'];
  if (dartvel is! YamlMap) return none;
  final DVCacheConfig? cache;
  try {
    cache = DVCacheConfig.read(dartvel['cache']);
  } on DVCacheConfigException catch (error) {
    throw StateError('$error');
  }
  if (cache == null) return none;
  final String entries = <String>[
    for (final MapEntry<String, Object?> entry in cache.toMap().entries)
      "'${esc(entry.key)}': '${esc('${entry.value}')}'",
  ].join(', ');
  return '''
/// `dartvel.cache` from pubspec.yaml: the store DV.Cache keeps its entries in,
/// opened before this process serves, works or ticks anything. Refuses to
/// start (DV-CACHE-004, DV-CACHE-005) rather than fall back to a cache of
/// this process's own, which would make every lock a lock on one instance.
Future<void> _dartvelInstallCache(core.DVDatabaseAdapter? database) =>
    core.DVCacheConfig.read(const <String, Object?>{$entries})!
        .install(database: database);
''';
}

/// The generated `_dartvelOpenSessionStore`, from `dartvel.sessions`.
///
/// With no block it is the store a server always had: this process's database
/// when it has one, memory otherwise. With one, the block is carried as the
/// map it was written as and read again at startup by the reader that checked
/// it here, so the build and the process cannot disagree about a key. A block
/// the reader refuses (DV-SESSION-005, 006) fails the build, and a store the
/// process cannot open (DV-SESSION-007) stops it starting rather than leaving
/// each instance with sessions of its own.
String _dvSessionStoreOpener(String root) {
  const String none = '''
/// `dartvel.sessions` names no driver: this process's database when it has
/// one, memory otherwise.
Future<core.DVSessionStore> _dartvelOpenSessionStore(core.DVDatabaseAdapter? database) async =>
    database == null ? core.DVMemorySessionStore() : core.DVDatabaseSessionStore(database);
''';
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return none;
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  if (parsed is! YamlMap) return none;
  final Object? dartvel = parsed['dartvel'];
  if (dartvel is! YamlMap) return none;
  final DVSessionsConfig? sessions;
  try {
    sessions = DVSessionsConfig.read(dartvel['sessions']);
  } on DVSessionsConfigException catch (error) {
    throw StateError('$error');
  }
  if (sessions == null) return none;
  final String entries = <String>[
    for (final MapEntry<String, Object?> entry in sessions.toMap().entries)
      "'${esc(entry.key)}': '${esc('${entry.value}')}'",
  ].join(', ');
  return '''
/// `dartvel.sessions` from pubspec.yaml: where sessions live, opened before
/// this process serves anything. Refuses to start (DV-SESSION-007) rather than
/// fall back to sessions of this process's own.
Future<core.DVSessionStore> _dartvelOpenSessionStore(core.DVDatabaseAdapter? database) =>
    core.DVSessionsConfig.read(const <String, Object?>{$entries})!
        .open(database: database);
''';
}

/// The generated `_dartvelInstallSync`, from `dartvel.sync`.
///
/// With no block it does nothing: a change reaches the watchers of the process
/// that saved it. With one, the block is carried as the map it was written as
/// and read again at startup by the reader that checked it here, so the build
/// and the process cannot disagree about a key. A block the reader refuses
/// (DV-SYNC-002, 003) fails the build, and a Redis the process cannot reach
/// (DV-SYNC-004) stops it starting rather than leaving it sharing nothing.
String _dvSyncInstaller(String root) {
  const String none = '''
/// `dartvel.sync` names no driver: changes stay in this process.
Future<void> _dartvelInstallSync() async {}
''';
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return none;
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  if (parsed is! YamlMap) return none;
  final Object? dartvel = parsed['dartvel'];
  if (dartvel is! YamlMap) return none;
  final DVSyncConfig? sync;
  try {
    sync = DVSyncConfig.read(dartvel['sync']);
  } on DVSyncConfigException catch (error) {
    throw StateError('$error');
  }
  if (sync == null) return none;
  final String entries = <String>[
    for (final MapEntry<String, Object?> entry in sync.toMap().entries)
      "'${esc(entry.key)}': '${esc('${entry.value}')}'",
  ].join(', ');
  return '''
/// `dartvel.sync` from pubspec.yaml: how model changes and presence reach the
/// other instances, connected before this process serves anything. Refuses to
/// start (DV-SYNC-004) rather than share nothing.
Future<void> _dartvelInstallSync() async {
  await framework.DVSyncConfig.read(const <String, Object?>{$entries})!
      .install();
}
''';
}

/// `dartvel.webhooks`, read with the parser the generated server reads it
/// with, so the build and the process cannot disagree about a key.
DVWebhooksConfig _dvWebhooksConfig(String root, String pkgName) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  Object? block;
  if (pubspec.existsSync()) {
    final Object? parsed = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = parsed is YamlMap ? parsed['dartvel'] : null;
    block = dartvel is YamlMap ? dartvel['webhooks'] : null;
  }
  try {
    return DVWebhooksConfig.read(block, application: pkgName);
  } on DVWebhooksConfigException catch (error) {
    throw StateError('$error');
  }
}

/// The generated `_dartvelConfigureWebhooks`, which every role calls before
/// application code runs. The configuration is carried as the map the build
/// read and read again by the same reader at startup.
String _dvWebhooksConfiguration(DVWebhooksConfig config) =>
    '''
/// `dartvel.webhooks` from pubspec.yaml: the envelope and signature webhook
/// deliveries are sent in.
void _dartvelConfigureWebhooks() {
  core.DVWebhooks.config = core.DVWebhooksConfig.read(
      conv.jsonDecode('${esc(jsonEncode(config.toMap()))}'));
}
''';

/// `dartvel.billing`, read with the reader the generated server reads it
/// with, so the build and the process cannot disagree about a key. Null when
/// the project declares no billing.
DVBillingConfig? _dvBillingConfig(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  final Object? dartvel = parsed is YamlMap ? parsed['dartvel'] : null;
  final Object? block = dartvel is YamlMap ? dartvel['billing'] : null;
  if (block == null) return null;
  try {
    return DVBillingConfig.read(block);
  } on DVBillingConfigException catch (error) {
    throw StateError('$error');
  }
}

/// The generated `_dartvelConfigureBilling`, which every role calls before
/// application code runs. The block is carried as the map the build read and
/// read again by the same reader at startup. No key is read here: DV.Billing
/// builds the provider at first use, so a server whose keys are not set yet
/// starts, and checkout says billing is not set up.
String _dvBillingConfiguration(DVBillingConfig? config) => config == null
    ? '''
/// `dartvel.billing` is not declared; DV.Billing bills only through a
/// provider installed in code.
void _dartvelConfigureBilling() {}
'''
    : '''
/// `dartvel.billing` from pubspec.yaml: the provider DV.Billing builds at
/// first use. DARTVEL_BILLING_PROVIDER and DARTVEL_BILLING_SITE_URL change it
/// without a rebuild.
void _dartvelConfigureBilling() {
  const core.DVBilling().configure(core.DVBillingConfig.read(
      conv.jsonDecode('${esc(jsonEncode(config.toMap()))}')));
}
''';

/// `dartvel.security.csp` from pubspec.yaml, or null.
///
/// Read at generation time so a route declaring the key with nothing
/// configured fails the build, rather than starting a server that sends no
/// header while the annotation says it sends one.
String? _dvContentSecurityPolicy(String root) {
  return _dvSecurityString(root, 'csp');
}

/// [policy] with the origins every mounted module in [mounts] declares under
/// `dartvel.module.csp`.
///
/// A federated module's pages are served by its own deployment under its own
/// policy, so it adds nothing here.
String dvPageCspWithModules(String policy, List<DVModuleMount> mounts) {
  String merged = policy;
  for (final DVModuleMount mount in mounts) {
    if (!mount.mounted || mount.csp.isEmpty) continue;
    if (mount.deployment == DVModuleDeployment.federated) continue;
    merged = dvAddContentSecurityPolicySources(merged, mount.csp);
  }
  return merged;
}

/// A string under `dartvel.security` in pubspec.yaml, trimmed, or null when it
/// is missing or empty.
String? _dvSecurityString(String root, String key) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  if (parsed is! YamlMap) return null;
  final Object? dartvel = parsed['dartvel'];
  if (dartvel is! YamlMap) return null;
  final Object? security = dartvel['security'];
  if (security is! YamlMap) return null;
  final Object? value = security[key];
  if (value is! String || value.trim().isEmpty) return null;
  return value.trim();
}

/// What a project with no `dartvel.tenancy` runs at startup: one tenant,
/// whatever host a request reached.
const String _dvSingleTenant =
    '\n  const core.DVTenants().configure(resolvesRequests: false);';

/// The Dart that configures tenancy at startup, from `dartvel.tenancy`.
///
/// A project that declares none is a single-tenant application: it keeps the
/// shared-database default it already ran, and its requests name no tenant
/// ([_dvSingleTenant]). Since the host is the Host header (#531), a request
/// to `shop.example.com` would otherwise run on a tenant called "shop", where
/// none of the sessions and rows written on the default tenant answer.
///
/// This is the only place a project can say any of it. Choosing an isolation
/// strategy meant calling DVTenants.configure from Dart that no generated
/// entrypoint runs, so schema-per-tenant and database-per-tenant -- the two
/// an application picks in order to keep tenants in separate schemas or
/// separate databases -- could not be selected, and every deployment ran the
/// shared-database default whether that is what it wanted or not.
/// DVMiddlewareSettings.requireTenant was in the same position: it gated a
/// refusal and nothing set it.
///
/// A value nobody implements fails the build. Dropping a misspelling leaves
/// the application on the default while the pubspec says otherwise, every
/// query still returns rows, and nothing about running it looks wrong.
String _dvTenancyConfiguration(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return _dvSingleTenant;
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  if (parsed is! YamlMap) return _dvSingleTenant;
  final Object? dartvel = parsed['dartvel'];
  if (dartvel is! YamlMap) return _dvSingleTenant;
  final Object? tenancy = dartvel['tenancy'];
  if (tenancy is! YamlMap) return _dvSingleTenant;

  const Map<String, String> isolations = <String, String>{
    'shared-database': 'sharedDatabase',
    'schema-per-tenant': 'schemaPerTenant',
    'database-per-tenant': 'databasePerTenant',
  };
  const Map<String, String> sources = <String, String>{
    'subdomain': 'subdomain',
    'header': 'header',
    'path-prefix': 'pathPrefix',
    'query-parameter': 'queryParameter',
  };

  String? named(String key, Map<String, String> allowed, String what) {
    final Object? value = tenancy[key];
    if (value == null) return null;
    final String written = '$value'.trim();
    final String? resolved = allowed[written];
    if (resolved == null) {
      throw StateError(
        'dartvel.tenancy.$key: "$written" is not a $what Dartvel has. '
        'Accepted: ${allowed.keys.join(', ')}.',
      );
    }
    return resolved;
  }

  final String? isolation = named('isolation', isolations, 'tenant isolation');
  final String? source = named('source', sources, 'tenant source');
  final Object? header = tenancy['header'];
  final Object? queryParameter = tenancy['queryParameter'];
  final Object? ignored = tenancy['ignoredHostLabels'];
  final Object? siteUrl = tenancy['siteUrl'];
  if (siteUrl != null && !'$siteUrl'.contains('{tenant}')) {
    throw StateError(
      'dartvel.tenancy.siteUrl: "$siteUrl" is the tenants\' address and '
      'needs {tenant} where the tenant goes, such as https://{tenant}.example.com.',
    );
  }

  final List<String> arguments = <String>[
    if (isolation != null) 'isolation: core.DVTenantIsolation.$isolation',
    if (source != null) 'source: core.DVTenantSource.$source',
    // Lower-cased here because header names are case-insensitive on the wire
    // and the resolver looks the name up in a lower-cased map. Declared as
    // X-Account and matched against x-account, the lookup misses and every
    // request names no tenant.
    if (header is String && header.trim().isNotEmpty)
      "headerName: '${esc(header.trim().toLowerCase())}'",
    if (queryParameter is String && queryParameter.trim().isNotEmpty)
      "queryParameterName: '${esc(queryParameter.trim())}'",
    if (ignored is YamlList && ignored.isNotEmpty)
      'ignoredHostLabels: const <String>{'
          "${ignored.map((Object? l) => "'${esc('$l'.trim().toLowerCase())}'").join(', ')}}",
    if (siteUrl != null)
      "siteUrl: '${esc('$siteUrl'.trim().replaceAll(RegExp(r'/+$'), ''))}'",
  ];

  final StringBuffer out = StringBuffer();
  if (arguments.isNotEmpty) {
    out.write('\n  const core.DVTenants().configure(${arguments.join(', ')});');
  }
  if (tenancy['require'] == true) {
    out.write('\n  core.DVMiddlewareSettings.requireTenant = true;');
  }
  return out.toString();
}

/// `dartvel.server` from pubspec.yaml.
///
/// Read at generation time and emitted into `startBackend`, because that is
/// the only serve call a Dartvel application has. The refusal for
/// `DVMiddlewares.cors` used to say "pass cors: to the serve call", which
/// was advice nobody could take: the generated entrypoint made that call and
/// read no configuration, so an application could not set a CORS policy at
/// all and could not turn compression off.
/// `dartvel.api.graphql` from the project's pubspec, or null when it
/// declares none. Throws a [FormatException] naming a key the runtime cannot
/// use.
DVGraphQLApiOptions? dvGraphQLApiOptions(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  if (parsed is! YamlMap) return null;
  return DVGraphQLApiOptions.parse(parsed['dartvel']);
}

/// The page Content-Security-Policy [root]'s server sends with its pages;
/// see [BackendGenerator.pageContentSecurityPolicyFor].
String? dvPageContentSecurityPolicyFor(String root) => BackendGenerator.pageContentSecurityPolicyFor(root);

DVServerOptions dvServerOptions(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return const DVServerOptions();
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  if (parsed is! YamlMap) return const DVServerOptions();
  final DVServerOptions options = DVServerOptions.parse(parsed['dartvel']);
  // A wasm build that did not say: isolated unless the project embeds or
  // runs something from another site that the headers would break.
  return options.crossOriginIsolationDecided
      ? options
      : options.withCrossOriginIsolation(
          dvCrossOriginIsolationBlockers(root).isEmpty);
}

/// `dartvel.seo.favicon` from pubspec.yaml, or null.
///
/// The application-wide fallback for a model page's icon. Read here rather
/// than guessed from web/favicon.png, because a file that happens to exist is
/// not a decision somebody made -- and a page that quietly wore the wrong
/// icon would look like the feature working.
String? _dvSeoFavicon(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  final Object? parsed = loadYaml(pubspec.readAsStringSync());
  if (parsed is! YamlMap) return null;
  final Object? dartvel = parsed['dartvel'];
  if (dartvel is! YamlMap) return null;
  final Object? seo = dartvel['seo'];
  if (seo is! YamlMap) return null;
  final Object? favicon = seo['favicon'];
  if (favicon == null) return null;
  final String value = '$favicon'.trim();
  return value.isEmpty ? null : value;
}

/// The `DVSessionScope` constant the generated backend installs, from
/// `dartvel.hosts` and `dartvel.auth` in [root]'s pubspec.
///
/// Throws [FormatException] naming every problem -- a session domain that is
/// a public suffix, one that is not a parent of every host, a scope that is
/// not one -- because each would otherwise be a cookie a browser drops
/// silently or one that reaches hosts the application does not serve.
/// Problems in `dartvel.hosts` itself are reported where the hosts are
/// read, and leave the session host-only here.
String _dvSessionScopeSource(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return 'core.DVSessionScope.host()';
  final Object? doc = loadYaml(pubspec.readAsStringSync());
  final Object? dartvel = doc is Map ? doc['dartvel'] : null;
  if (dartvel is! Map) return 'core.DVSessionScope.host()';
  final Object? seo = dartvel['seo'];
  final Object? siteUrl = seo is Map ? seo['siteUrl'] : null;
  final DVHostsParse hosts = DVHosts.parse(dartvel['hosts'],
      defaultSiteUrl: siteUrl is String ? siteUrl : null);
  if (hosts.problems.isNotEmpty) return 'core.DVSessionScope.host()';
  final DVSessionScopeResolution resolution =
      DVSessionScope.resolve(hosts: hosts.hosts, auth: dartvel['auth']);
  if (resolution.problems.isNotEmpty) {
    throw FormatException(resolution.problems.join('\n'));
  }
  final DVSessionScope scope = resolution.scope;
  // Host names are validated labels: nothing in one needs escaping.
  String literal(String value) => "'$value'";
  final String hostList =
      '<String>[${scope.hosts.map(literal).join(', ')}]';
  final String? domain = scope.domain;
  return domain == null
      ? 'core.DVSessionScope.host(hosts: $hostList)'
      : 'core.DVSessionScope.site(domain: ${literal(domain)}, hosts: $hostList)';
}


/// The tables a server built from [root] makes on SQLite as it starts: the
/// application's own, as its model generator wrote them down, and those of
/// every mounted module compiled in whose data lives in this database
/// (`shared` under the model's own name, `schema-isolated` under the
/// module's), from the `moduleTables` each module's generator writes.
List<Map<String, Object?>> dvServerSchemaTables(String root) {
  List<Map<String, Object?>> read(String projectRoot, String key) {
    final File file = File(p.join(projectRoot, '.dart_tool', 'dartvel_schema.g.json'));
    if (!file.existsSync()) return const <Map<String, Object?>>[];
    final Object? decoded = jsonDecode(file.readAsStringSync());
    final Object? tables = decoded is Map ? decoded[key] : null;
    if (tables is! List) return const <Map<String, Object?>>[];
    return <Map<String, Object?>>[
      for (final Object? table in tables)
        if (table is Map) table.cast<String, Object?>(),
    ];
  }

  final List<Map<String, Object?>> tables = <Map<String, Object?>>[...read(root, 'tables')];
  for (final DVModuleMount mount in dvDiscoverModuleMounts(root)) {
    if (!mount.mounted || mount.sourcePath.isEmpty) continue;
    if (mount.deployment != DVModuleDeployment.embedded && mount.deployment != DVModuleDeployment.backendOnly) continue;
    if (mount.data != 'shared' && mount.data != 'schema-isolated') continue;
    final String prefix = mount.data == 'schema-isolated' ? '${mount.id}_' : '';
    for (final Map<String, Object?> table in read(p.join(root, mount.sourcePath), 'moduleTables')) {
      final String name = '${table['table']}';
      final String createSql = '${table['createSql'] ?? ''}';
      tables.add(<String, Object?>{
        ...table,
        'table': '$prefix$name',
        // Quoted as the generator writes it now, or bare as a module built
        // by an earlier release wrote it.
        'createSql': createSql
            .replaceFirst('CREATE TABLE IF NOT EXISTS "$name" (', 'CREATE TABLE IF NOT EXISTS "$prefix$name" (')
            .replaceFirst('CREATE TABLE IF NOT EXISTS $name (', 'CREATE TABLE IF NOT EXISTS $prefix$name ('),
      });
    }
  }
  return tables;
}

/// The generated `_dartvelConfigureBackups`: `dartvel.backup` from
/// pubspec.yaml, read at build time by the reader the server reads it with,
/// so a schedule that does not parse fails the build rather than a night.
///
/// Without `dartvel.backup`, the deprecated
/// `dartvel.infra.<env>.database.backup` (`schedule`, `retain`) is read in
/// its place: production's, else the only environment's. There is one
/// backup engine and one scheduler, the application's own; the infra key
/// used to install a pg_dump timer of its own beside it.
String _dvBackupConfiguration(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  Object? block;
  Object? dartvel;
  if (pubspec.existsSync()) {
    final Object? parsed = loadYaml(pubspec.readAsStringSync());
    dartvel = parsed is YamlMap ? parsed['dartvel'] : null;
    block = dartvel is YamlMap ? dartvel['backup'] : null;
  }
  Map<String, Object?> config = block is YamlMap
      ? <String, Object?>{
          for (final MapEntry<Object?, Object?> e in block.entries)
            '${e.key}': e.value is YamlNode ? (e.value! as YamlNode).value : e.value,
        }
      : <String, Object?>{};
  if (block == null && dartvel is YamlMap) {
    final Map<String, Object?>? legacy = dvLegacyInfraBackup(dartvel['infra']);
    if (legacy != null) {
      config = legacy;
      block = legacy;
    }
  }
  try {
    DVBackupSettings.fromConfig(block == null ? null : config);
  } on FormatException catch (error) {
    throw StateError(error.message);
  }

  final Object? directory = config['directory'];
  return '''
/// `dartvel.backup` from pubspec.yaml: when backups are taken, how many are
/// kept, and where. Studio's Backups screen can change the schedule and the
/// count; this is what it starts from.
void _dartvelConfigureBackups() {
  core.DVBackupRuntime.configure(
    settings: core.DVBackupSettings.fromConfig(${block == null ? 'null' : "conv.jsonDecode('${esc(jsonEncode(config))}')"}),
    directory: ${directory == null ? 'null' : "'${esc('$directory')}'"},
  );
}
''';
}

/// `dartvel.backup` read from the deprecated
/// `dartvel.infra.<env>.database.backup`: production's, else the only
/// environment's that declares one. Null when none does.
///
/// `retain` becomes `max_age_days`, and `keep` the number of backups the
/// schedule takes in that time, so age is what removes them, as it was.
Map<String, Object?>? dvLegacyInfraBackup(Object? infra) {
  if (infra is! Map) return null;
  final Map<String, Map<Object?, Object?>> declared = <String, Map<Object?, Object?>>{};
  for (final MapEntry<Object?, Object?> env in infra.entries) {
    final Object? database = env.value is Map ? (env.value as Map)['database'] : null;
    final Object? backup = database is Map ? database['backup'] : null;
    // Only the deprecated keys say anything about the backups themselves.
    if (backup is Map && (backup['schedule'] != null || backup['retain'] != null)) {
      declared['${env.key}'] = backup;
    }
  }
  final Map<Object?, Object?>? backup =
      declared['production'] ?? (declared.length == 1 ? declared.values.single : null);
  if (backup == null) return null;
  final String schedule = '${backup['schedule'] ?? DVBackupSettings.defaultSchedule}';
  final Match? retain = RegExp(r'^(\d+)d$').firstMatch('${backup['retain'] ?? ''}'.trim());
  final int? days = retain == null ? null : int.parse(retain.group(1)!);
  int keep = DVBackupSettings.defaultKeep;
  if (days != null) {
    final DVCronSchedule cron = DVCronSchedule.parse(schedule);
    final DateTime start = DateTime.utc(2026);
    final DateTime end = start.add(Duration(days: days));
    keep = 0;
    DateTime? next = cron.nextAfter(start);
    while (next != null && !next.isAfter(end) && keep < 100000) {
      keep++;
      next = cron.nextAfter(next);
    }
    if (keep < 1) keep = 1;
  }
  return <String, Object?>{
    'schedule': schedule,
    'keep': keep,
    if (days != null) 'max_age_days': days,
  };
}

/// Whether a page_data file declares a top-level `dartvelSitemapEntries`.
/// Read from the text, as the import is decided: a declaration starts a line.
bool _dvDeclaresSitemapEntries(String source) => RegExp(
      r'^(?:[A-Za-z_][\w<>?, ]*\s+)?dartvelSitemapEntries\s*[(=]',
      multiLine: true,
    ).hasMatch(source);
