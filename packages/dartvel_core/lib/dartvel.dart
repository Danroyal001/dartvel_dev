library dartvel_core;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';

import 'src/ai/ai.dart';
import 'src/auth/api_scopes.dart';
import 'src/auth/sms_code.dart' show DVSmsCode;
import 'src/secrets/secrets.dart';
import 'src/database/adapter.dart';
import 'src/database/framework_tables.dart';
import 'src/events/events.dart' show DVEventFake, DVEvents;
import 'src/billing/invoice.dart';
import 'src/billing/subscription_lifecycle.dart';
import 'src/http/aws_sigv4.dart';
import 'src/http/outbound.dart';
import 'src/http/flat_buffer.dart';
import 'src/http/transport.dart';
// import 'dart:io'; // Removed to avoid breaking web builds
import 'src/http/wintercg.dart' as dv;
import 'src/mail/mail_attachment.dart';
import 'src/mail/smtp.dart';
import 'src/notifications/fcm.dart';
import 'src/notifications/push_exception.dart';
import 'src/notifications/web_push.dart';
import 'src/notifications/web_push_vapid.dart';
import 'src/observability/observability.dart';
import 'src/preview/preview_outbound.dart' show DVPreviewOutbound;
import 'src/preview/preview_secrets.dart' show dvPreviewEnvironment;
import 'src/preview/process_environment.dart' show dvProcessEnvironment;
import 'src/scene3d/scene3d.dart' show DV3DDegradation, DVSceneFake;
import 'src/scheduling/cron.dart';
import 'src/schema/schema_change.dart' show DVAddColumn;
import 'src/search/search_index.dart' show DVSearchIndexWriter;
import 'src/search/search_tuning.dart';
import 'src/tenancy/tenants.dart';

export 'src/run/entry.dart';
export 'src/run/command.dart' show DVCommandLine, DVCommandUsageError;
export 'src/config/file_associations.dart';
export 'src/ai/ai.dart';
export 'src/ai/ai_eval.dart';
export 'src/ai/ai_features.dart';
export 'src/ai/mcp.dart';
export 'src/ai/prompts.dart';
export 'src/alerting/alerting.dart';
export 'src/ads/ads.dart';
export 'src/analytics/agreements.dart';
export 'src/analytics/analytics.dart';
export 'src/analytics/analytics_runtime.dart';
export 'src/analytics/attribution.dart';
export 'src/analytics/consent.dart';
export 'src/analytics/local_database.dart';
export 'src/analytics/product_analytics.dart';
export 'src/analytics/standard_events.dart';
export 'src/analytics/interactions.dart';
export 'src/analytics/interactions_store.dart';
export 'src/annotations/annotations.dart';
export 'src/annotations/model_access.dart';
export 'src/auth/account_deletions.dart';
export 'src/auth/account_mail.dart';
export 'src/auth/api_keys.dart';
export 'src/auth/api_scopes.dart';
export 'src/auth/auth.dart';
export 'src/auth/auth_endpoints.dart';
export 'src/auth/auth_events.dart';
export 'src/auth/backend_policy.dart';
export 'src/auth/database_auth_provider.dart';
export 'src/auth/external_sign_in.dart';
export 'src/auth/first_run_owner.dart';
export 'src/auth/oauth_endpoints.dart';
export 'src/auth/platform_api.dart';
export 'src/auth/platform_api_management.dart';
export 'src/auth/platform_api_config.dart';
export 'src/auth/secret_hash.dart';
export 'src/admin/admin_server.dart';
export 'src/admin/published_pages.dart';
export 'src/admin/studio_access.dart';
export 'src/admin/studio_claim.dart';
export 'src/admin/model_data_api.dart';
export 'src/admin/studio_activity.dart';
export 'src/admin/data_api_access.dart';
export 'src/config/data_api.dart';
export 'src/admin/studio_api.dart' hide dvStudioMissingFields, dvStudioProblemsOf;
export 'src/admin/studio_document.dart';
export 'src/admin/studio_redirects.dart';
export 'src/admin/studio_backups.dart';
export 'src/admin/studio_model_schema.dart';
export 'src/admin/studio_site.dart';
export 'src/admin/studio_repository.dart';
export 'src/admin/studio_platforms.dart';
export 'src/admin/studio_forms.dart';
export 'src/admin/studio_modules.dart';
export 'src/admin/studio_media.dart';
export 'src/admin/studio_source_files.dart';
export 'src/admin/studio_dev_grant.dart';
export 'src/auth/session_authentication.dart';
export 'src/auth/session_scope.dart';
export 'src/billing/invoice.dart';
export 'src/billing/money.dart';
export 'src/billing/paddle.dart';
export 'src/billing/stripe.dart';
export 'src/billing/subscription_lifecycle.dart';
export 'src/billing/webhooks.dart';
export 'src/billing/one_time.dart';
export 'src/billing/paystack.dart';
export 'src/billing/flutterwave.dart';
export 'src/billing/bachs.dart';
export 'src/billing/config.dart';
export 'src/billing/dv_billing.dart';
export 'src/calls/call.dart';
export 'src/calls/call_names.dart';
export 'src/calls/fake_call_backend.dart';
export 'src/commerce/commerce.dart';
export 'src/commerce/disputes.dart';
export 'src/commerce/payouts.dart';
export 'src/commerce/promotions.dart';
export 'src/commerce/tax.dart';
export 'src/purchases/app_store.dart';
export 'src/purchases/database_ledger.dart';
export 'src/purchases/device.dart';
export 'src/purchases/endpoints.dart';
export 'src/purchases/fake_device_store.dart';
export 'src/purchases/play_billing_names.dart';
export 'src/purchases/fake_store.dart';
export 'src/purchases/storekit_names.dart';
export 'src/purchases/play_store.dart';
export 'src/purchases/purchases.dart';
// LDAP is a raw TCP protocol, so a browser cannot speak it. Exported
// unconditionally this pulls dart:io into every web build, which is what broke
// the site build -- as a cascade of unrelated type errors in another file
// rather than as anything mentioning dart:io.
export 'src/auth/ldap_unsupported.dart'
    if (dart.library.io) 'src/auth/ldap.dart';
export 'src/auth/oauth2.dart';
export 'src/auth/oauth_provider.dart';
export 'src/auth/one_time_code.dart';
export 'src/auth/sms_code.dart';
export 'src/auth/password.dart';
export 'src/auth/saml.dart';
export 'src/auth/second_factor.dart';
export 'src/auth/signed_routes.dart';
export 'src/auth/sessions.dart';
export 'src/auth/sessions_config.dart';
export 'src/auth/step_up.dart';
export 'src/auth/tokens.dart';
export 'src/auth/web3.dart';
export 'src/auth/webauthn.dart';
export 'src/cache/adapters.dart';
export 'src/cache/cache_config.dart';
export 'src/cache/distributed.dart';
// DVCacheRuntime, the store, the lock and tag inspection, is the
// framework's and is exported from framework.dart.
export 'src/cache/dv_cache.dart'
    show DVCache, DVCacheTag, DVCacheTarget, DVCacheView;
export 'src/cache/memcached.dart';
export 'src/cache/redis.dart';
export 'src/config/app_shortcuts.dart';
export 'src/config/platforms.dart';
export 'src/content/content_workflow.dart';
export 'src/crashes/crashes.dart';
export 'src/crypto/app_key.dart';
export 'src/crypto/field_cipher.dart';
export 'src/crypto/key_stores.dart';
export 'src/database/adapters.dart';
export 'src/database/connection.dart';
export 'src/database/mysql.dart';
export 'src/database/postgres.dart';
export 'src/database/records.dart' hide dvSortRecordMaps;
export 'src/data/workflow_writes.dart';
export 'src/database/transactions.dart' show DVTransactional;
export 'src/data/model_query.dart' hide DVQuerySource, dvLoadEach;
export 'src/data/model_relations.dart';
export 'src/database/sql_compiler.dart' show DVSqlDialect, DVSqlDialectAware;
export 'src/diagnostics/startup_profile.dart';
// The documentation document `dartvel docs` writes and DVDocsApp draws.
// Shared rather than declared twice, because the two packages that need it
// do not depend on each other.
export 'src/docs/docs_document.dart';
export 'src/docs/docs_mount.dart';
export 'src/docs/docs_server.dart';
export 'src/edge/bot_protection.dart';
export 'src/edge/captcha_providers.dart';
export 'src/edge/form_protection.dart' hide DVFormProof, dvFormProofHeaders, dvRunWithFormProof;
export 'src/edge/forms_config.dart';
export 'src/edge/credentials.dart';
export 'src/edge/rate_limiter.dart';
export 'src/edge/waf.dart';
export 'src/events/events.dart';
export 'src/events/model_observers.dart';
export 'src/graphql/graphql.dart';
export 'src/http/aws_sigv4.dart';
export 'src/http/client_address.dart'
    show DVClientAddress, DVCidr, DVForwardedHeader;
export 'src/http/flat_buffer.dart';
// Conditional, because the native client needs dart:ffi and web has none.
// Exporting it unconditionally broke the web build with "Dart library
// 'dart:ffi' is not available on this platform", and nothing noticed because
// nothing built web afterwards.
export 'src/http/native_client_web.dart'
    if (dart.library.ffi) 'src/http/native_client.dart';
export 'src/http/outbound.dart';
export 'src/http/peer_address.dart' show DVIpAddress, DVPeerAddress;
export 'src/http/security_headers.dart'
    show dvApplySecurityHeaders, dvDefaultSecurityHeaders, dvDefaultStrictTransportSecurity;
export 'src/http/refusal.dart';
// A backend function declared offline: true keeps a call it cannot send and
// says so with DVCallQueued; DV.Platform.network.queue reads the queue.
export 'src/data/offline_calls.dart' show DVCallQueued, DVQueuedCalls, DVRefusedCall;
export 'src/http/idempotency.dart';
export 'src/validation/validator.dart' hide dvModelRulesFor;
export 'src/session/session_data.dart';
export 'src/http/link_preview.dart';
export 'src/http/link_preview_server.dart';
export 'src/http/transport.dart';
export 'src/http/local_server_stub.dart'
    if (dart.library.io) 'src/http/local_server.dart';
export 'src/midi/midi.dart';
// Re-export common types so backends can import only dartvel_core.
// The wire types live here now. dartvel_core is on both sides of the wire, so
// owning them is what lets a frontend depend on nothing else -- it used to
// reach into dartvel_shelf for three type names and acquire a server package
// along with them.
// Three names, which is the surface this barrel has always had. `Body` and
// `URLPattern` are generic enough that exporting them here collides with
// application code -- it broke the Dartvel site, which has its own `Body`
// widget. Server code that wants the full set imports
// `package:dartvel_core/http.dart`.
export 'src/http/wintercg.dart' show Request, Response, Headers;
export 'src/http/backend_request.dart' show DVBackendRequest, DVHmacAlgorithm;
export 'src/compute/web_worker_protocol.dart' hide dvDebugResetCopiedReport;
export 'src/compute/worker_buffer_stub.dart'
    if (dart.library.ffi) 'src/compute/worker_buffer_ffi.dart';
export 'src/compute/worker_types.dart'
    hide DVWorkerCall, DVWorkerExecution, DVWorkerRunner, DVWorkerSink,
        dvCheckedProgress;
export 'src/compute/workers.dart';
// Change capture is @DVModel(capture: true) and dartvel.capture in the
// pubspec, and the log, its consumers, the destinations and their jobs are
// how the framework delivers it: they are in framework.dart. A save whose
// change could not be logged is undone and throws DVCaptureWriteError, which
// an application may catch.
export 'src/data/change_capture.dart' show DVCaptureWriteError;
export 'src/data/csv.dart';
export 'src/data/import_chunking.dart';
// An offline data model is saved, deleted and read like any other, and the
// runtime sends its queue. What an application sees of it is what a record
// says about where it stands and the refusal a full queue gives a save; the
// store, the remote, the mutations, the replay and its codecs are how the
// framework delivers, and live in framework.dart.
export 'src/data/offline_store.dart'
    show DVSyncState, DVOfflineQueueFullError, DVOfflineStrategyError;
// A model is the surface, and the record layer is how it is delivered.
// DVRecordTable is the table under a model, DVRecord a raw row, DVWriteResult
// a write's outcome and DVRecordScope the tenant filter. An application that
// names one of them is writing its model's table, key, columns and types out
// a second time, where the two are free to disagree; they stay in
// framework.dart, which the generated models import.
//
// What a model hands back is not hidden: history() returns DVHistoryEntry,
// revert() returns DVRevertResult, and both have to be nameable.
export 'src/data/record_history.dart'
    hide DVRecordTable, DVRecord, DVWriteResult, DVRecordScope, dvFieldChanges;
export 'src/devclient/dev_backend_url.dart';
export 'src/devclient/dev_client.dart';
export 'src/devclient/dev_client_certificate.dart';
export 'src/devclient/dev_client_tls.dart';
export 'src/devclient/preview_app_link.dart';
export 'src/diagnostics/diagnostics.dart';
export 'src/i18n/locale_negotiation.dart';
export 'src/i18n/plural_rules.dart';
export 'src/backup/backup_runtime.dart';
export 'src/backup/backups.dart';
export 'src/i18n/interface_text.dart';
export 'src/i18n/i18n_locales.dart';
export 'src/infra/infra.dart';
export 'src/flags/flags.dart';
export 'src/kiosk/enforcement.dart';
export 'src/kiosk/containment.dart';
export 'src/kiosk/policy.dart';
export 'src/kiosk/runtime.dart';
export 'src/kiosk/updates.dart';
export 'src/lifecycle/lifecycle.dart';
export 'src/mail/smtp.dart';
export 'src/mail/mail_attachment.dart';
export 'src/media/asset.dart';
export 'src/media/audio_focus.dart';
export 'src/media/capture.dart';
export 'src/media/capture_backend.dart';
export 'src/media/capture_fakes.dart';
export 'src/media/capture_files.dart';
export 'src/media/image.dart';
export 'src/media/image_variants.dart';
export 'src/media/camera.dart';
export 'src/media/captions.dart';
export 'src/media/media_cache.dart';
export 'src/media/media_controller.dart';
export 'src/media/now_playing.dart';
export 'src/media/media_fakes.dart';
export 'src/media/media_signal.dart';
export 'src/media/hosted_video.dart';
export 'src/media/media_source.dart';
export 'src/media/player_backend.dart';
export 'src/metering/meters.dart';
export 'src/metering/reporting.dart';
export 'src/memory/memory.dart';
export 'src/middleware/app_middleware.dart';
export 'src/middleware/body_limit.dart';
export 'src/middleware/middleware.dart';
export 'src/middleware/middleware_runtime.dart';
export 'src/middleware/page_middleware_keys.dart';
export 'src/modules/manifest.dart';
export 'src/modules/module_outcome.dart';
export 'src/modules/module_rpc.dart';
export 'src/modules/module_state.dart';
export 'src/modules/module_store.dart';
export 'src/modules/modules.dart';
export 'src/modules/record_documents.dart';
export 'src/modules/page_views.dart';
// The device side of push. Exported by nothing until now, so the API that
// registers a device, requests permission and subscribes to a topic was
// written, tested through a src/ import, and callable by no application.
export 'src/notifications/fcm.dart';
export 'src/notifications/push.dart';
export 'src/notifications/push_config.dart';
export 'src/notifications/push_exception.dart';
export 'src/notifications/push_names.dart';
export 'src/notifications/web_push.dart';
export 'src/notifications/web_push_vapid.dart';
// The framework's own implementation of the observability namespace. The
// surface a project uses is DV.log and DV.ObservabilityAndLogging, in
// src/dv.dart; DVObservability itself stays inside the framework.
export 'src/observability/observability.dart' hide DVObservability;
export 'src/platform/android_capture.dart';
export 'src/platform/android_media.dart';
export 'src/platform/biometric_failure.dart';
export 'src/platform/drag_drop_bridge.dart';
export 'src/platform/ios_platform_shim.dart';
export 'src/platform_config.dart';
export 'src/preview/preview.dart';
export 'src/privacy/opt_out.dart';
// DVOfflineStorePrivacyAdapter takes an offline store, which is the
// framework's; it is exported from framework.dart with the store.
export 'src/privacy/privacy.dart' hide DVOfflineStorePrivacyAdapter;
export 'src/process/process_configuration.dart';
export 'src/process/process_health.dart';
export 'src/process/process_stores.dart';
export 'src/process/queue_worker.dart';
export 'src/queues/background_function.dart';
export 'src/protocol/protocol.dart';
export 'src/queues/amqp_queue.dart';
export 'src/queues/amqp_socket_io.dart';
export 'src/queues/kafka_queue.dart';
export 'src/queues/kafka_socket_io.dart';
export 'src/queues/pubsub_queue.dart';
export 'src/queues/redis_queue.dart';
export 'src/queues/sqs_queue.dart';
export 'src/release/release.dart';
export 'src/routing/route_order.dart';
export 'src/scene3d/scene3d.dart';
export 'src/scheduling/cron.dart';
export 'src/scheduling/scheduler.dart';
export 'src/schema/schema.dart';
export 'src/search/postgres_search.dart';
export 'src/search/search_tuning.dart';
export 'src/search/latent_semantic_embedder.dart';
export 'src/search/semantic_search.dart' hide DVSemanticIndex, DVDeferredSearchProvider;
export 'src/secrets/env_format.dart';
export 'src/secrets/public_env_library.dart';
export 'src/secrets/secrets.dart';
export 'src/shell/shell.dart';
export 'src/storage/adapters.dart';
export 'src/storage/transactional.dart';
export 'src/storage/azure_blob.dart';
export 'src/storage/device_storage_config.dart';
export 'src/storage/file.dart';
export 'src/storage/gcs.dart';
// The filesystem this process is standing on: a server's disk, or the
// directory an application owns on a device. Conditional, because the web
// has neither, and there the adapter says so rather than not existing.
export 'src/storage/local_unsupported.dart'
    if (dart.library.io) 'src/storage/local_io.dart';
export 'src/storage/server_files_default.dart' show dvKeepServerFilesIn;
// The transports are the framework's own way of carrying a change between
// processes, not something an application writes. A model opted into syncing
// is read and written like any other; there is no object to implement and
// nothing to connect. They stay in the library for the framework and its
// tests, and out of the surface an application sees.
export 'src/sync/model_sync.dart' hide DVModelSync, DVModelSyncTransport;
export 'src/sync/presence.dart' hide DVPresenceTransport;
export 'src/tenancy/tenants.dart';
export 'src/transaction/transaction.dart';
export 'src/updates/ota.dart';
export 'src/updates/patch_signing.dart';
export 'src/updates/rollout.dart';
export 'src/updates/shorebird_patch_source.dart';
export 'src/updates/update_info.dart';
export 'src/web/deep_links.dart';
export 'src/web/error_routes.dart';
export 'src/web/find_in_page.dart';
export 'src/web/host_routing.dart';
export 'src/web/public_suffix.dart' show dvRegistrableDomain, dvIsPublicSuffix;
export 'src/web/page_data.dart' hide dvPageResolverIsStatic;
export 'src/web/document_form.dart';
export 'src/web/mounted_page_data.dart';
export 'src/web/live_sitemap.dart';
export 'src/web/site_address.dart';
export 'src/web/route_target.dart';
export 'src/web/page_text.dart';
export 'src/config/accessibility_controls.dart';
export 'src/web/off_switches.dart' show DVOffSwitches, dvOffVariable, dvOffMetaName;
export 'src/web/ssr_first.dart';
export 'src/web/ssr_first_layout.dart';
export 'src/web/capture_data.dart' hide dvCapturedPageWords;
export 'src/web/page_rows.dart';
export 'src/web/inline_script_csp.dart';
export 'src/web/csp_sources.dart';
export 'src/web/document_slots.dart';
export 'src/web/minify.dart';
export 'src/web/route_page.dart';
export 'src/web/guarded_page.dart';
export 'src/web/module_marks.dart' show dvModuleMarkAttribute, dvWithoutModules, dvWithoutSwitchedOffModules, dvWithOffModulesMarked;
export 'src/web/site_pages.dart';
export 'src/web/sitemap_read.dart';
export 'src/web/structured_data.dart';
export 'src/web/seo_card.dart';
export 'src/web/seo_head.dart';
export 'src/webhooks/webhooks.dart';
export 'src/webhooks/standard_webhooks.dart';
export 'src/webhooks/cloudevents.dart';
export 'src/widgets/home_widget.dart';
export 'src/windowing/single_instance.dart';

typedef RequestType = dv.Request;
typedef ResponseType = dv.Response;

enum DVCronTarget { backend, client }

class DVCronEntry {
  final String name;
  final String cron;
  final DVCronTarget target;
  final String importUri;
  final String filePath;

  /// What the schedule itself said about catch-up, or null if it said
  /// nothing.
  ///
  /// Nullable rather than defaulted so a schedule that wrote false can be
  /// told from one that wrote nothing: the first has decided, and must win
  /// over the blanket setting a starter is called with; the second is
  /// leaving that decision to the application.
  final bool? catchUp;

  const DVCronEntry({
    required this.name,
    required this.cron,
    required this.target,
    required this.importUri,
    required this.filePath,
    this.catchUp,
  });
}

class DVAIToolEntry {
  final String name;
  final String description;
  final String importUri;
  final String filePath;

  const DVAIToolEntry({
    required this.name,
    required this.description,
    required this.importUri,
    required this.filePath,
  });
}

// Simple HeaderValue parser to avoid dart:io dependency
class _HeaderValue {
  final String value;
  final Map<String, String> parameters;

  _HeaderValue(this.value, this.parameters);

  static _HeaderValue parse(String headerValue) {
    final parts = headerValue.split(';');
    final value = parts.first.trim();
    final parameters = <String, String>{};
    for (var i = 1; i < parts.length; i++) {
      final part = parts[i].trim();
      final index = part.indexOf('=');
      if (index != -1) {
        final key = part.substring(0, index).trim();
        var val = part.substring(index + 1).trim();
        if (val.startsWith('"') && val.endsWith('"')) {
          val = val.substring(1, val.length - 1);
        }
        parameters[key] = val;
      }
    }
    return _HeaderValue(value, parameters);
  }
}

extension RequestFormData on dv.Request {
  Future<Map<String, Object?>> formData() async {
    final contentType = headers.get('content-type');
    if (contentType == null) return {};

    final mediaType = MediaType.parse(contentType);
    if (mediaType.mimeType == 'application/x-www-form-urlencoded') {
      final text = await body.text();
      return Uri.splitQueryString(text);
    }

    if (mediaType.mimeType == 'multipart/form-data') {
      final boundary = mediaType.parameters['boundary'];
      if (boundary == null) return {};

      final transformer = MimeMultipartTransformer(boundary);
      final parts = body.stream.transform(transformer);

      final data = <String, Object?>{};

      await for (final part in parts) {
        final contentDisposition = part.headers['content-disposition'];
        if (contentDisposition != null) {
          final header = _HeaderValue.parse(contentDisposition);
          final name = header.parameters['name'];
          final filename = header.parameters['filename'];

          if (name != null) {
            if (filename != null) {
              // It's a file
              final bytes =
                  await part.fold<List<int>>([], (p, e) => p..addAll(e));
              data[name] = MultipartFile(
                filename: filename,
                contentType: part.headers['content-type'],
                bytes: bytes,
              );
            } else if (part.headers['content-type'] == dvFlatContentType) {
              // A field packed as a binary flat buffer, which is what the
              // transport spec asks for: over text multipart every value
              // arrives as a String and the type is gone by the time a
              // parameter is decoded.
              //
              // A damaged buffer is refused rather than falling back to text.
              // Handing a parameter the raw bytes of a corrupt envelope is
              // exactly the plausible-looking wrong value this is meant to
              // prevent.
              final bytes =
                  await part.fold<List<int>>(<int>[], (p, e) => p..addAll(e));
              data[name] = dvFlatDecode(Uint8List.fromList(bytes));
            } else {
              // It's a field
              final value = await utf8.decodeStream(part);
              data[name] = value;
            }
          }
        }
      }
      return data;
    }

    return {};
  }
}

class MultipartFile {
  final String filename;
  final String? contentType;
  final List<int> bytes;

  MultipartFile({
    required this.filename,
    this.contentType,
    required this.bytes,
  });

  @override
  String toString() =>
      'MultipartFile(filename: $filename, bytes: ${bytes.length})';
}

class Res {
  static dv.Response json(Object data,
          {int status = 200, Map<String, String>? headers}) =>
      dv.Response(status,
          headers: dv.Headers(
              {'content-type': 'application/json; charset=utf-8', ...?headers}),
          body: Stream<List<int>>.value(utf8.encode(jsonEncode(data))));

  static dv.Response text(String data,
          {int status = 200, Map<String, String>? headers}) =>
      dv.Response.text(data,
          status: status, headers: dv.Headers(headers ?? const {}));

  static dv.Response bytes(List<int> data,
          {int status = 200, Map<String, String>? headers}) =>
      dv.Response(status,
          headers: dv.Headers(headers ?? const {}),
          body: Stream<List<int>>.value(data));

  static dv.Response notFound([String message = 'Not found']) =>
      text(message, status: 404);

  static dv.Response sse(Stream<String> events,
      {int status = 200, Map<String, String>? headers}) {
    final stream = events
        .map((e) => 'data: ${e.replaceAll('\n', '\ndata: ')}\n\n')
        .map(utf8.encode);
    return dv.Response(status,
        headers: dv.Headers({
          'content-type': 'text/event-stream; charset=utf-8',
          'cache-control': 'no-cache',
          'connection': 'keep-alive',
          ...?headers,
        }),
        body: stream);
  }
}

// Middleware hints for dartvel_shelf (string-identifiable)
class _CorsMw {
  @override
  String toString() => 'cors';
}

Object cors() => _CorsMw();

enum DVJobState {
  queued,
  running,
  completed,
  failed,
  deadLettered,
}

/// Type-erased queue storage marker. User job payloads remain strongly typed
/// at dispatch and handler registration boundaries.
abstract class DVJobPayload {
  const DVJobPayload();

  Type get payloadType;

  /// Wraps a decoded payload so a durable adapter can rebuild the envelope a
  /// handler expects. Handlers are routed by [payloadType], so [TPayload] must
  /// be the type the handler was registered for.
  static DVJobPayload of<TPayload>(TPayload value) =>
      _DVStoredJobPayload<TPayload>(value);
}

class _DVStoredJobPayload<TPayload> extends DVJobPayload {
  final TPayload value;

  const _DVStoredJobPayload(this.value);

  @override
  Type get payloadType => TPayload;
}

typedef DVJobHandler<TPayload> = FutureOr<void> Function(TPayload payload);
typedef DVPolicyCheck<TUser, TResource> = FutureOr<bool> Function(
  TUser user,
  TResource resource,
);

class DVSearchResultPage<TModel> {
  final List<TModel> items;
  final int total;
  final int page;
  final int perPage;

  const DVSearchResultPage({
    required this.items,
    required this.total,
    required this.page,
    required this.perPage,
    this.highlights = const <String>[],
    this.facetCounts = const <String, Map<String, int>>{},
  });

  /// One highlighted document per item, in the same order.
  ///
  /// Empty when the provider does not highlight; never a different length from
  /// [items], because a list that drifts attributes one record's snippet to
  /// another and still renders.
  final List<String> highlights;

  /// How many results each facet value would leave, keyed by facet then value.
  ///
  /// Describes the current query rather than the whole corpus: a count that
  /// ignores the query offers narrowing that returns nothing.
  final Map<String, Map<String, int>> facetCounts;
}

abstract class DVSearchProvider<TModel, TFacets> {
  Future<DVSearchResultPage<TModel>> query(
    String query, {
    TFacets? facets,
    int page = 1,
    int perPage = 20,
  });
}

typedef DVSearchDocument<TModel> = String Function(TModel model);
typedef DVSearchFacetMatcher<TModel, TFacets> = bool Function(
  TModel model,
  TFacets? facets,
);

/// A concrete local search provider for development, tests, and small apps.
///
/// Applications should replace this provider with a database or hosted search
/// adapter when their dataset does not fit in memory.
class DVInMemorySearchProvider<TModel, TFacets>
    implements DVSearchProvider<TModel, TFacets> {
  final List<TModel> records;
  final DVSearchDocument<TModel> document;
  final DVSearchFacetMatcher<TModel, TFacets>? facetMatcher;

  /// Facet name to the value a record carries for it, used for counts.
  final Map<String, String Function(TModel)> facetValues;

  /// Synonyms, typo tolerance and highlight markers.
  final DVSearchTuning tuning;

  DVInMemorySearchProvider({
    required List<TModel> records,
    required this.document,
    this.facetMatcher,
    // Not a const default: TModel is a type variable, which a const literal
    // cannot mention.
    Map<String, String Function(TModel)>? facetValues,
    this.tuning = const DVSearchTuning(),
  })  : records = List<TModel>.unmodifiable(records),
        facetValues =
            facetValues ?? <String, String Function(TModel)>{};

  @override
  Future<DVSearchResultPage<TModel>> query(
    String query, {
    TFacets? facets,
    int page = 1,
    int perPage = 20,
  }) async {
    if (page < 1) throw ArgumentError.value(page, 'page', 'must be positive');
    if (perPage < 1) {
      throw ArgumentError.value(perPage, 'perPage', 'must be positive');
    }

    final String needle = query.trim();
    final List<String> terms = needle.isEmpty
        ? const <String>[]
        : tuning.expand(needle);

    _read();
    final List<String> texts = _texts!;
    // The words within a typo of each term, found once in the vocabulary of
    // every record rather than once per record.
    final Map<String, Set<String>> typos = _typos(terms);

    bool documentMatches(int i) {
      if (terms.isEmpty) return true;
      final String text = texts[i];
      for (final String term in terms) {
        if (text.contains(term)) return true;
        // A typo has to be compared word by word: the whole document is never
        // within an edit or two of a single term.
        final Set<String> near = typos[term]!;
        if (near.isNotEmpty && _distinct![i].any(near.contains)) return true;
      }
      return false;
    }

    // Facet counts describe what the text query found, before the facet
    // filter narrows it -- otherwise every count but the selected one is zero
    // and the UI can only ever narrow further.
    final List<int> matchedAt = _ranked(typos, 
      <int>[
        for (int i = 0; i < records.length; i++)
          if (documentMatches(i)) i,
      ],
      terms,
    );
    final List<TModel> textMatches = <TModel>[
      for (final int i in matchedAt) records[i],
    ];
    final Map<TModel, int> position = Map<TModel, int>.identity();
    for (final int i in matchedAt) {
      position[records[i]] = i;
    }

    final matches = textMatches
        .where((TModel record) => facetMatcher?.call(record, facets) ?? true)
        .toList(growable: false);

    final start = (page - 1) * perPage;
    final end =
        start + perPage > matches.length ? matches.length : start + perPage;
    final pageItems =
        start >= matches.length ? <TModel>[] : matches.sublist(start, end);

    final Map<String, Map<String, int>> counts =
        <String, Map<String, int>>{};
    for (final MapEntry<String, String Function(TModel)> facet
        in facetValues.entries) {
      final Map<String, int> byValue = <String, int>{};
      for (final TModel record in textMatches) {
        final String value = facet.value(record);
        byValue[value] = (byValue[value] ?? 0) + 1;
      }
      counts[facet.key] = byValue;
    }

    return DVSearchResultPage<TModel>(
      items: List<TModel>.unmodifiable(pageItems),
      total: matches.length,
      page: page,
      perPage: perPage,
      highlights: List<String>.unmodifiable(
        pageItems.map(
          (TModel record) => dvHighlight(
            _documents![position[record]!],
            terms,
            pre: tuning.highlightPre,
            post: tuning.highlightPost,
          ),
        ),
      ),
      facetCounts: Map<String, Map<String, int>>.unmodifiable(counts),
    );
  }

  /// [matched] best first, by BM25 over the query's terms.
  ///
  /// What matches is unchanged; only the order is decided here. A keyword
  /// search is half of a hybrid one, and reciprocal rank fusion reads only
  /// positions, so matches in the order they were stored gave the fusion a
  /// ranking that meant nothing. Rare terms weigh more than common ones, a
  /// term said again counts for less each time, and a long record does not
  /// win by being long. Records that score the same keep the stored order.
  List<int> _ranked(
      Map<String, Set<String>> typos, List<int> matched, List<String> terms) {
    if (terms.isEmpty || matched.length < 2) return matched;
    final List<List<String>> words = <List<String>>[
      for (final int i in matched) _words![i],
    ];
    final double averageLength =
        words.fold<int>(0, (int sum, List<String> w) => sum + w.length) /
            words.length;

    // How strongly each record says each term: a word that is or contains
    // it counts one, a word within a typo of it half.
    final List<Map<String, double>> said = <Map<String, double>>[
      for (final int i in matched)
        <String, double>{
          for (final String term in terms)
            term: _counts![i].entries.fold<double>(
              0,
              (double sum, MapEntry<String, int> word) =>
                  sum +
                  word.value *
                      (word.key.contains(term)
                          ? 1
                          : typos[term]!.contains(word.key)
                              ? 0.5
                              : 0),
            ),
        },
    ];
    final int n = matched.length;
    final Map<String, double> idf = <String, double>{};
    for (final String term in terms) {
      final int df =
          said.where((Map<String, double> s) => s[term]! > 0).length;
      idf[term] = math.log(1 + (n - df + 0.5) / (df + 0.5));
    }
    final List<double> scores = <double>[
      for (int i = 0; i < n; i++)
        terms.fold<double>(0, (double sum, String term) {
          final double tf = said[i][term]!;
          if (tf == 0) return sum;
          final double norm = averageLength == 0
              ? 1
              : 0.25 + 0.75 * words[i].length / averageLength;
          return sum + idf[term]! * tf * 2.2 / (tf + 1.2 * norm);
        }),
    ];
    final List<int> order = List<int>.generate(n, (int i) => i)
      ..sort((int a, int b) {
        final int byScore = scores[b].compareTo(scores[a]);
        return byScore != 0 ? byScore : a.compareTo(b);
      });
    return <int>[for (final int i in order) matched[i]];
  }

  // Each record's document, read once: the records are fixed when the
  // provider is made, and reading and splitting every one on every query was
  // most of what a query cost.
  List<String>? _documents;
  List<String>? _texts;
  List<List<String>>? _words;
  List<Set<String>>? _distinct;
  List<Map<String, int>>? _counts;

  Set<String>? _vocabulary;

  Map<String, Set<String>> _typos(List<String> terms) => <String, Set<String>>{
        for (final String term in terms)
          term: tuning.typoTolerance
              ? <String>{
                  for (final String word in _vocabulary!)
                    if (!word.contains(term) && dvTypoMatches(term, word)) word,
                }
              : const <String>{},
      };

  void _read() {
    if (_texts != null) return;
    final RegExp separator = RegExp(r'[^A-Za-z0-9]+');
    _documents = <String>[for (final TModel record in records) document(record)];
    _texts = <String>[for (final String d in _documents!) d.toLowerCase()];
    _words = <List<String>>[
      for (final String t in _texts!)
        t.split(separator).where((String w) => w.isNotEmpty).toList(growable: false),
    ];
    _distinct = <Set<String>>[for (final List<String> w in _words!) w.toSet()];
    _vocabulary = <String>{for (final Set<String> d in _distinct!) ...d};
    _counts = <Map<String, int>>[
      for (final List<String> w in _words!)
        () {
          final Map<String, int> c = <String, int>{};
          for (final String word in w) {
            c[word] = (c[word] ?? 0) + 1;
          }
          return c;
        }(),
    ];
  }
}

/// Full-text search backed by SQLite's FTS5 extension.
///
/// FTS5 does the matching and relevance ranking; the models stay in Dart. That
/// buys real tokenisation and BM25 ordering instead of the substring scan
/// [DVInMemorySearchProvider] performs, so "lovelace" no longer matches
/// "unlovelaced" and better matches sort first.
///
/// Facets are applied in Dart after the index returns candidates, which is the
/// post-filtering the spec allows when a provider cannot enforce them itself.
/// Ranked ids are read in full before paging, so this suits datasets that fit
/// in memory rather than very large corpora.
class DVSqliteSearchProvider<TModel, TFacets>
    implements DVSearchProvider<TModel, TFacets> {
  final DVDatabaseAdapter database;
  final String tableName;
  final DVSearchDocument<TModel> document;
  final DVSearchFacetMatcher<TModel, TFacets>? facetMatcher;

  /// Treats the final term as a prefix, so "ada lov" matches "Ada Lovelace".
  final bool prefixMatchLastTerm;

  List<TModel> _records;
  bool _indexed = false;

  DVSqliteSearchProvider({
    required this.database,
    required List<TModel> records,
    required this.document,
    this.facetMatcher,
    this.tableName = 'dartvel_search',
    this.prefixMatchLastTerm = true,
  }) : _records = List<TModel>.unmodifiable(records) {
    if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(tableName)) {
      throw ArgumentError.value(
        tableName,
        'tableName',
        'Search table names must be plain SQL identifiers.',
      );
    }
  }

  List<TModel> get records => _records;

  /// Rebuilds the index. Call it after the underlying records change; passing
  /// [records] replaces the indexed set.
  Future<void> reindex([List<TModel>? records]) async {
    if (records != null) {
      _records = List<TModel>.unmodifiable(records);
    }
    await database.execute('DROP TABLE IF EXISTS $tableName');
    await database.execute(
      'CREATE VIRTUAL TABLE $tableName USING fts5(doc)',
    );
    for (var i = 0; i < _records.length; i++) {
      await database.execute(
        'INSERT INTO $tableName (rowid, doc) VALUES (?, ?)',
        <Object?>[i + 1, document(_records[i])],
      );
    }
    _indexed = true;
  }

  @override
  Future<DVSearchResultPage<TModel>> query(
    String query, {
    TFacets? facets,
    int page = 1,
    int perPage = 20,
  }) async {
    if (page < 1) throw ArgumentError.value(page, 'page', 'must be positive');
    if (perPage < 1) {
      throw ArgumentError.value(perPage, 'perPage', 'must be positive');
    }
    if (!_indexed) await reindex();

    final expression = _toMatchExpression(query);
    final List<TModel> matches;
    if (expression == null) {
      // No usable terms behaves like the in-memory provider's empty query.
      matches = _records.where((record) => _matchesFacets(record, facets))
          .toList(growable: false);
    } else {
      final rows = await database.query(
        'SELECT rowid FROM $tableName WHERE $tableName MATCH ? '
        'ORDER BY bm25($tableName)',
        <Object?>[expression],
      );
      matches = <TModel>[
        for (final row in rows)
          if (row['rowid'] case final int rowid)
            if (rowid >= 1 && rowid <= _records.length)
              if (_matchesFacets(_records[rowid - 1], facets))
                _records[rowid - 1],
      ];
    }

    final start = (page - 1) * perPage;
    final end =
        start + perPage > matches.length ? matches.length : start + perPage;
    final pageItems =
        start >= matches.length ? <TModel>[] : matches.sublist(start, end);

    return DVSearchResultPage<TModel>(
      items: List<TModel>.unmodifiable(pageItems),
      total: matches.length,
      page: page,
      perPage: perPage,
    );
  }

  bool _matchesFacets(TModel record, TFacets? facets) =>
      facetMatcher?.call(record, facets) ?? true;

  /// Builds a safe FTS5 MATCH expression from raw user input.
  ///
  /// Every term is quoted, so FTS5 operators typed by a user ("AND", "*", ":",
  /// quotes) are matched literally instead of being executed as query syntax
  /// or raising a syntax error. Returns null when nothing searchable remains.
  String? _toMatchExpression(String query) {
    final terms = query
        .split(RegExp(r'[^\p{L}\p{N}_]+', unicode: true))
        .where((term) => term.isNotEmpty)
        .toList(growable: false);
    if (terms.isEmpty) return null;

    final quoted = <String>[
      for (var i = 0; i < terms.length; i++)
        if (prefixMatchLastTerm && i == terms.length - 1)
          '"${terms[i].replaceAll('"', '""')}"*'
        else
          '"${terms[i].replaceAll('"', '""')}"',
    ];
    return quoted.join(' ');
  }
}

/// Builds provider filter expressions from typed facets. Meilisearch and
/// Algolia both express facets as filter strings, so this is where an
/// application maps its own facet type onto that syntax.
typedef DVSearchFacetFilter<TFacets> = List<String> Function(TFacets? facets);

/// Thrown when a hosted search service rejects a query or answers with a shape
/// Dartvel cannot read. A failed search never degrades to an empty page.
class DVSearchProviderException implements Exception {
  final String provider;
  final int? statusCode;
  final String message;
  final String? responseBody;

  const DVSearchProviderException(
    this.provider,
    this.message, {
    this.statusCode,
    this.responseBody,
  });

  @override
  String toString() {
    final status = statusCode == null ? '' : ' (HTTP $statusCode)';
    final body = responseBody == null || responseBody!.isEmpty
        ? ''
        : '\nResponse: $responseBody';
    return 'DVSearchProviderException[$provider]$status: $message$body';
  }
}

/// Shared behaviour for hosted search services reached over HTTP.
///
/// The service owns the index, so results arrive as JSON documents; [fromJson]
/// turns each hit back into the application's model.
abstract class DVHttpSearchProvider<TModel, TFacets>
    implements DVSearchProvider<TModel, TFacets>, DVSearchIndexWriter {
  /// Reads facet counts out of an engine-shaped `{facet: {value: count}}`.
  ///
  /// The result page declares these, and until now no hosted provider filled
  /// them: a caller asking for facet counts got an empty map from every hosted
  /// engine and a populated one from the local provider, which is worse than
  /// either answer on its own.
  static Map<String, Map<String, int>> readFacetCounts(Object? source) {
    if (source is! Map) return const <String, Map<String, int>>{};
    final counts = <String, Map<String, int>>{};
    source.forEach((Object? facet, Object? values) {
      if (values is! Map) return;
      counts['$facet'] = <String, int>{
        for (final MapEntry<Object?, Object?> e in values.entries)
          if (e.value is int) '${e.key}': e.value! as int,
      };
    });
    return Map<String, Map<String, int>>.unmodifiable(counts);
  }

  final Uri baseUrl;
  final String apiKey;
  final String indexName;
  final TModel Function(Map<String, Object?> hit) fromJson;
  final DVSearchFacetFilter<TFacets>? facetFilter;
  final DVHttpSend transport;

  /// The document field a tenant-scoped model's documents carry their tenant
  /// in. When set, every query is filtered to the current tenant in the
  /// engine itself, so a search never has to be trusted to be post-filtered.
  /// Leave it null for a model with no tenant.
  @override
  final String? tenantField;

  const DVHttpSearchProvider({
    required this.baseUrl,
    required this.apiKey,
    required this.indexName,
    required this.fromJson,
    this.facetFilter,
    this.tenantField,
    this.transport = dvSendHttpRequest,
  });

  String get providerName;

  DVHttpRequest buildRequest(
    String query,
    List<String> filters,
    int page,
    int perPage,
  );

  DVSearchResultPage<TModel> readResponse(
    Map<String, Object?> payload,
    int page,
    int perPage,
  );

  @override
  Future<DVSearchResultPage<TModel>> query(
    String query, {
    TFacets? facets,
    int page = 1,
    int perPage = 20,
  }) async {
    if (page < 1) throw ArgumentError.value(page, 'page', 'must be positive');
    if (perPage < 1) {
      throw ArgumentError.value(perPage, 'perPage', 'must be positive');
    }

    final filters = facetFilter?.call(facets) ?? const <String>[];
    final String? scopedField = tenantField;
    final response = await transport(
      scopedField == null
          ? buildRequest(query, filters, page, perPage)
          : buildTenantRequest(
              query,
              filters,
              page,
              perPage,
              scopedField,
              const DVTenants().currentTenant,
            ),
    );
    if (!response.isSuccess) {
      throw DVSearchProviderException(
        providerName,
        'The search service rejected the query.',
        statusCode: response.statusCode,
        responseBody: response.body,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException catch (error) {
      throw DVSearchProviderException(
        providerName,
        'Response was not valid JSON: ${error.message}',
        responseBody: response.body,
      );
    }
    if (decoded is! Map<String, Object?>) {
      throw DVSearchProviderException(
        providerName,
        'Expected a JSON object at the top level of the response.',
        responseBody: response.body,
      );
    }
    return readResponse(decoded, page, perPage);
  }

  /// The request for a query that is limited to [tenant]'s documents on
  /// [field]. The engine applies the limit, in its own filter syntax.
  DVHttpRequest buildTenantRequest(
    String query,
    List<String> filters,
    int page,
    int perPage,
    String field,
    String tenant,
  ) =>
      buildRequest(
        query,
        <String>[...filters, tenantFilter(field, tenant)],
        page,
        perPage,
      );

  /// One filter expression: [field] is exactly [tenant].
  String tenantFilter(String field, String tenant) =>
      throw DVSearchProviderException(
        providerName,
        'This provider cannot filter on a tenant field.',
      );

  /// The request that puts [document] in the index under [id].
  DVHttpRequest buildWriteRequest(
    String id,
    Map<String, Object?> document, {
    required String idField,
  }) =>
      throw DVSearchProviderException(
        providerName,
        'This provider cannot write documents.',
      );

  /// The request that removes the document [id].
  DVHttpRequest buildDeleteRequest(String id) =>
      throw DVSearchProviderException(
        providerName,
        'This provider cannot remove documents.',
      );

  @override
  Future<void> prepare() async {}

  @override
  Future<void> write(
    String id,
    Map<String, Object?> document, {
    required String idField,
  }) =>
      _sendChecked(buildWriteRequest(id, document, idField: idField));

  @override
  Future<void> delete(String id) =>
      _sendChecked(buildDeleteRequest(id), missingIsFine: true);

  /// Sends a write, and fails loudly on any answer that is not a success: an
  /// index that quietly stopped accepting documents is a search box that
  /// slowly stops finding things.
  Future<DVHttpResponse> _sendChecked(
    DVHttpRequest request, {
    bool missingIsFine = false,
  }) async {
    final DVHttpResponse response = await transport(request);
    if (response.isSuccess || (missingIsFine && response.statusCode == 404)) {
      return response;
    }
    throw DVSearchProviderException(
      providerName,
      'The search service rejected a ${request.method} to '
      '${request.url.path}.',
      statusCode: response.statusCode,
      responseBody: response.body,
    );
  }

  /// [value] as a double-quoted filter string: a backslash or a quote in a
  /// tenant name must not end the string and add a clause of its own.
  static String quote(String value) =>
      value.replaceAll('\\', '\\\\').replaceAll('"', '\\"');

  /// A path segment for a document id.
  static String segment(String id) => Uri.encodeComponent(id);

  List<TModel> readHits(Map<String, Object?> payload, String key) {
    final hits = payload[key];
    if (hits is! List<Object?>) {
      throw DVSearchProviderException(
        providerName,
        '"$key" was not a JSON array.',
        responseBody: jsonEncode(payload),
      );
    }
    return List<TModel>.unmodifiable(<TModel>[
      for (final hit in hits)
        if (hit is Map<String, Object?>) fromJson(hit),
    ]);
  }
}

/// Meilisearch search endpoint. Paging is 1-based, matching Dartvel.
class MeilisearchProvider<TModel, TFacets>
    extends DVHttpSearchProvider<TModel, TFacets> {
  const MeilisearchProvider({
    required super.baseUrl,
    required super.apiKey,
    required super.indexName,
    required super.fromJson,
    super.facetFilter,
    super.tenantField,
    super.transport,
    this.facetFields = const <String>[],
    this.tuning = const DVSearchTuning(),
  });

  /// Fields to return counts for. Meilisearch returns counts only for fields
  /// the query names *and* the index lists as filterable.
  final List<String> facetFields;

  /// Supplies the highlight markers; the engine does the matching.
  final DVSearchTuning tuning;

  @override
  String get providerName => 'meilisearch';

  Map<String, String> get _headers => <String, String>{
        'content-type': 'application/json',
        if (apiKey.isNotEmpty) 'authorization': 'Bearer $apiKey',
      };

  Uri get _settingsUrl =>
      baseUrl.replace(path: '/indexes/$indexName/settings/filterable-attributes');

  @override
  String tenantFilter(String field, String tenant) =>
      '$field = "${DVHttpSearchProvider.quote(tenant)}"';

  /// Makes the tenant field filterable, keeping every attribute the index
  /// already lists: the setting replaces the list, so writing only ours would
  /// switch off the filters the application's facets use.
  @override
  Future<void> prepare() async {
    final String? field = tenantField;
    if (field == null) return;
    final DVHttpResponse current = await transport(
      DVHttpRequest(url: _settingsUrl, method: 'GET', headers: _headers),
    );
    final List<Object?> existing;
    if (current.statusCode == 404) {
      existing = const <Object?>[];
    } else if (current.isSuccess) {
      existing = (jsonDecode(current.body) as List<Object?>?) ?? const <Object?>[];
    } else {
      throw DVSearchProviderException(
        providerName,
        'Could not read the filterable attributes.',
        statusCode: current.statusCode,
        responseBody: current.body,
      );
    }
    if (existing.contains(field)) return;
    await _sendChecked(DVHttpRequest(
      url: _settingsUrl,
      method: 'PUT',
      headers: _headers,
      body: utf8.encode(jsonEncode(<Object?>[...existing, field])),
    ));
  }

  @override
  DVHttpRequest buildWriteRequest(
    String id,
    Map<String, Object?> document, {
    required String idField,
  }) =>
      DVHttpRequest(
        // Named, because with two fields that end in "id" (the key and a
        // tenant's) Meilisearch refuses to infer which is the key.
        url: baseUrl.replace(
          path: '/indexes/$indexName/documents',
          queryParameters: <String, String>{'primaryKey': idField},
        ),
        headers: _headers,
        body: utf8.encode(jsonEncode(<Object?>[document])),
      );

  @override
  DVHttpRequest buildDeleteRequest(String id) => DVHttpRequest(
        url: baseUrl.replace(
          path: '/indexes/$indexName/documents/${DVHttpSearchProvider.segment(id)}',
        ),
        method: 'DELETE',
        headers: _headers,
      );

  @override
  DVHttpRequest buildRequest(
    String query,
    List<String> filters,
    int page,
    int perPage,
  ) =>
      DVHttpRequest(
        url: baseUrl.replace(path: '/indexes/$indexName/search'),
        headers: <String, String>{
          'content-type': 'application/json',
          // Omitted when empty. A Meilisearch with no master key configured
          // rejects `Bearer ` with "The provided API key is invalid", so an
          // empty key is worse than no header: it fails every request rather
          // than none.
          if (apiKey.isNotEmpty) 'authorization': 'Bearer $apiKey',
        },
        body: utf8.encode(jsonEncode(<String, Object?>{
          'q': query,
          'page': page,
          'hitsPerPage': perPage,
          if (filters.isNotEmpty) 'filter': filters,
          // Asked for explicitly. Meilisearch returns neither unless the query
          // requests them, so a provider that only reads the response finds
          // nothing there and reports no highlights and no counts.
          'attributesToHighlight': const <String>['*'],
          'highlightPreTag': tuning.highlightPre,
          'highlightPostTag': tuning.highlightPost,
          if (facetFields.isNotEmpty) 'facets': facetFields,
        })),
      );

  @override
  DVSearchResultPage<TModel> readResponse(
    Map<String, Object?> payload,
    int page,
    int perPage,
  ) {
    final hits = payload['hits'];
    final highlights = <String>[];
    if (hits is List) {
      for (final Object? hit in hits) {
        final Object? formatted =
            hit is Map ? hit['_formatted'] : null;
        highlights.add(
          formatted is Map
              ? formatted.values.whereType<String>().join(' ')
              : '',
        );
      }
    }

    return DVSearchResultPage<TModel>(
      items: readHits(payload, 'hits'),
      // estimatedTotalHits is the default; totalHits appears only when the
      // query asks to be exhaustive, so both are read.
      total: payload['totalHits'] is int
          ? payload['totalHits']! as int
          : payload['estimatedTotalHits'] is int
              ? payload['estimatedTotalHits']! as int
              : readHits(payload, 'hits').length,
      page: page,
      perPage: perPage,
      highlights: List<String>.unmodifiable(highlights),
      facetCounts: DVHttpSearchProvider.readFacetCounts(
        payload['facetDistribution'],
      ),
    );
  }
}

/// Algolia query endpoint.
///
/// Algolia pages are zero-based while Dartvel's contract is one-based, so the
/// page number is translated in both directions.
class AlgoliaSearchProvider<TModel, TFacets>
    extends DVHttpSearchProvider<TModel, TFacets> {
  final String applicationId;

  /// Attributes to return counts for.
  final List<String> facetFields;

  /// Supplies the highlight markers; the engine does the matching.
  final DVSearchTuning tuning;

  AlgoliaSearchProvider({
    required this.applicationId,
    required super.apiKey,
    required super.indexName,
    required super.fromJson,
    this.facetFields = const <String>[],
    this.tuning = const DVSearchTuning(),
    Uri? baseUrl,
    Uri? writeBaseUrl,
    super.facetFilter,
    super.tenantField,
    super.transport,
  })  : writeBaseUrl = writeBaseUrl ?? Uri.https('$applicationId.algolia.net'),
        super(baseUrl: baseUrl ?? Uri.https('$applicationId-dsn.algolia.net'));

  /// Where writes go. Algolia answers reads from the `-dsn` host and writes
  /// from the plain one; a write key sent to the read host is refused.
  final Uri writeBaseUrl;

  @override
  String get providerName => 'algolia';

  Map<String, String> get _headers => <String, String>{
        'content-type': 'application/json',
        'x-algolia-api-key': apiKey,
        'x-algolia-application-id': applicationId,
      };

  @override
  String tenantFilter(String field, String tenant) =>
      '$field:"${DVHttpSearchProvider.quote(tenant)}"';

  /// Lists the tenant field for filtering, keeping the facets the index
  /// already has: `attributesForFaceting` is replaced as a whole.
  @override
  Future<void> prepare() async {
    final String? field = tenantField;
    if (field == null) return;
    final Uri url = writeBaseUrl.replace(path: '/1/indexes/$indexName/settings');
    final DVHttpResponse current = await transport(
      DVHttpRequest(url: url, method: 'GET', headers: _headers),
    );
    List<Object?> existing = const <Object?>[];
    if (current.isSuccess) {
      final Object? decoded = jsonDecode(current.body);
      if (decoded is Map && decoded['attributesForFaceting'] is List) {
        existing = decoded['attributesForFaceting']! as List<Object?>;
      }
    } else if (current.statusCode != 404) {
      throw DVSearchProviderException(
        providerName,
        'Could not read the index settings.',
        statusCode: current.statusCode,
        responseBody: current.body,
      );
    }
    final bool listed = existing.any(
      (Object? entry) =>
          entry == field ||
          entry == 'filterOnly($field)' ||
          entry == 'searchable($field)',
    );
    if (listed) return;
    await _sendChecked(DVHttpRequest(
      url: url,
      method: 'PUT',
      headers: _headers,
      body: utf8.encode(jsonEncode(<String, Object?>{
        'attributesForFaceting': <Object?>[...existing, 'filterOnly($field)'],
      })),
    ));
  }

  @override
  DVHttpRequest buildWriteRequest(
    String id,
    Map<String, Object?> document, {
    required String idField,
  }) =>
      DVHttpRequest(
        url: writeBaseUrl.replace(
          path: '/1/indexes/$indexName/${DVHttpSearchProvider.segment(id)}',
        ),
        method: 'PUT',
        headers: _headers,
        body: utf8.encode(jsonEncode(document)),
      );

  @override
  DVHttpRequest buildDeleteRequest(String id) => DVHttpRequest(
        url: writeBaseUrl.replace(
          path: '/1/indexes/$indexName/${DVHttpSearchProvider.segment(id)}',
        ),
        method: 'DELETE',
        headers: _headers,
      );

  @override
  DVHttpRequest buildRequest(
    String query,
    List<String> filters,
    int page,
    int perPage,
  ) =>
      DVHttpRequest(
        url: baseUrl.replace(path: '/1/indexes/$indexName/query'),
        headers: <String, String>{
          'content-type': 'application/json',
          'x-algolia-api-key': apiKey,
          'x-algolia-application-id': applicationId,
        },
        body: utf8.encode(jsonEncode(<String, Object?>{
          'query': query,
          // Dartvel pages are 1-based; Algolia counts from zero.
          'page': page - 1,
          'hitsPerPage': perPage,
          if (filters.isNotEmpty) 'filters': filters.join(' AND '),
          'highlightPreTag': tuning.highlightPre,
          'highlightPostTag': tuning.highlightPost,
          if (facetFields.isNotEmpty) 'facets': facetFields,
          // Only sent when off: on is Algolia's default, and sending the
          // default back is noise in every request.
          if (!tuning.typoTolerance) 'typoTolerance': false,
        })),
      );

  @override
  DVSearchResultPage<TModel> readResponse(
    Map<String, Object?> payload,
    int page,
    int perPage,
  ) =>
      DVSearchResultPage<TModel>(
        items: readHits(payload, 'hits'),
        total: payload['nbHits'] is int
            ? payload['nbHits']! as int
            : readHits(payload, 'hits').length,
        // Translate back, so callers always see the page they asked for.
        page: payload['page'] is int ? (payload['page']! as int) + 1 : page,
        perPage: perPage,
        highlights: List<String>.unmodifiable(<String>[
          for (final Object? hit
              in (payload['hits'] is List ? payload['hits']! as List : const []))
            if (hit is Map && hit['_highlightResult'] is Map)
              (hit['_highlightResult']! as Map)
                  .values
                  .whereType<Map>()
                  .map((Map v) => v['value'])
                  .whereType<String>()
                  .join(' ')
            else
              '',
        ]),
        facetCounts: DVHttpSearchProvider.readFacetCounts(payload['facets']),
      );
}

/// OpenSearch and Elasticsearch, which share this query API.
///
/// Three things differ from the other hosted providers, and each is translated
/// here so callers see one contract: paging is offset-based (`from`/`size`)
/// rather than page numbers, hits are nested under `hits.hits[]._source`, and
/// the total is an object on 7.x but a bare integer on 6.x.
class OpenSearchProvider<TModel, TFacets>
    extends DVHttpSearchProvider<TModel, TFacets> {
  /// Fields to match against. `['*']` searches every indexed field.
  final List<String> searchFields;

  /// Keyword fields to aggregate on for counts.
  final List<String> facetFields;

  /// Supplies the highlight markers; the engine does the matching.
  final DVSearchTuning tuning;

  final String? username;
  final String? password;

  const OpenSearchProvider({
    required super.baseUrl,
    required super.indexName,
    required super.fromJson,
    super.apiKey = '',
    this.searchFields = const <String>['*'],
    this.facetFields = const <String>[],
    this.tuning = const DVSearchTuning(),
    this.username,
    this.password,
    super.facetFilter,
    super.tenantField,
    super.transport,
  });

  @override
  String get providerName => 'opensearch';

  /// An exact `term` on the tenant field, never a `query_string`: a phrase
  /// over analysed text finds `acme` inside `acme-2`, which is another
  /// tenant's document.
  @override
  DVHttpRequest buildTenantRequest(
    String query,
    List<String> filters,
    int page,
    int perPage,
    String field,
    String tenant,
  ) =>
      _request(query, filters, page, perPage, tenantField: field, tenant: tenant);

  @override
  String tenantFilter(String field, String tenant) =>
      throw StateError('OpenSearch filters a tenant with a term, not a string.');

  Map<String, String> get _writeHeaders => <String, String>{
        'content-type': 'application/json',
        ..._authHeaders,
      };

  /// Maps the tenant field as a keyword, so a term on it is an exact match.
  /// An index whose field was already mapped as analysed text refuses, and
  /// that refusal is the answer: Dartvel does not guess a second mapping.
  @override
  Future<void> prepare() async {
    final String? field = tenantField;
    if (field == null) return;
    final String mapping = jsonEncode(<String, Object?>{
      'properties': <String, Object?>{
        field: <String, Object?>{'type': 'keyword'},
      },
    });
    final DVHttpResponse updated = await transport(DVHttpRequest(
      url: baseUrl.replace(path: '/$indexName/_mapping'),
      method: 'PUT',
      headers: _writeHeaders,
      body: utf8.encode(mapping),
    ));
    if (updated.isSuccess) return;
    if (updated.statusCode != 404) {
      throw DVSearchProviderException(
        providerName,
        'Could not map the tenant field "$field" as a keyword.',
        statusCode: updated.statusCode,
        responseBody: updated.body,
      );
    }
    await _sendChecked(DVHttpRequest(
      url: baseUrl.replace(path: '/$indexName'),
      method: 'PUT',
      headers: _writeHeaders,
      body: utf8.encode('{"mappings":$mapping}'),
    ));
  }

  @override
  DVHttpRequest buildWriteRequest(
    String id,
    Map<String, Object?> document, {
    required String idField,
  }) =>
      DVHttpRequest(
        url: baseUrl.replace(
          path: '/$indexName/_doc/${DVHttpSearchProvider.segment(id)}',
        ),
        method: 'PUT',
        headers: _writeHeaders,
        body: utf8.encode(jsonEncode(document)),
      );

  @override
  DVHttpRequest buildDeleteRequest(String id) => DVHttpRequest(
        url: baseUrl.replace(
          path: '/$indexName/_doc/${DVHttpSearchProvider.segment(id)}',
        ),
        method: 'DELETE',
        headers: _writeHeaders,
      );

  Map<String, String> get _authHeaders {
    if (username != null && password != null) {
      final token = base64Encode(utf8.encode('$username:$password'));
      return <String, String>{'authorization': 'Basic $token'};
    }
    if (apiKey.isNotEmpty) {
      return <String, String>{'authorization': 'ApiKey $apiKey'};
    }
    return const <String, String>{};
  }

  @override
  DVHttpRequest buildRequest(
    String query,
    List<String> filters,
    int page,
    int perPage,
  ) =>
      _request(query, filters, page, perPage);

  DVHttpRequest _request(
    String query,
    List<String> filters,
    int page,
    int perPage, {
    String? tenantField,
    String? tenant,
  }) =>
      DVHttpRequest(
        url: baseUrl.replace(path: '/$indexName/_search'),
        headers: <String, String>{
          'content-type': 'application/json',
          ..._authHeaders,
        },
        body: utf8.encode(jsonEncode(<String, Object?>{
          // Dartvel pages are 1-based; Elasticsearch takes an offset.
          'from': (page - 1) * perPage,
          'size': perPage,
          'query': <String, Object?>{
            'bool': <String, Object?>{
              'must': <Object?>[
                if (query.trim().isEmpty)
                  <String, Object?>{'match_all': <String, Object?>{}}
                else
                  <String, Object?>{
                    'multi_match': <String, Object?>{
                      'query': query,
                      'fields': searchFields,
                    },
                  },
              ],
              if (filters.isNotEmpty || tenantField != null)
                'filter': <Object?>[
                  for (final filter in filters)
                    <String, Object?>{'query_string': <String, Object?>{
                      'query': filter,
                    }},
                  if (tenantField != null)
                    <String, Object?>{
                      'term': <String, Object?>{tenantField: tenant},
                    },
                ],
            },
          },
          'highlight': <String, Object?>{
            'pre_tags': <String>[tuning.highlightPre],
            'post_tags': <String>[tuning.highlightPost],
            'fields': <String, Object?>{'*': <String, Object?>{}},
          },
          if (facetFields.isNotEmpty)
            'aggs': <String, Object?>{
              // A terms aggregation must name a keyword field. Pointed at an
              // analysed text field it counts word fragments, and returns
              // plausible numbers for values nobody stored.
              for (final field in facetFields)
                field: <String, Object?>{
                  'terms': <String, Object?>{'field': field},
                },
            },
        })),
      );

  @override
  DVSearchResultPage<TModel> readResponse(
    Map<String, Object?> payload,
    int page,
    int perPage,
  ) {
    final envelope = payload['hits'];
    if (envelope is! Map<String, Object?>) {
      throw DVSearchProviderException(
        providerName,
        '"hits" was not a JSON object.',
        responseBody: jsonEncode(payload),
      );
    }
    final rows = envelope['hits'];
    if (rows is! List<Object?>) {
      throw DVSearchProviderException(
        providerName,
        '"hits.hits" was not a JSON array.',
        responseBody: jsonEncode(payload),
      );
    }

    return DVSearchResultPage<TModel>(
      items: List<TModel>.unmodifiable(<TModel>[
        for (final row in rows)
          if (row is Map<String, Object?>)
            if (row['_source'] case final Map<String, Object?> source)
              fromJson(source),
      ]),
      total: _readTotal(envelope, rows.length),
      page: page,
      perPage: perPage,
      highlights: List<String>.unmodifiable(<String>[
        for (final Object? row in rows)
          if (row is Map && row['highlight'] is Map)
            (row['highlight']! as Map)
                .values
                .whereType<List<Object?>>()
                .expand((List<Object?> l) => l.whereType<String>())
                .join(' ')
          else
            '',
      ]),
      facetCounts: <String, Map<String, int>>{
        // Elasticsearch reports a terms aggregation as a bucket list rather
        // than as the value/count map every other engine uses.
        for (final MapEntry<String, Object?> agg
            in (payload['aggregations'] is Map<String, Object?>
                    ? payload['aggregations']! as Map<String, Object?>
                    : const <String, Object?>{})
                .entries)
          if (agg.value is Map && (agg.value! as Map)['buckets'] is List)
            agg.key: <String, int>{
              for (final Object? bucket
                  in (agg.value! as Map)['buckets']! as List<Object?>)
                if (bucket is Map &&
                    bucket['key'] != null &&
                    bucket['doc_count'] is int)
                  '${bucket['key']}': bucket['doc_count']! as int,
            },
      },
    );
  }

  /// 7.x reports `{"value": n, "relation": "eq"}`; 6.x reports a bare integer.
  static int _readTotal(Map<String, Object?> envelope, int fallback) {
    final total = envelope['total'];
    if (total is int) return total;
    if (total is Map<String, Object?> && total['value'] is int) {
      return total['value']! as int;
    }
    return fallback;
  }
}

/// Fails loudly when a searchable model has no configured provider.
class DVUnconfiguredSearchProvider<TModel, TFacets>
    implements DVSearchProvider<TModel, TFacets> {
  const DVUnconfiguredSearchProvider();

  @override
  Future<DVSearchResultPage<TModel>> query(
    String query, {
    TFacets? facets,
    int page = 1,
    int perPage = 20,
  }) {
    throw StateError(
      'No search provider is configured. Call Model.Search.useProvider(...) '
      'before querying a searchable model.',
    );
  }
}

class BillingPlan {
  final String id;
  final String displayName;

  /// What the plan costs, in [currency]'s minor units.
  ///
  /// Zero means the plan declares no unit price: free, or billed by the
  /// meter. Anything else is checked against what the provider will actually
  /// charge before a customer is sent to a checkout, so this is the number
  /// the application is held to rather than a caption.
  final int priceMinorUnits;
  final String currency;

  /// Free days before the first charge, zero for none.
  ///
  /// A plan that advertises a fortnight free and a provider that charges on
  /// day one disagree in a way only the customer finds out about. Stripe
  /// takes this with the checkout session; Paddle keeps trials on the price,
  /// so the provider checks the two agree rather than sending it.
  final int trialDays;

  const BillingPlan({
    required this.id,
    required this.displayName,
    required this.priceMinorUnits,
    required this.currency,
    this.trialDays = 0,
  }) : assert(trialDays >= 0, 'a trial is a number of free days, or none');

  @override
  bool operator ==(Object other) =>
      other is BillingPlan &&
      other.id == id &&
      other.displayName == displayName &&
      other.priceMinorUnits == priceMinorUnits &&
      other.currency == currency &&
      other.trialDays == trialDays;

  @override
  int get hashCode => Object.hash(id, displayName, priceMinorUnits, currency, trialDays);

  static const pro = BillingPlan(
    id: 'pro',
    displayName: 'Pro',
    priceMinorUnits: 0,
    currency: 'USD',
  );
}

class Entitlement {
  final String id;

  // No operator == on purpose: applications declare entitlements in const
  // sets (`const <Entitlement>{pro}`), and a const set only takes elements
  // with primitive equality. Code that matches entitlements read at run time
  // (pubspec, webhooks) compares their ids.
  const Entitlement(this.id);

  @override
  String toString() => 'Entitlement($id)';

  static const analytics = Entitlement('analytics');
}

/// A domain object that says which billing customer it is.
///
/// Implement it on the user, account or tenant that pays, returning the id
/// the provider knows -- a Stripe `cus_...`, a Paddle `ctm_...`, or whatever
/// the application stores against the row. Two objects loaded from the same
/// record then answer as the same customer, which is what a grant needs and
/// what object identity does not give.
abstract class DVBillingCustomer {
  String get billingCustomerId;
}

/// The key entitlements and usage are stored under for [customer].
///
/// Providers took `customer.toString()`. For a String that is an identity;
/// for an ordinary Dart object it is the constant "Instance of 'User'", so
/// passing the logged-in user -- the obvious thing to do, and what a
/// parameter typed Object invites -- filed every user in the application
/// under one key. One person subscribes, everybody has the plan, and
/// nothing anywhere reports a problem.
///
/// So an identity is required. A [DVBillingCustomer] states one, a String or
/// a number is one, and a class with a meaningful toString has one. An
/// object with the default toString has none, and gets an error rather than
/// a shared key: keying on the type name is the same bug as the hash code
/// this replaced, with better spelling.
String dvBillingCustomerKey(Object customer) {
  final String key = customer is DVBillingCustomer
      ? customer.billingCustomerId
      : customer.toString();

  if (key.isEmpty) {
    throw ArgumentError.value(
      customer,
      'customer',
      'a billing customer needs an identifier, and this one is empty. An '
          'empty key is one key, shared by everybody who has none',
    );
  }
  if (RegExp(r"^Instance of '.*'$").hasMatch(key)) {
    throw ArgumentError.value(
      customer,
      'customer',
      'a ${customer.runtimeType} has no billing identity: its toString is '
          'the same text for every instance, so entitlements and usage would '
          'be shared by every ${customer.runtimeType} in the application. '
          'Implement DVBillingCustomer on it, or pass the provider customer '
          'id',
    );
  }
  return key;
}

/// Something an application counts and a provider bills for.
///
/// The meter is the application's name for the thing -- `api_calls`,
/// `seats`, `minutes_transcribed`. What the provider calls it is provider
/// configuration, the same way a plan's price identifier is, so a meter can
/// be referred to from application code without the code knowing which
/// billing account it ends up in.
class DVUsageMeter {
  const DVUsageMeter(this.id);

  final String id;

  @override
  bool operator ==(Object other) => other is DVUsageMeter && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'DVUsageMeter($id)';
}

class DVBillingCheckoutSession {
  final String id;
  final BillingPlan plan;
  final Object customer;
  final Uri? checkoutUrl;
  final DateTime createdAt;

  const DVBillingCheckoutSession({
    required this.id,
    required this.plan,
    required this.customer,
    required this.createdAt,
    this.checkoutUrl,
  });
}

abstract class DVBillingProvider {
  Future<DVBillingCheckoutSession> checkout({
    required BillingPlan plan,
    required Object customer,
  });

  Future<bool> hasEntitlement(Object customer, Entitlement entitlement);

  /// Records [quantity] against [meter] for [customer].
  ///
  /// [idempotencyKey] identifies this record and is required. Usage is
  /// reported from jobs and queues, which redeliver, and a provider counts
  /// one record per identifier: without one, the ordinary retry doubles
  /// somebody's bill. There is no default worth having, because a generated
  /// key differs on the redelivery and is the value that breaks it.
  ///
  /// [at] is when the usage happened, defaulting to now. It matters when a
  /// record is written late: usage that crosses a billing period lands in
  /// whichever period its timestamp says.
  Future<void> recordUsage({
    required Object customer,
    required DVUsageMeter meter,
    required int quantity,
    required String idempotencyKey,
    DateTime? at,
  });

  /// [customer]'s invoices, newest first, at most [limit] of them.
  ///
  /// Only theirs. The provider filters server-side, so a row for anybody
  /// else means the filter did not apply -- a renamed parameter, a copied
  /// request, a provider that ignores a key it does not know -- and the
  /// implementations drop those rather than render one customer another
  /// customer's billing history on a page that looks entirely normal.
  Future<List<DVInvoice>> invoices(Object customer, {int limit = 20});
}

class DVLocalBillingProvider implements DVBillingProvider, DVSubscriptionLifecycle {
  /// Entitlement ids held, by customer.
  final Map<String, Set<String>> _grants = <String, Set<String>>{};
  var _nextSession = 0;

  /// Who holds what, for an entitlements view.
  ///
  /// `hasEntitlement` answers one pair at a time, so a customer who lost
  /// access and one who never had it are indistinguishable without this.
  Map<String, Set<String>> get grants => Map<String, Set<String>>.unmodifiable(
        <String, Set<String>>{
          for (final entry in _grants.entries)
            entry.key: Set<String>.unmodifiable(entry.value),
        },
      );

  void grant(Object customer, Entitlement entitlement) {
    (_grants[_customerKey(customer)] ??= <String>{}).add(entitlement.id);
  }

  void revoke(Object customer, Entitlement entitlement) {
    final held = _grants[_customerKey(customer)];
    if (held == null) return;
    held.remove(entitlement.id);
    if (held.isEmpty) _grants.remove(_customerKey(customer));
  }

  @override
  Future<DVBillingCheckoutSession> checkout({
    required BillingPlan plan,
    required Object customer,
  }) async {
    _nextSession += 1;
    return DVBillingCheckoutSession(
      id: 'local_checkout_$_nextSession',
      plan: plan,
      customer: customer,
      createdAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<bool> hasEntitlement(Object customer, Entitlement entitlement) async {
    return _grants[_customerKey(customer)]?.contains(entitlement.id) ?? false;
  }

  @override
  Future<void> recordUsage({
    required Object customer,
    required DVUsageMeter meter,
    required int quantity,
    required String idempotencyKey,
    DateTime? at,
  }) async {
    if (quantity <= 0) {
      throw ArgumentError.value(
        quantity,
        'quantity',
        'usage is something that happened, so it is a positive number. A '
            'negative record reduces a bill while reading like a measurement',
      );
    }
    // The local provider dedupes for the same reason a real one does: this
    // is what a test runs against, and a double count that only shows up in
    // production is the one nobody catches.
    if (!_usageSeen.add(idempotencyKey)) return;
    final Map<String, int> meters =
        _usage.putIfAbsent(_customerKey(customer), () => <String, int>{});
    meters[meter.id] = (meters[meter.id] ?? 0) + quantity;
  }

  /// None: nothing here charges anybody, so there is nothing to invoice.
  ///
  /// Empty rather than an error, because a local billing setup is a working
  /// configuration and a billing history page against it should render an
  /// empty history rather than fail.
  @override
  Future<List<DVInvoice>> invoices(Object customer, {int limit = 20}) async =>
      const <DVInvoice>[];

  @override
  Future<void> changeSubscriptionPlan({
    required Object customer,
    required BillingPlan plan,
    bool prorate = true,
  }) async {
    throw UnsupportedError('Local billing does not support plan changes.');
  }

  @override
  Future<void> cancelSubscription({
    required Object customer,
    bool atPeriodEnd = false,
  }) async {
    throw UnsupportedError('Local billing does not support cancellation.');
  }

  @override
  Future<void> resumeSubscription({required Object customer}) async {
    throw UnsupportedError('Local billing does not support resumption.');
  }

  @override
  Future<void> pauseSubscription({required Object customer}) async {
    throw UnsupportedError('Local billing does not support pausing.');
  }

  @override
  Future<DVSubscriptionStatus> subscriptionStatus({required Object customer}) async {
    throw UnsupportedError('Local billing does not expose subscription status.');
  }

  @override
  Future<String> customerPortalUrl({required Object customer}) async {
    throw UnsupportedError('Local billing does not provide a customer portal.');
  }

  /// What [customer] has run up against [meter], zero if nothing.
  int usage(Object customer, DVUsageMeter meter) =>
      _usage[_customerKey(customer)]?[meter.id] ?? 0;

  /// Every meter's running total, by customer.
  Map<String, Map<String, int>> get usageLedger =>
      Map<String, Map<String, int>>.unmodifiable(<String, Map<String, int>>{
        for (final MapEntry<String, Map<String, int>> e in _usage.entries)
          e.key: Map<String, int>.unmodifiable(e.value),
      });

  final Map<String, Map<String, int>> _usage = <String, Map<String, int>>{};
  final Set<String> _usageSeen = <String>{};

  /// Identity, not hash. Keying grants by `customer.hashCode` meant two
  /// customers whose hashes collided shared entitlements — one paying for a
  /// plan could unlock it for a stranger — and made the stored keys
  /// unreadable to anything inspecting them.
  String _customerKey(Object customer) => dvBillingCustomerKey(customer);
}

class DVImportRowError {
  final int row;
  final String message;

  const DVImportRowError({
    required this.row,
    required this.message,
  });
}

class DVImportResult<TModel> {
  final List<TModel> items;
  final List<DVImportRowError> errors;

  const DVImportResult({
    required this.items,
    this.errors = const <DVImportRowError>[],
  });

  bool get hasErrors => errors.isNotEmpty;
}

class DVImportChunk {
  final String model;
  final String format;
  final int startRow;
  final List<String> rows;

  /// The header line, for a format that has one.
  ///
  /// Carried on every chunk rather than only the first. Without it a worker
  /// handed chunk 2 of a CSV has no column order and cannot build a record --
  /// which is why resumable CSV import could not work at all.
  final String? header;

  const DVImportChunk({
    required this.model,
    required this.format,
    required this.startRow,
    required this.rows,
    this.header,
  });
}

class DVExportResult {
  final String fileName;
  final String contentType;
  final List<int> bytes;
  final Map<String, String> metadata;

  const DVExportResult({
    required this.fileName,
    required this.contentType,
    required this.bytes,
    this.metadata = const <String, String>{},
  });

  /// The file a backend function answered with, read back from its response.
  ///
  /// A `@DVBackendFunction` returning a [DVExportResult] answers with the
  /// file itself: [bytes] as the body, [contentType] as `content-type` and
  /// [fileName] in `content-disposition`. This is the generated client's half.
  /// [metadata] does not travel -- it can name a tenant, and a header is not
  /// the place for that -- so the result here has none.
  ///
  /// [fallbackFileName] names the file when the response does not (the
  /// generated client passes the route's last segment). An answer that is not
  /// a success throws [DVExportDownloadException]: an error page handed over
  /// as `tracker.csv` is a file that looks like it worked.
  factory DVExportResult.fromHttpResponse(
    DVHttpResponse response, {
    required String fallbackFileName,
  }) {
    if (!response.isSuccess) {
      throw DVExportDownloadException(response.statusCode, response.body);
    }
    return DVExportResult(
      fileName:
          dvContentDispositionFileName(response.headers['content-disposition']) ??
              fallbackFileName,
      contentType:
          response.headers['content-type'] ?? 'application/octet-stream',
      bytes: response.bodyBytes,
    );
  }
}

/// A download of a [DVExportResult] that the server refused or failed.
class DVExportDownloadException implements Exception {
  /// The HTTP status the server answered with.
  final int statusCode;

  /// What the server said instead of the file.
  final String body;

  const DVExportDownloadException(this.statusCode, this.body);

  @override
  String toString() =>
      'DVExportDownloadException: the server answered $statusCode instead '
      'of the file: $body';
}

/// A `content-disposition` header that downloads a file named [fileName].
///
/// RFC 6266: a quoted ASCII `filename` for clients that read only that, and
/// `filename*` in UTF-8 (RFC 8187) carrying the real name. Control characters
/// become `_` in both, so a name can never end the header and start another;
/// a quote or backslash is escaped inside the quoted form. An empty name is
/// `download`.
String dvContentDisposition(String fileName) {
  final String safe = String.fromCharCodes(fileName.runes.map(
      (int rune) => rune < 0x20 || rune == 0x7f ? 0x5f : rune));
  final String name = safe.isEmpty ? 'download' : safe;
  final StringBuffer ascii = StringBuffer();
  for (final int rune in name.runes) {
    if (rune > 0x7e) {
      ascii.write('_');
    } else if (rune == 0x22 || rune == 0x5c) {
      ascii
        ..write(r'\')
        ..writeCharCode(rune);
    } else {
      ascii.writeCharCode(rune);
    }
  }
  const String attrChars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'
      '0123456789!#\$&+-.^_`|~';
  final StringBuffer encoded = StringBuffer();
  for (final int byte in utf8.encode(name)) {
    if (byte < 0x80 && attrChars.contains(String.fromCharCode(byte))) {
      encoded.writeCharCode(byte);
    } else {
      encoded.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return 'attachment; filename="$ascii"; filename*=UTF-8\'\'$encoded';
}

/// The file name a `content-disposition` [header] gives, or null.
///
/// Prefers `filename*` (RFC 8187, UTF-8 or ISO-8859-1) over `filename`, and
/// keeps only the last path segment: a name is a name, and a sender's
/// `../../etc/passwd` or `..\boot.ini` must not become a path on the device
/// that saves it.
String? dvContentDispositionFileName(String? header) {
  if (header == null) return null;
  // Parameters split on `;` outside quotes, so a quoted name holding `;` or
  // a lookalike `filename*=` stays one value.
  final Map<String, String> parameters = <String, String>{};
  final StringBuffer part = StringBuffer();
  bool quoted = false;
  void finish() {
    final String text = part.toString();
    part.clear();
    final int equals = text.indexOf('=');
    if (equals < 0) return;
    final String key = text.substring(0, equals).trim().toLowerCase();
    String value = text.substring(equals + 1).trim();
    if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
      value = value
          .substring(1, value.length - 1)
          .replaceAllMapped(RegExp(r'\\(.)'), (Match m) => m.group(1)!);
    }
    parameters.putIfAbsent(key, () => value);
  }

  for (int index = 0; index < header.length; index++) {
    final String char = header[index];
    if (quoted && char == r'\' && index + 1 < header.length) {
      part
        ..write(char)
        ..write(header[++index]);
    } else if (char == '"') {
      quoted = !quoted;
      part.write(char);
    } else if (char == ';' && !quoted) {
      finish();
    } else {
      part.write(char);
    }
  }
  finish();

  String? name;
  final String? extended = parameters['filename*'];
  if (extended != null) {
    final RegExpMatch? match =
        RegExp(r"^([A-Za-z0-9!#$%&+\-^_`{}~]+)'[^']*'(.*)$").firstMatch(extended);
    if (match != null) {
      final List<int> bytes = <int>[];
      final String raw = match.group(2)!;
      for (int index = 0; index < raw.length; index++) {
        if (raw[index] == '%' && index + 2 < raw.length) {
          final int? byte = int.tryParse(raw.substring(index + 1, index + 3),
              radix: 16);
          if (byte != null) {
            bytes.add(byte);
            index += 2;
            continue;
          }
        }
        bytes.addAll(utf8.encode(raw[index]));
      }
      name = match.group(1)!.toLowerCase() == 'utf-8'
          ? utf8.decode(bytes, allowMalformed: true)
          : latin1.decode(bytes, allowInvalid: true);
    }
  }
  name ??= parameters['filename'];
  if (name == null) return null;
  final String base = name.split(RegExp(r'[/\\]')).last.trim();
  if (base.isEmpty || base == '.' || base == '..') return null;
  return base;
}

class DVExportOptions<TModel> {
  final String? tenantId;
  final bool Function(TModel item)? policyFilter;
  final int chunkSize;
  final Map<String, String> metadata;

  /// Whether `@DVModel.sensitiveField()` columns are written to the export.
  ///
  /// Off by default: an export is a file that leaves the system, and the
  /// spec excludes sensitive fields from generated tables unless something
  /// asks for them. Turning it on is the explicit authorization step.
  final bool includeSensitiveFields;

  const DVExportOptions({
    this.tenantId,
    this.policyFilter,
    this.chunkSize = 1000,
    this.metadata = const <String, String>{},
    this.includeSensitiveFields = false,
  });

  Iterable<TModel> apply(Iterable<TModel> items) {
    final declared = tenantId;
    final current = const DVTenants().currentTenant;
    if (declared != null && declared != current) {
      // [tenantId] used to reach the metadata and nothing else, so an export
      // declaring a tenant wrote whichever rows it was handed and stamped
      // the declared tenant on the file. Beside it, policyFilter did narrow
      // -- which is what made the pair read as two filters rather than one
      // filter and one label.
      //
      // Refused rather than narrowed here, because it cannot be narrowed:
      // the rows were read before this was called and the tenant column is
      // not a field on the generated model, so there is nothing on an item
      // to compare. Read the rows as the tenant instead --
      // DV.Tenants.withTenant(...) around the query and the export both --
      // which is the only order in which the file's contents can match its
      // label.
      throw StateError(
        'This export declares tenant "$declared" and is running as '
        '"$current". The rows it was given were read as "$current", so '
        'writing them under the other name would be a file that states a '
        'tenant it does not hold. Read and export inside '
        'DV.Tenants.withTenant("$declared", ...).',
      );
    }
    final filter = policyFilter;
    return filter == null ? items : items.where(filter);
  }

  Map<String, String> exportMetadata() => <String, String>{
        if (tenantId != null) 'tenantId': tenantId!,
        ...metadata,
      };
}

class DVReportResult {
  final String name;
  final DateTime generatedAt;
  final Map<String, Object?> metrics;

  const DVReportResult({
    required this.name,
    required this.generatedAt,
    required this.metrics,
  });
}

class DVScheduledReport {
  final String name;
  final String model;
  final String report;
  final String cron;
  final String queue;
  final DateTime scheduledAt;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final Map<String, String> metadata;

  const DVScheduledReport({
    required this.name,
    required this.model,
    required this.report,
    required this.cron,
    required this.queue,
    required this.scheduledAt,
    this.periodStart,
    this.periodEnd,
    this.metadata = const <String, String>{},
  });

  /// The parsed schedule.
  ///
  /// The cron used to be stored and never read, so
  /// `scheduleMonthly(cron: '0 8 1 * *')` and
  /// `scheduleMonthly(cron: 'every month')` were indistinguishable: both
  /// produced a payload, both dispatched, and nothing evaluated either.
  ///
  /// Throws naming the report as well as the string, because the string alone
  /// could belong to any of a dozen schedules and the name is what a person
  /// needs to find the declaration.
  DVCronSchedule get schedule {
    try {
      return DVCronSchedule.parse(cron);
    } on FormatException catch (error) {
      throw FormatException(
        'Scheduled report "$name" has an unparseable cron "$cron": '
        '${error.message}',
      );
    }
  }

  /// The next time this report is due after [from], or null if never.
  ///
  /// Null is a real answer: the 31st of February parses and occurs never, and
  /// a report scheduled for it should say so rather than be asked forever.
  DateTime? nextRunAfter(DateTime from) => schedule.nextAfter(from);

  bool isDue(DateTime at) => schedule.matches(at);
}

class DVJobEnvelope<TPayload> {
  final String id;
  final String queue;
  final Type payloadType;
  final TPayload payload;
  final int priority;
  final int maxAttempts;
  final Duration backoff;
  final DateTime createdAt;
  final int attempts;
  final DVJobState state;
  final String? lastError;

  /// The tenant the job was dispatched under, or null for none.
  ///
  /// The worker runs the handler as this tenant, so DV.Database, the cache
  /// and every tenant-scoped model resolve what they resolved in the request
  /// that dispatched it. Null runs as [DVTenants.defaultTenant] -- never as
  /// whatever the worker process, or the job before it, was set to.
  final String? tenant;

  /// When the job may first be worked: a delayed job's time, or the end of the
  /// backoff after a failed attempt. Null is ready now.
  final DateTime? availableAt;

  /// The last moment a failed attempt is retried after; a failure past it is
  /// dead-lettered whatever attempts are left. Null is no deadline.
  final DateTime? retryUntil;

  /// The key that made dispatching this job idempotent, or null.
  final String? uniqueKey;

  const DVJobEnvelope({
    required this.id,
    required this.queue,
    required this.payloadType,
    required this.payload,
    required this.priority,
    required this.maxAttempts,
    required this.backoff,
    required this.createdAt,
    required this.attempts,
    required this.state,
    this.lastError,
    this.tenant,
    this.availableAt,
    this.retryUntil,
    this.uniqueKey,
  });

  DVJobEnvelope<TPayload> copyWith({
    int? attempts,
    DVJobState? state,
    String? lastError,
    DateTime? availableAt,
    bool clearAvailableAt = false,
  }) {
    return DVJobEnvelope<TPayload>(
      id: id,
      queue: queue,
      payloadType: payloadType,
      payload: payload,
      priority: priority,
      maxAttempts: maxAttempts,
      backoff: backoff,
      createdAt: createdAt,
      attempts: attempts ?? this.attempts,
      state: state ?? this.state,
      lastError: lastError ?? this.lastError,
      tenant: tenant,
      availableAt: clearAvailableAt ? null : availableAt ?? this.availableAt,
      retryUntil: retryUntil,
      uniqueKey: uniqueKey,
    );
  }
}

/// The wait before the next attempt of a job that has failed [failures] times:
/// [base] after the first, double that after the second, and so on, never more
/// than an hour. A zero [base] retries at once.
Duration dvBackoffDelay(Duration base, int failures) {
  if (base <= Duration.zero || failures < 1) return Duration.zero;
  const Duration cap = Duration(hours: 1);
  final int doublings = math.min(failures - 1, 20);
  final Duration delay = base * (1 << doublings);
  return delay > cap ? cap : delay;
}

/// A queue that keeps time: delayed jobs, a backoff between attempts, a
/// deadline for retrying, a key that makes dispatching idempotent, and
/// pause/resume.
///
/// An adapter that cannot do these does not implement this class, and
/// [DVQueues] refuses a dispatch that asks for one rather than running the job
/// at once and dropping the request. The in-memory and the database adapters
/// implement it.
abstract class DVScheduledQueueAdapter implements DVQueueAdapter {
  /// [enqueue], plus the options of a scheduled queue.
  ///
  /// [delay] and [runAt] say when the job is first worked (not both; a past
  /// [runAt] is ready now). [retryUntil] ends the retrying. A job whose
  /// [uniqueKey] matches one that is waiting, running or waiting to be
  /// retried on the same queue is not queued again: that job is returned.
  Future<DVJobEnvelope<TPayload>> enqueueScheduled<TPayload>(
    String queue,
    TPayload payload, {
    int priority,
    int maxAttempts,
    Duration backoff,
    String? tenant,
    Duration? delay,
    DateTime? runAt,
    DateTime? retryUntil,
    String? uniqueKey,
  });

  /// Holds back every job on [queue] until [resume]. Jobs may still be added.
  Future<void> pause(String queue);

  /// Lets [queue] hand out jobs again.
  Future<void> resume(String queue);

  /// Whether [queue] is paused.
  Future<bool> isPaused(String queue);
}

/// The checks every scheduled adapter makes on a dispatch, so they cannot drift.
DateTime? dvResolveAvailableAt(
  DateTime now, {
  Duration? delay,
  DateTime? runAt,
}) {
  if (delay != null && runAt != null) {
    throw ArgumentError('Give a delay or a runAt, not both.');
  }
  if (delay != null) {
    if (delay.isNegative) {
      throw ArgumentError.value(delay, 'delay', 'cannot be negative');
    }
    return delay == Duration.zero ? null : now.add(delay);
  }
  if (runAt != null && runAt.isAfter(now)) return runAt;
  return null;
}

abstract class DVQueueAdapter {
  /// Stores [payload] on [queue].
  ///
  /// [tenant] is the tenant the job was dispatched under, and an adapter
  /// stores it and hands it back on the envelope [reserve] returns. Dropping
  /// it is not a smaller feature: the worker would run the job as no tenant,
  /// which reads nothing on a scoped table and writes rows nobody can see.
  Future<DVJobEnvelope<TPayload>> enqueue<TPayload>(
    String queue,
    TPayload payload, {
    int priority,
    int maxAttempts,
    Duration backoff,
    String? tenant,
  });

  Future<DVJobEnvelope<DVJobPayload>?> reserve(String queue);
  Future<void> complete(String id);
  Future<void> fail(String id, String error, StackTrace stackTrace);
  Future<List<DVJobEnvelope<DVJobPayload>>> pending(String queue);
  Future<List<DVJobEnvelope<DVJobPayload>>> deadLetters(String queue);
  Future<bool> retry(String id);

  /// Drops one dead-lettered job. Flushing a queue to be rid of a single
  /// poison message would take every other job with it.
  Future<bool> discard(String id);

  Future<int> flush(String queue);
}

class DVInMemoryQueueAdapter implements DVScheduledQueueAdapter {
  /// A queue in this process. [clock] is what "now" means to its delays and
  /// backoff, for a test that moves time by hand.
  DVInMemoryQueueAdapter({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Map<String, List<DVJobEnvelope<DVJobPayload>>> _pending = {};
  final Map<String, DVJobEnvelope<DVJobPayload>> _reserved = {};
  final Map<String, List<DVJobEnvelope<DVJobPayload>>> _deadLetters = {};
  final Set<String> _paused = <String>{};
  int _sequence = 0;

  @override
  Future<DVJobEnvelope<TPayload>> enqueue<TPayload>(
    String queue,
    TPayload payload, {
    int priority = 0,
    int maxAttempts = 3,
    Duration backoff = const Duration(seconds: 30),
    String? tenant,
  }) =>
      enqueueScheduled<TPayload>(
        queue,
        payload,
        priority: priority,
        maxAttempts: maxAttempts,
        backoff: backoff,
        tenant: tenant,
      );

  @override
  Future<DVJobEnvelope<TPayload>> enqueueScheduled<TPayload>(
    String queue,
    TPayload payload, {
    int priority = 0,
    int maxAttempts = 3,
    Duration backoff = const Duration(seconds: 30),
    String? tenant,
    Duration? delay,
    DateTime? runAt,
    DateTime? retryUntil,
    String? uniqueKey,
  }) async {
    final DateTime now = _clock();
    final DateTime? availableAt = dvResolveAvailableAt(now, delay: delay, runAt: runAt);
    if (uniqueKey != null) {
      final DVJobEnvelope<DVJobPayload>? existing = _activeWithKey(queue, uniqueKey);
      if (existing != null) return dvUnwrapEnvelope<TPayload>(existing, payload);
    }
    final envelope = DVJobEnvelope<TPayload>(
      id: 'job-${now.microsecondsSinceEpoch}-${_sequence++}',
      queue: queue,
      payloadType: TPayload,
      payload: payload,
      priority: priority,
      maxAttempts: maxAttempts,
      backoff: backoff,
      createdAt: now,
      attempts: 0,
      state: DVJobState.queued,
      tenant: tenant,
      availableAt: availableAt,
      retryUntil: retryUntil,
      uniqueKey: uniqueKey,
    );
    final stored = DVJobEnvelope<DVJobPayload>(
      id: envelope.id,
      queue: envelope.queue,
      payloadType: envelope.payloadType,
      payload: _DVStoredJobPayload<TPayload>(payload),
      priority: envelope.priority,
      maxAttempts: envelope.maxAttempts,
      backoff: envelope.backoff,
      createdAt: envelope.createdAt,
      attempts: envelope.attempts,
      state: envelope.state,
      tenant: envelope.tenant,
      availableAt: availableAt,
      retryUntil: retryUntil,
      uniqueKey: uniqueKey,
    );
    (_pending[queue] ??= []).add(stored);
    _pending[queue]!.sort((a, b) => b.priority.compareTo(a.priority));
    return envelope;
  }

  DVJobEnvelope<DVJobPayload>? _activeWithKey(String queue, String key) {
    for (final DVJobEnvelope<DVJobPayload> job in _pending[queue] ?? const <DVJobEnvelope<DVJobPayload>>[]) {
      if (job.uniqueKey == key) return job;
    }
    for (final DVJobEnvelope<DVJobPayload> job in _reserved.values) {
      if (job.queue == queue && job.uniqueKey == key) return job;
    }
    return null;
  }

  @override
  Future<DVJobEnvelope<DVJobPayload>?> reserve(String queue) async {
    if (_paused.contains(queue)) return null;
    final list = _pending[queue];
    if (list == null || list.isEmpty) return null;
    final DateTime now = _clock();
    final int index = list.indexWhere(
      (DVJobEnvelope<DVJobPayload> job) => job.availableAt == null || !job.availableAt!.isAfter(now),
    );
    if (index == -1) return null;
    final next = list.removeAt(index).copyWith(state: DVJobState.running, clearAvailableAt: true);
    _reserved[next.id] = next;
    return next;
  }

  @override
  Future<void> complete(String id) async {
    _reserved.remove(id);
  }

  @override
  Future<void> fail(String id, String error, StackTrace stackTrace) async {
    final current = _reserved.remove(id);
    if (current == null) return;
    final DateTime now = _clock();
    final int attempts = current.attempts + 1;
    final DateTime retryAt = now.add(dvBackoffDelay(current.backoff, attempts));
    final bool dead = attempts >= current.maxAttempts ||
        (current.retryUntil != null && retryAt.isAfter(current.retryUntil!));
    final failed = current.copyWith(
      attempts: attempts,
      state: dead ? DVJobState.deadLettered : DVJobState.failed,
      lastError: error,
    );
    if (dead) {
      (_deadLetters[failed.queue] ??= []).add(failed);
    } else {
      (_pending[failed.queue] ??= []).add(failed.copyWith(
        state: DVJobState.queued,
        availableAt: retryAt.isAfter(now) ? retryAt : null,
      ));
    }
  }

  @override
  Future<List<DVJobEnvelope<DVJobPayload>>> pending(String queue) async {
    return List<DVJobEnvelope<DVJobPayload>>.unmodifiable(
      _pending[queue] ?? const <DVJobEnvelope<DVJobPayload>>[],
    );
  }

  @override
  Future<List<DVJobEnvelope<DVJobPayload>>> deadLetters(String queue) async {
    return List<DVJobEnvelope<DVJobPayload>>.unmodifiable(
      _deadLetters[queue] ?? const <DVJobEnvelope<DVJobPayload>>[],
    );
  }

  @override
  Future<bool> retry(String id) async {
    for (final entry in _deadLetters.entries) {
      final index = entry.value.indexWhere((job) => job.id == id);
      if (index == -1) continue;
      final job = entry.value.removeAt(index);
      (_pending[job.queue] ??= []).add(job.copyWith(
        attempts: 0,
        state: DVJobState.queued,
        clearAvailableAt: true,
      ));
      _pending[job.queue]!.sort((a, b) => b.priority.compareTo(a.priority));
      return true;
    }
    return false;
  }

  @override
  Future<bool> discard(String id) async {
    for (final entry in _deadLetters.entries) {
      final index = entry.value.indexWhere((job) => job.id == id);
      if (index == -1) continue;
      entry.value.removeAt(index);
      return true;
    }
    return false;
  }

  @override
  Future<int> flush(String queue) async {
    final pending = _pending.remove(queue)?.length ?? 0;
    final deadLetters = _deadLetters.remove(queue)?.length ?? 0;
    return pending + deadLetters;
  }

  @override
  Future<void> pause(String queue) async => _paused.add(queue);

  @override
  Future<void> resume(String queue) async => _paused.remove(queue);

  @override
  Future<bool> isPaused(String queue) async => _paused.contains(queue);
}

/// A stored job read back as the typed envelope its dispatcher asked for.
///
/// [fallback] stands in for the payload when the stored one is of another type,
/// which a unique key reused for a different payload produces.
DVJobEnvelope<TPayload> dvUnwrapEnvelope<TPayload>(
  DVJobEnvelope<DVJobPayload> stored,
  TPayload fallback,
) {
  final DVJobPayload wrapped = stored.payload;
  final TPayload payload = wrapped is _DVStoredJobPayload<TPayload> ? wrapped.value : fallback;
  return DVJobEnvelope<TPayload>(
    id: stored.id,
    queue: stored.queue,
    payloadType: TPayload,
    payload: payload,
    priority: stored.priority,
    maxAttempts: stored.maxAttempts,
    backoff: stored.backoff,
    createdAt: stored.createdAt,
    attempts: stored.attempts,
    state: stored.state,
    lastError: stored.lastError,
    tenant: stored.tenant,
    availableAt: stored.availableAt,
    retryUntil: stored.retryUntil,
    uniqueKey: stored.uniqueKey,
  );
}

/// Converts a job payload to and from JSON so a durable queue can store it.
///
/// [name] is written to the database and read back after a restart, so it must
/// stay stable across releases even if the Dart class is renamed.
class DVJobPayloadCodec<TPayload> {
  final String name;
  final Map<String, Object?> Function(TPayload payload) encode;
  final TPayload Function(Map<String, Object?> json) decode;

  const DVJobPayloadCodec({
    required this.name,
    required this.encode,
    required this.decode,
  });
}

class _DVRegisteredCodec {
  final String name;
  final Type type;
  final Map<String, Object?> Function(Object? value) encode;
  final DVJobPayload Function(Map<String, Object?> json) decode;

  const _DVRegisteredCodec({
    required this.name,
    required this.type,
    required this.encode,
    required this.decode,
  });
}

/// Codecs that let [DVDatabaseQueueAdapter] persist job payloads.
///
/// In-memory queues keep the Dart object itself and need no codec. A durable
/// queue has to write bytes, so every persisted payload type must be
/// registered; enqueueing an unregistered type fails loudly rather than
/// storing something that cannot be read back.
class DVJobPayloadCodecs {
  static final Map<Type, _DVRegisteredCodec> _byType = {};
  static final Map<String, _DVRegisteredCodec> _byName = {};

  const DVJobPayloadCodecs();

  /// The codec name registered for [TPayload], or null when none is.
  ///
  /// Public so a queue adapter can live outside this library and still use
  /// the one registry — a second registry would drift from this one.
  String? nameFor<TPayload>() => _byType[TPayload]?.name;

  /// Encodes [payload] with its registered codec.
  ///
  /// Throws when nothing is registered: a durable queue that silently
  /// dropped an unencodable payload would lose work with no trace.
  Map<String, Object?> encodeFor<TPayload>(TPayload payload) {
    final codec = _byType[TPayload];
    if (codec == null) {
      throw StateError(
        'No DVJobPayloadCodec registered for $TPayload, so it cannot be '
        'persisted. Register one, or use DVInMemoryQueueAdapter.',
      );
    }
    return codec.encode(payload);
  }

  /// Decodes a payload previously encoded under [name].
  ///
  /// Returns null for an unknown name, which happens when a job outlives the
  /// code that could read it — the caller decides whether that is a
  /// dead-letter or a deploy skew to wait out.
  DVJobPayload? decodeNamed(String name, Map<String, Object?> json) =>
      _byName[name]?.decode(json);

  /// The runtime type registered under [name], for rebuilding an envelope.
  Type? typeNamed(String name) => _byName[name]?.type;

  /// Decodes the payload stored under [name] back to the [TPayload] it was
  /// registered for, or null when nothing is registered under [name] or it
  /// was registered for another type. A queued event listener uses it to read
  /// its event back out of a durable queue.
  TPayload? decodeValueNamed<TPayload>(String name, Map<String, Object?> json) {
    final _DVRegisteredCodec? codec = _byName[name];
    if (codec == null || codec.type != TPayload) return null;
    final DVJobPayload stored = codec.decode(json);
    return stored is _DVStoredJobPayload<TPayload> ? stored.value : null;
  }

  void register<TPayload>(DVJobPayloadCodec<TPayload> codec) {
    if (codec.name.trim().isEmpty) {
      throw ArgumentError.value(
        codec.name,
        'name',
        'Job payload codec names cannot be empty.',
      );
    }
    final existing = _byName[codec.name];
    if (existing != null && existing.type != TPayload) {
      throw ArgumentError.value(
        codec.name,
        'name',
        'Codec name "${codec.name}" is already registered for '
            '${existing.type}.',
      );
    }
    final registered = _DVRegisteredCodec(
      name: codec.name,
      type: TPayload,
      encode: (value) => codec.encode(value as TPayload),
      decode: (json) => DVJobPayload.of<TPayload>(codec.decode(json)),
    );
    _byType[TPayload] = registered;
    _byName[codec.name] = registered;
  }

  bool supports(Type type) => _byType.containsKey(type);

  List<String> get names => List<String>.unmodifiable(_byName.keys);

  void clear() {
    _byType.clear();
    _byName.clear();
  }
}

/// Queue storage backed by a [DVDatabaseAdapter], so dispatched jobs survive a
/// process restart. With SQLite this is the durable local queue the spec calls
/// for, sharing one database file with the application and cache.
///
/// Payload types must be registered with [DVJobPayloadCodecs] first.
class DVDatabaseQueueAdapter implements DVScheduledQueueAdapter {
  final DVDatabaseAdapter database;
  final String tableName;

  /// What "now" means to this queue's delays and backoff, for a test that
  /// moves time by hand.
  final DateTime Function() _clock;

  bool _initialized = false;
  int _sequence = 0;

  DVDatabaseQueueAdapter(
    this.database, {
    this.tableName = 'dartvel_jobs',
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(tableName)) {
      throw ArgumentError.value(
        tableName,
        'tableName',
        'Queue table names must be plain SQL identifiers.',
      );
    }
  }

  String get _pausedTable => '${tableName}_paused';

  Future<void> initialize() async {
    if (_initialized) return;
    await dvEnsureFrameworkTable(database, '''
      CREATE TABLE IF NOT EXISTS $tableName (
        id VARCHAR(255) PRIMARY KEY,
        queue TEXT NOT NULL,
        payload_name TEXT NOT NULL,
        payload TEXT NOT NULL,
        priority INTEGER NOT NULL,
        max_attempts INTEGER NOT NULL,
        backoff_ms BIGINT NOT NULL,
        created_at BIGINT NOT NULL,
        attempts INTEGER NOT NULL,
        state TEXT NOT NULL,
        last_error TEXT,
        tenant TEXT,
        available_at BIGINT,
        retry_until BIGINT,
        unique_key TEXT
      )
    ''');
    // A table an earlier release made has none of the columns added since, and
    // CREATE TABLE IF NOT EXISTS leaves it that way. Its rows were dispatched
    // with no tenant recorded, so they run with none, and with no delay,
    // deadline or key, so they are ready now and unique to nothing.
    await dvEnsureFrameworkColumns(database, <DVAddColumn>[
      DVAddColumn(tableName, 'tenant', type: 'TEXT'),
      DVAddColumn(tableName, 'available_at', type: 'BIGINT'),
      DVAddColumn(tableName, 'retry_until', type: 'BIGINT'),
      DVAddColumn(tableName, 'unique_key', type: 'TEXT'),
    ]);
    await dvEnsureFrameworkTable(database, '''
      CREATE TABLE IF NOT EXISTS $_pausedTable (
        queue VARCHAR(255) PRIMARY KEY
      )
    ''');
    _initialized = true;
  }

  @override
  Future<DVJobEnvelope<TPayload>> enqueue<TPayload>(
    String queue,
    TPayload payload, {
    int priority = 0,
    int maxAttempts = 3,
    Duration backoff = const Duration(seconds: 30),
    String? tenant,
  }) =>
      enqueueScheduled<TPayload>(
        queue,
        payload,
        priority: priority,
        maxAttempts: maxAttempts,
        backoff: backoff,
        tenant: tenant,
      );

  @override
  Future<DVJobEnvelope<TPayload>> enqueueScheduled<TPayload>(
    String queue,
    TPayload payload, {
    int priority = 0,
    int maxAttempts = 3,
    Duration backoff = const Duration(seconds: 30),
    String? tenant,
    Duration? delay,
    DateTime? runAt,
    DateTime? retryUntil,
    String? uniqueKey,
  }) async {
    await initialize();
    final DateTime now = _clock();
    final DateTime? availableAt = dvResolveAvailableAt(now, delay: delay, runAt: runAt);
    final codec = DVJobPayloadCodecs._byType[TPayload];
    if (codec == null) {
      throw StateError(
        'No DVJobPayloadCodec registered for $TPayload, so it cannot be '
        'persisted. Register one, or use DVInMemoryQueueAdapter.',
      );
    }
    if (uniqueKey != null) {
      // Looked for and then inserted, not one statement: two processes that
      // dispatch the same key in the same instant can both pass. A key makes
      // dispatching idempotent for a caller that retries; it is not a lock.
      final rows = await database.query(
        'SELECT * FROM $tableName WHERE queue = ? AND unique_key = ? '
        'AND state IN (?, ?) LIMIT 1',
        <Object?>[queue, uniqueKey, DVJobState.queued.name, DVJobState.running.name],
      );
      if (rows.isNotEmpty) {
        final DVJobState state = DVJobState.values.byName(rows.first['state'] as String);
        return dvUnwrapEnvelope<TPayload>(_toEnvelope(rows.first, state: state), payload);
      }
    }

    final envelope = DVJobEnvelope<TPayload>(
      id: 'job-${now.microsecondsSinceEpoch}-${_sequence++}',
      queue: queue,
      payloadType: TPayload,
      payload: payload,
      priority: priority,
      maxAttempts: maxAttempts,
      backoff: backoff,
      createdAt: now,
      attempts: 0,
      state: DVJobState.queued,
      tenant: tenant,
      availableAt: availableAt,
      retryUntil: retryUntil,
      uniqueKey: uniqueKey,
    );

    await database.execute(
      'INSERT INTO $tableName (id, queue, payload_name, payload, priority, '
      'max_attempts, backoff_ms, created_at, attempts, state, last_error, '
      'tenant, available_at, retry_until, unique_key) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, ?, ?, ?)',
      <Object?>[
        envelope.id,
        queue,
        codec.name,
        jsonEncode(codec.encode(payload)),
        priority,
        maxAttempts,
        backoff.inMilliseconds,
        envelope.createdAt.millisecondsSinceEpoch,
        0,
        DVJobState.queued.name,
        tenant,
        availableAt?.millisecondsSinceEpoch,
        retryUntil?.millisecondsSinceEpoch,
        uniqueKey,
      ],
    );
    return envelope;
  }

  @override
  Future<DVJobEnvelope<DVJobPayload>?> reserve(String queue) async {
    await initialize();
    if (await isPaused(queue)) return null;
    final int now = _clock().millisecondsSinceEpoch;
    // Several workers share this table. The row is claimed by an UPDATE that
    // only matches while it is still queued, and the claim counts only when
    // it changed the row: reading the next row and then marking it by id let
    // two workers read the same row before either marked it, and both ran
    // the job. A worker whose claim changed nothing lost that row to another
    // and reads the next one, rather than reporting an empty queue while a
    // job waits. Each lost claim is a row some worker took, so this ends.
    while (true) {
      final rows = await database.query(
        'SELECT * FROM $tableName WHERE queue = ? AND state = ? '
        'AND (available_at IS NULL OR available_at <= ?) '
        'ORDER BY priority DESC, created_at ASC LIMIT 1',
        <Object?>[queue, DVJobState.queued.name, now],
      );
      if (rows.isEmpty) return null;

      final id = rows.first['id'] as String;
      final claimed = await database.execute(
        'UPDATE $tableName SET state = ? WHERE id = ? AND state = ?',
        <Object?>[DVJobState.running.name, id, DVJobState.queued.name],
      );
      if (claimed == 1) {
        return _toEnvelope(rows.first, state: DVJobState.running);
      }
    }
  }

  @override
  Future<void> complete(String id) async {
    await initialize();
    await database.execute(
      'DELETE FROM $tableName WHERE id = ?',
      <Object?>[id],
    );
  }

  @override
  Future<void> fail(String id, String error, StackTrace stackTrace) async {
    await initialize();
    final rows = await database.query(
      'SELECT attempts, max_attempts, backoff_ms, retry_until FROM $tableName '
      'WHERE id = ?',
      <Object?>[id],
    );
    if (rows.isEmpty) return;

    final DateTime now = _clock();
    final int attempts = (rows.first['attempts'] as int) + 1;
    final int maxAttempts = rows.first['max_attempts'] as int;
    final Duration backoff = Duration(milliseconds: rows.first['backoff_ms'] as int);
    final int? retryUntil = rows.first['retry_until'] as int?;
    final DateTime retryAt = now.add(dvBackoffDelay(backoff, attempts));
    final bool dead = attempts >= maxAttempts ||
        (retryUntil != null && retryAt.millisecondsSinceEpoch > retryUntil);

    if (dead) {
      // The key is released with the job: a dead letter does not block
      // dispatching the same work again.
      await database.execute(
        'UPDATE $tableName SET attempts = ?, state = ?, last_error = ?, '
        'available_at = NULL, unique_key = NULL WHERE id = ?',
        <Object?>[attempts, DVJobState.deadLettered.name, error, id],
      );
    } else {
      await database.execute(
        'UPDATE $tableName SET attempts = ?, state = ?, last_error = ?, '
        'available_at = ? WHERE id = ?',
        <Object?>[
          attempts,
          DVJobState.queued.name,
          error,
          retryAt.isAfter(now) ? retryAt.millisecondsSinceEpoch : null,
          id,
        ],
      );
    }
  }

  @override
  Future<List<DVJobEnvelope<DVJobPayload>>> pending(String queue) =>
      _select(queue, DVJobState.queued);

  @override
  Future<List<DVJobEnvelope<DVJobPayload>>> deadLetters(String queue) =>
      _select(queue, DVJobState.deadLettered);

  @override
  Future<bool> retry(String id) async {
    await initialize();
    final moved = await database.execute(
      'UPDATE $tableName SET state = ?, attempts = 0, available_at = NULL '
      'WHERE id = ? AND state = ?',
      <Object?>[
        DVJobState.queued.name,
        id,
        DVJobState.deadLettered.name,
      ],
    );
    return moved > 0;
  }

  @override
  Future<bool> discard(String id) async {
    await initialize();
    // Scoped to dead-lettered rows: discarding a job that is queued or
    // running would delete work nobody asked to abandon.
    final removed = await database.execute(
      'DELETE FROM $tableName WHERE id = ? AND state = ?',
      <Object?>[id, DVJobState.deadLettered.name],
    );
    return removed > 0;
  }

  @override
  Future<int> flush(String queue) async {
    await initialize();
    return database.execute(
      'DELETE FROM $tableName WHERE queue = ?',
      <Object?>[queue],
    );
  }

  @override
  Future<void> pause(String queue) async {
    await initialize();
    if (await isPaused(queue)) return;
    await database.execute(
      'INSERT INTO $_pausedTable (queue) VALUES (?)',
      <Object?>[queue],
    );
  }

  @override
  Future<void> resume(String queue) async {
    await initialize();
    await database.execute(
      'DELETE FROM $_pausedTable WHERE queue = ?',
      <Object?>[queue],
    );
  }

  @override
  Future<bool> isPaused(String queue) async {
    await initialize();
    final rows = await database.query(
      'SELECT queue FROM $_pausedTable WHERE queue = ?',
      <Object?>[queue],
    );
    return rows.isNotEmpty;
  }

  Future<List<DVJobEnvelope<DVJobPayload>>> _select(
    String queue,
    DVJobState state,
  ) async {
    await initialize();
    final rows = await database.query(
      'SELECT * FROM $tableName WHERE queue = ? AND state = ? '
      'ORDER BY priority DESC, created_at ASC',
      <Object?>[queue, state.name],
    );
    return List<
        DVJobEnvelope<DVJobPayload>>.unmodifiable(<DVJobEnvelope<DVJobPayload>>[
      for (final row in rows) _toEnvelope(row, state: state),
    ]);
  }

  DVJobEnvelope<DVJobPayload> _toEnvelope(
    Map<String, Object?> row, {
    required DVJobState state,
  }) {
    final name = row['payload_name'] as String;
    final codec = DVJobPayloadCodecs._byName[name];
    if (codec == null) {
      throw StateError(
        'Job ${row['id']} was stored with payload codec "$name", which is '
        'not registered in this process. Register it before draining the '
        'queue, or the job cannot be decoded.',
      );
    }
    final decoded = jsonDecode(row['payload'] as String);
    DateTime? instant(Object? milliseconds) => milliseconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(milliseconds as int, isUtc: true);
    return DVJobEnvelope<DVJobPayload>(
      id: row['id'] as String,
      queue: row['queue'] as String,
      payloadType: codec.type,
      payload: codec.decode(
        decoded is Map<String, Object?> ? decoded : const <String, Object?>{},
      ),
      priority: row['priority'] as int,
      maxAttempts: row['max_attempts'] as int,
      backoff: Duration(milliseconds: row['backoff_ms'] as int),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      attempts: row['attempts'] as int,
      state: state,
      lastError: row['last_error'] as String?,
      tenant: row['tenant'] as String?,
      availableAt: instant(row['available_at']),
      retryUntil: instant(row['retry_until']),
      uniqueKey: row['unique_key'] as String?,
    );
  }
}

abstract class _DVRegisteredJobHandler {
  Future<void> invoke(DVJobPayload payload);
}

class _DVTypedRegisteredJobHandler<TPayload>
    implements _DVRegisteredJobHandler {
  final DVJobHandler<TPayload> handler;

  const _DVTypedRegisteredJobHandler(this.handler);

  @override
  Future<void> invoke(DVJobPayload payload) async {
    final stored = payload as _DVStoredJobPayload<TPayload>;
    await handler(stored.value);
  }
}

class DVQueues {
  static DVQueueAdapter _adapter = DVInMemoryQueueAdapter();
  static final Map<Type, _DVRegisteredJobHandler> _handlers = {};

  const DVQueues();

  void useAdapter(DVQueueAdapter adapter) {
    _adapter = adapter;
    _adapterConfigured = true;
  }

  static bool _adapterConfigured = false;

  /// Whether anything configured an adapter. False means this process is on
  /// the process-local default, which no other process can reach.
  bool get adapterConfigured => _adapterConfigured;

  /// Whether any job handler is registered in this process.
  bool get hasHandlers => _handlers.isNotEmpty;

  /// Whether the queue in use keeps its jobs when this process stops: false
  /// for the in-memory adapter, whose jobs are lost with the process, true for
  /// every adapter that keeps them somewhere else. Work that promised to be
  /// durable is refused rather than put where it cannot keep that promise.
  bool get isDurable => _adapter is! DVInMemoryQueueAdapter;

  static String? _namespace;
  static bool _namespaceSettled = false;
  static final RegExp _namespacePattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$');

  /// Puts every queue this process dispatches to, works, lists or flushes
  /// under [namespace], as `<namespace>.<queue>`. Null for none.
  ///
  /// In a preview, read from `DARTVEL_QUEUE_NAMESPACE` when nothing set it,
  /// which is what a preview deployment writes, and ignored in every other
  /// environment: a preview on production's broker would
  /// otherwise reserve from production's `default` queue and run production's
  /// jobs against a seeded database, and nothing would throw. Applied here
  /// rather than in each adapter, so an adapter added later cannot forget it.
  ///
  /// A process in a preview with no namespace uses no queue at all, and a
  /// process with no namespace cannot name a preview's queue.
  void useNamespace(String? namespace) {
    if (namespace != null) _checkNamespace(namespace);
    _namespace = namespace;
    _namespaceSettled = true;
  }

  /// The namespace this process's queues are under, or null.
  String? get namespace => _resolvedNamespace();

  static String? _resolvedNamespace() {
    if (!_namespaceSettled) {
      final Map<String, String> environment = dvProcessEnvironment();
      final String? declared = environment['DARTVEL_QUEUE_NAMESPACE'];
      // Only a preview's. The variable is what a preview deployment writes,
      // and a production deploy whose settings were copied from a preview's
      // would otherwise dispatch into the preview's queues and stop
      // consuming its own.
      if (environment['DARTVEL_ENVIRONMENT'] != dvPreviewEnvironment) {
        // Nothing to take from the environment.
      } else if (declared != null && declared.isNotEmpty) {
        _checkNamespace(declared);
        _namespace = declared;
      } else {
        // Not settled, so every use refuses rather than only the first.
        throw StateError(
          'This process runs as a preview and DARTVEL_QUEUE_NAMESPACE is not '
          'set, so its queues would be production\'s: it would consume '
          'production\'s jobs and production would consume its own. No queue '
          'is used until the deployment names the preview\'s namespace.',
        );
      }
      _namespaceSettled = true;
    }
    return _namespace;
  }

  static void _checkNamespace(String namespace) {
    if (!_namespacePattern.hasMatch(namespace)) {
      throw ArgumentError.value(
        namespace,
        'namespace',
        'a queue namespace is letters, digits, "-" and "_", starting with a '
            'letter or digit, so that "<namespace>.<queue>" reads back one way',
      );
    }
  }

  static String _queue(String queue) {
    final String? namespace = _resolvedNamespace();
    if (namespace != null) return '$namespace.$queue';
    final int dot = queue.indexOf('.');
    if (dot > 0 &&
        queue.startsWith('preview-') &&
        _namespacePattern.hasMatch(queue.substring(0, dot))) {
      throw ArgumentError.value(
        queue,
        'queue',
        'names a preview\'s queue, and this process is not that preview; a '
            'queue under a preview\'s namespace is reached only from the '
            'preview',
      );
    }
    return queue;
  }

  void register<TPayload>(DVJobHandler<TPayload> handler) {
    _handlers[TPayload] = _DVTypedRegisteredJobHandler<TPayload>(handler);
  }

  /// Puts [payload] on [queue].
  ///
  /// [backoff] is the wait after the first failed attempt; each further failure
  /// waits twice as long, up to an hour, and a zero [backoff] retries at once.
  ///
  /// [delay] or [runAt] holds the job back until then. [retryUntil] is the last
  /// moment a failure is retried after: a failure past it is dead-lettered
  /// whatever attempts are left. A job with a [uniqueKey] is not queued again
  /// while one with the same key on the same queue is waiting, running or
  /// waiting for a retry; that job is returned. The key is released when the
  /// job completes or is dead-lettered.
  ///
  /// The options after [backoff] need a queue that keeps time (the in-memory
  /// and the database queues do); on any other this throws [UnsupportedError]
  /// rather than run the job at once and ignore them.
  Future<DVJobEnvelope<TPayload>> dispatch<TPayload>(
    TPayload payload, {
    String queue = 'default',
    int priority = 0,
    int maxAttempts = 3,
    Duration backoff = const Duration(seconds: 30),
    Duration? delay,
    DateTime? runAt,
    DateTime? retryUntil,
    String? uniqueKey,
  }) {
    final String qualified = _queue(queue);
    final bool scheduled =
        delay != null || runAt != null || retryUntil != null || uniqueKey != null;
    if (scheduled && _adapter is! DVScheduledQueueAdapter) {
      return Future<DVJobEnvelope<TPayload>>.error(UnsupportedError(
        '${_adapter.runtimeType} cannot delay a job, give it a retry deadline '
        'or make dispatching it idempotent, and running it at once would '
        'ignore what was asked. Use the in-memory or the database queue for '
        'work that needs them.',
      ));
    }
    final DVQueueAdapter adapter = _adapter;
    Future<DVJobEnvelope<TPayload>> enqueue() => adapter is DVScheduledQueueAdapter
        ? adapter.enqueueScheduled<TPayload>(
            qualified,
            payload,
            priority: priority,
            maxAttempts: maxAttempts,
            backoff: backoff,
            tenant: _dispatchTenant(),
            delay: delay,
            runAt: runAt,
            retryUntil: retryUntil,
            uniqueKey: uniqueKey,
          )
        : adapter.enqueue<TPayload>(
            qualified,
            payload,
            priority: priority,
            maxAttempts: maxAttempts,
            backoff: backoff,
            tenant: _dispatchTenant(),
          );
    // A producer span by the messaging semantic conventions, inside a trace
    // only: the request that dispatched the job shows that it did.
    final DVSpan? parent =
        DVObservability.requestTracing ? dvCurrentSpan : null;
    if (parent == null) return enqueue();
    return DVObservability.tracer.trace(
      'publish $qualified',
      (DVSpan _) => enqueue(),
      parent: parent,
      kind: DVSpanKind.producer,
      attributes: <String, Object>{
        'messaging.system': 'dartvel',
        'messaging.operation.type': 'send',
        'messaging.operation.name': 'publish',
        'messaging.destination.name': qualified,
        'dartvel.job.payload': '$TPayload',
      },
    );
  }

  /// The tenant a job dispatched now belongs to, or null for none.
  ///
  /// Read from [DVTenants.currentTenant] rather than only from a scope: a
  /// single-tenant deployment sets the process tenant and every query it
  /// makes runs as that, so its jobs have to as well. The default tenant is
  /// recorded as none, which is what it is.
  static String? _dispatchTenant() {
    final String tenant = const DVTenants().currentTenant;
    return tenant == DVTenants.defaultTenant ? null : tenant;
  }

  Future<int> work({
    String queue = 'default',
    int maxJobs = 1,
  }) async {
    final String qualified = _queue(queue);
    var completed = 0;
    for (var i = 0; i < maxJobs; i++) {
      final envelope = await _adapter.reserve(qualified);
      if (envelope == null) break;
      final handler = _handlers[envelope.payloadType];
      if (handler == null) {
        await _adapter.fail(
          envelope.id,
          'No DV job handler registered for ${envelope.payloadType}.',
          StackTrace.current,
        );
        continue;
      }
      try {
        // Inside the job's own tenant, always. A zone rather than setting
        // the process tenant: the handler awaits, and anything set
        // process-wide would reach whatever else runs in the isolate. A job
        // with none runs as the default tenant rather than as the worker's,
        // or the previous job's, or the scope work() was called from.
        //
        // As a consumer span of its own trace when anything reads spans, so
        // the handler's queries, calls and log lines hang off the job. A
        // trace of its own rather than the dispatching request's: a job runs
        // seconds or hours later, and a request span lasting four hours draws
        // nothing useful.
        Future<void> run() => const DVTenants().withTenant(
              envelope.tenant ?? DVTenants.defaultTenant,
              () => handler.invoke(envelope.payload),
            );
        if (DVObservability.requestTracing) {
          await runZoned(() => DVObservability.tracer.trace(
            'process $qualified',
            (DVSpan _) => run(),
            kind: DVSpanKind.consumer,
            attributes: <String, Object>{
              'messaging.system': 'dartvel',
              'messaging.operation.type': 'process',
              'messaging.operation.name': 'process',
              'messaging.destination.name': qualified,
              'messaging.message.id': envelope.id,
              'dartvel.job.payload': '${envelope.payloadType}',
              'dartvel.job.attempt': envelope.attempts + 1,
            },
          ), zoneValues: <Object, Object?>{dvSpanZoneKey: null});

        } else {
          await run();
        }

        await _adapter.complete(envelope.id);
        completed++;
      } catch (error, stackTrace) {
        await _adapter.fail(envelope.id, error.toString(), stackTrace);
        // Only the attempt nothing will retry: an earlier failure is one the
        // queue still expects to recover from, and reporting each would turn
        // one poison job into maxAttempts crashes.
        if (envelope.attempts + 1 >= envelope.maxAttempts) {
          try {
            onJobDeadLettered?.call(error, stackTrace);
          } on Object {
            // The job is dead-lettered whatever a listener does.
          }
        }
      }
    }
    return completed;
  }

  /// Holds back every job on [queue], here and in every process that shares
  /// the queue's storage, until [resume]. Jobs can still be dispatched to it.
  Future<void> pause([String queue = 'default']) async =>
      _scheduled('pause').pause(_queue(queue));

  /// Lets [queue] hand out jobs again.
  Future<void> resume([String queue = 'default']) async =>
      _scheduled('resume').resume(_queue(queue));

  /// Whether [queue] is paused.
  Future<bool> isPaused([String queue = 'default']) async =>
      _scheduled('read a pause from').isPaused(_queue(queue));

  DVScheduledQueueAdapter _scheduled(String what) {
    final DVQueueAdapter adapter = _adapter;
    if (adapter is DVScheduledQueueAdapter) return adapter;
    throw UnsupportedError(
      '${adapter.runtimeType} cannot $what a queue. Pausing needs the '
      'in-memory or the database queue.',
    );
  }

  /// Told about a job whose last attempt failed and was dead-lettered. The
  /// generated backend records it as an unhandled error of the worker.
  static void Function(Object error, StackTrace stack)? onJobDeadLettered;

  Future<List<DVJobEnvelope<DVJobPayload>>> pending([
    String queue = 'default',
  ]) {
    return _adapter.pending(_queue(queue));
  }

  Future<List<DVJobEnvelope<DVJobPayload>>> deadLetters([
    String queue = 'default',
  ]) {
    return _adapter.deadLetters(_queue(queue));
  }

  Future<bool> retry(String id) {
    return _adapter.retry(id);
  }

  /// Drops one dead-lettered job, for a message that will never succeed.
  Future<bool> discard(String id) {
    return _adapter.discard(id);
  }

  Future<int> flush({String queue = 'default'}) {
    return _adapter.flush(_queue(queue));
  }
}

enum DVMailPriority { low, normal, high }

class DVMailAddress {
  final String email;
  final String? name;

  const DVMailAddress(this.email, {this.name});
}

class DVMailMessage {
  final DVMailAddress from;
  final List<DVMailAddress> to;

  /// Copies: delivered, and named in a header every recipient reads.
  final List<DVMailAddress> cc;

  /// Blind copies: delivered, and named in no header anybody receives.
  final List<DVMailAddress> bcc;

  /// Where a reply goes, when not to [from].
  final DVMailAddress? replyTo;
  final String subject;
  final String text;
  final String? html;
  final DVMailPriority priority;
  final Map<String, String> headers;

  /// Files sent with the message.
  final List<DVMailAttachment> attachments;

  const DVMailMessage({
    required this.from,
    required this.to,
    required this.subject,
    required this.text,
    this.cc = const <DVMailAddress>[],
    this.bcc = const <DVMailAddress>[],
    this.replyTo,
    this.html,
    this.priority = DVMailPriority.normal,
    this.headers = const <String, String>{},
    this.attachments = const <DVMailAttachment>[],
  });
}

/// The headers that carry [priority] to a mail client.
///
/// No provider API here has a priority field, so priority travels as headers
/// or not at all - and for a long while it was not at all. Three are emitted
/// because no single one is universally honoured: `X-Priority` is what Outlook
/// and most Windows clients read, `Importance` is the RFC 2156 header Gmail
/// and Thunderbird prefer, and `Priority` (RFC 2156 too) is what a handful of
/// gateways consult when ordering a queue.
///
/// Normal returns nothing. Stamping `Importance: normal` on every message adds
/// bytes to every send, changes no client's behaviour, and gives spam filters
/// that score explicit priority headers something to score - so the default
/// stays silent.
Map<String, String> dvMailPriorityHeaders(DVMailPriority priority) =>
    switch (priority) {
      DVMailPriority.high => const <String, String>{
          'X-Priority': '1 (Highest)',
          'Importance': 'high',
          'Priority': 'urgent',
        },
      DVMailPriority.low => const <String, String>{
          'X-Priority': '5 (Lowest)',
          'Importance': 'low',
          'Priority': 'non-urgent',
        },
      DVMailPriority.normal => const <String, String>{},
    };

/// Every header [message] should reach the wire with.
///
/// An explicit entry in `message.headers` wins over the one priority would
/// have added. Someone writing the header by hand has said something more
/// specific than the enum can, and silently overwriting it would leave the
/// typed field and the escape hatch fighting over the same wire bytes.
Map<String, String> dvMailWireHeaders(DVMailMessage message) =>
    <String, String>{
      ...dvMailPriorityHeaders(message.priority),
      ...message.headers,
    };

abstract class DVMailProvider {
  Future<void> send(DVMailMessage message);
}

/// Thrown when a mail provider rejects a message. Delivery failures are never
/// swallowed - a caller always learns the message did not go out.
class DVMailProviderException implements Exception {
  final String provider;
  final int? statusCode;
  final String message;
  final String? responseBody;

  const DVMailProviderException(
    this.provider,
    this.message, {
    this.statusCode,
    this.responseBody,
  });

  @override
  String toString() {
    final status = statusCode == null ? '' : ' (HTTP $statusCode)';
    final body = responseBody == null || responseBody!.isEmpty
        ? ''
        : '\nResponse: $responseBody';
    return 'DVMailProviderException[$provider]$status: $message$body';
  }
}

/// Shared behaviour for mail providers that speak HTTP.
///
/// Each provider supplies the endpoint, headers and body encoding for its own
/// API; this posts the request and turns a non-2xx answer into a
/// [DVMailProviderException] carrying the status and body.
abstract class DVHttpMailProvider implements DVMailProvider {
  final String apiKey;
  final Uri baseUrl;
  final DVHttpSend transport;

  const DVHttpMailProvider({
    required this.apiKey,
    required this.baseUrl,
    required this.transport,
  });

  String get providerName;

  DVHttpRequest buildRequest(DVMailMessage message);

  @override
  Future<void> send(DVMailMessage message) async {
    if (message.to.isEmpty) {
      throw ArgumentError.value(
        message.to,
        'to',
        'A mail message needs at least one recipient.',
      );
    }
    final response = await transport(buildRequest(message));
    if (!response.isSuccess) {
      throw DVMailProviderException(
        providerName,
        'The provider rejected the message.',
        statusCode: response.statusCode,
        responseBody: response.body,
      );
    }
  }

  /// RFC 5322 display form, e.g. `Ada Lovelace <ada@example.com>`.
  static String formatAddress(DVMailAddress address) {
    final name = address.name;
    if (name == null || name.trim().isEmpty) return address.email;
    final escaped = name.replaceAll('"', '');
    return '"$escaped" <${address.email}>';
  }
}

/// Resend (https://resend.com) transactional mail.
class ResendMailProvider extends DVHttpMailProvider {
  ResendMailProvider({
    required super.apiKey,
    Uri? baseUrl,
    super.transport = dvSendHttpRequest,
  }) : super(baseUrl: baseUrl ?? Uri.https('api.resend.com'));

  @override
  String get providerName => 'resend';

  @override
  DVHttpRequest buildRequest(DVMailMessage message) => DVHttpRequest(
        url: baseUrl.replace(path: '/emails'),
        headers: <String, String>{
          'content-type': 'application/json',
          'authorization': 'Bearer $apiKey',
        },
        body: utf8.encode(jsonEncode(<String, Object?>{
          'from': DVHttpMailProvider.formatAddress(message.from),
          'to': <String>[
            for (final address in message.to)
              DVHttpMailProvider.formatAddress(address),
          ],
          if (message.cc.isNotEmpty)
            'cc': <String>[for (final address in message.cc) DVHttpMailProvider.formatAddress(address)],
          if (message.bcc.isNotEmpty)
            'bcc': <String>[for (final address in message.bcc) DVHttpMailProvider.formatAddress(address)],
          if (message.replyTo case final replyTo?)
            'reply_to': <String>[DVHttpMailProvider.formatAddress(replyTo)],
          'subject': message.subject,
          'text': message.text,
          if (message.html != null) 'html': message.html,
          if (dvMailWireHeaders(message) case final wire when wire.isNotEmpty)
            'headers': wire,
          // Resend takes the type from the file name; it has no field for it
          // that its API reference documents.
          if (message.attachments.isNotEmpty)
            'attachments': <Object?>[
              for (final attachment in message.attachments)
                <String, Object?>{
                  'filename': attachment.filename,
                  'content': base64Encode(attachment.bytes),
                },
            ],
        })),
      );
}

/// SendGrid v3 mail send.
class SendGridMailProvider extends DVHttpMailProvider {
  SendGridMailProvider({
    required super.apiKey,
    Uri? baseUrl,
    super.transport = dvSendHttpRequest,
  }) : super(baseUrl: baseUrl ?? Uri.https('api.sendgrid.com'));

  @override
  String get providerName => 'sendgrid';

  @override
  DVHttpRequest buildRequest(DVMailMessage message) => DVHttpRequest(
        url: baseUrl.replace(path: '/v3/mail/send'),
        headers: <String, String>{
          'content-type': 'application/json',
          'authorization': 'Bearer $apiKey',
        },
        body: utf8.encode(jsonEncode(<String, Object?>{
          'personalizations': <Object?>[
            <String, Object?>{
              'to': <Object?>[
                for (final address in message.to)
                  <String, Object?>{
                    'email': address.email,
                    if (address.name != null) 'name': address.name,
                  },
              ],
              if (message.cc.isNotEmpty) 'cc': _sendGridAddresses(message.cc),
              if (message.bcc.isNotEmpty) 'bcc': _sendGridAddresses(message.bcc),
            },
          ],
          if (message.replyTo case final replyTo?)
            'reply_to': _sendGridAddresses(<DVMailAddress>[replyTo]).single,
          'from': <String, Object?>{
            'email': message.from.email,
            if (message.from.name != null) 'name': message.from.name,
          },
          'subject': message.subject,
          'content': <Object?>[
            <String, Object?>{'type': 'text/plain', 'value': message.text},
            if (message.html != null)
              <String, Object?>{'type': 'text/html', 'value': message.html},
          ],
          if (dvMailWireHeaders(message) case final wire when wire.isNotEmpty)
            'headers': wire,
          if (message.attachments.isNotEmpty)
            'attachments': <Object?>[
              for (final attachment in message.attachments)
                <String, Object?>{
                  'content': base64Encode(attachment.bytes),
                  'filename': attachment.filename,
                  'type': attachment.contentType,
                  'disposition': 'attachment',
                },
            ],
        })),
      );

  static List<Map<String, Object?>> _sendGridAddresses(List<DVMailAddress> addresses) =>
      <Map<String, Object?>>[
        for (final address in addresses)
          <String, Object?>{
            'email': address.email,
            if (address.name != null) 'name': address.name,
          },
      ];
}

/// Postmark single-message send.
class PostmarkMailProvider extends DVHttpMailProvider {
  final String messageStream;

  PostmarkMailProvider({
    required super.apiKey,
    this.messageStream = 'outbound',
    Uri? baseUrl,
    super.transport = dvSendHttpRequest,
  }) : super(baseUrl: baseUrl ?? Uri.https('api.postmarkapp.com'));

  @override
  String get providerName => 'postmark';

  @override
  DVHttpRequest buildRequest(DVMailMessage message) => DVHttpRequest(
        url: baseUrl.replace(path: '/email'),
        headers: <String, String>{
          'content-type': 'application/json',
          'accept': 'application/json',
          'x-postmark-server-token': apiKey,
        },
        body: utf8.encode(jsonEncode(<String, Object?>{
          'From': DVHttpMailProvider.formatAddress(message.from),
          'To': message.to.map(DVHttpMailProvider.formatAddress).join(', '),
          if (message.cc.isNotEmpty)
            'Cc': message.cc.map(DVHttpMailProvider.formatAddress).join(', '),
          if (message.bcc.isNotEmpty)
            'Bcc': message.bcc.map(DVHttpMailProvider.formatAddress).join(', '),
          if (message.replyTo case final replyTo?)
            'ReplyTo': DVHttpMailProvider.formatAddress(replyTo),
          'Subject': message.subject,
          'TextBody': message.text,
          if (message.html != null) 'HtmlBody': message.html,
          'MessageStream': messageStream,
          if (message.attachments.isNotEmpty)
            'Attachments': <Object?>[
              for (final attachment in message.attachments)
                <String, Object?>{
                  'Name': attachment.filename,
                  'Content': base64Encode(attachment.bytes),
                  'ContentType': attachment.contentType,
                },
            ],
          if (dvMailWireHeaders(message) case final wire when wire.isNotEmpty)
            'Headers': <Object?>[
              for (final entry in wire.entries)
                <String, Object?>{'Name': entry.key, 'Value': entry.value},
            ],
        })),
      );
}

/// Sends through an SMTP server.
///
/// Unlike the HTTP providers this speaks the SMTP protocol over a raw socket,
/// so it is unavailable on web; constructing a connection there throws with the
/// HTTP alternatives named. STARTTLS is used automatically when the server
/// advertises it and the connection is not already secure.
class SmtpMailProvider implements DVMailProvider {
  final DVSmtpClient client;

  SmtpMailProvider({
    required String host,
    int port = 587,
    bool secure = false,
    String? username,
    String? password,
    String clientName = 'dartvel',
    DVSmtpConnect connect = dvConnectSmtp,
  }) : client = DVSmtpClient(
          host: host,
          port: port,
          secure: secure,
          username: username,
          password: password,
          clientName: clientName,
          connect: connect,
        );

  @override
  Future<void> send(DVMailMessage message) async {
    if (message.to.isEmpty) {
      throw ArgumentError.value(
        message.to,
        'to',
        'A mail message needs at least one recipient.',
      );
    }
    await client.send(
      envelopeFrom: message.from.email,
      // A blind copy is a recipient of the envelope and of nothing else: no
      // header names it, or every recipient would learn who else got it.
      recipients: <String>[
        for (final address in <DVMailAddress>[...message.to, ...message.cc, ...message.bcc])
          address.email,
      ],
      fromHeader: DVHttpMailProvider.formatAddress(message.from),
      toHeaders: <String>[
        for (final address in message.to)
          DVHttpMailProvider.formatAddress(address),
      ],
      ccHeaders: <String>[
        for (final address in message.cc) DVHttpMailProvider.formatAddress(address),
      ],
      replyToHeader: message.replyTo == null
          ? null
          : DVHttpMailProvider.formatAddress(message.replyTo!),
      subject: message.subject,
      text: message.text,
      html: message.html,
      headers: dvMailWireHeaders(message),
      attachments: message.attachments,
    );
  }
}

/// Amazon SES v2, signed with AWS Signature Version 4.
///
/// SES has no API-key auth, so this signs each request with the account's
/// credentials. Temporary credentials work too: a session token is included in
/// the signature when present.
class SesMailProvider extends DVHttpMailProvider {
  final DVAwsCredentials credentials;
  final String region;

  /// Injectable clock. SigV4 signatures are time-bound, so tests pin it.
  final DateTime Function() now;

  SesMailProvider({
    required this.credentials,
    required this.region,
    Uri? baseUrl,
    DateTime Function()? now,
    super.transport = dvSendHttpRequest,
  })  : now = now ?? DateTime.now,
        super(
          apiKey: '',
          baseUrl: baseUrl ?? Uri.https('email.$region.amazonaws.com'),
        );

  @override
  String get providerName => 'ses';

  @override
  DVHttpRequest buildRequest(DVMailMessage message) {
    final url = baseUrl.replace(path: '/v2/email/outbound-emails');
    // SES v2 takes custom headers on Simple content as a Name/Value list. This
    // provider built its payload without them, so a header set on a message
    // survived five providers and vanished on the sixth. SES accepts the
    // request either way, so the only symptom was a header missing from mail
    // nobody inspects.
    final wire = dvMailWireHeaders(message);
    final body = utf8.encode(jsonEncode(<String, Object?>{
      'FromEmailAddress': DVHttpMailProvider.formatAddress(message.from),
      'Destination': <String, Object?>{
        // The full RFC 5322 form, which SES v2 accepts here. Sending the bare
        // mailbox dropped every recipient display name on this provider and
        // no other, so the same code produced named recipients on five
        // providers and unnamed ones on the sixth.
        'ToAddresses': <String>[
          for (final address in message.to)
            DVHttpMailProvider.formatAddress(address),
        ],
        if (message.cc.isNotEmpty)
          'CcAddresses': <String>[
            for (final address in message.cc) DVHttpMailProvider.formatAddress(address),
          ],
        if (message.bcc.isNotEmpty)
          'BccAddresses': <String>[
            for (final address in message.bcc) DVHttpMailProvider.formatAddress(address),
          ],
      },
      if (message.replyTo case final replyTo?)
        'ReplyToAddresses': <String>[DVHttpMailProvider.formatAddress(replyTo)],
      'Content': <String, Object?>{
        'Simple': <String, Object?>{
          'Subject': <String, Object?>{'Data': message.subject},
          'Body': <String, Object?>{
            'Text': <String, Object?>{'Data': message.text},
            if (message.html != null)
              'Html': <String, Object?>{'Data': message.html},
          },
          if (wire.isNotEmpty)
            'Headers': <Object?>[
              for (final entry in wire.entries)
                <String, Object?>{'Name': entry.key, 'Value': entry.value},
            ],
          if (message.attachments.isNotEmpty)
            'Attachments': <Object?>[
              for (final attachment in message.attachments)
                <String, Object?>{
                  'FileName': attachment.filename,
                  'ContentType': attachment.contentType,
                  'ContentDisposition': 'ATTACHMENT',
                  // A blob in SES's JSON protocol is base64.
                  'RawContent': base64Encode(attachment.bytes),
                },
            ],
        },
      },
    }));

    const baseHeaders = <String, String>{'content-type': 'application/json'};
    return DVHttpRequest(
      url: url,
      headers: <String, String>{
        ...baseHeaders,
        ...DVAwsSigV4.signedHeaders(
          method: 'POST',
          url: url,
          headers: baseHeaders,
          body: body,
          credentials: credentials,
          region: region,
          service: 'ses',
          timestamp: now(),
        ),
      },
      body: body,
    );
  }
}

/// Mailgun messages API. Unlike the others this is form-encoded, and it
/// authenticates with HTTP Basic using the literal user name `api`.
class MailgunMailProvider extends DVHttpMailProvider {
  final String domain;

  MailgunMailProvider({
    required super.apiKey,
    required this.domain,
    Uri? baseUrl,
    super.transport = dvSendHttpRequest,
  }) : super(baseUrl: baseUrl ?? Uri.https('api.mailgun.net'));

  @override
  String get providerName => 'mailgun';

  @override
  DVHttpRequest buildRequest(DVMailMessage message) {
    final credentials = base64Encode(utf8.encode('api:$apiKey'));
    final fields = <(String, String)>[
      ('from', DVHttpMailProvider.formatAddress(message.from)),
      for (final address in message.to)
        ('to', DVHttpMailProvider.formatAddress(address)),
      for (final address in message.cc)
        ('cc', DVHttpMailProvider.formatAddress(address)),
      for (final address in message.bcc)
        ('bcc', DVHttpMailProvider.formatAddress(address)),
      ('subject', message.subject),
      ('text', message.text),
      if (message.html != null) ('html', message.html!),
      if (message.replyTo case final replyTo?)
        ('h:Reply-To', DVHttpMailProvider.formatAddress(replyTo)),
      for (final entry in dvMailWireHeaders(message).entries)
        ('h:${entry.key}', entry.value),
    ];
    final url = baseUrl.replace(path: '/v3/$domain/messages');
    if (message.attachments.isEmpty) {
      return DVHttpRequest(
        url: url,
        headers: <String, String>{
          'content-type': 'application/x-www-form-urlencoded',
          'authorization': 'Basic $credentials',
        },
        body: dvEncodeFormBody(fields),
      );
    }
    // A file cannot travel form-encoded; Mailgun takes attachments as
    // multipart/form-data parts named `attachment`.
    // The random part is two 16-bit draws: `1 << 32` is 0 on the web.
    final boundary = 'dartvel-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-'
        '${math.Random.secure().nextInt(0x10000).toRadixString(36)}'
        '${math.Random.secure().nextInt(0x10000).toRadixString(36)}';
    final body = BytesBuilder(copy: false);
    void add(String text) => body.add(utf8.encode(text));
    for (final (name, value) in fields) {
      add('--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n');
    }
    for (final attachment in message.attachments) {
      add('--$boundary\r\nContent-Disposition: form-data; name="attachment"; '
          'filename="${attachment.filename}"\r\nContent-Type: ${attachment.contentType}\r\n\r\n');
      body.add(attachment.bytes);
      add('\r\n');
    }
    add('--$boundary--\r\n');
    return DVHttpRequest(
      url: url,
      headers: <String, String>{
        'content-type': 'multipart/form-data; boundary=$boundary',
        'authorization': 'Basic $credentials',
      },
      body: body.takeBytes(),
    );
  }
}

class DVMemoryMailProvider implements DVMailProvider {
  final List<DVMailMessage> sent = <DVMailMessage>[];

  @override
  Future<void> send(DVMailMessage message) async {
    sent.add(message);
  }
}

class DVNotificationMail {
  static DVMailProvider? _provider;

  const DVNotificationMail();

  void useProvider(DVMailProvider provider) {
    _provider = provider;
  }

  /// The provider mail goes through, or null when none is registered. Studio's
  /// outbox reads it: only an in-memory provider keeps a record to list.
  DVMailProvider? get provider => _provider;

  /// Whether a message sent now has somewhere to go: a registered provider,
  /// or a preview capturing mail. Something that would otherwise report
  /// sending a message asks this first, rather than learning from a throw
  /// after it already promised the person a mail.
  bool get isConfigured => _provider != null || DVPreviewOutbound.isActive;

  Future<void> send(DVMailMessage message) {
    // A preview captures before a provider is even looked up, so the
    // application's real provider -- registered before or after the preview
    // started -- is never handed a message from one (Branch deployments,
    // DV-PREVIEW-006).
    if (DVPreviewOutbound.isActive) return DVPreviewOutbound.captureMail(message);
    final provider = _provider;
    if (provider == null) {
      throw StateError(
        'No mail provider registered. Configure SMTP, a hosted mail provider, or an explicit local/test provider.',
      );
    }
    return provider.send(message);
  }
}

enum DVNotificationChannel {
  inApp,
  email,
  push,
  sms,
  webPush,
}

enum DVNotificationProviderKind {
  firebase,
  apns,
  webPush,
  sms,
  windows,
  macos,
  linux,
  tizen,
  webos,
  local,
}

class DVNotificationMessage {
  final String title;
  final String body;
  final Map<String, String> data;
  final List<DVNotificationChannel> channels;

  /// The one-time code this message carries (`DV.Auth.code()`), or null.
  ///
  /// Sent by text, it ends the message with the lines that let the phone and
  /// the browser fill the code in by themselves: `@<host> #<code>` for this
  /// site's -- or this tenant's -- address, and the Android app hash when
  /// `dartvel.smsCode` names one. See [DVSmsCode]. [body] stays what the
  /// person reads; the code is usually in it too.
  final String? oneTimeCode;

  const DVNotificationMessage({
    required this.title,
    required this.body,
    this.data = const <String, String>{},
    this.channels = const <DVNotificationChannel>[DVNotificationChannel.inApp],
    this.oneTimeCode,
  });
}

abstract class DVNotificationProvider {
  DVNotificationProviderKind get kind;
  Future<void> send(String recipient, DVNotificationMessage message);
}

class DVSentNotification {
  final String recipient;
  final DVNotificationMessage message;

  const DVSentNotification({
    required this.recipient,
    required this.message,
  });
}

/// Supplies a short-lived OAuth2 access token for a push service.
///
/// Fetched per send so an expired token is never reused. Most applications
/// do not write one: [FirebasePushProvider.fromSecrets] mints tokens from the
/// service account in Secrets ([DVGoogleAccessTokens]).
typedef DVAccessTokenSupplier = Future<String> Function();

/// Firebase Cloud Messaging, HTTP v1.
///
/// The recipient is an FCM registration token. A stale token surfaces as a
/// [DVPushProviderException] whose [DVPushProviderException.isUnregisteredToken]
/// is true, which is the signal to drop it rather than retry.
///
/// [FirebasePushProvider.fromSecrets] is the usual way to build one: the
/// service-account key file in the `FCM_SERVICE_ACCOUNT_JSON` secret is the
/// only credential. [sendTopic] reaches every device subscribed to a topic and
/// [sendData] sends a data-only message the app handles itself.
class FirebasePushProvider implements DVNotificationProvider {
  final String projectId;
  final DVAccessTokenSupplier accessToken;
  final Uri baseUrl;
  final DVHttpSend transport;
  final FirebasePushOptions options;

  /// Called when FCM answers 401, before one retry with a fresh token. Drop
  /// the cached token here; [FirebasePushProvider.fromSecrets] does.
  final Future<void> Function()? onUnauthorized;

  FirebasePushProvider({
    required this.projectId,
    required this.accessToken,
    Uri? baseUrl,
    this.transport = dvSendHttpRequest,
    this.options = const FirebasePushOptions(),
    this.onUnauthorized,
  }) : baseUrl = baseUrl ?? Uri.https('fcm.googleapis.com');

  /// A provider whose credentials are the service account in the
  /// `FCM_SERVICE_ACCOUNT_JSON` secret. The private key is read through
  /// [DVSecrets], so it is redacted from logs, and is not part of any error.
  factory FirebasePushProvider.fromSecrets({
    DVHttpSend transport = dvSendHttpRequest,
    FirebasePushOptions options = const FirebasePushOptions(),
    Uri? baseUrl,
    DateTime Function()? clock,
  }) {
    final DVGoogleServiceAccount account = DVGoogleServiceAccount.fromSecrets();
    final DVGoogleAccessTokens tokens = DVGoogleAccessTokens(
      account: account,
      transport: transport,
      clock: clock,
    );
    return FirebasePushProvider(
      projectId: account.projectId,
      accessToken: tokens.call,
      onUnauthorized: () async => tokens.invalidate(),
      transport: transport,
      options: options,
      baseUrl: baseUrl,
    );
  }

  @override
  DVNotificationProviderKind get kind => DVNotificationProviderKind.firebase;

  @override
  Future<void> send(String recipient, DVNotificationMessage message) async {
    if (recipient.trim().isEmpty) {
      throw ArgumentError.value(
        recipient,
        'recipient',
        'A push notification needs an FCM registration token.',
      );
    }
    await _post(<String, Object?>{
      'token': recipient,
      ..._notificationBlock(message),
    });
  }

  /// Sends [message] to every device subscribed to [topic].
  Future<void> sendTopic(String topic, DVNotificationMessage message) async {
    await _post(<String, Object?>{
      'topic': _topicName(topic),
      ..._notificationBlock(message),
    });
  }

  /// Sends a data-only message to [token]: no notification is shown, the app
  /// receives [data] and decides. [highPriority] wakes a sleeping device, at a
  /// battery cost, so it is opt-in.
  Future<void> sendData(
    String token,
    Map<String, String> data, {
    bool highPriority = false,
  }) async {
    if (token.trim().isEmpty) {
      throw ArgumentError.value(token, 'token',
          'A push message needs an FCM registration token.');
    }
    _checkDataKeys(data);
    await _post(<String, Object?>{
      'token': token,
      'data': data,
      ..._androidBlock(forcePriority: highPriority ? 'high' : null),
    });
  }

  static final RegExp _topicShape = RegExp(r'^[a-zA-Z0-9\-_.~%]+$');

  static String _topicName(String topic) {
    final String name =
        topic.startsWith('/topics/') ? topic.substring('/topics/'.length) : topic;
    if (!_topicShape.hasMatch(name)) {
      throw ArgumentError.value(topic, 'topic',
          'An FCM topic matches [a-zA-Z0-9-_.~%]+.');
    }
    return name;
  }

  static void _checkDataKeys(Map<String, String> data) {
    for (final String key in data.keys) {
      if (key == 'from' || key.startsWith('gcm') || key.startsWith('google')) {
        throw ArgumentError.value(key, 'data',
            'FCM reserves "from" and any key starting with "gcm" or "google".');
      }
    }
  }

  Map<String, Object?> _notificationBlock(DVNotificationMessage message) {
    _checkDataKeys(message.data);
    return <String, Object?>{
      'notification': <String, Object?>{
        'title': message.title,
        'body': message.body,
      },
      if (message.data.isNotEmpty) 'data': message.data,
      ..._androidBlock(),
    };
  }

  Map<String, Object?> _androidBlock({String? forcePriority}) {
    final String? priority = forcePriority ?? options.androidPriority?.name;
    if (priority == null && !options.hasAndroidOptions) {
      return const <String, Object?>{};
    }
    return <String, Object?>{
      'android': <String, Object?>{
        if (priority != null) 'priority': priority,
        if (options.timeToLive != null) 'ttl': '${options.timeToLive!.inSeconds}s',
        if (options.collapseKey != null) 'collapse_key': options.collapseKey,
        if (options.androidChannelId != null)
          'notification': <String, Object?>{'channel_id': options.androidChannelId},
      },
    };
  }

  Future<void> _post(Map<String, Object?> message) async {
    final List<int> body = utf8.encode(jsonEncode(<String, Object?>{
      'message': message,
      if (options.dryRun) 'validate_only': true,
    }));

    Future<DVHttpResponse> attempt() async {
      final String token = await accessToken();
      return transport(
        DVHttpRequest(
          url: baseUrl.replace(path: '/v1/projects/$projectId/messages:send'),
          headers: <String, String>{
            'content-type': 'application/json',
            'authorization': 'Bearer $token',
          },
          body: body,
        ),
      );
    }

    DVHttpResponse response = await attempt();
    final Future<void> Function()? refresh = onUnauthorized;
    if (response.statusCode == 401 && refresh != null) {
      // The cached token was refused: drop it and try once with a new one. A
      // second 401 is a credentials problem, reported rather than looped on.
      await refresh();
      response = await attempt();
    }

    if (!response.isSuccess) {
      final String? errorCode = dvFcmErrorCode(response.body);
      throw DVPushProviderException(
        'firebase',
        dvFcmFailureReason(errorCode, response.statusCode),
        statusCode: response.statusCode,
        responseBody: response.body,
        errorCode: errorCode,
      );
    }
  }
}

/// Which APNS environment a device token belongs to.
///
/// A token minted by a development build is not valid in production and vice
/// versa, and the failure is a `BadDeviceToken` that says nothing about which
/// half is wrong — so this is explicit rather than inferred.
enum ApnsEnvironment {
  production('api.push.apple.com'),
  sandbox('api.sandbox.push.apple.com');

  const ApnsEnvironment(this.host);

  final String host;
}

/// What kind of notification is being delivered.
///
/// Required by APNS on iOS 13 and later, and rejected outright when it does
/// not match the payload — a `background` push carrying an alert is an error,
/// not a warning.
enum ApnsPushType {
  alert,
  background,
  location,
  voip,
  complication,
  fileprovider,
  mdm,
  liveactivity,
  pushtotalk;

  String get wireName => name;
}

/// Apple Push Notification service.
///
/// The recipient is the hex device token. Delivery is **HTTP/2 only** — Apple
/// operates no HTTP/1.1 endpoint — which is why this provider pins
/// [DVHttpProtocolChain.http2Only] rather than accepting the default chain. A
/// silent downgrade would surface as a connection error that could not explain
/// itself.
///
/// Authorization is a bearer JWT signed with ES256 over an Apple `.p8` key.
/// Signing that needs an ECDSA implementation Dartvel does not bundle, so the
/// token comes from the application's own credentials layer and is fetched per
/// send — the same arrangement [FirebasePushProvider] uses, and for the same
/// reason. Apple accepts a token for one hour and refuses one older than that,
/// so a supplier that caches should refresh well inside the hour.
class ApnsPushProvider implements DVNotificationProvider {
  /// The app's bundle identifier, sent as `apns-topic`.
  final String topic;

  /// Supplies the bearer JWT.
  final DVAccessTokenSupplier accessToken;

  final ApnsEnvironment environment;

  final ApnsPushType pushType;

  /// 10 delivers immediately; 5 lets the device batch for power. APNS requires
  /// 5 for a `background` push and rejects 10.
  final int priority;

  final DVHttpSend transport;

  ApnsPushProvider({
    required this.topic,
    required this.accessToken,
    this.environment = ApnsEnvironment.production,
    this.pushType = ApnsPushType.alert,
    int? priority,
    this.transport = dvSendHttpRequest,
  }) : priority = priority ??
            (pushType == ApnsPushType.background ? 5 : 10);

  @override
  DVNotificationProviderKind get kind => DVNotificationProviderKind.apns;

  /// The APNS payload for [message].
  ///
  /// Custom data goes at the top level, as a sibling of `aps` — nesting it
  /// inside `aps` is the usual mistake, and Apple silently ignores unknown
  /// keys there rather than reporting them.
  Map<String, Object?> buildPayload(DVNotificationMessage message) {
    return <String, Object?>{
      'aps': <String, Object?>{
        if (pushType == ApnsPushType.background)
          'content-available': 1
        else
          'alert': <String, Object?>{
            'title': message.title,
            'body': message.body,
          },
      },
      ...message.data,
    };
  }

  @override
  Future<void> send(String recipient, DVNotificationMessage message) async {
    final deviceToken = recipient.trim();
    if (deviceToken.isEmpty) {
      throw ArgumentError.value(
        recipient,
        'recipient',
        'An APNS notification needs a device token.',
      );
    }

    final token = await accessToken();
    final response = await transport(
      DVHttpRequest(
        url: Uri.https(environment.host, '/3/device/$deviceToken'),
        headers: <String, String>{
          'content-type': 'application/json',
          'authorization': 'bearer $token',
          'apns-topic': topic,
          'apns-push-type': pushType.wireName,
          'apns-priority': '$priority',
        },
        body: utf8.encode(jsonEncode(buildPayload(message))),
        // Apple runs no HTTP/1.1 endpoint. Falling back would fail at a layer
        // that cannot say why.
        protocols: DVHttpProtocolChain.http2Only,
      ),
    );

    if (!response.isSuccess) {
      throw DVPushProviderException(
        'apns',
        apnsFailureReason(response),
        statusCode: response.statusCode,
        responseBody: response.body,
      );
    }
  }
}

/// A readable explanation for an APNS rejection.
///
/// Apple answers failures with `{"reason": "BadDeviceToken"}` and nothing else,
/// which is precise and unhelpful in a log. The few reasons that mean something
/// an operator should act on are spelled out; the rest are passed through so a
/// new one is never swallowed.
String apnsFailureReason(DVHttpResponse response) {
  final data = response.data;
  final reason = data is Map ? data['reason'] : null;
  if (reason is! String || reason.isEmpty) {
    return 'The push service rejected the notification.';
  }
  return switch (reason) {
    'BadDeviceToken' =>
      'BadDeviceToken: the token is malformed, or belongs to the other APNS '
          'environment than the one configured.',
    'Unregistered' =>
      'Unregistered: the app was uninstalled or the token expired. Stop '
          'sending to it.',
    'TopicDisallowed' =>
      'TopicDisallowed: apns-topic does not match the key\'s app.',
    'ExpiredProviderToken' =>
      'ExpiredProviderToken: the bearer JWT is older than one hour.',
    'InvalidProviderToken' =>
      'InvalidProviderToken: the JWT signature or key id was rejected.',
    'PayloadTooLarge' =>
      'PayloadTooLarge: APNS caps a payload at 4KB (5KB for VoIP).',
    _ => reason,
  };
}

/// Web Push, per RFC 8291 (encryption) and RFC 8292 (VAPID).
///
/// The recipient is the browser subscription as JSON, exactly as
/// `PushManager.subscribe()` produced it. It is not a token that can be posted
/// to: the push service is untrusted infrastructure that never sees the
/// plaintext, so the payload is encrypted to a key only the subscribing user
/// agent holds, and the request is signed so the service knows which
/// application server is sending.
///
/// Both halves already exist as [DVWebPush] and [DVWebPushVapid]; this is what
/// puts them on the wire together. Neither is optional — an unencrypted body
/// is a protocol error rather than a degraded mode, and an unsigned POST is
/// refused because anyone who learned the endpoint could otherwise send to it.
class WebPushProvider implements DVNotificationProvider {
  /// The application server's identity key. **Stable across sends**: it is the
  /// public half of this pair that the browser pinned at subscribe time, so
  /// rotating it invalidates every existing subscription.
  final DVWebPushKeyPair vapidKeys;

  /// A `mailto:` or `https:` contact for whoever operates this server. Push
  /// services require one so they can report abuse to a human.
  final String subject;

  /// How long a message may wait if the device is offline.
  final Duration timeToLive;

  final DVHttpSend transport;

  WebPushProvider({
    required this.vapidKeys,
    required this.subject,
    this.timeToLive = const Duration(hours: 24),
    this.transport = dvSendHttpRequest,
  });

  /// A provider whose VAPID identity is in Secrets: `VAPID_PRIVATE_KEY`, the
  /// 32-byte private scalar as unpadded base64url (what `web-push
  /// generate-vapid-keys` prints), and `VAPID_SUBJECT`, the `mailto:` or
  /// `https:` contact. The public key is derived from the private one, so the
  /// two cannot disagree; hand [vapidPublicKey] to the browser.
  factory WebPushProvider.fromSecrets({
    Duration timeToLive = const Duration(hours: 24),
    DVHttpSend transport = dvSendHttpRequest,
  }) {
    const secrets = DVSecrets();
    final Uint8List privateKey =
        dvWebPushBase64Decode(secrets.get('VAPID_PRIVATE_KEY').trim());
    return WebPushProvider(
      vapidKeys: DVWebPushKeyPair.fromPrivateKey(privateKey),
      subject: secrets.get('VAPID_SUBJECT').trim(),
      timeToLive: timeToLive,
      transport: transport,
    );
  }

  /// The public half of the identity key as unpadded base64url: the
  /// `applicationServerKey` the browser subscribes with. Not a secret.
  String get vapidPublicKey => dvWebPushBase64Encode(vapidKeys.publicKey);

  @override
  DVNotificationProviderKind get kind => DVNotificationProviderKind.webPush;

  /// The payload a service worker receives in its `push` event.
  Map<String, Object?> buildPayload(DVNotificationMessage message) =>
      <String, Object?>{
        'title': message.title,
        'body': message.body,
        if (message.data.isNotEmpty) 'data': message.data,
      };

  @override
  Future<void> send(String recipient, DVNotificationMessage message) async {
    final subscription = _parseSubscription(recipient);

    // A fresh key pair per message, which is what stops one recovered key
    // from opening every message ever sent. Distinct from the VAPID pair,
    // which must stay stable — conflating them is the mistake that silently
    // breaks every subscription on the next send.
    final encrypted = DVWebPush.encrypt(
      subscription: subscription,
      payload: utf8.encode(jsonEncode(buildPayload(message))),
    );

    final response = await transport(
      DVHttpRequest(
        url: Uri.parse(subscription.endpoint),
        headers: <String, String>{
          ...encrypted.headers,
          'authorization': DVWebPushVapid.authorizationHeader(
            endpoint: subscription.endpoint,
            keyPair: vapidKeys,
            subject: subject,
          ),
          'ttl': '${timeToLive.inSeconds}',
        },
        body: encrypted.body,
      ),
    );

    if (!response.isSuccess) {
      throw DVPushProviderException(
        'webPush',
        webPushFailureReason(response),
        statusCode: response.statusCode,
        responseBody: response.body,
      );
    }
  }

  DVWebPushSubscription _parseSubscription(String recipient) {
    if (recipient.trim().isEmpty) {
      throw ArgumentError.value(
        recipient,
        'recipient',
        'A Web Push notification needs the browser subscription JSON.',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(recipient);
    } on FormatException catch (error) {
      throw ArgumentError.value(
        recipient,
        'recipient',
        'A Web Push recipient is the subscription JSON from '
            'PushManager.subscribe(): $error',
      );
    }
    if (decoded is! Map<String, Object?>) {
      throw ArgumentError.value(
        recipient,
        'recipient',
        'A Web Push subscription is a JSON object.',
      );
    }
    return DVWebPushSubscription.fromJson(decoded);
  }
}

/// A readable explanation for a push service rejection.
///
/// Push services answer with a status and little else, and the statuses that
/// matter mean different things here than they do elsewhere — a 410 is not a
/// missing page, it is an instruction to stop sending to this subscription
/// forever.
String webPushFailureReason(DVHttpResponse response) {
  return switch (response.statusCode) {
    404 || 410 =>
      'The subscription is gone: the user revoked permission or cleared site '
          'data. Delete it rather than retrying.',
    413 =>
      'Payload too large. A push service guarantees only 4KB of encrypted '
          'payload.',
    429 => 'Rate limited by the push service. Honour Retry-After.',
    401 || 403 =>
      'VAPID rejected: the signature, the subject, or the key does not match '
          'the one the browser subscribed with.',
    _ => 'The push service rejected the notification.',
  };
}

/// Twilio SMS.
///
/// The recipient is the destination number in E.164 form (`+15551234567`).
/// [DVNotificationMessage] carries a title and a body; SMS has no title, so a
/// non-empty title is prefixed on its own line rather than dropped.
class TwilioSmsProvider implements DVNotificationProvider {
  final String accountSid;
  final String authToken;

  /// The sending number, in E.164 form.
  final String? fromNumber;

  /// A Twilio Messaging Service, used instead of a single sending number.
  final String? messagingServiceSid;

  final Uri baseUrl;
  final DVHttpSend transport;

  TwilioSmsProvider({
    required this.accountSid,
    required this.authToken,
    this.fromNumber,
    this.messagingServiceSid,
    Uri? baseUrl,
    this.transport = dvSendHttpRequest,
  }) : baseUrl = baseUrl ?? Uri.https('api.twilio.com') {
    if ((fromNumber == null) == (messagingServiceSid == null)) {
      throw ArgumentError(
        'Provide exactly one of fromNumber or messagingServiceSid.',
      );
    }
  }

  @override
  DVNotificationProviderKind get kind => DVNotificationProviderKind.sms;

  @override
  Future<void> send(String recipient, DVNotificationMessage message) async {
    if (recipient.trim().isEmpty) {
      throw ArgumentError.value(
        recipient,
        'recipient',
        'An SMS needs a destination number.',
      );
    }

    final credentials = base64Encode(utf8.encode('$accountSid:$authToken'));
    final response = await transport(DVHttpRequest(
      url: baseUrl.replace(
        path: '/2010-04-01/Accounts/$accountSid/Messages.json',
      ),
      headers: <String, String>{
        'content-type': 'application/x-www-form-urlencoded',
        'accept': 'application/json',
        'authorization': 'Basic $credentials',
      },
      body: dvEncodeFormBody(<(String, String)>[
        ('To', recipient.trim()),
        if (fromNumber case final from?) ('From', from),
        if (messagingServiceSid case final service?)
          ('MessagingServiceSid', service),
        ('Body', smsBody(message)),
      ]),
    ));

    if (!response.isSuccess) {
      throw DVPushProviderException(
        'twilio',
        _describe(response.body),
        statusCode: response.statusCode,
        responseBody: response.body,
      );
    }
  }

  /// SMS has no subject line, so a title becomes the first line. A message
  /// carrying a [DVNotificationMessage.oneTimeCode] ends with the lines
  /// [DVSmsCode.text] writes, bound to [DVSmsCode.siteHost].
  static String smsBody(DVNotificationMessage message) {
    final String said = message.title.trim().isEmpty
        ? message.body
        : '${message.title}\n${message.body}';
    final String? code = message.oneTimeCode;
    return code == null ? said : DVSmsCode.text(code, message: said, host: DVSmsCode.siteHost);
  }

  static String _describe(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, Object?> && decoded['message'] is String) {
        final code = decoded['code'];
        return code == null
            ? decoded['message']! as String
            : '${decoded['message']} (Twilio code $code)';
      }
    } on FormatException {
      // Fall through to the generic message below.
    }
    return 'Twilio rejected the message.';
  }
}

class DVMemoryNotificationProvider implements DVNotificationProvider {
  final List<DVSentNotification> sent = <DVSentNotification>[];

  @override
  DVNotificationProviderKind get kind => DVNotificationProviderKind.local;

  @override
  Future<void> send(String recipient, DVNotificationMessage message) async {
    sent.add(DVSentNotification(recipient: recipient, message: message));
  }
}

/// Where one recipient can be reached, per channel.
///
/// `DV.Notifications.send` takes a recipient id, because that is what
/// application code has. Every provider underneath takes something else: a
/// mailbox, an FCM registration token, a browser subscription, an E.164
/// number. This is the translation, and without it the id itself was handed
/// to whichever provider ran - which a push service accepts and then delivers
/// to nobody.
class DVNotificationRoutes {
  /// Where in-app records are filed. Defaults to the recipient id.
  final String? inApp;

  final DVMailAddress? email;

  /// Native push registration tokens. A recipient with three devices has
  /// three; sending to only the first is a notification two devices never get.
  final List<String> pushTokens;

  /// Browser subscriptions, each the JSON `PushManager.subscribe()` produced.
  final List<String> webPushSubscriptions;

  /// E.164, e.g. `+15551234567`.
  final String? sms;

  const DVNotificationRoutes({
    this.inApp,
    this.email,
    this.pushTokens = const <String>[],
    this.webPushSubscriptions = const <String>[],
    this.sms,
  });
}

/// A daily window during which interruptive channels stay quiet.
///
/// [utcOffset] is the recipient's, not the server's. A quiet-hours window read
/// in the server's clock is quiet hours for the server, which is nobody.
class DVQuietHours {
  /// Start of the window, as time since local midnight.
  final Duration from;

  /// End of the window, exclusive.
  final Duration to;

  final Duration utcOffset;

  const DVQuietHours({
    required this.from,
    required this.to,
    this.utcOffset = Duration.zero,
  });

  /// Whether [instant] falls inside the window.
  ///
  /// Windows that wrap midnight are the normal case - 22:00 to 07:00 is what
  /// anyone actually configures - and the obvious `from <= t && t < to`
  /// comparison is empty for every one of them. That reads as quiet hours
  /// being off, and the only symptom is a phone buzzing at 3am.
  bool covers(DateTime instant) {
    final local = instant.toUtc().add(utcOffset);
    final sinceMidnight = Duration(
      hours: local.hour,
      minutes: local.minute,
      seconds: local.second,
    );
    if (from <= to) return sinceMidnight >= from && sinceMidnight < to;
    return sinceMidnight >= from || sinceMidnight < to;
  }
}

/// What a recipient has asked to receive.
class DVNotificationPreferences {
  /// Channels this recipient has turned off.
  final Set<DVNotificationChannel> mutedChannels;

  final DVQuietHours? quietHours;

  /// Opted out of everything. Not an error to send to - the send simply
  /// delivers nothing and says so.
  final bool unsubscribed;

  const DVNotificationPreferences({
    this.mutedChannels = const <DVNotificationChannel>{},
    this.quietHours,
    this.unsubscribed = false,
  });
}

/// What happened on one channel.
enum DVNotificationOutcome {
  delivered,

  /// No provider is registered for the channel, or the channel needs
  /// configuration the application has not supplied.
  notConfigured,

  /// The provider exists, but this recipient has no address for it.
  noRoute,

  /// Suppressed by the recipient's preferences.
  muted,

  /// Held because the recipient is inside their quiet hours.
  quietHours,

  /// The provider was called and rejected or failed.
  failed,
}

/// One channel's result, including the ones that went nowhere.
class DVNotificationAttempt {
  final DVNotificationChannel channel;

  /// Which provider ran. Null when the channel never reached one, and for
  /// email, which goes through the mail provider rather than the notification
  /// provider registry.
  final DVNotificationProviderKind? provider;

  final DVNotificationOutcome outcome;
  final Object? error;

  const DVNotificationAttempt({
    required this.channel,
    required this.outcome,
    this.provider,
    this.error,
  });

  @override
  String toString() => provider == null
      ? '${channel.name}: ${outcome.name}'
      : '${channel.name} via ${provider!.name}: ${outcome.name}';
}

/// Everything one `send` did, per channel.
class DVNotificationDelivery {
  final String recipient;
  final List<DVNotificationAttempt> attempts;

  const DVNotificationDelivery({
    required this.recipient,
    required this.attempts,
  });

  Set<DVNotificationChannel> get delivered => <DVNotificationChannel>{
        for (final attempt in attempts)
          if (attempt.outcome == DVNotificationOutcome.delivered)
            attempt.channel,
      };

  /// True when nothing reached the recipient on any channel.
  bool get isSilent => delivered.isEmpty;
}

/// Resolves a recipient id to the addresses its channels need.
typedef DVNotificationRouteResolver = Future<DVNotificationRoutes> Function(
  String recipient,
);

/// Resolves a recipient id to what they have asked to receive.
typedef DVNotificationPreferenceResolver
    = Future<DVNotificationPreferences> Function(String recipient);

class DVNotificationsService {
  static final Map<DVNotificationProviderKind, DVNotificationProvider>
      _providers = {};

  static DVNotificationRouteResolver? _routes;
  static DVNotificationPreferenceResolver? _preferences;
  static DVMailAddress? _mailSender;

  const DVNotificationsService();

  DVNotificationMail get mail => const DVNotificationMail();

  void register(DVNotificationProvider provider) {
    _providers[provider.kind] = provider;
  }

  /// The providers registered, by kind. Studio's outbox reads them: only an
  /// in-memory provider keeps a record to list.
  Map<DVNotificationProviderKind, DVNotificationProvider> get providers =>
      Map<DVNotificationProviderKind, DVNotificationProvider>.unmodifiable(_providers);

  /// Where each recipient can be reached.
  void useRoutes(DVNotificationRouteResolver resolver) {
    _routes = resolver;
  }

  /// What each recipient has asked to receive.
  void usePreferences(DVNotificationPreferenceResolver resolver) {
    _preferences = resolver;
  }

  /// The `From` on mail sent through the email channel.
  ///
  /// Required rather than guessed: a plausible default sender is a domain the
  /// application does not control, so the mail is delivered to spam by
  /// everyone who checks SPF and to nobody by everyone who checks DMARC.
  void useMailSender(DVMailAddress sender) {
    _mailSender = sender;
  }

  /// The configured `From`, or null when [useMailSender] was never called.
  DVMailAddress? get mailSender => _mailSender;

  /// Forgets the routing configuration. For tests.
  void resetRouting() {
    _routes = null;
    _preferences = null;
    _mailSender = null;
  }

  /// The channels this process could deliver on right now.
  Set<DVNotificationChannel> get availableChannels => <DVNotificationChannel>{
        for (final channel in DVNotificationChannel.values)
          if (channel == DVNotificationChannel.email
              ? _mailSender != null
              : _candidateKinds(channel)
                  .any((DVNotificationProviderKind k) =>
                      _providers.containsKey(k)))
            channel,
      };

  /// Sends [message] to [recipient] on the channels it asks for.
  ///
  /// This used to take one provider kind and ignore `message.channels`
  /// entirely, so the spec's own three-channel example delivered to the local
  /// in-app provider and reported success. Each channel now resolves its own
  /// provider and its own address for this recipient, and every channel's
  /// result comes back - including the ones that were suppressed, which is the
  /// difference between a notification that was withheld and one that was lost.
  ///
  /// Pass [provider] to bypass routing entirely and send through one named
  /// provider, which is what a test or a one-off admin push wants.
  ///
  /// Throws when every channel failed for a reason the application could fix -
  /// nothing registered, no address, a provider that rejected. A recipient who
  /// opted out, or whose quiet hours are in force, is not that: the send
  /// returns with those recorded.
  Future<DVNotificationDelivery> send(
    String recipient,
    DVNotificationMessage message, {
    DVNotificationProviderKind? provider,
    DVNotificationRoutes? routes,
    DVNotificationPreferences? preferences,
    DateTime? now,
  }) async {
    if (provider != null) {
      final selected = _providers[provider];
      if (selected == null) {
        throw StateError('No notification provider registered for $provider.');
      }
      if (DVPreviewOutbound.isActive) {
        await DVPreviewOutbound.captureNotification(recipient, message, provider);
      } else {
        await selected.send(recipient, message);
      }
      return DVNotificationDelivery(
        recipient: recipient,
        attempts: <DVNotificationAttempt>[
          for (final channel in message.channels)
            DVNotificationAttempt(
              channel: channel,
              provider: provider,
              outcome: DVNotificationOutcome.delivered,
            ),
        ],
      );
    }

    final resolvedRoutes =
        routes ?? await _routes?.call(recipient) ?? const DVNotificationRoutes();
    final resolvedPreferences = preferences ??
        await _preferences?.call(recipient) ??
        const DVNotificationPreferences();
    final instant = now ?? DateTime.now();

    final attempts = <DVNotificationAttempt>[];
    for (final channel in message.channels) {
      attempts.addAll(await _sendOn(
        channel: channel,
        recipient: recipient,
        message: message,
        routes: resolvedRoutes,
        preferences: resolvedPreferences,
        now: instant,
      ));
    }

    final delivery =
        DVNotificationDelivery(recipient: recipient, attempts: attempts);
    if (delivery.isSilent) {
      final broken = attempts
          .where((DVNotificationAttempt a) =>
              a.outcome == DVNotificationOutcome.notConfigured ||
              a.outcome == DVNotificationOutcome.noRoute ||
              a.outcome == DVNotificationOutcome.failed)
          .toList();
      if (broken.isNotEmpty) {
        throw StateError(
          'Notification to $recipient reached nobody: '
          '${broken.join('; ')}.',
        );
      }
    }
    return delivery;
  }

  /// Channels that interrupt, and so are the ones quiet hours are about.
  ///
  /// Email and in-app are excluded deliberately. Holding a push until morning
  /// delays a buzz; holding an email drops it, because nothing re-sends it
  /// when the window closes.
  static const Set<DVNotificationChannel> _interruptive =
      <DVNotificationChannel>{
    DVNotificationChannel.push,
    DVNotificationChannel.webPush,
    DVNotificationChannel.sms,
  };

  /// Which providers can carry [channel], best first.
  ///
  /// Web Push sits last under `push`: it is the fallback for a target with no
  /// native push provider, and for a native provider that failed.
  static List<DVNotificationProviderKind> _candidateKinds(
    DVNotificationChannel channel,
  ) =>
      switch (channel) {
        DVNotificationChannel.inApp => const <DVNotificationProviderKind>[
            DVNotificationProviderKind.local,
          ],
        DVNotificationChannel.push => const <DVNotificationProviderKind>[
            DVNotificationProviderKind.firebase,
            DVNotificationProviderKind.apns,
            DVNotificationProviderKind.windows,
            DVNotificationProviderKind.macos,
            DVNotificationProviderKind.linux,
            DVNotificationProviderKind.tizen,
            DVNotificationProviderKind.webos,
            DVNotificationProviderKind.webPush,
          ],
        DVNotificationChannel.webPush => const <DVNotificationProviderKind>[
            DVNotificationProviderKind.webPush,
          ],
        DVNotificationChannel.sms => const <DVNotificationProviderKind>[
            DVNotificationProviderKind.sms,
          ],
        DVNotificationChannel.email => const <DVNotificationProviderKind>[],
      };

  static List<String> _addressesFor(
    DVNotificationProviderKind kind,
    String recipient,
    DVNotificationRoutes routes,
  ) =>
      switch (kind) {
        DVNotificationProviderKind.local => <String>[
            routes.inApp ?? recipient,
          ],
        DVNotificationProviderKind.webPush => routes.webPushSubscriptions,
        DVNotificationProviderKind.sms =>
          routes.sms == null ? const <String>[] : <String>[routes.sms!],
        _ => routes.pushTokens,
      };

  Future<List<DVNotificationAttempt>> _sendOn({
    required DVNotificationChannel channel,
    required String recipient,
    required DVNotificationMessage message,
    required DVNotificationRoutes routes,
    required DVNotificationPreferences preferences,
    required DateTime now,
  }) async {
    if (preferences.unsubscribed ||
        preferences.mutedChannels.contains(channel)) {
      return <DVNotificationAttempt>[
        DVNotificationAttempt(
          channel: channel,
          outcome: DVNotificationOutcome.muted,
        ),
      ];
    }

    final quiet = preferences.quietHours;
    if (quiet != null && _interruptive.contains(channel) && quiet.covers(now)) {
      return <DVNotificationAttempt>[
        DVNotificationAttempt(
          channel: channel,
          outcome: DVNotificationOutcome.quietHours,
        ),
      ];
    }

    if (channel == DVNotificationChannel.email) {
      return <DVNotificationAttempt>[
        await _sendEmail(message: message, routes: routes),
      ];
    }

    final attempts = <DVNotificationAttempt>[];
    var sawProvider = false;
    for (final kind in _candidateKinds(channel)) {
      final provider = _providers[kind];
      if (provider == null) continue;
      final addresses = _addressesFor(kind, recipient, routes);
      if (addresses.isEmpty) continue;
      sawProvider = true;

      Object? failure;
      var anyDelivered = false;
      for (final address in addresses) {
        try {
          if (DVPreviewOutbound.isActive) {
            await DVPreviewOutbound.captureNotification(address, message, kind);
          } else {
            await provider.send(address, message);
          }
          anyDelivered = true;
        } catch (error) {
          failure ??= error;
        }
      }

      if (anyDelivered) {
        attempts.add(DVNotificationAttempt(
          channel: channel,
          provider: kind,
          outcome: DVNotificationOutcome.delivered,
        ));
        return attempts;
      }

      // Recorded rather than swallowed, then the next candidate is tried. A
      // fallback that hides the first failure is how a broken push provider
      // stays broken for months.
      attempts.add(DVNotificationAttempt(
        channel: channel,
        provider: kind,
        outcome: DVNotificationOutcome.failed,
        error: failure,
      ));
      _countFailure(channel);
    }

    if (attempts.isEmpty) {
      attempts.add(DVNotificationAttempt(
        channel: channel,
        outcome: sawProvider
            ? DVNotificationOutcome.failed
            : _candidateKinds(channel)
                    .any((DVNotificationProviderKind k) =>
                        _providers.containsKey(k))
                ? DVNotificationOutcome.noRoute
                : DVNotificationOutcome.notConfigured,
      ));
    }
    return attempts;
  }

  Future<DVNotificationAttempt> _sendEmail({
    required DVNotificationMessage message,
    required DVNotificationRoutes routes,
  }) async {
    final to = routes.email;
    if (to == null) {
      return const DVNotificationAttempt(
        channel: DVNotificationChannel.email,
        outcome: DVNotificationOutcome.noRoute,
      );
    }
    final from = _mailSender;
    if (from == null) {
      return DVNotificationAttempt(
        channel: DVNotificationChannel.email,
        outcome: DVNotificationOutcome.notConfigured,
        error: StateError(
          'The email channel needs a sender. Call '
          'DV.Notifications.useMailSender(...) with an address the '
          'application is authorised to send from.',
        ),
      );
    }
    try {
      await const DVNotificationMail().send(DVMailMessage(
        from: from,
        to: <DVMailAddress>[to],
        subject: message.title,
        text: message.body,
      ));
      return const DVNotificationAttempt(
        channel: DVNotificationChannel.email,
        outcome: DVNotificationOutcome.delivered,
      );
    } catch (error) {
      _countFailure(DVNotificationChannel.email);
      return DVNotificationAttempt(
        channel: DVNotificationChannel.email,
        outcome: DVNotificationOutcome.failed,
        error: error,
      );
    }
  }

  /// Provider failures go where a scrape can see them. A fallback that works
  /// makes the primary's failure invisible in every other way.
  static void _countFailure(DVNotificationChannel channel) {
    DVObservability.metrics
        .counter(
          '${dvMetricPrefix}notification_failures_total',
          <String, String>{'channel': channel.name},
          'Notification sends a provider rejected or failed.',
        )
        .increment();
  }
}

/// One registered check, and what it can be asked with.
class _DVPolicyEntry {
  _DVPolicyEntry(this.check, this.accepts, this.signature, this.takesNoUser);

  final FutureOr<bool> Function(Object?, Object?) check;

  /// Whether the check can be called with no caller at all: its user
  /// parameter is nullable.
  final bool takesNoUser;

  /// Whether the check can be called with this caller and resource at all.
  final bool Function(Object? user, Object? resource) accepts;

  /// `(User, Order)`, for a refusal that has to say what the check takes.
  final String signature;

  /// A check that takes any caller and any resource, and decides itself.
  static _DVPolicyEntry untyped(
    FutureOr<bool> Function(Object? caller, Object? resource) check,
  ) =>
      _DVPolicyEntry(
        check,
        (Object? user, Object? resource) => true,
        '(Object?, Object?)',
        true,
      );

  static _DVPolicyEntry of<TUser, TResource>(
    DVPolicyCheck<TUser, TResource> check,
  ) =>
      _DVPolicyEntry(
        (Object? user, Object? resource) =>
            check(user as TUser, resource as TResource),
        (Object? user, Object? resource) => user is TUser && resource is TResource,
        '($TUser, $TResource)',
        null is TUser,
      );
}

class DVAuthAuthorization {
  /// What the application registered itself. It wins.
  static final Map<String, _DVPolicyEntry> _policies = {};

  /// What the generated client and server registered from `@DVPolicy`
  /// classes, asked only where the application registered nothing.
  static final Map<String, _DVPolicyEntry> _declared = {};

  /// The keys a refusal has already been logged for, so a route asked a
  /// thousand times says why once.
  static final Set<String> _explained = <String>{};

  const DVAuthAuthorization();

  /// The registry key for [action] on [TResource]: `Order?` is `Order`,
  /// because a policy that answers for a route takes its resource nullable
  /// and is still the policy for orders.
  static String _keyOf<TResource>(String action) =>
      '$action:${_resourceName<TResource>()}';

  static String _resourceName<TResource>() {
    final String name = '$TResource';
    return name.endsWith('?') ? name.substring(0, name.length - 1) : name;
  }

  /// Every registered policy, as `action:ResourceType`.
  ///
  /// `can` answers one question at a time and returns false for a policy that
  /// was never registered, which is indistinguishable from a policy that
  /// denied. Enumerating them is how that distinction becomes visible.
  Set<String> get registeredPolicies =>
      Set<String>.unmodifiable(<String>{..._policies.keys, ..._declared.keys});

  /// The policies registered from `@DVPolicy` classes.
  Set<String> get declaredPolicies => Set<String>.unmodifiable(_declared.keys);

  /// The declared policies the application registered its own answer for,
  /// which is the one asked.
  Set<String> get overriddenPolicies => Set<String>.unmodifiable(
        _declared.keys.where(_policies.containsKey).toSet(),
      );

  /// Registers the application's own answer for [action] on [TResource].
  ///
  /// It replaces an earlier one of the application's, and wins over one
  /// registered from a `@DVPolicy` class whichever of the two ran first -- an
  /// answer written in code is the one somebody chose for this process, and
  /// which one a request gets must not depend on startup order.
  void register<TUser, TResource>(
    String action,
    DVPolicyCheck<TUser, TResource> check,
  ) {
    _policies[_keyOf<TResource>(action)] =
        _DVPolicyEntry.of<TUser, TResource>(check);
  }

  /// Registers a `@DVPolicy` class's method. Called by the generated client
  /// and server; the application's own [register] for the same action and
  /// resource is asked instead.
  void registerDeclared<TUser, TResource>(
    String action,
    DVPolicyCheck<TUser, TResource> check,
  ) {
    _declared[_keyOf<TResource>(action)] =
        _DVPolicyEntry.of<TUser, TResource>(check);
  }

  /// Registers the application's own answer for [action], named as
  /// `Resource.action`, where there is no Dart type for the resource.
  ///
  /// `Studio.access` is one: Studio is the application's admin, not a model,
  /// so there is no `Studio` type to register a policy against with
  /// [register]. The check is handed whoever is calling -- a
  /// `DVSessionPrincipal`, or the application's user where it resolves one --
  /// and no resource. Like [register], it wins over a declared answer.
  void registerAction(
    String action,
    FutureOr<bool> Function(Object? caller, Object? resource) check,
  ) {
    _policies[_actionKey(action)] = _DVPolicyEntry.untyped(check);
  }

  /// A framework default for [action], asked only where the application
  /// registered nothing for it.
  void registerDeclaredAction(
    String action,
    FutureOr<bool> Function(Object? caller, Object? resource) check,
  ) {
    _declared[_actionKey(action)] = _DVPolicyEntry.untyped(check);
  }

  static String _actionKey(String action) {
    final int dot = action.indexOf('.');
    if (dot <= 0 || dot == action.length - 1) {
      throw ArgumentError.value(
          action, 'action', 'An action is named as Resource.action.');
    }
    return DVApiScopes.policyKeyOf(action);
  }

  /// Forgets every registered policy. For a test: a process registers its
  /// policies once, at start.
  static void reset() {
    _policies.clear();
    _declared.clear();
    _explained.clear();
  }

  _DVPolicyEntry? _entry(String key) => _policies[key] ?? _declared[key];

  /// Whether the policy for [action], named as `Resource.action`, can be
  /// called with [user] as its caller and no resource.
  ///
  /// The registry holds the types the policy was torn off with, which is how
  /// a route picks the caller a policy takes: the application's user for a
  /// policy written against it, the session principal for one written
  /// against that. False for an action nothing registered.
  bool acceptsCaller(String action, Object? user) {
    final _DVPolicyEntry? entry = _entry(DVApiScopes.policyKeyOf(action));
    return entry != null && entry.accepts(user, null);
  }

  /// Whether the policy for [action] needs a caller: its user parameter is
  /// not nullable, so a request that authenticated nobody cannot be asked
  /// about. Judged on the user alone -- a policy that also needs a resource
  /// is refused for that, which signing in would not change. False for an
  /// action nothing registered.
  bool requiresCaller(String action) {
    final _DVPolicyEntry? entry = _entry(DVApiScopes.policyKeyOf(action));
    return entry != null && !entry.takesNoUser;
  }

  Future<bool> can<TUser, TResource>(
    TUser user,
    String action,
    TResource resource,
  ) async {
    if (_outsideScopes<TResource>(user, action) != null) return false;
    final _DVPolicyEntry? entry = _entry(_keyOf<TResource>(action));
    if (entry == null) return false;
    return entry.check(user, resource);
  }

  /// Whether [user] may [action], named as `Resource.action`, optionally on
  /// [resource].
  ///
  /// The question a route asks: it knows the action it declared and who is
  /// calling, and usually has no resource. A policy that cannot be called
  /// with what it is given -- one taking `Order` asked without an order, or a
  /// `User` asked with an API key -- is refused and says so once, rather than
  /// throwing a cast error from inside the registry where a refusal belongs.
  Future<bool> canAction(
    Object? user,
    String action, {
    Object? resource,
  }) async {
    final int dot = action.indexOf('.');
    if (dot <= 0 || dot == action.length - 1) return false;
    if (user is DVScopedPrincipal && !user.permits(action)) {
      DVObservability.logger.warn('${DVApiScopeRefused(action, user.scopes)}');
      return false;
    }
    final String key = DVApiScopes.policyKeyOf(action);
    final _DVPolicyEntry? entry = _entry(key);
    if (entry == null) return false;
    if (!entry.accepts(user, resource)) {
      if (_explained.add(key)) {
        DVObservability.logger.warn(
          'The policy for $action takes ${entry.signature} and was asked with '
          '${user == null ? 'no caller' : user.runtimeType} and '
          '${resource == null ? 'no resource' : resource.runtimeType}, so it '
          'refused. A route has no resource to hand a policy: take the '
          'resource as nullable to answer for a route, or answer it with '
          'DVBackendPolicy.decide.',
        );
      }
      return false;
    }
    return entry.check(user, resource);
  }

  /// A third-party caller's scopes are the policy context: an action they do
  /// not cover is refused here, before the policy runs, so a scope can narrow
  /// what a policy allows and never widen it (`DV-APIKEY-002`).
  static DVApiScopeRefused? _outsideScopes<TResource>(
    Object? user,
    String action,
  ) {
    if (user is! DVScopedPrincipal) return null;
    final String name = DVApiScopes.actionName('$TResource', action);
    if (user.permits(name)) return null;
    final DVApiScopeRefused refused = DVApiScopeRefused(name, user.scopes);
    DVObservability.logger.warn('$refused');
    return refused;
  }

  Future<void> authorize<TUser, TResource>(
    TUser user,
    String action,
    TResource resource,
  ) async {
    final DVApiScopeRefused? refused =
        _outsideScopes<TResource>(user, action);
    if (refused != null) throw refused;
    if (!await can<TUser, TResource>(user, action, resource)) {
      throw StateError('Action "$action" is not authorized for $TResource.');
    }
  }
}

class DVCacheTags {
  static final Map<String, Set<String>> _tags = {};

  const DVCacheTags();

  void tag(String key, Iterable<String> tags) {
    for (final tag in tags) {
      (_tags[tag] ??= <String>{}).add(key);
    }
  }

  Set<String> keysForTag(String tag) {
    return Set<String>.unmodifiable(_tags[tag] ?? const <String>{});
  }

  /// Every tag that currently has keys under it.
  ///
  /// Without this a tag can only be inspected by already knowing its name,
  /// which is no use to an operator asking what is cached.
  Set<String> get tags => Set<String>.unmodifiable(_tags.keys);

  Set<String> revalidateTag(String tag) {
    final keys = _tags.remove(tag) ?? const <String>{};
    return Set<String>.unmodifiable(keys);
  }

  void clear() {
    _tags.clear();
  }
}

class DVTestHarness {
  const DVTestHarness();

  /// Substitutes a headless 3D backend: every scene created afterwards gets
  /// its own [DVSceneRecordingRenderer], so scene logic -- signals, picking,
  /// asset loading, resource lifetime -- tests without a GPU.
  /// `DVScene3D.reset()` takes it away.
  DVSceneFake fake3D({DV3DDegradation initialization = DV3DDegradation.none}) =>
      DVSceneFake.install(initialization: initialization);

  /// Answers outbound `DV.Http` requests from [stubs], by declared host name
  /// or by the host of an absolute URL, and refuses any request no stub
  /// answers (`DV-HTTP-004`) -- a suite whose result depends on somebody
  /// else's uptime is not a suite. `DVHttp.reset()` puts the real wire back.
  DVHttpFake fakeHttp(Map<String, DVHttpStub> stubs) =>
      const DVHttp().fake(stubs);

  /// Supplies [secrets] for the duration of [body], then puts everything
  /// back -- values that were there before, values that were not, and any
  /// rotation hook the body registered.
  ///
  /// So a suite never depends on the developer's environment, and a forgotten
  /// override cannot leak into the next test. Restores on a throw too.
  Future<T> withSecrets<T>(
    Map<String, String> secrets,
    FutureOr<T> Function() body,
  ) async {
    final DVSecretsState before = DVSecrets.captureState();
    DVSecrets.configure(secrets);
    try {
      return await body();
    } finally {
      DVSecrets.restoreState(before);
    }
  }

  DVInMemoryQueueAdapter fakeQueue() {
    final adapter = DVInMemoryQueueAdapter();
    const DVQueues().useAdapter(adapter);
    DVQueues._handlers.clear();
    return adapter;
  }

  /// Records every dispatched `DV.Events` event instead of delivering it, so
  /// a test asks what happened rather than what the listeners did:
  /// `fake.assertDispatched<OrderPlaced>()`. With [callListeners] the events
  /// are recorded and still delivered. [resetEvents] puts delivery back.
  DVEventFake fakeEvents({bool callListeners = false}) =>
      DVEvents.installFake(callListeners: callListeners);

  /// Puts real event delivery back after [fakeEvents].
  void resetEvents() => DVEvents.removeFake();

  DVMemoryMailProvider fakeMail() {
    final provider = DVMemoryMailProvider();
    const DVNotificationMail().useProvider(provider);
    return provider;
  }

  DVMemoryNotificationProvider fakeNotifications() {
    final provider = DVMemoryNotificationProvider();
    const DVNotificationsService().register(provider);
    return provider;
  }

  void resetQueues() {
    fakeQueue();
  }

  /// Returns queues to a process that configured nothing: the process-local
  /// default adapter, no handlers, and [DVQueues.adapterConfigured] false.
  /// [resetQueues] installs a fake, which counts as configured.
  void unconfigureQueues() {
    DVQueues._adapter = DVInMemoryQueueAdapter();
    DVQueues._adapterConfigured = false;
    DVQueues._handlers.clear();
  }

  void resetSignals() {
    resetQueues();
  }

  void resetPolicies() {
    DVAuthAuthorization._policies.clear();
  }

  void resetCacheTags() {
    DVCacheTags._tags.clear();
  }

  void resetAITools() {
    const DVAIToolRegistry().clear();
  }

  void resetMail() {
    const DVNotificationMail().useProvider(DVMemoryMailProvider());
  }

  void clearMailProvider() {
    DVNotificationMail._provider = null;
  }

  void resetNotifications() {
    DVNotificationsService._providers
      ..clear()
      ..[DVNotificationProviderKind.local] = DVMemoryNotificationProvider();
    // Routing is process-wide too. A resolver left registered by one test
    // sends the next test's notification to an address it never configured.
    const DVNotificationsService().resetRouting();
  }

  void clearNotificationProviders() {
    DVNotificationsService._providers.clear();
  }
}

