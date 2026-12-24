/// SQLite-backed [DVDatabaseAdapter] for platforms with `dart:ffi`.
///
/// The spec makes SQLite the zero-config local database: fast, available by
/// default, and requiring no separate service for development and tests.
library dartvel_core.database.sqlite_ffi;

import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../observability/database_telemetry.dart';
import '../schema/schema_change.dart';
import 'adapter.dart';
import 'transactions.dart';
import 'sql_compiler.dart';

/// A real SQLite adapter. Unlike [MemoryDVDatabaseAdapter] — which interprets
/// the subset of SQL Dartvel itself issues — this executes arbitrary SQL.
class SqliteDVDatabaseAdapter
    implements DVDatabaseAdapter, DVSchemaClassifier, DVTransactional, DVSqlDialectAware {
  @override
  DVSqlDialect get sqlDialect => DVSqlDialect.sqlite;

  final sqlite.Database _db;
  final String location;

  /// What each schema change costs on the SQLite library this process linked.
  ///
  /// The linked library, not a version written down somewhere: a bundled
  /// SQLite and the system one differ, and it is the linked one that runs the
  /// statement.
  DVSqliteSchemaRules get schemaRules => DVSqliteSchemaRules(
        DVDatabaseServerVersion.parse(sqlite.sqlite3.version.libVersion),
      );

  @override
  DVSchemaChangeClass? classify(DVSchemaChange change) =>
      schemaRules.classify(change);
  bool _closed = false;

  SqliteDVDatabaseAdapter._(this._db, this.location) {
    // SQLite reads a double-quoted name that matches no column as a string
    // literal. The framework quotes every identifier it writes, so with
    // that on, `"group" = ?` against a table missing the column compares the
    // word group and answers no rows instead of failing. Off, a quoted name
    // is only ever a name; a string is written in single quotes, as the
    // standard has it. A SQLite older than 3.29 has no switch for it.
    try {
      _db.config.doubleQuotedStringLiterals = false;
    } on Object {
      // Nothing to turn off.
    }
  }

  /// In-memory database. Nothing is persisted; each instance is isolated.
  /// This is the adapter tests should use.
  factory SqliteDVDatabaseAdapter.memory() =>
      SqliteDVDatabaseAdapter._(sqlite.sqlite3.openInMemory(), ':memory:');

  /// File-backed database. Write-ahead logging is enabled where the platform
  /// supports it, and foreign keys are enforced.
  ///
  /// A write that meets another connection's lock waits up to
  /// [busyTimeoutMilliseconds] for it rather than failing.
  factory SqliteDVDatabaseAdapter.file(
    String path, {
    bool walMode = true,
    bool foreignKeys = true,
    int busyTimeoutMilliseconds = 5000,
  }) {
    final db = sqlite.sqlite3.open(path);
    // Before anything else touches the file. A file is shared by every
    // process of a deployment that runs on one host -- the web process
    // dispatching, the worker reserving, two cron processes claiming one
    // occurrence -- and with no busy timeout a write that meets another
    // connection's lock fails at once with "database is locked" rather than
    // waiting the milliseconds the other write takes.
    db.execute('PRAGMA busy_timeout = $busyTimeoutMilliseconds;');
    if (walMode) {
      // WAL is unavailable on some filesystems; SQLite reports the mode it
      // actually applied rather than failing, so this is best effort by design.
      db.execute('PRAGMA journal_mode = WAL;');
    }
    if (foreignKeys) {
      db.execute('PRAGMA foreign_keys = ON;');
    }
    return SqliteDVDatabaseAdapter._(db, path);
  }

  /// True when the connection applied write-ahead logging.
  bool get isWalEnabled {
    final rows = _db.select('PRAGMA journal_mode;');
    if (rows.isEmpty) return false;
    final mode = rows.first.values.first;
    return mode is String && mode.toLowerCase() == 'wal';
  }

  /// Keeps another request's statements out of an open transaction: see
  /// [DVTransactionGate].
  late final DVTransactionGate _gate = DVTransactionGate(
    raw: (String sql) async {
      await _executeNow(sql);
    },
    retryable: isRetryable,
    begin: 'BEGIN',
  );

  @override
  Future<T> transaction<T>(
    Future<T> Function() body, {
    int attempts = 1,
    bool Function(Object error)? retryIf,
  }) => _gate.run<T>(body, attempts: attempts, retryIf: retryIf);

  @override
  bool isRetryable(Object error) => error is sqlite.SqliteException && (error.resultCode == 5 || error.resultCode == 6);

  @override
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? params]) =>
      _gate.guard(
        () => dvTracedDatabaseCall('sqlite', sql, () => _queryNow(sql, params)),
      );

  Future<List<Map<String, Object?>>> _queryNow(
    String sql, [
    List<Object?>? params,
  ]) async {
    _assertOpen();
    final result = _db.select(sql, _bind(params));
    return List<Map<String, Object?>>.unmodifiable(<Map<String, Object?>>[
      for (final row in result)
        Map<String, Object?>.unmodifiable(<String, Object?>{
          for (final column in result.columnNames) column: row[column],
        }),
    ]);
  }

  @override
  Future<int> execute(String sql, [List<Object?>? params]) => _gate.guard(
    () => dvTracedDatabaseCall('sqlite', sql, () => _executeNow(sql, params)),
  );

  Future<int> _executeNow(String sql, [List<Object?>? params]) async {
    _assertOpen();
    _db.execute(sql, _bind(params));
    return _db.updatedRows;
  }

  /// Row id assigned by the most recent insert on this connection.
  int get lastInsertRowId => _db.lastInsertRowId;

  void close() {
    if (_closed) return;
    _closed = true;
    _db.dispose();
  }

  void _assertOpen() {
    if (_closed) {
      throw StateError(
        'This SqliteDVDatabaseAdapter ($location) is closed.',
      );
    }
  }

  static List<Object?> _bind(List<Object?>? params) =>
      params == null ? const <Object?>[] : List<Object?>.of(params);
}
