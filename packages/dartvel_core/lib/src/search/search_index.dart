/// Keyword search indexing: what a save writes to a search engine.
///
/// The spec's Search section says model lifecycle signals enqueue index,
/// update and delete jobs. Hosted engines (Meilisearch, Algolia, OpenSearch)
/// could only be queried, so something outside Dartvel had to fill them. A
/// [DVSearchIndex] is the framework's half of that: saving a record queues a
/// job, the job loads the record as it is when it runs and writes its public
/// document, and destroying one queues its removal.
///
/// It is the machinery behind `Model.useSearchProvider`, not something an
/// application names: a model whose provider can be written to is indexed
/// from then on.
library dartvel_core.search.search_index;

import 'dart:async';

import '../../dartvel.dart' show DVQueues;

/// A search engine that documents can be written to and removed from.
abstract interface class DVSearchIndexWriter {
  /// The field a tenant-scoped model's documents carry their tenant in, and
  /// that queries filter on. Null for an engine with none, which cannot
  /// index a tenant-scoped model: a search would return every tenant's rows.
  String? get tenantField;

  /// Makes the engine ready to hold the documents: whatever it needs to
  /// filter on [tenantField]. Safe to call again.
  Future<void> prepare();

  /// Puts [document] in the index under [id], replacing an earlier one.
  /// [idField] is the document field that holds the id.
  Future<void> write(
    String id,
    Map<String, Object?> document, {
    required String idField,
  });

  /// Removes the document with [id]. A document that is already gone is not
  /// an error.
  Future<void> delete(String id);
}

/// A search index the framework cannot honour, `DV-SEARCH-001`.
class DVSearchConfigError implements Exception {
  const DVSearchConfigError(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => '$code: $message';
}

/// The job a write enqueues.
class DVSearchIndexJob {
  const DVSearchIndexJob({
    required this.index,
    required this.recordId,
    this.remove = false,
  });

  final String index;
  final String recordId;
  final bool remove;
}

/// Keeps one model's documents in a search engine.
class DVSearchIndex<T> {
  DVSearchIndex({
    required this.name,
    required this.writer,
    required this.idField,
    required this.idOf,
    required this.document,
    required this.load,
    this.tenantOf,
    this.queues = const DVQueues(),
    this.queue = 'search',
    this.maxAttempts = 5,
  }) {
    if (tenantOf != null && writer.tenantField == null) {
      throw DVSearchConfigError(
        'DV-SEARCH-001',
        '"$name" is tenant-scoped and its search engine has no tenantField. '
            'Its documents would carry no tenant and a search would return '
            'every tenant\'s rows. Give the provider a tenantField.',
      );
    }
    _registry[name] = this;
    queues.register<DVSearchIndexJob>(_runJob);
  }

  /// The model's name.
  final String name;
  final DVSearchIndexWriter writer;

  /// The document field that holds the record's id.
  final String idField;
  final String Function(T record) idOf;

  /// The document a record is indexed as: its public JSON, which never holds
  /// a sensitive field.
  final Map<String, Object?> Function(T record) document;

  /// Loads a record by id, so a document is always the record as it is now.
  final Future<T?> Function(String id) load;

  /// The record's tenant. Non-null makes the documents tenant-scoped.
  final String? Function(T record)? tenantOf;
  final DVQueues queues;
  final String queue;
  final int maxAttempts;

  static final Map<String, DVSearchIndex<Object?>> _registry =
      <String, DVSearchIndex<Object?>>{};

  /// Forgets every registered index. Tests use this.
  static void resetRegistry() => _registry.clear();

  static Future<void> _runJob(DVSearchIndexJob job) async {
    final DVSearchIndex<Object?>? index = _registry[job.index];
    if (index == null) {
      throw StateError('No search index named "${job.index}" is registered '
          'in this process; the job will be retried.');
    }
    await index._process(job);
  }

  /// Enqueues [record] for indexing. Nothing is sent inline: a save that
  /// waits on a hosted engine turns a form post into a timeout during the
  /// engine's outage.
  Future<void> indexed(T record) =>
      _dispatch(DVSearchIndexJob(index: name, recordId: idOf(record)));

  /// Enqueues removal of a record's document.
  Future<void> removed(String recordId) => _dispatch(
        DVSearchIndexJob(index: name, recordId: recordId, remove: true),
      );

  /// Enqueues every record in [records]: the first fill of an index, or a
  /// refill after the engine lost it. Answers how many were queued.
  Future<int> reindex(Iterable<T> records) async {
    int queued = 0;
    for (final T record in records) {
      await indexed(record);
      queued++;
    }
    return queued;
  }

  Future<void> _dispatch(DVSearchIndexJob job) async {
    await queues.dispatch<DVSearchIndexJob>(
      job,
      queue: queue,
      maxAttempts: maxAttempts,
    );
  }

  Future<void>? _preparing;

  Future<void> _ready() {
    return _preparing ??= writer.prepare().catchError((Object error) {
      // Tried again by the next job, rather than remembered as done.
      _preparing = null;
      throw error;
    });
  }

  Future<void> _process(DVSearchIndexJob job) async {
    await _ready();
    if (job.remove) {
      await writer.delete(job.recordId);
      return;
    }
    final T? record = await load(job.recordId);
    if (record == null) {
      await writer.delete(job.recordId);
      return;
    }
    final String id = idOf(record);
    final Map<String, Object?> body = <String, Object?>{
      ...document(record),
      idField: id,
      if (tenantOf != null) writer.tenantField!: tenantOf!(record),
    };
    await writer.write(id, body, idField: idField);
  }
}
