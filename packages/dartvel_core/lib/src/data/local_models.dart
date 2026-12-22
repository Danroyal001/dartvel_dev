/// The device half of every local data model, run by the framework.
///
/// A data model that declares `local: true` is read and written like any
/// other, and lives on the device and nowhere else. Where an offline model
/// keeps a copy of a server's rows and a log of writes waiting to reach it,
/// a local model has no server: `save()` returns once the record is in the
/// device's database, nothing is queued, and there is no bound on how many
/// records it holds or how long they stay.
///
/// Not in the barrel an application imports: the generated models are what
/// name it.
library dartvel_core.data.local_models;

import 'dart:async';

import '../annotations/model_access.dart' show DVIndex;
import '../database/adapter.dart';
import 'offline_database.dart' show DVSnapshotDatabaseAdapter;
import 'record_history.dart' show DVRecordTable;

/// Opens the databases local data models are kept in, and prepares each
/// model's table the first time it is used.
class DVLocalModels {
  DVLocalModels._();

  static Future<DVDatabaseAdapter> Function()? _openDatabase;
  static Future<DVDatabaseAdapter>? _database;
  static final Map<String, _LocalDatabase> _byModel =
      <String, _LocalDatabase>{};

  /// Wires the runtime to this device, once, as the application starts.
  ///
  /// [database] opens the device's local store (`dvLocalModelDatabase`). It is
  /// opened on first use, so an application that declares local models and
  /// never touches one opens nothing.
  static void install({Future<DVDatabaseAdapter> Function()? database}) {
    if (database != null) {
      _openDatabase = database;
      _database = null;
    }
  }

  /// The device's local database, opened on first use.
  ///
  /// With nothing installed -- a plain Dart test, or a process that never
  /// started the generated runtime -- the database the process configured,
  /// or memory, which keeps nothing past the process.
  static Future<DVDatabaseAdapter> open() => _database ??= () async {
        final Future<DVDatabaseAdapter> Function()? open = _openDatabase;
        if (open != null) return open();
        return const DVDatabase().configuredAdapter ??
            MemoryDVDatabaseAdapter();
      }();

  /// The database [model]'s records are read and written through.
  ///
  /// Its first statement creates the table [table] describes and the indexes
  /// that go with it, on whichever database is open at that moment, so a
  /// model needs no setup and the same call works after the database has been
  /// reopened. A unique index on the key is always made: a lookup by key is
  /// what every save starts with, and without one the thousandth save reads
  /// a thousand rows to find out the record is new.
  static DVDatabaseAdapter database(
    String model, {
    required DVRecordTable Function(DVDatabaseAdapter database) table,
    List<DVIndex> indexes = const <DVIndex>[],
  }) =>
      _byModel[model] ??= _LocalDatabase(table: table, indexes: indexes);

  /// Forgets everything, for a test.
  static void resetForTesting() {
    _byModel.clear();
    _openDatabase = null;
    _database = null;
  }
}

/// A database whose table is made before its first statement runs.
class _LocalDatabase implements DVDatabaseAdapter {
  _LocalDatabase({required this.table, required this.indexes});

  final DVRecordTable Function(DVDatabaseAdapter database) table;
  final List<DVIndex> indexes;

  DVDatabaseAdapter? _prepared;
  Future<void>? _preparing;

  Future<DVDatabaseAdapter> _ready() async {
    final DVDatabaseAdapter open = await DVLocalModels.open();
    if (!identical(_prepared, open)) {
      // One preparation for however many statements arrive while it runs,
      // and a new one when the database underneath has been reopened.
      final Future<void> running = _preparing ??= _prepare(open);
      try {
        await running;
      } finally {
        _preparing = null;
      }
      _prepared = open;
    }
    return open;
  }

  Future<void> _prepare(DVDatabaseAdapter open) async {
    final DVRecordTable records = table(open);
    await records.ensureSchema();
    // A database kept in memory runs the statements Dartvel itself issues and
    // has no indexes to make.
    if (open is MemoryDVDatabaseAdapter || open is DVSnapshotDatabaseAdapter) {
      return;
    }
    final String name = records.table.replaceAll('.', '_');
    await open.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS ${records.quotedName('${name}__key')} '
      'ON ${records.quotedTable} (${records.quotedName(records.key)})',
    );
    for (final DVIndex index in indexes) {
      await open.execute(
        'CREATE ${index.unique ? 'UNIQUE ' : ''}INDEX IF NOT EXISTS '
        '${records.quotedName('${name}__${index.fields.join('_')}')} '
        'ON ${records.quotedTable} (${index.fields.map(records.quotedName).join(', ')})',
      );
    }
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?>? params,
  ]) async =>
      (await _ready()).query(sql, params);

  @override
  Future<int> execute(String sql, [List<Object?>? params]) async =>
      (await _ready()).execute(sql, params);
}
