/// What the framework and its generated code are written against.
///
/// An application does not import this. A model's capabilities are members
/// of the model -- `Article.search`, `Article.semanticSearch`,
/// `Article.syncPolicy`, `Article.changes` -- and the machinery underneath
/// them is the framework's own. It lives here so the generator can write
/// against it and the framework's tests can reset it, and out of
/// `package:dartvel_core/dartvel.dart`, which is what an application sees.
///
/// Naming one of these in application code means the surface is missing
/// something, so the fix is to add the member to the model rather than to
/// import this.
library;

// The cache's machinery: the store behind DV.Cache, the lock, housekeeping
// and tag inspection. An application reads and writes DV.Cache and names its
// store in dartvel.cache.
export 'src/cache/dv_cache.dart' show DVCacheRuntime;
export 'src/run/boot.dart';
export 'src/run/command.dart';
export 'src/data/offline_database.dart';
export 'src/data/model_query.dart' show DVQuerySource, dvLoadEach;
export 'src/database/sql_compiler.dart' show DVSqlCompiler, dvSqlDialectOf;
export 'src/data/offline_replay.dart';
export 'src/data/offline_sync.dart';
export 'src/data/offline_calls.dart' show DVOfflineCalls, DVQueuedCallSend;
export 'src/data/local_models.dart';
// The record layer, which the generated models are built on and an
// application does not name. See the note in dartvel.dart.
export 'src/data/record_history.dart'
    show DVRecordTable, DVRecord, DVWriteResult, DVRecordScope;
// A draft record read in its own page's preview.
export 'src/data/record_preview.dart';
// The offline runtime: the store and its log, the remotes, the mutations
// and the replay. A data model that declares offline: uses them; an
// application saves the model.
export 'src/data/offline_store.dart';
export 'src/privacy/privacy.dart' show DVOfflineStorePrivacyAdapter;
export 'src/search/semantic_search.dart' show DVSemanticIndex, DVDeferredSearchProvider;
export 'src/search/search_index.dart';
export 'src/sync/model_sync.dart' show DVModelSync, DVModelSyncTransport;
export 'src/sync/presence.dart' show DVPresenceTransport;
// Change capture: the log, its consumers, the store destination, the jobs,
// dartvel.capture as the build and the generated server read it, and the
// runtime that runs it all. An application writes @DVModel(capture: true)
// and the pubspec, never these.
export 'src/data/change_capture.dart' hide DVCaptureWriteError;
export 'src/data/capture_config.dart';
export 'src/data/capture_runtime.dart';
// The policy questions a generated model page asks: whether a viewer may
// have a record's page, and whether it may show them the protected fields.
// An application answers them by writing the model's view and viewSensitive
// policies.
export 'src/web/model_page_access.dart' show DVModelPageAccess;
// The one question the model's GraphQL fields, data API and pages ask.
export 'src/auth/model_authorization.dart' show dvModelActionAllowed;
// Where a server reads a site's files from: a directory, or the pack a
// web-server binary carries.
export 'src/process/asset_pack.dart' show DVAssetCodecs, DVAssetDecoder, DVAssetEncoding;
export 'src/web/asset_http_policy.dart';
export 'src/web/asset_source.dart';

export 'src/web/rendered_page_cache.dart';
export 'src/web/page_data.dart' show dvPageResolverIsStatic;

// A form field in a server-rendered document, with the password eye: written
// by the build's capture and by Studio's own sign-in document.
export 'src/web/document_fields.dart';
export 'src/sync/redis_fanout.dart';
export 'src/sync/sync_config.dart';
// How code that writes Dart source quotes a string: the CLI's generators and
// Studio's page documents.
export 'src/source/dart_literal.dart';

// The one OpenAPI 3.1 builder: the backend functions' document the CLI
// writes and the data models' document the model data API answers.
export 'src/openapi/openapi_document.dart';
// What a form's submission adds to the requests it makes (dartvel.forms):
// the framework's clients send it; an application never names it.
export 'src/edge/form_protection.dart' show DVFormProof, dvFormProofHeaders, dvRunWithFormProof;
