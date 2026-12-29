/// The database adapter contract plus the in-memory development adapter.
library dartvel_core.database.adapter;

import 'dart:async';

import '../observability/database_telemetry.dart';
import '../preview/preview_database_guard.dart';
import '../tenancy/tenants.dart';
import 'records.dart';

abstract class DVDatabaseAdapter {
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? params]);
  Future<int> execute(String sql, [List<Object?>? params]);
}

/// The development database: an in-memory table store that runs the subset of
/// SQL Dartvel itself issues.
///
/// It exists so the framework can be run and tested without a database -- a
/// widget test, `dartvel dev` on a project with none configured, the Studio
/// demo. That only works if it answers the statements the framework writes,
/// and for a long time it did not: Studio's page store,
/// `DVDatabaseCacheAdapter` and `DVDatabaseQueueAdapter` all issue CREATE
/// TABLE, scoped DELETE, column-subset SELECT, UPDATE, ORDER BY, LIMIT and
/// COUNT(*), and every one of those threw. Studio's Pages tab rendered the
/// throw where the pages should have been.
///
/// What it runs, against rows held in a map:
///
/// * `CREATE TABLE [IF NOT EXISTS] t (...)` and `DROP TABLE [IF EXISTS] t`
/// * `INSERT INTO t (cols) VALUES (...)`, including an explicit `rowid`
/// * `UPDATE t SET col = ... [WHERE ...]` and `DELETE FROM t [WHERE ...]`
/// * `SELECT [DISTINCT] * | cols | COUNT(*) [AS alias] FROM t`
///   `[WHERE ...] [ORDER BY col [ASC|DESC], ...] [LIMIT n] [OFFSET n]`
/// * a `WHERE` of comparisons -- `= != <> < <= > >=` against a value or a
///   second column, `IS NULL` and `IS NOT NULL`, `IN (...)`, `LIKE` with
///   `ESCAPE` (case-insensitive, or `LIKE BINARY` for case-sensitive) and
///   `NOT` -- joined by `AND` and `OR` and grouped by parentheses, with `AND`
///   binding tighter as it does in SQL, and null compared as SQL has it
/// * `COUNT(col)`, `SUM`, `AVG`, `MIN` and `MAX` of one column, as the only
///   thing selected, and `NULLS FIRST` or `NULLS LAST` in `ORDER BY`
///
/// Anything else -- a join, a subquery, SQLite's FTS5 `MATCH`, an
/// `ALTER TABLE` -- throws an [ArgumentError] naming the statement. An
/// in-memory adapter that quietly answers a query it did not understand is
/// worse than one that cannot: the wrong rows look exactly like the right
/// ones. Configure SQLite when the answer needs a real database.
class MemoryDVDatabaseAdapter implements DVDatabaseAdapter {
  final Map<String, _MemoryTable> _tables = <String, _MemoryTable>{};

  static final RegExp _select = RegExp(
    r'^select\s+(distinct\s+)?(.+?)\s+from\s+([A-Za-z_]\w*)\s*(.*)$',
    caseSensitive: false,
  );
  static final RegExp _insert = RegExp(
    r'^insert\s+into\s+([A-Za-z_]\w*)\s*\(([^)]+)\)\s*values\s*\((.*)\)$',
    caseSensitive: false,
  );
  static final RegExp _update = RegExp(
    r'^update\s+([A-Za-z_]\w*)\s+set\s+(.*?)(?:\s+where\s+(.*))?$',
    caseSensitive: false,
  );
  static final RegExp _delete = RegExp(
    r'^delete\s+from\s+([A-Za-z_]\w*)(?:\s+where\s+(.*))?$',
    caseSensitive: false,
  );
  static final RegExp _createTable = RegExp(
    r'^create\s+table\s+(if\s+not\s+exists\s+)?([A-Za-z_]\w*)\s*\((.*)\)$',
    caseSensitive: false,
  );
  static final RegExp _dropTable = RegExp(
    r'^drop\s+table\s+(if\s+exists\s+)?([A-Za-z_]\w*)$',
    caseSensitive: false,
  );
  static final RegExp _whereKeyword =
      RegExp(r'^where\s+', caseSensitive: false);
  static final RegExp _orderKeyword =
      RegExp(r'^order\s+by\s+', caseSensitive: false);
  static final RegExp _limitKeyword =
      RegExp(r'^limit\s+(\S+)', caseSensitive: false);
  static final RegExp _offsetKeyword =
      RegExp(r'^offset\s+(\S+)', caseSensitive: false);
  static final RegExp _afterWhere =
      RegExp(r'\s+(?:order\s+by|limit|offset)\s+', caseSensitive: false);
  static final RegExp _afterOrder =
      RegExp(r'\s+(?:limit|offset)\s+', caseSensitive: false);
  static final RegExp _count = RegExp(
    r'^count\s*\(\s*\*\s*\)(?:\s+as\s+([A-Za-z_]\w*))?$',
    caseSensitive: false,
  );
  static final RegExp _aliased = RegExp(
    r'^([A-Za-z_]\w*)\s+as\s+([A-Za-z_]\w*)$',
    caseSensitive: false,
  );
  static final RegExp _column = RegExp(r'^[A-Za-z_]\w*$');
  static final RegExp _assignment = RegExp(r'^([A-Za-z_]\w*)\s*=\s*(.+)$');
  static final RegExp _nullTest = RegExp(
    r'^([A-Za-z_]\w*)\s+is\s+(not\s+)?null$',
    caseSensitive: false,
  );
  static final RegExp _comparison =
      RegExp(r'^([A-Za-z_]\w*)\s*(=|!=|<>|<=|>=|<|>)\s*(.+)$');
  static final RegExp _numericComparison = RegExp(
    r'^cast\s*\(\s*([A-Za-z_]\w*)\s+as\s+real\s*\)\s*(=|!=|<>|<=|>=|<|>)\s*(.+)$',
    caseSensitive: false,
  );
  static final RegExp _numericSortKey = RegExp(
    r'^cast\s*\(\s*([A-Za-z_]\w*)\s+as\s+real\s*\)(?:\s+(asc|desc))?(?:\s+nulls\s+(first|last))?$',
    caseSensitive: false,
  );
  static final RegExp _sortKey = RegExp(
    r'^([A-Za-z_]\w*)(?:\s+(asc|desc))?(?:\s+nulls\s+(first|last))?$',
    caseSensitive: false,
  );
  static final RegExp _inList = RegExp(
    r'^([A-Za-z_]\w*)\s+(not\s+)?in\s*\((.*)\)$',
    caseSensitive: false,
  );
  static final RegExp _like = RegExp(
    r"^([A-Za-z_]\w*)\s+(not\s+)?like\s+(binary\s+)?(\?|'(?:[^']|'')*')"
    r"(?:\s+escape\s+'(.)')?$",
    caseSensitive: false,
  );
  static final RegExp _constant = RegExp(r'^1\s*=\s*([01])$');
  static final RegExp _identifierOnly = RegExp(r'^[A-Za-z_]\w*$');
  static final RegExp _aggregateItem = RegExp(
    r'^(count|sum|avg|min|max)\s*\(\s*([A-Za-z_]\w*)\s*\)(?:\s+as\s+([A-Za-z_]\w*))?$',
    caseSensitive: false,
  );

  /// [table]'s rows, their rowids and the next rowid, as data a store that
  /// persists this database somewhere else can keep -- or null when there is
  /// no such table. [importTable] reads it back.
  Map<String, Object?>? exportTable(String table) {
    final _MemoryTable? held = _tables[_storedName(table)];
    if (held == null) return null;
    return <String, Object?>{
      'next': held._nextRowid,
      'rows': <Object?>[
        for (final _MemoryRow row in held.rows)
          <String, Object?>{
            'rowid': row.rowid,
            'values': Map<String, Object?>.of(row.values),
          },
      ],
    };
  }

  /// Puts back a table [exportTable] gave, replacing any of that name.
  void importTable(String table, Map<String, Object?> exported) {
    final _MemoryTable held = _MemoryTable();
    for (final Object? entry in exported['rows'] as List<Object?>? ?? const []) {
      final Map<Object?, Object?> row = entry! as Map<Object?, Object?>;
      held.add(
        <String, Object?>{
          for (final MapEntry<Object?, Object?> value
              in (row['values']! as Map<Object?, Object?>).entries)
            '${value.key}': value.value,
        },
        rowid: (row['rowid']! as num).toInt(),
      );
    }
    final Object? next = exported['next'];
    if (next is num && next.toInt() > held._nextRowid) {
      held._nextRowid = next.toInt();
    }
    _tables[_storedName(table)] = held;
  }

  /// The name [table] is held under: a table called after one of
  /// [_parserWords] -- `order` -- is held masked, as its quoted name is read.
  static String _storedName(String table) =>
      _parserWords.contains(table.toLowerCase()) ? '$_masked$table' : table;

  @override
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? params]) =>
      dvTracedDatabaseCall('other_sql', sql, () => _queryNow(sql, params));

  Future<List<Map<String, Object?>>> _queryNow(
    String sql, [
    List<Object?>? params,
  ]) async {
    final statement = _normalize(sql);
    if (statement.toLowerCase() == 'select 1') {
      return const [
        {'1': 1}
      ];
    }

    final select = _select.firstMatch(statement);
    if (select == null) throw _unsupported(statement);
    final binding = _Binding(statement, params);
    final clauses = _readClauses(select.group(4)!, binding, statement);
    binding.done();

    final rows = <_MemoryRow>[
      for (final row in _tables[select.group(3)!]?.rows ?? const <_MemoryRow>[])
        if (clauses.where.matches(row)) row,
    ];
    _sort(rows, clauses.order);

    var projected = _project(rows, select.group(2)!.trim(), statement);
    if (select.group(1) != null) projected = _distinct(projected);
    final offset = clauses.offset;
    if (offset != null) projected = projected.skip(offset).toList();
    final limit = clauses.limit;
    if (limit != null) projected = projected.take(limit).toList();
    return _unmasked(projected);
  }

  @override
  Future<int> execute(String sql, [List<Object?>? params]) =>
      dvTracedDatabaseCall('other_sql', sql, () => _executeNow(sql, params));

  Future<int> _executeNow(String sql, [List<Object?>? params]) async {
    final statement = _normalize(sql);
    final binding = _Binding(statement, params);

    final create = _createTable.firstMatch(statement);
    if (create != null) {
      final name = create.group(2)!;
      if (create.group(1) == null && _tables.containsKey(name)) {
        throw _unsupported(statement, 'Table $name already exists.');
      }
      _tables.putIfAbsent(name, _MemoryTable.new);
      return 0;
    }

    final drop = _dropTable.firstMatch(statement);
    if (drop != null) {
      final name = drop.group(2)!;
      if (_tables.remove(name) == null && drop.group(1) == null) {
        throw _unsupported(statement, 'Table $name does not exist.');
      }
      return 0;
    }

    final insert = _insert.firstMatch(statement);
    if (insert != null) {
      final columns = _splitTopLevel(insert.group(2)!);
      final expressions = _splitTopLevel(insert.group(3)!);
      if (columns.length != expressions.length) {
        throw _unsupported(
          statement,
          'It names ${columns.length} columns and ${expressions.length} '
          'values.',
        );
      }
      final values = <String, Object?>{};
      int? rowid;
      for (var i = 0; i < columns.length; i++) {
        final value = _readValue(expressions[i], binding, statement);
        if (columns[i].toLowerCase() == 'rowid') {
          if (value is! int) {
            throw _unsupported(statement, 'A rowid must be an integer.');
          }
          rowid = value;
          continue;
        }
        values[columns[i]] = value;
      }
      binding.done();
      _tables
          .putIfAbsent(insert.group(1)!, _MemoryTable.new)
          .add(values, rowid: rowid);
      return 1;
    }

    final update = _update.firstMatch(statement);
    if (update != null) {
      final assignments = <String, Object?>{};
      for (final assignment in _splitTopLevel(update.group(2)!)) {
        final parts = _assignment.firstMatch(assignment);
        if (parts == null) throw _unsupported(statement);
        assignments[parts.group(1)!] =
            _readValue(parts.group(2)!, binding, statement);
      }
      final conditions = _readConditions(update.group(3), binding, statement);
      binding.done();
      var affected = 0;
      final rows = _tables[update.group(1)!]?.rows ?? const <_MemoryRow>[];
      for (final row in rows) {
        if (!conditions.matches(row)) continue;
        row.values.addAll(assignments);
        affected++;
      }
      return affected;
    }

    final delete = _delete.firstMatch(statement);
    if (delete != null) {
      final conditions = _readConditions(delete.group(2), binding, statement);
      binding.done();
      final table = _tables[delete.group(1)!];
      if (table == null) return 0;
      final before = table.rows.length;
      table.rows.removeWhere(
        (row) => conditions.matches(row),
      );
      return before - table.rows.length;
    }

    throw _unsupported(statement);
  }

  /// The `WHERE`, `ORDER BY`, `LIMIT` and `OFFSET` that follow a `FROM`, read
  /// in the order they are written so their `?` placeholders bind in it too.
  ({_Predicate where, List<_SortKey> order, int? limit, int? offset})
      _readClauses(String tail, _Binding binding, String statement) {
    var remaining = tail.trim();

    _Predicate where = const _Always();
    final whereAt = _whereKeyword.firstMatch(remaining);
    if (whereAt != null) {
      remaining = remaining.substring(whereAt.end);
      final stop = _afterWhere.firstMatch(remaining);
      where = _readConditions(
        stop == null ? remaining : remaining.substring(0, stop.start),
        binding,
        statement,
      );
      remaining = stop == null ? '' : remaining.substring(stop.start).trim();
    }

    var order = const <_SortKey>[];
    final orderAt = _orderKeyword.firstMatch(remaining);
    if (orderAt != null) {
      remaining = remaining.substring(orderAt.end);
      final stop = _afterOrder.firstMatch(remaining);
      order = _readOrder(
        stop == null ? remaining : remaining.substring(0, stop.start),
        statement,
      );
      remaining = stop == null ? '' : remaining.substring(stop.start).trim();
    }

    int? limit;
    final limitAt = _limitKeyword.firstMatch(remaining);
    if (limitAt != null) {
      limit = _readCount(limitAt.group(1)!, binding, statement);
      remaining = remaining.substring(limitAt.end).trim();
    }

    int? offset;
    final offsetAt = _offsetKeyword.firstMatch(remaining);
    if (offsetAt != null) {
      offset = _readCount(offsetAt.group(1)!, binding, statement);
      remaining = remaining.substring(offsetAt.end).trim();
    }

    if (remaining.isNotEmpty) throw _unsupported(statement);
    return (where: where, order: order, limit: limit, offset: offset);
  }

  /// The `WHERE` as a predicate tree.
  ///
  /// A flat list joined by `AND` was enough while the framework wrote every
  /// statement itself. The record layer compiles `DVFilter.any` to
  /// `(a = ? OR b = ?)` and nests it under an `AND`, so a database that
  /// refused a parenthesis refused a filter the layer publishes. This reads
  /// the grammar SQL actually has: comparisons, grouped by parentheses,
  /// joined by `OR` at the loosest level and `AND` inside it.
  ///
  /// Read in one pass over the text, because a `?` binds in the order the
  /// statement writes it and splitting the text up first loses that order.
  _Predicate _readConditions(
    String? text,
    _Binding binding,
    String statement,
  ) {
    if (text == null || text.trim().isEmpty) return const _Always();
    final _WhereParser parser = _WhereParser(text, binding, statement, this);
    final _Predicate predicate = parser.parse();
    // Anything left over is something this does not understand, and matching
    // on the half it read would answer a question nobody asked.
    if (!parser.done) throw _unsupported(statement);
    return predicate;
  }

  /// One comparison, or a null test.
  _Predicate _readComparison(String text, _Binding binding, String statement) {
    final String trimmed = text.trim();
    final RegExpMatch? nullTest = _nullTest.firstMatch(trimmed);
    if (nullTest != null) {
      return _Condition(
        nullTest.group(1)!,
        nullTest.group(2) == null ? 'is null' : 'is not null',
        null,
      );
    }
    final RegExpMatch? constant = _constant.firstMatch(trimmed);
    if (constant != null) return _Constant(constant.group(1) == '1');
    final RegExpMatch? inList = _inList.firstMatch(trimmed);
    if (inList != null) {
      final values = <Object?>[
        for (final item in _splitTopLevel(inList.group(3)!))
          _readValue(item, binding, statement),
      ];
      final found = _InCondition(inList.group(1)!, values);
      return inList.group(2) == null ? found : _Not(found);
    }
    final RegExpMatch? like = _like.firstMatch(trimmed);
    if (like != null) {
      final pattern = _readValue(like.group(4)!, binding, statement);
      final found = _LikeCondition(
        like.group(1)!,
        pattern is String ? pattern : null,
        caseSensitive: like.group(3) != null,
        escape: like.group(5),
      );
      return like.group(2) == null ? found : _Not(found);
    }
    final RegExpMatch? numeric = _numericComparison.firstMatch(trimmed);
    if (numeric != null) {
      return _Condition(
        numeric.group(1)!,
        numeric.group(2)!,
        _readValue(numeric.group(3)!, binding, statement),
        numeric: true,
      );
    }
    final RegExpMatch? comparison = _comparison.firstMatch(trimmed);
    if (comparison == null) throw _unsupported(statement);
    final String right = comparison.group(3)!.trim();
    if (_identifierOnly.hasMatch(right) && right.toLowerCase() != 'null') {
      return _ColumnCondition(
        comparison.group(1)!,
        comparison.group(2)!,
        right,
      );
    }
    return _Condition(
      comparison.group(1)!,
      comparison.group(2)!,
      _readValue(comparison.group(3)!, binding, statement),
    );
  }

  List<_SortKey> _readOrder(String text, String statement) {
    final keys = <_SortKey>[];
    for (final key in _splitTopLevel(text)) {
      final RegExpMatch? numeric = _numericSortKey.firstMatch(key);
      final match = numeric ?? _sortKey.firstMatch(key);
      if (match == null) throw _unsupported(statement);
      keys.add(_SortKey(
        match.group(1)!,
        (match.group(2) ?? 'asc').toLowerCase() == 'desc',
        match.group(3) == null ? null : match.group(3)!.toLowerCase() == 'first',
        numeric != null,
      ));
    }
    return keys;
  }

  /// Sorted through the insertion index, so equal keys keep insertion order:
  /// Dart's sort is not stable, and a statement ending `, rowid DESC` is
  /// relying on exactly that tie-break.
  static void _sort(List<_MemoryRow> rows, List<_SortKey> order) {
    if (order.isEmpty) return;
    final indexed = rows.indexed.toList();
    indexed.sort((a, b) {
      for (final key in order) {
        final x = key.numeric ? dvAsNumber(a.$2[key.column]) : a.$2[key.column];
        final y = key.numeric ? dvAsNumber(b.$2[key.column]) : b.$2[key.column];
        if ((x == null) != (y == null)) {
          // Nulls are the smallest value unless the key says where they go.
          final nullsFirst = key.nullsFirst ?? !key.descending;
          return (x == null) == nullsFirst ? -1 : 1;
        }
        final comparison = _compareValues(x, y);
        if (comparison != 0) return key.descending ? -comparison : comparison;
      }
      return a.$1.compareTo(b.$1);
    });
    rows
      ..clear()
      ..addAll(indexed.map((entry) => entry.$2));
  }

  List<Map<String, Object?>> _project(
    List<_MemoryRow> rows,
    String projection,
    String statement,
  ) {
    if (projection == '*') {
      return <Map<String, Object?>>[
        for (final row in rows) Map<String, Object?>.from(row.values),
      ];
    }

    final items = _splitTopLevel(projection);
    if (items.length == 1) {
      final aggregate = _count.firstMatch(items.single);
      if (aggregate != null) {
        return <Map<String, Object?>>[
          <String, Object?>{aggregate.group(1) ?? 'COUNT(*)': rows.length},
        ];
      }
    }

    if (items.length == 1) {
      final aggregate = _aggregateItem.firstMatch(items.single);
      if (aggregate != null) {
        return <Map<String, Object?>>[
          <String, Object?>{
            aggregate.group(3) ?? items.single: _aggregate(
              aggregate.group(1)!.toLowerCase(),
              [for (final row in rows) row[aggregate.group(2)!]],
            ),
          },
        ];
      }
    }

    final columns = <String, String>{};
    for (final item in items) {
      final aliased = _aliased.firstMatch(item);
      if (aliased != null) {
        columns[aliased.group(2)!] = aliased.group(1)!;
        continue;
      }
      if (!_column.hasMatch(item)) throw _unsupported(statement);
      columns[item] = item;
    }
    return <Map<String, Object?>>[
      for (final row in rows)
        <String, Object?>{
          for (final column in columns.entries) column.key: row[column.value],
        },
    ];
  }

  /// `COUNT(col)`, `SUM`, `AVG`, `MIN` and `MAX` over [values], which skip
  /// nulls as SQL's do; all but `COUNT` answer null over nothing.
  static Object? _aggregate(String function, List<Object?> values) {
    final present = <Object>[
      for (final value in values)
        if (value != null) value,
    ];
    if (function == 'count') return present.length;
    if (present.isEmpty) return null;
    switch (function) {
      case 'min':
      case 'max':
        var best = present.first;
        for (final value in present.skip(1)) {
          final order = _compareValues(value, best);
          if (function == 'min' ? order < 0 : order > 0) best = value;
        }
        return best;
    }
    final numbers = <num>[
      for (final value in present) value is num ? value : num.parse('$value'),
    ];
    final sum = numbers.fold<num>(0, (total, value) => total + value);
    return function == 'sum' ? sum : sum / numbers.length;
  }

  static List<Map<String, Object?>> _distinct(List<Map<String, Object?>> rows) {
    final seen = <String>{};
    return <Map<String, Object?>>[
      for (final row in rows)
        if (seen.add(
          row.entries.map((entry) => '${entry.key}=${entry.value}').join('|'),
        ))
          row,
    ];
  }

  int _readCount(String expression, _Binding binding, String statement) {
    final value = _readValue(expression, binding, statement);
    if (value is int) return value;
    throw _unsupported(statement, 'A row count must be an integer.');
  }

  Object? _readValue(String expression, _Binding binding, String statement) {
    final token = expression.trim();
    if (token == '?') return binding.next();
    if (token.toLowerCase() == 'null') return null;
    if (token.length >= 2 && token.startsWith("'") && token.endsWith("'")) {
      return token.substring(1, token.length - 1).replaceAll("''", "'");
    }
    final number = num.tryParse(token);
    if (number != null) return number;
    throw _unsupported(
      statement,
      "'$token' is not a value it can read; bind it with ? instead.",
    );
  }

  /// The words this adapter's own reading of a statement gives a meaning
  /// to. A quoted identifier spelled like one of them is held under
  /// [_masked] so that `WHERE "limit" = ?` is a comparison and not a LIMIT.
  static const Set<String> _parserWords = <String>{
    'select', 'distinct', 'from', 'where', 'order', 'by', 'limit', 'offset',
    'and', 'or', 'not', 'is', 'null', 'in', 'like', 'escape', 'binary',
    'asc', 'desc', 'nulls', 'first', 'last', 'count', 'sum', 'avg', 'min',
    'max', 'as', 'set', 'values', 'into', 'table', 'if', 'exists',
  };

  /// What a quoted identifier that is one of [_parserWords] is held under.
  static const String _masked = '__dv_quoted__';

  /// [sql] with its quoted identifiers -- `"group"`, or MySQL's `` `group` ``
  /// -- written bare, as this adapter reads names. A quote inside a string
  /// literal is part of the literal and left alone.
  static String _unquoted(String sql) {
    if (!sql.contains('"') && !sql.contains('`')) return sql;
    final StringBuffer out = StringBuffer();
    var literal = false;
    for (var i = 0; i < sql.length; i++) {
      final String c = sql[i];
      if (c == "'") literal = !literal;
      if (!literal && (c == '"' || c == '`')) {
        final int end = sql.indexOf(c, i + 1);
        if (end > i) {
          final String name = sql.substring(i + 1, end);
          out.write(_parserWords.contains(name.toLowerCase())
              ? '$_masked$name'
              : name);
          i = end;
          continue;
        }
      }
      out.write(c);
    }
    return out.toString();
  }

  /// [rows] with every column held under [_masked] given its own name back.
  static List<Map<String, Object?>> _unmasked(List<Map<String, Object?>> rows) {
    if (!rows.any((Map<String, Object?> row) =>
        row.keys.any((String k) => k.startsWith(_masked)))) {
      return rows;
    }
    return <Map<String, Object?>>[
      for (final Map<String, Object?> row in rows)
        <String, Object?>{
          for (final MapEntry<String, Object?> e in row.entries)
            (e.key.startsWith(_masked)
                ? e.key.substring(_masked.length)
                : e.key): e.value,
        },
    ];
  }

  static String _normalize(String sql) {
    var statement =
        _unquoted(sql.trim()).replaceAll(RegExp(r'\s+'), ' ');
    while (statement.endsWith(';')) {
      statement = statement.substring(0, statement.length - 1).trimRight();
    }
    return statement;
  }

  static ArgumentError _unsupported(String statement, [String? detail]) =>
      ArgumentError(
        'MemoryDVDatabaseAdapter cannot run this statement: $statement. '
        '${detail ?? _subset}',
      );

  static const String _subset =
      'It runs the subset Dartvel issues against it -- CREATE TABLE, INSERT, '
      'UPDATE, DELETE, and SELECT with WHERE, ORDER BY, LIMIT, DISTINCT and '
      'COUNT(*) -- over in-memory tables. Configure SQLite or another adapter '
      'for anything more.';

  static List<String> _splitTopLevel(String text) {
    final parts = <String>[];
    final buffer = StringBuffer();
    var depth = 0;
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final character = text[i];
      if (character == "'") quoted = !quoted;
      if (!quoted) {
        if (character == '(') depth++;
        if (character == ')') depth--;
        if (character == ',' && depth == 0) {
          parts.add(buffer.toString().trim());
          buffer.clear();
          continue;
        }
      }
      buffer.write(character);
    }
    final last = buffer.toString().trim();
    if (last.isNotEmpty) parts.add(last);
    return parts;
  }
}

/// A row, and the rowid SQLite gives every one of them: `ORDER BY at DESC,
/// rowid DESC` is how Studio's history stores break a tie, and a map of
/// columns alone cannot answer it.
class _MemoryRow {
  _MemoryRow(this.rowid, this.values);

  final int rowid;
  final Map<String, Object?> values;

  Object? operator [](String column) =>
      column.toLowerCase() == 'rowid' ? rowid : values[column];
}

class _MemoryTable {
  final List<_MemoryRow> rows = <_MemoryRow>[];
  int _nextRowid = 1;

  void add(Map<String, Object?> values, {int? rowid}) {
    final assigned = rowid ?? _nextRowid;
    if (assigned >= _nextRowid) _nextRowid = assigned + 1;
    rows.add(_MemoryRow(assigned, values));
  }
}

/// Something a row either satisfies or does not.
abstract class _Predicate {
  const _Predicate();

  /// True, false, or null where the answer is unknown, as SQL's is when a
  /// null is compared.
  bool? eval(_MemoryRow row);

  bool matches(_MemoryRow row) => eval(row) == true;
}

/// No `WHERE` at all: every row.
class _Always extends _Predicate {
  const _Always();

  @override
  bool? eval(_MemoryRow row) => true;
}

/// `1 = 1` or `1 = 0`.
class _Constant extends _Predicate {
  const _Constant(this.value);

  final bool value;

  @override
  bool? eval(_MemoryRow row) => value;
}

/// `NOT (...)`: unknown stays unknown.
class _Not extends _Predicate {
  const _Not(this.inner);

  final _Predicate inner;

  @override
  bool? eval(_MemoryRow row) {
    final answer = inner.eval(row);
    return answer == null ? null : !answer;
  }
}

/// `col IN (...)`.
class _InCondition extends _Predicate {
  const _InCondition(this.column, this.values);

  final String column;
  final List<Object?> values;

  @override
  bool? eval(_MemoryRow row) {
    final actual = row[column];
    if (actual == null) return null;
    for (final value in values) {
      if (value != null && _compareValues(actual, value) == 0) return true;
    }
    return false;
  }
}

/// `col op other`, two columns of one row.
class _ColumnCondition extends _Predicate {
  const _ColumnCondition(this.column, this.operator, this.other);

  final String column;
  final String operator;
  final String other;

  @override
  bool? eval(_MemoryRow row) {
    final actual = row[column];
    final expected = row[other];
    if (actual == null || expected == null) return null;
    return _Condition._test(operator, _compareValues(actual, expected));
  }
}

/// `col LIKE pattern [ESCAPE c]`, case-insensitive unless `BINARY`.
class _LikeCondition extends _Predicate {
  _LikeCondition(
    this.column,
    String? pattern, {
    required this.caseSensitive,
    String? escape,
  }) : _pattern = pattern == null ? null : _compile(pattern, escape, caseSensitive);

  final String column;
  final bool caseSensitive;
  final RegExp? _pattern;

  static RegExp _compile(String pattern, String? escape, bool caseSensitive) {
    final buffer = StringBuffer('^');
    final runes = pattern.runes.map(String.fromCharCode).toList();
    for (var i = 0; i < runes.length; i++) {
      final c = runes[i];
      if (escape != null && c == escape && i + 1 < runes.length) {
        buffer.write(RegExp.escape(runes[++i]));
      } else if (c == '%') {
        buffer.write('[\\s\\S]*');
      } else if (c == '_') {
        buffer.write('[\\s\\S]');
      } else {
        buffer.write(RegExp.escape(c));
      }
    }
    buffer.write(r'$');
    return RegExp(buffer.toString(), caseSensitive: caseSensitive);
  }

  @override
  bool? eval(_MemoryRow row) {
    final actual = row[column];
    final pattern = _pattern;
    if (actual == null || pattern == null) return null;
    return pattern.hasMatch('$actual');
  }
}

/// Every branch, or any branch.
class _Junction extends _Predicate {
  const _Junction(this.parts, {required this.all});

  final List<_Predicate> parts;
  final bool all;

  @override
  bool? eval(_MemoryRow row) {
    bool? result = all;
    for (final part in parts) {
      final answer = part.eval(row);
      if (answer == !all) return !all;
      if (answer == null) result = null;
    }
    return result;
  }
}

/// Reads `a = ? AND (b = ? OR c IS NULL)` into a tree.
///
/// One pass, left to right, so each `?` binds in the order the statement
/// writes it. `AND` binds tighter than `OR`, as it does in SQL.
class _WhereParser {
  _WhereParser(this.text, this.binding, this.statement, this.owner);

  final String text;
  final _Binding binding;
  final String statement;
  final MemoryDVDatabaseAdapter owner;
  int _at = 0;

  /// Whether the whole text was consumed.
  bool get done {
    _skipSpace();
    return _at >= text.length;
  }

  _Predicate parse() => _readOr();

  _Predicate _readOr() {
    final List<_Predicate> parts = <_Predicate>[_readAnd()];
    while (_take(_orWord)) {
      parts.add(_readAnd());
    }
    return parts.length == 1 ? parts.single : _Junction(parts, all: false);
  }

  _Predicate _readAnd() {
    final List<_Predicate> parts = <_Predicate>[_readTerm()];
    while (_take(_andWord)) {
      parts.add(_readTerm());
    }
    return parts.length == 1 ? parts.single : _Junction(parts, all: true);
  }

  _Predicate _readTerm() {
    _skipSpace();
    if (_take(_notWord)) return _Not(_readTerm());
    if (_at < text.length && text[_at] == '(') {
      _at++;
      final _Predicate inside = _readOr();
      _skipSpace();
      if (_at >= text.length || text[_at] != ')') {
        throw MemoryDVDatabaseAdapter._unsupported(statement);
      }
      _at++;
      return inside;
    }
    // A comparison runs to the next AND, OR or closing parenthesis that is
    // not inside a quoted string: 'Smith and Sons' is a value, not a join.
    final int from = _at;
    bool quoted = false;
    int depth = 0;
    while (_at < text.length) {
      final String character = text[_at];
      if (character == "'") quoted = !quoted;
      if (!quoted) {
        if (character == '(') depth++;
        if (character == ')') {
          if (depth == 0) break;
          depth--;
        }
        if (depth == 0 && (_startsWith(_andWord) || _startsWith(_orWord))) {
          break;
        }
      }
      _at++;
    }
    final String piece = text.substring(from, _at);
    if (piece.trim().isEmpty) {
      throw MemoryDVDatabaseAdapter._unsupported(statement);
    }
    return owner._readComparison(piece, binding, statement);
  }

  static final RegExp _andWord = RegExp(r'^and\b', caseSensitive: false);
  static final RegExp _orWord = RegExp(r'^or\b', caseSensitive: false);
  static final RegExp _notWord = RegExp(r'^not\b', caseSensitive: false);

  /// Whether a keyword starts here, as a word.
  ///
  /// The character before it has to end a word too. Testing only the far side
  /// found the `or` inside `actor = ?` and cut the comparison in half, which
  /// every agreement-acceptance test caught at once.
  bool _startsWith(RegExp word) {
    if (_at > 0 && text[_at - 1].trim().isNotEmpty && text[_at - 1] != ')') {
      return false;
    }
    return word.hasMatch(text.substring(_at));
  }

  bool _take(RegExp word) {
    _skipSpace();
    final Match? found = word.matchAsPrefix(text.substring(_at));
    if (found == null) return false;
    _at += found.end;
    return true;
  }

  void _skipSpace() {
    while (_at < text.length && text[_at].trim().isEmpty) {
      _at++;
    }
  }
}

/// One `WHERE` comparison, its right-hand side already bound.
class _Condition extends _Predicate {
  _Condition(this.column, this.operator, this.value, {this.numeric = false});

  final String column;
  final String operator;
  final Object? value;

  /// `CAST(column AS REAL)`: the column's value read as a number.
  final bool numeric;

  @override
  bool? eval(_MemoryRow row) {
    if (numeric) {
      final num? actual = dvAsNumber(row[column]);
      final num? expected = dvAsNumber(value);
      if (actual == null || expected == null) return null;
      return _test(operator, actual.compareTo(expected));
    }
    final actual = row[column];
    switch (operator) {
      case 'is null':
        return actual == null;
      case 'is not null':
        return actual != null;
    }
    // SQL's null: a comparison against it is unknown and never matches, which
    // is why the cache sweep tests IS NOT NULL before comparing the expiry.
    if (actual == null || value == null) return null;
    return _test(operator, _compareValues(actual, value));
  }

  static bool _test(String operator, int order) {
    switch (operator) {
      case '=':
        return order == 0;
      case '!=':
      case '<>':
        return order != 0;
      case '<':
        return order < 0;
      case '<=':
        return order <= 0;
      case '>':
        return order > 0;
      case '>=':
        return order >= 0;
    }
    return false;
  }
}

class _SortKey {
  _SortKey(this.column, this.descending, [this.nullsFirst, this.numeric = false]);

  final String column;
  final bool descending;
  final bool? nullsFirst;

  /// `CAST(column AS REAL)`: ordered by the value read as a number.
  final bool numeric;
}

/// Parameters consumed in the order the statement writes them, so a `?` in a
/// `SET` binds before a `?` in the `WHERE` that follows it.
class _Binding {
  _Binding(this.statement, List<Object?>? params)
      : _params = params ?? const <Object?>[];

  final String statement;
  final List<Object?> _params;
  int _index = 0;

  Object? next() {
    if (_index == _params.length) {
      throw ArgumentError(
        'MemoryDVDatabaseAdapter: $statement has more ? placeholders than the '
        '${_params.length} parameters given.',
      );
    }
    return _params[_index++];
  }

  void done() {
    if (_index != _params.length) {
      throw ArgumentError(
        'MemoryDVDatabaseAdapter: $statement binds $_index parameters but '
        '${_params.length} were given.',
      );
    }
  }
}

int _compareValues(Object? a, Object? b) {
  if (a == null && b == null) return 0;
  if (a == null) return -1;
  if (b == null) return 1;
  if (a is num && b is num) return a.compareTo(b);
  if (a is String && b is String) return a.compareTo(b);
  if (a is bool && b is bool) return (a ? 1 : 0).compareTo(b ? 1 : 0);
  return a.toString().compareTo(b.toString());
}

/// The database facade behind `DV.Database`.
///
/// Lives in core, not the Flutter layer: it wraps only [DVDatabaseAdapter],
/// and a backend isolate needs it as much as a widget does.
class DVDatabase {
  const DVDatabase();
  static DVDatabaseAdapter? _adapter;
  static DVDatabaseAdapter Function(String tenant)? _openForTenant;
  static final Map<String, DVDatabaseAdapter> _perTenant =
      <String, DVDatabaseAdapter>{};

  void configure(DVDatabaseAdapter adapter) {
    // In a preview, only the preview's own database.
    DVPreviewDatabaseGuard.check(adapter);
    _adapter = adapter;
  }

  /// The adapter [configure] was given, or null when nothing configured one.
  ///
  /// Unlike [adapter] this never throws and never resolves a tenant's
  /// database: it is for a process deciding whether something already chose
  /// its database -- a preview does, before anything else runs -- rather
  /// than opening a second connection beside it.
  DVDatabaseAdapter? get configuredAdapter => _adapter;

  /// How to open the database for one tenant, under
  /// [DVTenantIsolation.databasePerTenant].
  ///
  /// Required under that strategy and unused under the others. Without it
  /// every tenant would read the one configured adapter, which is the leak
  /// the strategy exists to prevent -- and every query would still return
  /// rows, so nothing would look wrong.
  ///
  /// Called once per tenant and the result kept. A connection per query is a
  /// connection pool nobody wrote, and on SQLite it is a second write lock
  /// over the same file.
  void configureTenantDatabases(
    DVDatabaseAdapter Function(String tenant) open,
  ) {
    _openForTenant = open;
    _perTenant.clear();
  }

  /// Forgets the configured adapter. Intended for tests.
  void unconfigure() {
    _adapter = null;
    _openForTenant = null;
    _perTenant.clear();
  }

  /// The record operations for the configured database: the adapter itself
  /// when it is a record engine, as a document database is, and otherwise
  /// the operations compiled to SQL through this facade, tenant checks and
  /// all. Framework code persists through this rather than [query].
  DVRecordAdapter get records {
    final DVDatabaseAdapter? configured = _adapter;
    if (configured is DVRecordAdapter) return configured as DVRecordAdapter;
    return DVSqlRecordAdapter();
  }

  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?>? params,
  ]) {
    _refuseUnscoped(sql);
    return _configuredAdapter.query(sql, params);
  }

  Future<int> execute(String sql, [List<Object?>? params]) {
    // Writes too, and a write without the column is the worse half: it puts
    // a row in the table belonging to nobody, which every tenant then cannot
    // see.
    _refuseUnscoped(sql);
    return _configuredAdapter.execute(sql, params);
  }

  /// Runs [body] with the tenant check off.
  ///
  /// An operator report, a migration, a support tool. The point is not that
  /// crossing tenants is hard -- it is that it is written down: visible in a
  /// diff, greppable, and a decision somebody made rather than a query that
  /// happened not to have a predicate.
  R acrossTenants<R>(R Function() body) => runZoned(
        body,
        zoneValues: <Object?, Object?>{_zoneAcrossTenants: true},
      );

  static const Symbol _zoneAcrossTenants = #dartvelAcrossTenants;

  static void _refuseUnscoped(String sql) {
    if (Zone.current[_zoneAcrossTenants] == true) return;
    final List<String> tables = dvUnscopedTablesIn(sql);
    if (tables.isEmpty) return;
    throw StateError(
      'This statement names ${tables.join(', ')}, whose rows belong to a '
      'tenant, and does not mention $dvTenantColumnName -- so it reads or '
      'writes across every tenant. Add the predicate, or say so with '
      'DV.Database.acrossTenants(() => ...) if crossing tenants is what this '
      'is for.',
    );
  }

  /// The configured adapter.
  ///
  /// Public because a module that shares the application's database needs
  /// the same connection rather than a second one: two adapters over one
  /// SQLite file is two write locks over one file.
  DVDatabaseAdapter get adapter => _configuredAdapter;

  static DVDatabaseAdapter get _configuredAdapter {
    const DVTenants tenants = DVTenants();
    if (tenants.isolation == DVTenantIsolation.databasePerTenant) {
      final open = _openForTenant;
      if (open == null) {
        throw StateError(
          'Tenant isolation is databasePerTenant and no per-tenant database '
          'is configured, so every tenant would read the one adapter -- '
          'which is the separation this strategy exists to provide, and '
          'every query would still return rows. Call '
          'DV.Database.configureTenantDatabases((tenant) => ...).',
        );
      }
      final String tenant = tenants.currentTenant;
      return _perTenant[tenant] ??= open(tenant);
    }

    final adapter = _adapter;
    if (adapter == null) {
      throw StateError(
        'DV.Database has no configured adapter. Configure SQLite or another '
        'database adapter before use.',
      );
    }
    return adapter;
  }
}
