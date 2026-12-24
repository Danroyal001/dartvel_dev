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

// The database engines and the record operations every framework store
// persists through (Storage-Neutral Records), and what the framework does
// with DV.Database: configure it, reach its adapter, run records and SQL.
// An application writes data through its data models and chooses a database
// by configuration, so none of this is in dartvel.dart.
export 'src/database/adapters.dart' hide DVDatabase;
export 'src/database/mysql.dart';
export 'src/database/postgres.dart';
export 'src/database/records.dart';
export 'src/admin/studio_api.dart' show dvStudioPagesShape;
export 'src/data/offline_database.dart';
export 'src/data/offline_replay.dart';
export 'src/data/offline_sync.dart';
// The record layer, which the generated models are built on and an
// application does not name. See the note in dartvel.dart.
export 'src/data/record_history.dart'
    show DVRecordTable, DVRecord, DVWriteResult, DVRecordScope;
// The offline runtime: the store and its log, the remotes, the mutations
// and the replay. A data model that declares offline: uses them; an
// application saves the model.
export 'src/data/offline_store.dart';
export 'src/privacy/privacy.dart' show DVOfflineStorePrivacyAdapter;
export 'src/search/semantic_search.dart' show DVSemanticIndex;
export 'src/sync/model_sync.dart' show DVModelSync, DVModelSyncTransport;
export 'src/sync/presence.dart' show DVPresenceTransport;
// Change capture: the log, its consumers, the store destination, the jobs,
// dartvel.capture as the build and the generated server read it, and the
// runtime that runs it all. An application writes @DVModel(capture: true)
// and the pubspec, never these.
export 'src/data/change_capture.dart' hide DVCaptureWriteError;
export 'src/data/capture_config.dart';
export 'src/data/capture_runtime.dart';
