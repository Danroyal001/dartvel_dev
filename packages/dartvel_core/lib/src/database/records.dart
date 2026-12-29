/// Records: one set of operations every database engine implements.
///
/// A model, a Studio page and a queued job are records -- a key, some fields
/// and a version -- and only the engine underneath should know whether they
/// sit in a SQL table or a MongoDB collection. [DVRecordAdapter] is that
/// contract, with a [DVFilter] tree where a SQL string used to be:
/// [DVSqlRecordAdapter] compiles it to parameterised SQL, and a document
/// engine maps the same tree to its own query. See Storage-Neutral Records in
/// NEW_SPEC.md.
library dartvel_core.database.records;

import 'adapter.dart';
import 'framework_tables.dart' show dvEnsureFrameworkTable;
import 'sql_compiler.dart';

/// How a field is stored, for engines that declare types.
enum DVFieldType {
  text('TEXT'),
  integer('BIGINT'),
  real('DOUBLE PRECISION'),

  /// Stored as 1 or 0 where the engine has no boolean.
  boolean('BIGINT');

  const DVFieldType(this.sql);

  /// The column type the SQL engine declares.
  final String sql;
}

/// A collection: its name, the field that identifies a record, and the
/// fields a record has.
class DVRecordShape {
  const DVRecordShape({
    required this.collection,
    this.key,
    required this.fields,
    this.indexes = const <DVRecordIndex>[],
  });

  /// The indexes the collection asks its engine for, beyond its key. An
  /// engine that indexes on its own, or has nothing to ask for, ignores
  /// them; a unique one is also a rule the caller checks, so a collection
  /// whose values already repeat still refuses the next repeat.
  final List<DVRecordIndex> indexes;

  final String collection;

  /// The field no two records share, or null for a collection such as a log
  /// where no one field identifies a record.
  final String? key;

  /// Every field, the key included, with how it is stored.
  final Map<String, DVFieldType> fields;
}

/// An index over one field or several, and whether no two records may share
/// the combination.
class DVRecordIndex {
  const DVRecordIndex(this.fields, {this.unique = false});

  final List<String> fields;
  final bool unique;

  /// The name an engine that names its indexes gives this one on
  /// [collection]: the same every time, so asking twice asks for one index.
  String nameOn(String collection) =>
      '${collection.split('.').last}_${fields.join('_')}_${unique ? 'unique' : 'idx'}';
}

/// A comparison a [DVFilter] can make.
enum DVCompare {
  equal('='),
  notEqual('!='),
  less('<'),
  lessOrEqual('<='),
  greater('>'),
  greaterOrEqual('>=');

  const DVCompare(this.sql);

  final String sql;
}

/// How a text field is matched by [DVFilter.text].
enum DVTextMatch { contains, startsWith, endsWith }

/// Which records an operation applies to: a tree of comparisons, rather than
/// a WHERE string only a SQL engine could run.
///
/// It compares as SQL does: a comparison against a missing or null value
/// never matches, [DVFilter.isNull] is how null is found. Beneath [not] the
/// same three-valued logic holds -- `not (note = 'x')` does not pick a record
/// whose note is null, because whether null equals `'x'` is unknown, and not
/// unknown is unknown.
sealed class DVFilter {
  const DVFilter();

  /// [field] compared with [value] by [compare].
  ///
  /// With [numeric], the field's values are compared as numbers whatever
  /// they are kept as: a number in a text field (every field a person
  /// designs in Studio is one) otherwise compares as text, and "10" is less
  /// than "9". A value that is not a number is then no value at all.
  const factory DVFilter.compare(
    String field,
    DVCompare compare,
    Object? value, {
    bool numeric,
  }) = DVFieldFilter;

  /// [field] equal to [value].
  factory DVFilter.equals(String field, Object? value) =>
      DVFieldFilter(field, DVCompare.equal, value);

  /// [field] missing or null.
  const factory DVFilter.isNull(String field) = DVNullFilter;

  /// [field] present and not null.
  factory DVFilter.isNotNull(String field) => DVNullFilter(field, negate: true);

  /// Every one of [filters]. None at all matches everything, and is refused
  /// by an update or a delete.
  const factory DVFilter.all(List<DVFilter> filters) = DVAllFilter;

  /// At least one of [filters].
  const factory DVFilter.any(List<DVFilter> filters) = DVAnyFilter;

  /// [field] equal to one of [values]. None at all picks nothing.
  const factory DVFilter.inList(String field, List<Object?> values) =
      DVInFilter;

  /// Every record [filter] does not pick, with SQL's rule that a record whose
  /// answer is unknown (a null compared) is not picked either.
  const factory DVFilter.not(DVFilter filter) = DVNotFilter;

  /// [field], a text, containing, starting or ending with [value], as
  /// [match] says. Case-insensitive unless [caseSensitive]. A `%` or `_` in
  /// [value] is itself, not a wildcard.
  const factory DVFilter.text(
    String field,
    DVTextMatch match,
    String value, {
    bool caseSensitive,
  }) = DVTextFilter;

  /// [field] compared with [other], a second field of the same record.
  const factory DVFilter.columns(
    String field,
    DVCompare compare,
    String other,
  ) = DVColumnFilter;

  /// [field] is the [keyColumn] of one of the records of [table] that
  /// [filter] picks: a relation's condition, `customer in (select id from
  /// customers where region = 'EU')`. Only an engine that runs SQL can answer
  /// it; a record engine without joins refuses, naming it.
  const factory DVFilter.in_(
    String field,
    String table,
    String keyColumn,
    DVFilter? filter,
  ) = DVSubqueryFilter;

  /// Whether [record] is one of the records this filter picks.
  bool matches(Map<String, Object?> record) => evaluate(record) == true;

  /// True, false, or null where the answer is unknown, as SQL's is when a
  /// null is compared.
  bool? evaluate(Map<String, Object?> record);

  /// True when the filter picks every record.
  bool get isEmpty => false;
}

/// A field compared with a value.
final class DVFieldFilter extends DVFilter {
  const DVFieldFilter(this.field, this.compare, this.value,
      {this.numeric = false});

  final String field;
  final DVCompare compare;
  final Object? value;

  /// Whether the field's values are compared as numbers: see
  /// [DVFilter.compare].
  final bool numeric;

  @override
  bool? evaluate(Map<String, Object?> record) => numeric
      ? _compareOutcome(dvAsNumber(record[field]), dvAsNumber(value), compare)
      : _compareOutcome(record[field], value, compare);
}

/// [value] as a number: itself when it is one, its text read as one, and
/// null for anything else -- how a comparison with `numeric` reads a value
/// on an engine with no SQL to cast it.
num? dvAsNumber(Object? value) => switch (value) {
      null => null,
      final num n => n,
      final bool b => b ? 1 : 0,
      _ => num.tryParse('$value'.trim()),
    };

bool? _compareOutcome(Object? actual, Object? expected, DVCompare compare) {
  if (actual == null || expected == null) return null;
  final int order = _compareValues(actual, expected);
  return switch (compare) {
    DVCompare.equal => order == 0,
    DVCompare.notEqual => order != 0,
    DVCompare.less => order < 0,
    DVCompare.lessOrEqual => order <= 0,
    DVCompare.greater => order > 0,
    DVCompare.greaterOrEqual => order >= 0,
  };
}

/// A field that is, or is not, null.
final class DVNullFilter extends DVFilter {
  const DVNullFilter(this.field, {this.negate = false});

  final String field;

  /// True for "is not null".
  final bool negate;

  @override
  bool? evaluate(Map<String, Object?> record) =>
      (record[field] == null) != negate;
}

/// Every one of a list of filters.
final class DVAllFilter extends DVFilter {
  const DVAllFilter(this.filters);

  final List<DVFilter> filters;

  @override
  bool? evaluate(Map<String, Object?> record) {
    bool? result = true;
    for (final DVFilter filter in filters) {
      final bool? answer = filter.evaluate(record);
      if (answer == false) return false;
      if (answer == null) result = null;
    }
    return result;
  }

  @override
  bool get isEmpty => filters.every((DVFilter f) => f.isEmpty);
}

/// At least one of a list of filters.
final class DVAnyFilter extends DVFilter {
  const DVAnyFilter(this.filters);

  final List<DVFilter> filters;

  @override
  bool? evaluate(Map<String, Object?> record) {
    bool? result = false;
    for (final DVFilter filter in filters) {
      final bool? answer = filter.evaluate(record);
      if (answer == true) return true;
      if (answer == null) result = null;
    }
    return result;
  }
}

/// A field equal to one of a list of values.
final class DVInFilter extends DVFilter {
  const DVInFilter(this.field, this.values);

  final String field;
  final List<Object?> values;

  @override
  bool? evaluate(Map<String, Object?> record) {
    final Object? actual = record[field];
    if (actual == null) return values.isEmpty ? false : null;
    for (final Object? value in values) {
      if (value != null && _compareValues(actual, value) == 0) return true;
    }
    return false;
  }
}

/// A field that is the key of a record another table's filter picks.
final class DVSubqueryFilter extends DVFilter {
  const DVSubqueryFilter(this.field, this.table, this.keyColumn, this.filter);

  final String field;
  final String table;
  final String keyColumn;
  final DVFilter? filter;

  @override
  bool? evaluate(Map<String, Object?> record) => throw UnsupportedError(
    'A condition on a related model ($field is a key of $table) needs a '
    'database that runs SQL: SQLite, PostgreSQL or MySQL. This one answers '
    'records only, and an answer it guessed would look exactly like a right one.',
  );
}

/// The records a filter does not pick.
final class DVNotFilter extends DVFilter {
  const DVNotFilter(this.filter);

  final DVFilter filter;

  @override
  bool? evaluate(Map<String, Object?> record) {
    final bool? answer = filter.evaluate(record);
    return answer == null ? null : !answer;
  }
}

/// A text field containing, starting or ending with a value.
final class DVTextFilter extends DVFilter {
  const DVTextFilter(
    this.field,
    this.match,
    this.value, {
    this.caseSensitive = false,
  });

  final String field;
  final DVTextMatch match;
  final String value;
  final bool caseSensitive;

  @override
  bool? evaluate(Map<String, Object?> record) {
    final Object? actual = record[field];
    if (actual == null) return null;
    String text = '$actual';
    String wanted = value;
    if (!caseSensitive) {
      text = text.toLowerCase();
      wanted = wanted.toLowerCase();
    }
    return switch (match) {
      DVTextMatch.contains => text.contains(wanted),
      DVTextMatch.startsWith => text.startsWith(wanted),
      DVTextMatch.endsWith => text.endsWith(wanted),
    };
  }
}

/// A field compared with another field of the same record.
final class DVColumnFilter extends DVFilter {
  const DVColumnFilter(this.field, this.compare, this.other);

  final String field;
  final DVCompare compare;
  final String other;

  @override
  bool? evaluate(Map<String, Object?> record) =>
      _compareOutcome(record[field], record[other], compare);
}

/// An order to return records in.
///
/// Nulls count as the smallest value, so they come first ascending and last
/// descending, on every engine: [nullsFirst] says otherwise. PostgreSQL
/// sorts them the other way unless told, which is why the choice is always
/// written out for it.
class DVSort {
  const DVSort(this.field,
      {this.descending = false, this.nullsFirst, this.numeric = false});

  final String field;
  final bool descending;

  /// Whether the field's values are ordered as numbers whatever they are
  /// kept as: see [DVFilter.compare].
  final bool numeric;

  /// Where records with no value for [field] go: true first, false last,
  /// null for the default above.
  final bool? nullsFirst;
}

/// The operations every database engine implements.
///
/// Framework code persists through these rather than through SQL strings, so
/// that a project on a document database gets the same Studio, models and
/// stores as one on PostgreSQL. `DV.Database.records` is the one for the
/// configured database.
abstract interface class DVRecordAdapter {
  /// The record operations for [database]: itself when it is a record
  /// engine, as a document database is, and otherwise compiled to SQL for it.
  static DVRecordAdapter over(DVDatabaseAdapter database) =>
      database is DVRecordAdapter
      ? database as DVRecordAdapter
      : DVSqlRecordAdapter(database);

  /// The collection exists with [shape]'s fields.
  Future<void> ensure(DVRecordShape shape);

  /// The records [where] picks, in [orderBy], at most [limit] of them after
  /// skipping [offset], with only [fields] when given.
  Future<List<Map<String, Object?>>> find(
    String collection, {
    DVFilter? where,
    List<DVSort> orderBy = const <DVSort>[],
    int? limit,
    int? offset,
    List<String>? fields,
  });

  /// How many records [where] picks.
  Future<int> count(String collection, {DVFilter? where});

  /// Adds one record.
  Future<void> insert(String collection, Map<String, Object?> record);

  /// Applies [changes] to the records [where] picks, and answers how many.
  ///
  /// An optimistic write names the version it read in [where]; nought
  /// changed is the conflict.
  Future<int> update(
    String collection,
    Map<String, Object?> changes, {
    required DVFilter where,
  });

  /// Removes the records [where] picks, and answers how many.
  Future<int> delete(String collection, {required DVFilter where});
}

/// The record operations compiled to SQL, for SQLite, PostgreSQL, MySQL and
/// the in-memory development database.
///
/// Every name is checked to be an identifier and every value is a parameter,
/// so nothing a record holds can become SQL.
class DVSqlRecordAdapter implements DVRecordAdapter {
  /// Over [database], or `DV.Database` -- with its tenant checks -- when none
  /// is given.
  DVSqlRecordAdapter([DVDatabaseAdapter? database]) : _database = database;

  final DVDatabaseAdapter? _database;

  Future<List<Map<String, Object?>>> _query(String sql, List<Object?> params) =>
      _database == null
      ? const DVDatabase().query(sql, params)
      : _database.query(sql, params);

  Future<int> _execute(String sql, List<Object?> params) => _database == null
      ? const DVDatabase().execute(sql, params)
      : _database.execute(sql, params);

  /// The shapes ensured on each database, so a store that ensures its
  /// collection before every operation pays for it once per process. Keyed by
  /// the collection and its fields: a shape that has grown a field since --
  /// a destination following a model's schema -- is ensured again, and
  /// the field added.
  static final Expando<Set<String>> _ensured = Expando<Set<String>>();

  static String _shapeKey(DVRecordShape shape) =>
      '${shape.collection}(${(shape.fields.keys.toList()..sort()).join(',')})'
      '[${<String>[for (final DVRecordIndex i in shape.indexes) i.nameOn(shape.collection)].join(',')}]';

  @override
  Future<void> ensure(DVRecordShape shape) async {
    final DVDatabaseAdapter database = _database ?? const DVDatabase().adapter;
    final Set<String> done = _ensured[database] ??= <String>{};
    final String ensured = _shapeKey(shape);
    if (done.contains(ensured)) return;
    final DVSqlCompiler sql = DVSqlCompiler(dvSqlDialectOf(database));
    final String table = sql.table(shape.collection);
    final String columns = <String>[
      for (final MapEntry<String, DVFieldType> field in shape.fields.entries)
        field.key == shape.key
            // MySQL cannot index TEXT without a prefix length, so a text key
            // is VARCHAR(255), as the framework's other keyed tables are.
            ? '${sql.identifier(field.key)} ${field.value == DVFieldType.text ? 'VARCHAR(255)' : field.value.sql} PRIMARY KEY'
            : '${sql.identifier(field.key)} ${field.value.sql}',
    ].join(', ');
    // Through the framework-table check: every column typed, and on
    // PostgreSQL and MySQL an integer column an earlier release made 32 bits
    // wide is widened, or refused with its plan when it has rows.
    await dvEnsureFrameworkTable(
      database,
      'CREATE TABLE IF NOT EXISTS $table ($columns)',
    );
    // A table from an earlier release keeps the columns it was made with.
    // Selecting a column the table lacks fails on SQLite, PostgreSQL and
    // MySQL alike, and ADD COLUMN is the one ALTER all three share -- the
    // same repair dartvel db migrate makes for a model.
    for (final MapEntry<String, DVFieldType> field in shape.fields.entries) {
      final String column = sql.identifier(field.key);
      try {
        await _query('SELECT $column FROM $table LIMIT 0', const <Object?>[]);
      } on Object {
        await _execute(
          'ALTER TABLE $table ADD COLUMN $column ${field.value.sql}',
          const <Object?>[],
        );
      }
    }
    for (final DVRecordIndex index in shape.indexes) {
      final String columns = index.fields.map(sql.identifier).join(', ');
      try {
        await _execute(
          'CREATE ${index.unique ? 'UNIQUE ' : ''}INDEX IF NOT EXISTS '
          '${sql.identifier(index.nameOn(shape.collection))} ON $table ($columns)',
          const <Object?>[],
        );
      } on Object {
        // MySQL has no IF NOT EXISTS for an index, and a unique index over
        // values that already repeat cannot be made. Either way the caller
        // checks the rule on every write, which is what holds it; the index
        // is what makes that check fast where the engine agreed to one.
      }
    }
    done.add(ensured);
  }

  @override
  Future<List<Map<String, Object?>>> find(
    String collection, {
    DVFilter? where,
    List<DVSort> orderBy = const <DVSort>[],
    int? limit,
    int? offset,
    List<String>? fields,
  }) {
    final List<Object?> params = <Object?>[];
    final StringBuffer sql = StringBuffer('SELECT ')
      ..write(fields == null ? '*' : fields.map(_sql.identifier).join(', '))
      ..write(' FROM ${_sql.table(collection)}')
      ..write(_sql.where(where, params));
    sql.write(_sql.orderBy(orderBy));
    if (limit != null) sql.write(' LIMIT ${_count(limit)}');
    if (offset != null) sql.write(' OFFSET ${_count(offset)}');
    return _query(sql.toString(), params);
  }

  @override
  Future<int> count(String collection, {DVFilter? where}) async {
    final List<Object?> params = <Object?>[];
    final List<Map<String, Object?>> rows = await _query(
      'SELECT COUNT(*) AS n FROM ${_sql.table(collection)}${_sql.where(where, params)}',
      params,
    );
    final Object? n = rows.isEmpty ? 0 : rows.first['n'];
    return n is int ? n : int.parse('$n');
  }

  @override
  Future<void> insert(String collection, Map<String, Object?> record) async {
    final List<String> names = record.keys.map(_sql.identifier).toList();
    await _execute(
      'INSERT INTO ${_sql.table(collection)} (${names.join(', ')}) '
      'VALUES (${List<String>.filled(names.length, '?').join(', ')})',
      record.values.map(_value).toList(),
    );
  }

  @override
  Future<int> update(
    String collection,
    Map<String, Object?> changes, {
    required DVFilter where,
  }) {
    _refuseEverything(where, 'update');
    final List<Object?> params = changes.values.map(_value).toList();
    final String assignments = changes.keys
        .map((String k) => '${_sql.identifier(k)} = ?')
        .join(', ');
    return _execute(
      'UPDATE ${_sql.table(collection)} SET $assignments${_sql.where(where, params)}',
      params,
    );
  }

  @override
  Future<int> delete(String collection, {required DVFilter where}) {
    _refuseEverything(where, 'delete');
    final List<Object?> params = <Object?>[];
    return _execute(
      'DELETE FROM ${_sql.table(collection)}${_sql.where(where, params)}',
      params,
    );
  }

  /// An update or a delete with a filter that picks everything is almost
  /// always a filter built from an empty list by mistake.
  static void _refuseEverything(DVFilter where, String operation) {
    if (where.isEmpty) {
      throw ArgumentError.value(
        where,
        'where',
        'An empty filter would $operation every record',
      );
    }
  }

  /// The compiler for the database this adapter writes to.
  DVSqlCompiler get _sql => DVSqlCompiler(
    dvSqlDialectOf(_database ?? const DVDatabase().adapter),
  );

  static int _count(int n) => DVSqlCompiler.count(n);
  static Object? _value(Object? value) => DVSqlCompiler.value(value);
}

/// [rows] in [orderBy], compared as the in-memory engine compares values:
/// nulls smallest unless a sort says where they go.
List<T> dvSortRecordMaps<T>(
  List<T> rows,
  List<DVSort> orderBy,
  Map<String, Object?> Function(T row) values,
) {
  if (orderBy.isEmpty) return rows;
  return rows
    ..sort((T left, T right) {
      final Map<String, Object?> a = values(left);
      final Map<String, Object?> b = values(right);
      for (final DVSort sort in orderBy) {
        // A number kept as text compares by its value when the sort says so.
        final Object? x = sort.numeric ? dvAsNumber(a[sort.field]) : a[sort.field];
        final Object? y = sort.numeric ? dvAsNumber(b[sort.field]) : b[sort.field];
        if (x == null || y == null) {
          if (x == null && y == null) continue;
          // Nulls are the smallest value: first ascending, last
          // descending, unless the sort says where they go.
          final bool nullsFirst = sort.nullsFirst ?? !sort.descending;
          return (x == null) == nullsFirst ? -1 : 1;
        }
        final int order = _compareValues(x, y);
        if (order != 0) return sort.descending ? -order : order;
      }
      return 0;
    });
}

int _compareValues(Object a, Object b) {
  if (a is num && b is num) return a.compareTo(b);
  if (a is String && b is String) return a.compareTo(b);
  if (a is bool && b is bool) return (a ? 1 : 0).compareTo(b ? 1 : 0);
  if (a is bool && b is num) return (a ? 1 : 0).compareTo(b);
  if (a is num && b is bool) return a.compareTo(b ? 1 : 0);
  return a.toString().compareTo(b.toString());
}

/// An in-memory database that runs the record operations and no SQL.
///
/// It stands in for a document engine. Configured as `DV.Database`, a
/// surface that still writes a SQL string fails naming the statement, and one
/// written against `DV.Database.records` works -- which is what a project on
/// MongoDB will see. For tests; the development database that runs the
/// framework's SQL is [MemoryDVDatabaseAdapter].
class DVMemoryRecordEngine implements DVDatabaseAdapter, DVRecordAdapter {
  final Map<String, List<Map<String, Object?>>> _collections =
      <String, List<Map<String, Object?>>>{};

  List<Map<String, Object?>> _in(String collection) =>
      _collections.putIfAbsent(collection, () => <Map<String, Object?>>[]);

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?>? params,
  ]) => Future<List<Map<String, Object?>>>.error(_noSql(sql));

  @override
  Future<int> execute(String sql, [List<Object?>? params]) =>
      Future<int>.error(_noSql(sql));

  static UnsupportedError _noSql(String sql) => UnsupportedError(
    'This database runs records, not SQL, as a document database does. '
    'Persist through DV.Database.records. Refused: $sql',
  );

  @override
  Future<void> ensure(DVRecordShape shape) async => _in(shape.collection);

  @override
  Future<List<Map<String, Object?>>> find(
    String collection, {
    DVFilter? where,
    List<DVSort> orderBy = const <DVSort>[],
    int? limit,
    int? offset,
    List<String>? fields,
  }) async {
    final List<Map<String, Object?>> matches = <Map<String, Object?>>[
      for (final Map<String, Object?> record in _in(collection))
        if (where == null || where.isEmpty || where.matches(record)) record,
    ];
    dvSortRecordMaps<Map<String, Object?>>(
        matches, orderBy, (Map<String, Object?> row) => row);
    final Iterable<Map<String, Object?>> paged = matches
        .skip(offset ?? 0)
        .take(limit ?? matches.length);
    return <Map<String, Object?>>[
      for (final Map<String, Object?> record in paged)
        fields == null
            ? Map<String, Object?>.of(record)
            : <String, Object?>{for (final String f in fields) f: record[f]},
    ];
  }

  @override
  Future<int> count(String collection, {DVFilter? where}) async =>
      (await find(collection, where: where)).length;

  @override
  Future<void> insert(String collection, Map<String, Object?> record) async =>
      _in(collection).add(Map<String, Object?>.of(record));

  @override
  Future<int> update(
    String collection,
    Map<String, Object?> changes, {
    required DVFilter where,
  }) async {
    DVSqlRecordAdapter._refuseEverything(where, 'update');
    int changed = 0;
    for (final Map<String, Object?> record in _in(collection)) {
      if (where.matches(record)) {
        record.addAll(changes);
        changed++;
      }
    }
    return changed;
  }

  @override
  Future<int> delete(String collection, {required DVFilter where}) async {
    DVSqlRecordAdapter._refuseEverything(where, 'delete');
    final List<Map<String, Object?>> records = _in(collection);
    final int before = records.length;
    records.removeWhere(where.matches);
    return before - records.length;
  }
}
