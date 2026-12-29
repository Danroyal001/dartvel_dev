/// Record history and optimistic concurrency: versioned writes, change logs,
/// revert, and soft delete, over any [DVDatabaseAdapter].
///
/// This is the runtime the specification's `# Record History and Optimistic
/// Concurrency` describes. A generated model reaches it through its table; it
/// is also usable directly, which is how it is tested.
library dartvel_core.data.record_history;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../database/adapter.dart';
import '../database/records.dart' show DVFilter, DVSort;
import '../database/sql_compiler.dart';
import '../database/framework_tables.dart' show dvIsSqlType;
import '../observability/logging.dart' show DVLogLevel;
import '../observability/observability.dart' show DVObservability;
import '../transaction/transaction.dart';
import 'change_capture.dart';
import 'record_preview.dart';

/// How a write that finds its row moved since it was read is resolved.
///
/// One vocabulary for the online case and the offline one: the difference is
/// not the strategies, it is whether anybody is present to ask. [ask] refuses
/// the write and hands both versions back, which is only possible when the
/// writer is there -- so it is the online default and not a legal offline
/// strategy (`DV-HISTORY-002`).
final class DVConflict {
  const DVConflict._(this.name, {this.allowedOffline = true}) : _resolve = null;

  const DVConflict._resolver(this._resolve)
      : name = 'resolver',
        allowedOffline = true;

  /// Refuse the write and hand both versions to the caller.
  static const DVConflict ask = DVConflict._('ask', allowedOffline: false);

  /// The later write replaces the whole record.
  static const DVConflict lastWriteWins = DVConflict._('lastWriteWins');

  /// The row keeps what it holds; the local change is discarded and reported.
  static const DVConflict serverWins = DVConflict._('serverWins');

  /// Per field: a field this writer changed from what it read takes this
  /// writer's value, and every other field keeps the row's.
  static const DVConflict fieldMerge = DVConflict._('fieldMerge');

  /// The named strategy, for a spec read back from a manifest.
  ///
  /// Only the ones a device may use offline: a resolver is a function and
  /// does not survive a manifest, and `ask` has nobody to ask on a device.
  /// An unknown name is refused rather than defaulted, because defaulting
  /// would resolve somebody's conflicts by a rule they did not choose.
  static DVConflict byName(String name) => switch (name) {
        'lastWriteWins' => lastWriteWins,
        'serverWins' => serverWins,
        'fieldMerge' => fieldMerge,
        _ => throw ArgumentError.value(
            name,
            'name',
            'not a conflict strategy a device may use offline',
          ),
      };

  /// A resolver the application writes, given both versions, returning the
  /// values to store.
  factory DVConflict.resolver(
    Map<String, Object?> Function(DVConflictError conflict) resolve,
  ) =>
      DVConflict._resolver(resolve);

  final String name;

  /// Whether a device can use this strategy while disconnected, where nobody
  /// is present at the moment of the merge.
  final bool allowedOffline;

  final Map<String, Object?> Function(DVConflictError conflict)? _resolve;

  @override
  String toString() => 'DVConflict.$name';
}

/// A write refused because the record changed since it was read
/// (`DV-HISTORY-001`).
class DVConflictError implements Exception {
  DVConflictError({
    required this.table,
    required this.key,
    required Map<String, Object?> mine,
    required Map<String, Object?> theirs,
    required Map<String, Object?>? base,
    required this.expectedVersion,
    required this.actualVersion,
  })  : mine = Map<String, Object?>.unmodifiable(mine),
        theirs = Map<String, Object?>.unmodifiable(theirs),
        base = base == null ? null : Map<String, Object?>.unmodifiable(base);

  final String code = 'DV-HISTORY-001';
  final String table;
  final Object key;

  /// What this session wrote.
  final Map<String, Object?> mine;

  /// What the row holds now.
  final Map<String, Object?> theirs;

  /// What this session read, or null when it wrote without reading -- which
  /// is the lost update with extra steps, and refused for the same reason.
  final Map<String, Object?>? base;

  /// The version this session read, or null when it read none.
  final int? expectedVersion;

  /// The version the row holds.
  final int actualVersion;

  @override
  String toString() => '$code: $table[$key] changed since it was read '
      '(read version ${expectedVersion ?? 'none'}, row is at $actualVersion). '
      'Reload it, or resolve with a DVConflict strategy.';
}

/// A history entry could not be written, so the change it recorded was
/// undone rather than kept unrecorded (`DV-HISTORY-005`).
class DVHistoryWriteError implements Exception {
  DVHistoryWriteError({
    required this.table,
    required this.key,
    required this.cause,
  });

  final String code = 'DV-HISTORY-005';
  final String table;
  final Object key;
  final Object cause;

  @override
  String toString() => '$code: the history entry for $table[$key] could not '
      'be written, so the change was rolled back: $cause';
}

/// A restore refused because a live record holds a unique field the deleted
/// one would claim (`DV-HISTORY-006`).
class DVRestoreConflictError implements Exception {
  DVRestoreConflictError({
    required this.table,
    required this.key,
    required Set<String> fields,
  }) : fields = Set<String>.unmodifiable(fields);

  final String code = 'DV-HISTORY-006';
  final String table;
  final Object key;

  /// The unique fields a live record already holds.
  final Set<String> fields;

  @override
  String toString() => '$code: $table[$key] cannot be restored; a live record '
      'already holds ${fields.join(', ')}.';
}

/// Whether a model keeps a change log, and for how long.
///
/// Opt-in, with retention declared beside it: a change log is a second copy
/// of the data with a different lifetime, and keeping it for every model
/// would double storage quietly and put values somewhere retention was never
/// applied.
class DVHistory {
  const DVHistory({this.keep});

  /// How long entries are kept; null keeps them until removed deliberately.
  final Duration? keep;
}

/// A stored record: its values, the version they are at, and whether it is
/// soft-deleted.
class DVRecord {
  DVRecord({
    required this.key,
    required this.version,
    required Map<String, Object?> values,
    this.deletedAt,
  }) : values = Map<String, Object?>.unmodifiable(values);

  final Object key;
  final int version;
  final Map<String, Object?> values;

  /// When the record was soft-deleted, or null when it is live.
  final DateTime? deletedAt;

  @override
  String toString() => 'DVRecord($key v$version${deletedAt == null ? '' : ' deleted'})';
}

/// The outcome of a write.
class DVWriteResult {
  const DVWriteResult(this.record,
      {this.conflict, this.discarded = false, this.inserted = false});

  /// Whether the write created the record rather than updating one.
  ///
  /// Not the same question as `record.version == 1`: an update that changed
  /// nothing leaves a record at version one too.
  final bool inserted;

  /// The record as stored after the write.
  final DVRecord record;

  /// The conflict a strategy resolved, or null when there was none.
  final DVConflictError? conflict;

  /// Whether the local change was discarded, as [DVConflict.serverWins] does.
  final bool discarded;
}

/// How one field changed in one history entry.
class DVFieldChange {
  const DVFieldChange({this.from, this.to}) : redacted = false;

  /// A sensitive field: that it changed, and nothing about what to.
  const DVFieldChange.redacted()
      : from = null,
        to = null,
        redacted = true;

  final Object? from;
  final Object? to;

  /// Whether the values were withheld because the field is sensitive.
  final bool redacted;

  Map<String, Object?> toJson() => redacted
      ? const <String, Object?>{'redacted': true}
      : <String, Object?>{'from': from, 'to': to};

  factory DVFieldChange.fromJson(Map<String, Object?> json) =>
      json['redacted'] == true
          ? const DVFieldChange.redacted()
          : DVFieldChange(from: json['from'], to: json['to']);
}

/// One change to one record: who, when, in which transaction, and what.
class DVHistoryEntry {
  DVHistoryEntry({
    required this.id,
    required this.key,
    required this.version,
    required this.at,
    required Map<String, DVFieldChange> changes,
    this.actor,
    this.tenant,
    this.transactionId,
    this.deleted = false,
    this.restored = false,
  }) : changes = Map<String, DVFieldChange>.unmodifiable(changes);

  final String id;
  final Object key;

  /// The record's version after this change.
  final int version;
  final DateTime at;
  final Map<String, DVFieldChange> changes;
  final String? actor;
  final String? tenant;
  final String? transactionId;

  /// Whether this change deleted the record.
  final bool deleted;

  /// Whether this change restored a deleted record.
  final bool restored;
}

/// The outcome of a revert.
class DVRevertResult {
  DVRevertResult(this.record, {Set<String> unrestored = const <String>{}})
      : unrestored = Set<String>.unmodifiable(unrestored);

  /// The record as stored after the revert.
  final DVRecord record;

  /// Sensitive fields the revert could not put back, because history records
  /// that they changed and never what they held. Left as they are, to be set
  /// deliberately.
  final Set<String> unrestored;

  /// `DV-HISTORY-003` when fields could not be restored, otherwise null.
  String? get code => unrestored.isEmpty ? null : 'DV-HISTORY-003';
}

/// A versioned table with optional history and soft delete.
///
/// Every write carries the version it read and is applied with a conditional
/// update, so a write against a row that has moved is refused rather than
/// silently replacing the change that moved it. When history is enabled the
/// entry is written alongside the change, and a change whose entry cannot be
/// written is undone -- a change log that can miss entries is not a record of
/// anything. Inside `DV.transaction` every write registers its own inverse, so
/// a failure later in the unit of work takes the write and its entry with it.
/// The part of a table one record table may see: the rows whose [column]
/// holds [value], such as a tenant-scoped model's `dv_tenant`.
///
/// Every read, write, delete and history lookup is matched on it, and a
/// write that names a different value is refused. Keys are then unique per
/// scope rather than per table, which is what lets two tenants each have an
/// order `o1` without either one reading, updating or deleting the other's.
final class DVRecordScope {
  const DVRecordScope(this.column, this.value);

  final String column;

  /// Bound as a parameter, and compared with `=`: a null value matches no
  /// row, as SQL has it, rather than every row with no tenant.
  final Object? value;
}

class DVRecordTable {
  DVRecordTable({
    required this.table,
    required this.key,
    required List<String> columns,
    Set<String> sensitive = const <String>{},
    Set<String> unique = const <String>{},
    DVHistory? history,
    this.versioned = true,
    this.softDelete = false,
    this.capture,
    this.scope,
    Map<String, String>? types,
    DVDatabaseAdapter? database,
  })  : historyPolicy = history,
        columns = List<String>.unmodifiable(columns),
        types = types == null ? null : Map<String, String>.unmodifiable(types),
        sensitive = Set<String>.unmodifiable(sensitive),
        unique = Set<String>.unmodifiable(unique),
        _database = database {
    // Names are interpolated into SQL, so they are checked rather than
    // trusted; a value never is -- values are always bound parameters.
    // The table may be schema-qualified, because schemaPerTenant resolves a
    // model's table to `tenant.orders`; nothing else may be.
    if (!_tableName.hasMatch(table)) {
      throw ArgumentError.value(table, 'table', 'not a plain SQL identifier');
    }
    for (final String name in <String>[key, ...columns]) {
      if (!_identifier.hasMatch(name)) {
        throw ArgumentError.value(name, 'name', 'not a plain SQL identifier');
      }
    }
    if (!columns.contains(key)) {
      throw ArgumentError.value(key, 'key', 'is not one of the columns');
    }
    final DVRecordScope? scoped = scope;
    if (scoped != null && !columns.contains(scoped.column)) {
      throw ArgumentError.value(
          scoped.column, 'scope', 'is not one of the columns');
    }
    for (final String name in <String>{...sensitive, ...unique}) {
      if (!columns.contains(name)) {
        throw ArgumentError.value(name, 'field', 'is not one of the columns');
      }
    }
    final Map<String, String>? declared = this.types;
    if (declared != null) {
      for (final String column in columns) {
        final String? type = declared[column];
        if (type == null) {
          throw ArgumentError.value(column, 'types', 'declares no type for it');
        }
        if (!dvIsSqlType(type)) {
          throw ArgumentError.value(type, 'types', 'is not a SQL type');
        }
      }
      for (final String name in declared.keys) {
        if (!columns.contains(name)) {
          throw ArgumentError.value(name, 'types', 'is not one of the columns');
        }
      }
    }
    capture?.track(this);
  }

  static final RegExp _identifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
  static final RegExp _tableName =
      RegExp(r'^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)?$');

  /// The column holding each row's version.
  static const String versionColumn = '_dv_version';

  /// The column holding when a row was soft-deleted.
  static const String deletedColumn = '_dv_deleted_at';

  final String table;
  final String key;
  final List<String> columns;

  /// The SQL type of each column, or null to declare none.
  ///
  /// PostgreSQL and MySQL refuse a column with no type, so a table made on a
  /// server needs them. Each type has to describe the values actually
  /// written: SQLite applies the declared type's affinity, and a `TEXT`
  /// column hands back `'1'` for a stored `1`, which every later diff reports
  /// as a change that did not happen.
  final Map<String, String>? types;

  /// Fields recorded as changed, never as values.
  final Set<String> sensitive;

  /// Fields a restore must not duplicate among live records.
  final Set<String> unique;

  /// Null when this table keeps no change log.
  final DVHistory? historyPolicy;

  /// Whether writes are checked against the version they read. `false` is for
  /// append-only data where writes never contend, and says so where the table
  /// is declared.
  final bool versioned;

  /// Whether delete marks the row rather than removing it.
  final bool softDelete;

  /// The change capture log every write is recorded to, or null when the
  /// model is not captured. Sensitive fields are left out of it.
  final DVCapture? capture;

  /// The rows this table may see, or null for the whole table.
  final DVRecordScope? scope;

  /// ` AND column = ?` for the scope, or nothing.
  String get _scopeAnd =>
      scope == null ? '' : ' AND ${quotedName(scope!.column)} = ?';

  /// [name] quoted for the database these rows live in, so a column called
  /// `group` or `order` is a column and not a syntax error.
  String quotedName(String name) => _compiler.identifier(name);

  /// The table, quoted.
  String get quotedTable => _compiler.table(table);

  /// The change log, quoted.
  String get quotedHistoryTable => _compiler.table(historyTable);

  List<Object?> get _scopeParams =>
      scope == null ? const <Object?>[] : <Object?>[scope!.value];

  /// The tenant a history entry and a captured change are recorded under:
  /// the one given, else the scope's.
  String? _tenant(String? given) =>
      given ?? (scope?.value == null ? null : '${scope!.value}');

  final DVDatabaseAdapter? _database;

  /// Where the rows live: the adapter given, or the configured database.
  DVDatabaseAdapter get database => _database ?? const _ConfiguredDatabase();

  /// Where the change log lives.
  String get historyTable => '${table}__history';

  List<String> get _storedColumns =>
      <String>[...columns, versionColumn, deletedColumn];

  /// Creates the table, and its history table when history is enabled.
  ///
  /// With [types] the columns take them, and the bookkeeping columns the
  /// types `dartvel db migrate` gives a generated model's. Without, nothing
  /// is declared, which SQLite and the in-memory adapter accept and
  /// PostgreSQL and MySQL refuse. The history table is the framework's own
  /// shape, and is always typed as the migration types it.
  Future<void> ensureSchema() async {
    final Map<String, String>? declared = types;
    final List<String> definitions = declared == null
        ? _storedColumns.map(quotedName).toList()
        : <String>[
            for (final String column in columns)
              '${quotedName(column)} ${declared[column]}',
            '${quotedName(versionColumn)} INTEGER NOT NULL DEFAULT 1',
            '${quotedName(deletedColumn)} TEXT',
          ];
    await database.execute(
      'CREATE TABLE IF NOT EXISTS $quotedTable (${definitions.join(', ')})',
    );
    if (historyPolicy != null) {
      await database.execute(
        'CREATE TABLE IF NOT EXISTS $quotedHistoryTable (entry_id TEXT, '
        'record_key TEXT, record_version INTEGER, actor TEXT, tenant TEXT, '
        'transaction_id TEXT, occurred_at TEXT, changes TEXT, '
        'deleted INTEGER, restored INTEGER)',
      );
    }
  }

  /// The record with [id], or null. A soft-deleted record is null unless
  /// [withDeleted].
  Future<DVRecord?> read(Object id, {bool withDeleted = false}) async {
    final DVRecordPreview? preview = _previewHere;
    if (preview != null && '$id' == preview.key) return _previewed(preview);
    return _readStored(id, withDeleted: withDeleted);
  }

  Future<DVRecord?> _readStored(Object id, {bool withDeleted = false}) async {
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT * FROM $quotedTable WHERE ${quotedName(key)} = ?$_scopeAnd',
      <Object?>[id, ..._scopeParams],
    );
    if (rows.isEmpty) return null;
    final DVRecord record = _fromRow(rows.first);
    if (!withDeleted && record.deletedAt != null) return null;
    return record;
  }

  /// Whether a live record holds [value] in [column], leaving out the record
  /// whose key is [exceptKey]: the question `DVRule.unique` and `DVRule.exists`
  /// ask a model before a write. Scoped like every other read, so one tenant's
  /// value is not taken by another's.
  Future<bool> hasValue(
    String column,
    Object? value, {
    Object? exceptKey,
  }) async {
    if (!columns.contains(column)) {
      throw ArgumentError.value(column, 'column', 'is not one of the columns');
    }
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT * FROM $quotedTable WHERE ${quotedName(column)} = ?$_scopeAnd',
      <Object?>[value, ..._scopeParams],
    );
    for (final Map<String, Object?> row in rows) {
      final DVRecord record = _fromRow(row);
      if (record.deletedAt != null) continue;
      if (exceptKey != null && '${record.values[key]}' == '$exceptKey') continue;
      return true;
    }
    return false;
  }

  /// Every record, excluding soft-deleted ones unless [withDeleted].
  Future<List<DVRecord>> all({bool withDeleted = false}) async {
    final DVRecordPreview? preview = _previewHere;
    if (preview != null) {
      return <DVRecord>[
        for (final DVRecord record in await _allStored(withDeleted: withDeleted))
          if ('${record.key}' != preview.key) record,
        await _previewed(preview),
      ];
    }
    return _allStored(withDeleted: withDeleted);
  }

  Future<List<DVRecord>> _allStored({bool withDeleted = false}) async {
    final List<String> where = <String>[
      if (scope != null) '${quotedName(scope!.column)} = ?',
      if (!withDeleted && softDelete) '${quotedName(deletedColumn)} IS NULL',
    ];
    final List<Map<String, Object?>> rows = await database.query(
      where.isEmpty
          ? 'SELECT * FROM $quotedTable'
          : 'SELECT * FROM $quotedTable WHERE ${where.join(' AND ')}',
      _scopeParams,
    );
    return <DVRecord>[
      for (final Map<String, Object?> row in rows)
        if (withDeleted || _fromRow(row).deletedAt == null) _fromRow(row),
    ];
  }

  /// The preview being served, when it is of a record of this table.
  DVRecordPreview? get _previewHere {
    final DVRecordPreview? preview = DVRecordPreview.current;
    return preview != null && preview.table == table ? preview : null;
  }

  /// The previewed record as its draft holds it, over what is stored: the
  /// stored row's version and the columns the draft does not name.
  Future<DVRecord> _previewed(DVRecordPreview preview) async {
    final DVRecord? stored =
        await _readStored(preview.values[key] ?? preview.key, withDeleted: true);
    final DVRecordScope? scoped = scope;
    return DVRecord(
      key: stored?.key ?? preview.values[key] ?? preview.key,
      version: stored?.version ?? 0,
      values: <String, Object?>{
        ...?stored?.values,
        for (final MapEntry<String, Object?> entry in preview.values.entries)
          if (columns.contains(entry.key)) entry.key: entry.value,
        if (scoped != null) scoped.column: scoped.value,
      },
    );
  }

  /// The compiler for the database these rows live in.
  DVSqlCompiler get _compiler => DVSqlCompiler(
        dvSqlDialectOf(_database ?? const DVDatabase().adapter),
      );

  /// [where] narrowed to what this table may show: its tenant's rows, and
  /// the live ones unless [withDeleted].
  DVFilter visibleFilter(DVFilter? where, {bool withDeleted = false}) =>
      _visible(where, withDeleted);

  DVFilter _visible(DVFilter? where, bool withDeleted) {
    final DVRecordScope? scoped = scope;
    return DVFilter.all(<DVFilter>[
      if (scoped != null) DVFilter.equals(scoped.column, scoped.value),
      if (softDelete && !withDeleted) const DVFilter.isNull(deletedColumn),
      if (where != null) where,
    ]);
  }

  /// The records [where] picks, in [orderBy], at most [limit] of them after
  /// skipping [offset].
  ///
  /// The filter, the order and the paging are the database's: nothing is
  /// loaded to be filtered here. The tenant scope and soft delete apply as
  /// they do to [all].
  Future<List<DVRecord>> select({
    DVFilter? where,
    List<DVSort> orderBy = const <DVSort>[],
    int? limit,
    int? offset,
    bool withDeleted = false,
  }) async {
    final DVRecordPreview? preview = _previewHere;
    if (preview != null) {
      // Read past the page by one record, without the previewed one, and
      // put the draft where the order puts it if the filter picks it.
      final List<DVRecord> rows = <DVRecord>[
        for (final DVRecord record in await _selectStored(
          where: where,
          orderBy: orderBy,
          limit: limit == null ? null : (offset ?? 0) + limit + 1,
          withDeleted: withDeleted,
        ))
          if ('${record.key}' != preview.key) record,
      ];
      final DVRecord mine = await _previewed(preview);
      if (DVRecordPreview.picks(_visible(where, withDeleted), mine.values)) {
        rows.add(mine);
        DVRecordPreview.sorted<DVRecord>(
            rows, orderBy, (DVRecord record) => record.values);
      }
      return rows.skip(offset ?? 0).take(limit ?? rows.length).toList();
    }
    return _selectStored(
      where: where,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
      withDeleted: withDeleted,
    );
  }

  Future<List<DVRecord>> _selectStored({
    DVFilter? where,
    List<DVSort> orderBy = const <DVSort>[],
    int? limit,
    int? offset,
    bool withDeleted = false,
  }) async {
    final DVSqlCompiler compiler = _compiler;
    final List<Object?> params = <Object?>[];
    final StringBuffer sql = StringBuffer('SELECT * FROM $quotedTable')
      ..write(compiler.where(_visible(where, withDeleted), params))
      ..write(compiler.orderBy(orderBy));
    if (limit != null) sql.write(' LIMIT ${DVSqlCompiler.count(limit)}');
    if (offset != null) {
      // MySQL and SQLite accept OFFSET only after a LIMIT.
      if (limit == null) sql.write(' LIMIT 9223372036854775807');
      sql.write(' OFFSET ${DVSqlCompiler.count(offset)}');
    }
    final List<Map<String, Object?>> rows =
        await database.query(sql.toString(), params);
    return <DVRecord>[for (final Map<String, Object?> row in rows) _fromRow(row)];
  }

  /// How many records [where] picks.
  Future<int> countWhere({DVFilter? where, bool withDeleted = false}) async {
    final DVRecordPreview? preview = _previewHere;
    if (preview != null) {
      final int others = await _countStored(
        where: DVFilter.all(<DVFilter>[
          if (where != null) where,
          DVFilter.not(DVFilter.equals(key, (await _previewed(preview)).key)),
        ]),
        withDeleted: withDeleted,
      );
      final DVRecord mine = await _previewed(preview);
      return others +
          (DVRecordPreview.picks(_visible(where, withDeleted), mine.values) ? 1 : 0);
    }
    return _countStored(where: where, withDeleted: withDeleted);
  }

  Future<int> _countStored({DVFilter? where, bool withDeleted = false}) async {
    final List<Object?> params = <Object?>[];
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT COUNT(*) AS n FROM $quotedTable'
      '${_compiler.where(_visible(where, withDeleted), params)}',
      params,
    );
    return rows.isEmpty ? 0 : _asInt(rows.first['n']);
  }

  /// `SUM`, `AVG`, `MIN` or `MAX` ([function]) of [column] over the records
  /// [where] picks, as the database computes it: null where none has a value.
  Future<Object?> aggregate(
    String function,
    String column, {
    DVFilter? where,
    bool withDeleted = false,
  }) async {
    if (!const <String>{'sum', 'avg', 'min', 'max'}.contains(function)) {
      throw ArgumentError.value(function, 'function', 'is not an aggregate');
    }
    if (!_identifier.hasMatch(column)) {
      throw ArgumentError.value(column, 'column', 'not a plain SQL identifier');
    }
    final List<Object?> params = <Object?>[];
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT ${function.toUpperCase()}(${quotedName(column)}) AS v FROM $quotedTable'
      '${_compiler.where(_visible(where, withDeleted), params)}',
      params,
    );
    return rows.isEmpty ? null : rows.first['v'];
  }

  /// Stores [values]: inserts a new record, or updates an existing one
  /// checked against [base], the record as this writer read it.
  ///
  /// An update with no [base] is refused under [DVConflict.ask]: a writer that
  /// never read the row cannot know what it is replacing.
  Future<DVWriteResult> write(
    Map<String, Object?> values, {
    DVRecord? base,
    DVConflict onConflict = DVConflict.ask,
    String? actor,
    String? tenant,
  }) async {
    final DVRecordScope? scoped = scope;
    if (scoped != null &&
        values.containsKey(scoped.column) &&
        !_same(values[scoped.column], scoped.value)) {
      // Refused rather than overridden: a caller naming another tenant has a
      // bug, and quietly storing the row under this one hides it.
      throw ArgumentError.value(values[scoped.column], scoped.column,
          'is not the scope of this table (${scoped.value})');
    }
    final Map<String, Object?> mine = _normalize(values);
    if (scoped != null) mine[scoped.column] = scoped.value;
    tenant = _tenant(tenant);
    final Object? id = mine[key];
    if (id == null) {
      throw ArgumentError.value(values, 'values', 'has no $key');
    }

    final DVRecord? current = await read(id, withDeleted: true);
    if (current == null) {
      return DVWriteResult(await _insert(id, mine, actor, tenant),
          inserted: true);
    }

    if (versioned && base?.version != current.version) {
      final DVConflictError conflict = DVConflictError(
        table: table,
        key: id,
        mine: mine,
        theirs: current.values,
        base: base?.values,
        expectedVersion: base?.version,
        actualVersion: current.version,
      );
      final Map<String, Object?> target;
      switch (onConflict.name) {
        case 'ask':
          throw conflict;
        case 'serverWins':
          return DVWriteResult(current, conflict: conflict, discarded: true);
        case 'lastWriteWins':
          target = mine;
        case 'fieldMerge':
          final Map<String, Object?>? read = base?.values;
          if (read == null) throw conflict;
          target = <String, Object?>{
            for (final String column in columns)
              column: _same(mine[column], read[column])
                  ? current.values[column]
                  : mine[column],
          };
        default:
          target = _normalize(onConflict._resolve!(conflict));
      }
      final DVRecord record = await _update(
        current,
        <String, Object?>{...target, key: id},
        deletedAt: current.deletedAt,
        actor: actor,
        tenant: tenant,
      );
      return DVWriteResult(record, conflict: conflict);
    }

    return DVWriteResult(
      await _update(current, mine,
          deletedAt: current.deletedAt, actor: actor, tenant: tenant),
    );
  }

  /// Deletes the record: marks it when [softDelete], removes it otherwise.
  ///
  /// With [base], the record as this writer read it, the delete is refused
  /// when the row has moved since, as a write is. Either way it applies only
  /// to the row at the version the delete itself read: one rewritten in
  /// between is refused with [DVConflictError] rather than reported deleted.
  Future<void> delete(Object id,
      {DVRecord? base, String? actor, String? tenant}) async {
    tenant = _tenant(tenant);
    final DVRecord? current = await read(id, withDeleted: true);
    if (current == null) return;
    if (versioned && base != null && base.version != current.version) {
      throw DVConflictError(
        table: table,
        key: id,
        mine: const <String, Object?>{},
        theirs: current.values,
        base: base.values,
        expectedVersion: base.version,
        actualVersion: current.version,
      );
    }

    if (softDelete) {
      if (current.deletedAt != null) return;
      await _update(current, current.values,
          deletedAt: _now(), actor: actor, tenant: tenant, deleted: true);
      return;
    }

    final int affected = await database.execute(
      'DELETE FROM $quotedTable WHERE ${quotedName(key)} = ? AND '
        '${quotedName(versionColumn)} = ?$_scopeAnd',
      <Object?>[id, current.version, ..._scopeParams],
    );
    if (affected != 1) {
      // Another write moved the row after it was read. Logging and capturing
      // a deletion now would record one that did not happen.
      final DVRecord? now = await read(id, withDeleted: true);
      throw DVConflictError(
        table: table,
        key: id,
        mine: const <String, Object?>{},
        theirs: now?.values ?? const <String, Object?>{},
        base: current.values,
        expectedVersion: current.version,
        actualVersion: now?.version ?? -1,
      );
    }
    final String? entry;
    try {
      entry = await _log(
        id,
        current.version + 1,
        _diff(current.values, const <String, Object?>{}),
        actor: actor,
        tenant: tenant,
        deleted: true,
      );
    } catch (error) {
      await _insertRow(current);
      throw DVHistoryWriteError(table: table, key: id, cause: error);
    }
    try {
      await capture?.record(
        table: this,
        operation: DVCaptureOp.delete,
        key: id,
        version: current.version + 1,
        values: const <String, Object?>{},
        tenant: tenant,
      );
    } catch (error) {
      await _insertRow(current);
      await _unlog(entry);
      throw DVCaptureWriteError(table: table, key: id, cause: error);
    }
    DVTransactionRunner.activeContext?.compensate(() async {
      await _insertRow(current);
      await _unlog(entry);
    });
  }

  /// Restores a soft-deleted record.
  ///
  /// Refused rather than forced when a live record holds one of its [unique]
  /// fields, because the alternative is two live rows claiming one value.
  Future<DVRecord> restore(Object id, {String? actor, String? tenant}) async {
    tenant = _tenant(tenant);
    final DVRecord? current = await read(id, withDeleted: true);
    if (current == null) {
      throw StateError('$table[$id] does not exist, so it cannot be restored.');
    }
    if (current.deletedAt == null) return current;

    final Set<String> taken = <String>{};
    for (final String field in unique) {
      final Object? value = current.values[field];
      if (value == null) continue;
      final List<Map<String, Object?>> holders = await database.query(
        'SELECT ${quotedName(key)} FROM $quotedTable WHERE ${quotedName(field)} = ? '
        'AND ${quotedName(deletedColumn)} IS NULL'
        '$_scopeAnd',
        <Object?>[value, ..._scopeParams],
      );
      if (holders.any((Map<String, Object?> row) => !_same(row[key], id))) {
        taken.add(field);
      }
    }
    if (taken.isNotEmpty) {
      throw DVRestoreConflictError(table: table, key: id, fields: taken);
    }

    return _update(current, current.values,
        deletedAt: null, actor: actor, tenant: tenant, restored: true);
  }

  /// The record's change log, oldest first. Empty when history is off.
  Future<List<DVHistoryEntry>> history(Object id) async {
    if (historyPolicy == null) return const <DVHistoryEntry>[];
    // Scoped by the tenant each entry was written under, which is the
    // scope's: another tenant's record with the same key is another record.
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT * FROM $quotedHistoryTable WHERE record_key = ? '
      '${scope == null ? '' : 'AND tenant = ? '}'
      'ORDER BY record_version ASC',
      <Object?>[id, if (scope != null) _tenant(null)],
    );
    return rows.map(_entryFromRow).toList(growable: false);
  }

  /// Puts the record back as it was after [to], as a new change.
  ///
  /// A revert adds to the history rather than rewinding it: the entries in
  /// between are the audit. It takes the same version check as any write when
  /// [base] is given, and inside `DV.transaction` rolls back with it.
  /// Sensitive fields changed since [to] cannot be put back -- history holds
  /// that they changed, not what they held -- and are reported in
  /// [DVRevertResult.unrestored].
  Future<DVRevertResult> revert(
    Object id, {
    required DVHistoryEntry to,
    DVRecord? base,
    String? actor,
    String? tenant,
  }) async {
    tenant = _tenant(tenant);
    final DVRecord? current = await read(id, withDeleted: true);
    if (current == null) {
      throw StateError('$table[$id] does not exist, so it cannot be reverted.');
    }

    final List<DVHistoryEntry> entries = await history(id);
    final Map<String, Object?> state = Map<String, Object?>.of(current.values);
    final Set<String> unrestored = <String>{};
    for (final DVHistoryEntry entry in entries.reversed) {
      if (entry.version <= to.version) break;
      entry.changes.forEach((String field, DVFieldChange change) {
        if (change.redacted) {
          unrestored.add(field);
        } else {
          state[field] = change.from;
        }
      });
    }

    if (versioned && base != null && base.version != current.version) {
      throw DVConflictError(
        table: table,
        key: id,
        mine: state,
        theirs: current.values,
        base: base.values,
        expectedVersion: base.version,
        actualVersion: current.version,
      );
    }

    final DVRecord record = await _update(current, state,
        deletedAt: current.deletedAt, actor: actor, tenant: tenant);
    return DVRevertResult(record, unrestored: unrestored);
  }

  /// Removes history entries older than [DVHistory.keep] (`DV-HISTORY-004`),
  /// returning how many. Never touches the records themselves.
  Future<int> prune({DateTime? now}) async {
    final Duration? keep = historyPolicy?.keep;
    if (keep == null) return 0;
    final String cutoff = _stamp((now ?? DateTime.now()).subtract(keep));
    final int removed = await database.execute(
      'DELETE FROM $quotedHistoryTable WHERE occurred_at < ?',
      <Object?>[cutoff],
    );
    if (removed > 0) {
      // A change log that shrinks is evidence leaving the system, so it
      // leaves a line saying how much and under which declaration.
      DVObservability.log(
        'Removed $removed history entries from $table older than the '
        'declared retention of ${keep.inDays} days.',
        level: DVLogLevel.info,
        code: 'DV-HISTORY-004',
        context: <String, Object?>{
          'table': table,
          'removed': removed,
          'keepDays': keep.inDays,
          'before': cutoff,
        },
      );
    }
    return removed;
  }

  // --- writes ---------------------------------------------------------------

  Future<DVRecord> _insert(
    Object id,
    Map<String, Object?> values,
    String? actor,
    String? tenant,
  ) async {
    final DVRecord record = DVRecord(key: id, version: 1, values: values);
    await _insertRow(record);
    final String? entry;
    try {
      entry = await _log(
        id,
        1,
        _diff(const <String, Object?>{}, values),
        actor: actor,
        tenant: tenant,
      );
    } catch (error) {
      await database.execute(
        'DELETE FROM $quotedTable WHERE ${quotedName(key)} = ? AND '
        '${quotedName(versionColumn)} = ?$_scopeAnd',
        <Object?>[id, 1, ..._scopeParams],
      );
      throw DVHistoryWriteError(table: table, key: id, cause: error);
    }
    try {
      await capture?.record(
        table: this,
        operation: DVCaptureOp.insert,
        key: id,
        version: 1,
        values: values,
        tenant: tenant,
      );
    } catch (error) {
      await database.execute(
        'DELETE FROM $quotedTable WHERE ${quotedName(key)} = ? AND '
        '${quotedName(versionColumn)} = ?$_scopeAnd',
        <Object?>[id, 1, ..._scopeParams],
      );
      await _unlog(entry);
      throw DVCaptureWriteError(table: table, key: id, cause: error);
    }
    DVTransactionRunner.activeContext?.compensate(() async {
      await database.execute(
        'DELETE FROM $quotedTable WHERE ${quotedName(key)} = ? AND '
        '${quotedName(versionColumn)} = ?$_scopeAnd',
        <Object?>[id, 1, ..._scopeParams],
      );
      await _unlog(entry);
    });
    return record;
  }

  Future<void> _insertRow(DVRecord record) => database.execute(
        'INSERT INTO $quotedTable (${_storedColumns.map(quotedName).join(', ')}) '
        'VALUES (${List<String>.filled(_storedColumns.length, '?').join(', ')})',
        <Object?>[
          for (final String column in columns) record.values[column],
          record.version,
          record.deletedAt == null ? null : _stamp(record.deletedAt!),
        ],
      );

  /// Moves [current] to [values] at the next version, conditional on the row
  /// still being at [current]'s version, with its history entry.
  Future<DVRecord> _update(
    DVRecord current,
    Map<String, Object?> values, {
    required DateTime? deletedAt,
    String? actor,
    String? tenant,
    bool deleted = false,
    bool restored = false,
  }) async {
    final Map<String, DVFieldChange> changes = _diff(current.values, values);
    final bool deletionChanged = (deletedAt == null) != (current.deletedAt == null);
    if (changes.isEmpty && !deletionChanged) return current;

    final int next = current.version + 1;
    final DVRecord record = DVRecord(
      key: current.key,
      version: next,
      values: values,
      deletedAt: deletedAt,
    );
    final int affected = await _setRow(record, expected: current.version);
    if (affected != 1) {
      final DVRecord? now = await read(current.key, withDeleted: true);
      throw DVConflictError(
        table: table,
        key: current.key,
        mine: values,
        theirs: now?.values ?? const <String, Object?>{},
        base: current.values,
        expectedVersion: current.version,
        actualVersion: now?.version ?? -1,
      );
    }

    final String? entry;
    try {
      entry = await _log(current.key, next, changes,
          actor: actor, tenant: tenant, deleted: deleted, restored: restored);
    } catch (error) {
      await _setRow(current, expected: next);
      throw DVHistoryWriteError(table: table, key: current.key, cause: error);
    }
    try {
      await capture?.record(
        table: this,
        operation: deleted
            ? DVCaptureOp.delete
            : restored
                ? DVCaptureOp.restore
                : DVCaptureOp.update,
        key: current.key,
        version: next,
        values: deleted ? const <String, Object?>{} : values,
        tenant: tenant,
      );
    } catch (error) {
      await _setRow(current, expected: next);
      await _unlog(entry);
      throw DVCaptureWriteError(table: table, key: current.key, cause: error);
    }

    DVTransactionRunner.activeContext?.compensate(() async {
      await _setRow(current, expected: next);
      await _unlog(entry);
    });
    return record;
  }

  /// Writes [record] over the row, if the row is at version [expected].
  Future<int> _setRow(DVRecord record, {required int expected}) {
    final String assignments =
        _storedColumns.map((String column) => '${quotedName(column)} = ?').join(', ');
    return database.execute(
      'UPDATE $quotedTable SET $assignments '
      'WHERE ${quotedName(key)} = ? AND ${quotedName(versionColumn)} = ?$_scopeAnd',
      <Object?>[
        for (final String column in columns) record.values[column],
        record.version,
        record.deletedAt == null ? null : _stamp(record.deletedAt!),
        record.key,
        expected,
        ..._scopeParams,
      ],
    );
  }

  // --- history --------------------------------------------------------------

  Future<String?> _log(
    Object id,
    int version,
    Map<String, DVFieldChange> changes, {
    String? actor,
    String? tenant,
    bool deleted = false,
    bool restored = false,
  }) async {
    if (historyPolicy == null) return null;
    final String entry = _newEntryId();
    await database.execute(
      'INSERT INTO $quotedHistoryTable (entry_id, record_key, record_version, actor, '
      'tenant, transaction_id, occurred_at, changes, deleted, restored) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        entry,
        id,
        version,
        actor,
        tenant,
        DVTransactionRunner.activeContext?.transactionId,
        _stamp(_now()),
        jsonEncode(<String, Object?>{
          for (final MapEntry<String, DVFieldChange> change in changes.entries)
            change.key: change.value.toJson(),
        }),
        deleted ? 1 : 0,
        restored ? 1 : 0,
      ],
    );
    return entry;
  }

  Future<void> _unlog(String? entry) async {
    if (entry == null) return;
    await database.execute(
      'DELETE FROM $quotedHistoryTable WHERE entry_id = ?',
      <Object?>[entry],
    );
  }

  /// What changed from [before] to [after], with sensitive fields recorded as
  /// changed and never as values -- copying one into a change log would defeat
  /// its exclusion from logs and traces in the one place nobody looks.
  Map<String, DVFieldChange> _diff(
    Map<String, Object?> before,
    Map<String, Object?> after,
  ) =>
      dvFieldChanges(before, after, fields: columns, sensitive: sensitive);

  DVHistoryEntry _entryFromRow(Map<String, Object?> row) {
    final Object? raw = row['changes'];
    final Map<String, Object?> decoded = raw is String && raw.isNotEmpty
        ? (jsonDecode(raw) as Map<String, Object?>)
        : const <String, Object?>{};
    return DVHistoryEntry(
      id: '${row['entry_id']}',
      key: row['record_key'] ?? '',
      version: _asInt(row['record_version']),
      at: DateTime.parse('${row['occurred_at']}'),
      changes: <String, DVFieldChange>{
        for (final MapEntry<String, Object?> change in decoded.entries)
          change.key:
              DVFieldChange.fromJson(change.value! as Map<String, Object?>),
      },
      actor: row['actor'] as String?,
      tenant: row['tenant'] as String?,
      transactionId: row['transaction_id'] as String?,
      deleted: _asBool(row['deleted']),
      restored: _asBool(row['restored']),
    );
  }

  // --- values ---------------------------------------------------------------

  Map<String, Object?> _normalize(Map<String, Object?> values) {
    final Iterable<String> unknown =
        values.keys.where((String name) => !columns.contains(name));
    if (unknown.isNotEmpty) {
      // Refused rather than dropped: a field silently not stored reads back as
      // a save that worked.
      throw ArgumentError.value(
          unknown.join(', '), 'values', 'are not columns of $table');
    }
    return <String, Object?>{
      for (final String column in columns) column: values[column],
    };
  }

  DVRecord _fromRow(Map<String, Object?> row) {
    final Object? deleted = row[deletedColumn];
    // PostgreSQL folds an unquoted column name to lower case, so `placedAt`
    // comes back as `placedat`: a column is read by either spelling.
    Object? read(String column) =>
        row.containsKey(column) ? row[column] : row[column.toLowerCase()];
    return DVRecord(
      key: read(key) ?? '',
      version: _asInt(row[versionColumn]),
      values: <String, Object?>{
        for (final String column in columns) column: read(column),
      },
      deletedAt: deleted == null ? null : DateTime.parse('$deleted'),
    );
  }
}

/// The database `DV.Database` is configured with, as an adapter.
class _ConfiguredDatabase implements DVDatabaseAdapter {
  const _ConfiguredDatabase();

  @override
  Future<List<Map<String, Object?>>> query(String sql,
          [List<Object?>? params]) =>
      const DVDatabase().query(sql, params);

  @override
  Future<int> execute(String sql, [List<Object?>? params]) =>
      const DVDatabase().execute(sql, params);
}

bool _same(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  return a == b;
}

Object? _jsonSafe(Object? value) =>
    value == null || value is num || value is String || value is bool
        ? value
        : '$value';

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

bool _asBool(Object? value) => value == true || value == 1 || value == '1';

DateTime _now() => DateTime.now().toUtc();

/// A timestamp at millisecond precision in UTC, so stored stamps compare
/// correctly as strings: Dart omits microseconds when they are zero, and
/// `.123Z` sorts after `.123456Z`.
String _stamp(DateTime time) => DateTime.fromMillisecondsSinceEpoch(
      time.toUtc().millisecondsSinceEpoch,
      isUtc: true,
    ).toIso8601String();

final math.Random _entryRandom = math.Random();
int _entryCounter = 0;

String _newEntryId() {
  _entryCounter = (_entryCounter + 1) & 0xFFFFFF;
  return 'h-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-'
      '${_entryCounter.toRadixString(36)}-'
      '${_entryRandom.nextInt(0x7FFFFFFF).toRadixString(36)}';
}

/// What changed in [fields] from [before] to [after]: the one differ behind a
/// record's history and Studio's Activity log.
///
/// A field in [sensitive] is recorded as changed and never with its values --
/// copying one into a change log would defeat its exclusion from logs and
/// traces in the one place nobody looks.
Map<String, DVFieldChange> dvFieldChanges(
  Map<String, Object?> before,
  Map<String, Object?> after, {
  required Iterable<String> fields,
  Set<String> sensitive = const <String>{},
}) =>
    <String, DVFieldChange>{
      for (final String field in fields)
        if (!_same(before[field], after[field]))
          field: sensitive.contains(field)
              ? const DVFieldChange.redacted()
              : DVFieldChange(
                  from: _jsonSafe(before[field]),
                  to: _jsonSafe(after[field]),
                ),
    };
