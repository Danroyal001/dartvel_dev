/// A [DVFilter] tree and a list of [DVSort]s as parameterised SQL.
///
/// One compiler under every SQL surface: the record operations
/// ([DVSqlRecordAdapter]) and the typed model queries. A name is checked to
/// be an identifier and every value is a bound parameter, so nothing a record
/// or a query holds can become SQL.
library dartvel_core.database.sql_compiler;

import 'adapter.dart';
import 'records.dart';

/// The places the SQL the engines accept differs, for what the compiler
/// writes.
enum DVSqlDialect {
  /// What the in-memory development database and anything unknown reads.
  standard,
  postgres,
  mysql,
  sqlite,
}

/// An adapter that says which SQL it speaks.
abstract interface class DVSqlDialectAware {
  DVSqlDialect get sqlDialect;
}

/// The dialect [adapter] speaks: what it declares, else [DVSqlDialect.standard].
DVSqlDialect dvSqlDialectOf(DVDatabaseAdapter adapter) =>
    adapter is DVSqlDialectAware
    ? (adapter as DVSqlDialectAware).sqlDialect
    : DVSqlDialect.standard;

/// Writes SQL for one [dialect].
class DVSqlCompiler {
  const DVSqlCompiler([this.dialect = DVSqlDialect.standard]);

  final DVSqlDialect dialect;

  /// The character that escapes `%` and `_` in a text match. `!` because a
  /// backslash means different things to string literals on MySQL.
  static const String escape = '!';

  static final RegExp _identifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  /// [name] when it is an identifier, else an [ArgumentError].
  static String name(String name) {
    if (!_identifier.hasMatch(name)) {
      throw ArgumentError.value(name, 'name', 'Not a collection or field name');
    }
    return name;
  }

  /// A collection's name, which may be qualified by a schema: a tenant's
  /// tables sit in its own under schema-per-tenant.
  static String collection(String name) {
    final List<String> parts = name.split('.');
    if (parts.length > 2) {
      throw ArgumentError.value(name, 'name', 'Not a collection name');
    }
    parts.forEach(DVSqlCompiler.name);
    return name;
  }

  /// A non-negative count, for LIMIT and OFFSET.
  static int count(int n) {
    if (n < 0) throw ArgumentError.value(n, 'n', 'Must not be negative');
    return n;
  }

  /// [value] as the database takes it: a boolean as 1 or 0.
  static Object? value(Object? value) =>
      value is bool ? (value ? 1 : 0) : value;

  /// ` WHERE ...` for [filter], binding into [params], or nothing.
  String where(DVFilter? filter, List<Object?> params) {
    if (filter == null || filter.isEmpty) return '';
    // A top-level AND needs no parentheses, and the in-memory development
    // database reads a WHERE as conditions joined by AND.
    if (filter is DVAllFilter) {
      return ' WHERE ${<String>[for (final DVFilter f in filter.filters)
        if (!f.isEmpty) condition(f, params)].join(' AND ')}';
    }
    return ' WHERE ${condition(filter, params)}';
  }

  /// One condition, parenthesised where it needs to be.
  String condition(DVFilter filter, List<Object?> params) {
    switch (filter) {
      case DVFieldFilter(
        :final String field,
        :final DVCompare compare,
        :final Object? value,
      ):
        params.add(DVSqlCompiler.value(value));
        return '${name(field)} ${compare.sql} ?';
      case DVNullFilter(:final String field, :final bool negate):
        return '${name(field)} IS ${negate ? 'NOT ' : ''}NULL';
      case DVAllFilter(:final List<DVFilter> filters):
        return _join(filters, 'AND', params);
      case DVAnyFilter(:final List<DVFilter> filters):
        // An empty "any" picks nothing, which SQL has no bare word for.
        if (filters.isEmpty) return '1 = 0';
        return _join(filters, 'OR', params);
      case DVInFilter(:final String field, :final List<Object?> values):
        // Nulls never match an IN, and an empty list picks nothing.
        final List<Object?> present = <Object?>[
          for (final Object? v in values)
            if (v != null) DVSqlCompiler.value(v),
        ];
        if (present.isEmpty) return '1 = 0';
        params.addAll(present);
        return '${name(field)} IN (${List<String>.filled(present.length, '?').join(', ')})';
      case DVSubqueryFilter(
        :final String field,
        :final String table,
        :final String keyColumn,
        :final DVFilter? filter,
      ):
        return '${name(field)} IN (SELECT ${name(keyColumn)} FROM '
            '${collection(table)}${where(filter, params)})';
      case DVNotFilter(:final DVFilter filter):
        if (filter.isEmpty) return '1 = 0';
        return 'NOT (${condition(filter, params)})';
      case DVColumnFilter(
        :final String field,
        :final DVCompare compare,
        :final String other,
      ):
        return '${name(field)} ${compare.sql} ${name(other)}';
      case DVTextFilter(
        :final String field,
        :final DVTextMatch match,
        :final String value,
        :final bool caseSensitive,
      ):
        return _text(name(field), match, value, caseSensitive, params);
    }
  }

  String _text(
    String column,
    DVTextMatch match,
    String value,
    bool caseSensitive,
    List<Object?> params,
  ) {
    // Every record that has a text matches the empty string.
    if (value.isEmpty) return '$column IS NOT NULL';
    if (caseSensitive && dialect == DVSqlDialect.sqlite) {
      // SQLite's LIKE ignores case for ASCII and cannot be told otherwise
      // without a pragma that changes every statement on the connection.
      switch (match) {
        case DVTextMatch.contains:
          params.add(value);
          return 'instr($column, ?) > 0';
        case DVTextMatch.startsWith:
          params.addAll(<Object?>[value.runes.length, value]);
          return 'substr($column, 1, ?) = ?';
        case DVTextMatch.endsWith:
          params.addAll(<Object?>[value.runes.length, value]);
          return 'substr($column, -?) = ?';
      }
    }
    final String escaped = value
        .replaceAll(escape, '$escape$escape')
        .replaceAll('%', '$escape%')
        .replaceAll('_', '${escape}_');
    params.add(switch (match) {
      DVTextMatch.contains => '%$escaped%',
      DVTextMatch.startsWith => '$escaped%',
      DVTextMatch.endsWith => '%$escaped',
    });
    final String like = switch ((dialect, caseSensitive)) {
      (DVSqlDialect.postgres, false) => 'ILIKE',
      (DVSqlDialect.postgres, true) => 'LIKE',
      (_, false) => 'LIKE',
      // MySQL's collations ignore case unless the pattern is binary.
      (_, true) => 'LIKE BINARY',
    };
    return "$column $like ? ESCAPE '$escape'";
  }

  String _join(List<DVFilter> filters, String word, List<Object?> params) {
    final List<String> parts = <String>[
      for (final DVFilter f in filters)
        if (!f.isEmpty) condition(f, params),
    ];
    if (parts.isEmpty) return '1 = 1';
    return parts.length == 1 ? parts.single : '(${parts.join(' $word ')})';
  }

  /// ` ORDER BY ...` for [orderBy], or nothing.
  ///
  /// Nulls are the smallest value on every engine: first ascending, last
  /// descending, unless a sort says where they go.
  String orderBy(List<DVSort> orderBy) {
    if (orderBy.isEmpty) return '';
    final List<String> parts = <String>[];
    for (final DVSort sort in orderBy) {
      final String column = name(sort.field);
      final String direction = sort.descending ? ' DESC' : '';
      final bool natural = !sort.descending;
      final bool nullsFirst = sort.nullsFirst ?? natural;
      switch (dialect) {
        case DVSqlDialect.postgres:
          // PostgreSQL sorts nulls as the largest value, so the choice is
          // always written out.
          parts.add('$column$direction NULLS ${nullsFirst ? 'FIRST' : 'LAST'}');
        case DVSqlDialect.mysql:
          // No NULLS FIRST or LAST: sort on whether it is null beforehand.
          if (nullsFirst == natural) {
            parts.add('$column$direction');
          } else {
            parts.add('$column IS NULL${nullsFirst ? ' DESC' : ''}');
            parts.add('$column$direction');
          }
        case DVSqlDialect.sqlite || DVSqlDialect.standard:
          parts.add(
            '$column$direction'
            '${nullsFirst == natural ? '' : ' NULLS ${nullsFirst ? 'FIRST' : 'LAST'}'}',
          );
      }
    }
    return ' ORDER BY ${parts.join(', ')}';
  }
}
