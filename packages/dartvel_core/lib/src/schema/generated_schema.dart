/// The generated models' tables, made and brought up to date in a database.
///
/// `dartvel routes` writes each model's table as a statement and a column
/// list. Two things apply them: `dartvel db migrate`, against the database
/// beside a project, and a web-server binary when it starts, against the
/// database it serves -- which, on a first run, it has just created. One
/// implementation for both, because a migration that makes one shape and a
/// server that expects another is the failure nothing reports.
library;

import '../database/adapter.dart';
import '../database/connection.dart' show DVDatabaseEngine;
import '../database/sql_compiler.dart';
import '../database/transactions.dart' show DVTransactional;
import 'schema_change.dart';

/// The column a tenant-scoped model's rows carry.
///
/// One definition, because the generator writes it into the schema and every
/// predicate, and the migration adds it to a table that predates the
/// annotation. Two spellings is a migration that adds one column and queries
/// that read another, on a database that reports as migrated.
const String dvTenantColumn = 'dv_tenant';

/// What applying the generated schema did.
final class DVGeneratedSchemaReport {
  const DVGeneratedSchemaReport({
    required this.applied,
    this.created = const <String>[],
    this.added = const <String>[],
    this.needsTenant = const <String>[],
    this.indexes = const <String>[],
    this.failedIndexes = const <String>[],
    this.foreignKeys = const <String>[],
    this.foreignKeysNotAdded = const <String>[],
    this.failedForeignKeys = const <String>[],
    this.typeMismatches = const <String>[],
    this.upgraded = const <String>[],
    this.rekeyed = const <String>[],
  });

  /// Tables whose statement ran.
  final List<String> applied;

  /// Tables that were not there before.
  final List<String> created;

  /// Columns added to a table that was already there, as `table.column`.
  ///
  /// CREATE TABLE IF NOT EXISTS is a no-op against a table that exists, so a
  /// model that gained a column since the table was made never got it, and
  /// every query naming that column failed.
  final List<String> added;

  /// Tables whose rows would be hidden by adding the tenant column, and
  /// which were left alone until somebody says whose those rows are.
  ///
  /// Rows written before the column existed belong to no tenant, and a
  /// predicate on every read hides all of them from everybody: the table
  /// reads as empty, which cannot be told apart from data loss.
  final List<String> needsTenant;

  /// Indexes made, by name.
  final List<String> indexes;

  /// Indexes that could not be made, with the database's reason: a unique
  /// index over rows that already repeat, for one. The migration goes on; the
  /// model's own checks hold the rule meanwhile.
  final List<String> failedIndexes;

  /// Foreign keys made on a table that already existed, as `table.column`.
  /// (Those on a new table are part of its `CREATE TABLE`.)
  final List<String> foreignKeys;

  /// Foreign keys that could not be added because the engine cannot add a
  /// constraint to an existing table (SQLite), as `table.column`.
  final List<String> foreignKeysNotAdded;

  /// Foreign keys the database refused, with its reason: existing rows that
  /// point at nothing, for one.
  final List<String> failedForeignKeys;

  /// Columns a model declares as a number that the table still holds as
  /// text, as `table.column`: every earlier release made every column TEXT,
  /// and a number compared as text answers `9 > 10000`. Left as they are
  /// until the upgrade is asked for.
  final List<String> typeMismatches;

  /// Columns converted from text to their declared type, as `table.column`.
  final List<String> upgraded;

  /// Tables that became tenant-scoped and lost the single-column primary key
  /// of their old definition, so each tenant may use the same ids: the key
  /// is the unique (dv_tenant, id) index, as on a table made scoped.
  final List<String> rekeyed;
}

/// The column [column] of a generated [table], as the change that adds it.
///
/// Nullable TEXT unless the generator recorded a type for it under
/// `columnTypes` -- the record version, which has to arrive as `NOT NULL
/// DEFAULT 1` so the rows already there can be written at the version they
/// hold.
DVAddColumn dvAddColumnFor(Map<String, Object?> table, String column) {
  final Object? types = table['columnTypes'];
  final Object? spec = types is Map ? types[column] : null;
  if (spec is! Map) return DVAddColumn('${table['table']}', column);
  return DVAddColumn(
    '${table['table']}',
    column,
    type: '${spec['type'] ?? 'TEXT'}',
    nullable: spec['nullable'] != false,
    defaultSql: spec['default'] == null ? null : '${spec['default']}',
  );
}

/// The SQL that makes [change]. `IF NOT EXISTS` only where asked for: it is
/// PostgreSQL's, and SQLite and MySQL refuse it.
///
/// The table and the column are quoted as [engine] quotes an identifier
/// (double quotes when none is named): a model field called `order` is added
/// as `"order"`, where bare it is a syntax error.
String dvAddColumnSql(
  DVAddColumn change, {
  bool ifNotExists = false,
  DVDatabaseEngine? engine,
}) {
  final DVSqlCompiler sql = _compilerFor(engine);
  return 'ALTER TABLE ${sql.table(change.table)} ADD COLUMN '
      '${ifNotExists ? 'IF NOT EXISTS ' : ''}${sql.identifier(change.column)} '
      '${change.type}'
      '${change.nullable ? '' : ' NOT NULL'}'
      '${change.defaultSql == null ? '' : ' DEFAULT ${change.defaultSql}'}';
}

DVSqlCompiler _compilerFor(DVDatabaseEngine? engine) => DVSqlCompiler(
  switch (engine) {
    DVDatabaseEngine.postgres => DVSqlDialect.postgres,
    DVDatabaseEngine.mysql => DVSqlDialect.mysql,
    DVDatabaseEngine.sqlite => DVSqlDialect.sqlite,
    null => DVSqlDialect.standard,
  },
);

/// [sql], a statement the generator wrote, as [engine] writes it.
///
/// The generator writes its statements once for every engine, with each
/// identifier in double quotes, the standard's own: `CREATE TABLE IF NOT
/// EXISTS "stockitems" ("id" VARCHAR(255) PRIMARY KEY, "group" TEXT)`. SQLite
/// runs that as it is. MySQL reads a double-quoted name as a string, so its
/// names go in backticks, and PostgreSQL gets each name in lower case, the
/// name an unquoted one always folded to (see [DVSqlCompiler.quote]). A
/// double quote inside a string literal -- a default of `'say "hi"'` -- is
/// part of the literal and left alone.
String dvGeneratedSqlFor(String sql, DVDatabaseEngine engine) {
  if (engine == DVDatabaseEngine.sqlite || !sql.contains('"')) return sql;
  final DVSqlCompiler compiler = _compilerFor(engine);
  final StringBuffer out = StringBuffer();
  var literal = false;
  for (var at = 0; at < sql.length; at++) {
    final String character = sql[at];
    if (character == "'") literal = !literal;
    if (!literal && character == '"') {
      final int end = sql.indexOf('"', at + 1);
      if (end < 0) {
        throw ArgumentError.value(sql, 'sql', 'has a quote that is not closed');
      }
      out.write(compiler.identifier(sql.substring(at + 1, end)));
      at = end;
      continue;
    }
    out.write(character);
  }
  return out.toString();
}

/// The columns of [table] and their types, lower-cased and without a length:
/// `bigint`, `text`, `varchar`, `double precision`. Empty when the table is
/// not there.
Future<Map<String, String>> dvTableColumnTypes(
  DVDatabaseAdapter database,
  DVDatabaseEngine engine,
  String table,
) async {
  final Map<String, String> columns = <String, String>{};
  switch (engine) {
    case DVDatabaseEngine.sqlite:
      for (final Map<String, Object?> row
          in await database.query(
              'PRAGMA table_info(${_compilerFor(engine).table(table)})',
            )) {
        columns['${row['name']}'.toLowerCase()] = _plainType('${row['type']}');
      }
    case DVDatabaseEngine.postgres:
      for (final Map<String, Object?> row in await database.query(
        'SELECT column_name, data_type FROM information_schema.columns '
        'WHERE table_schema = current_schema() AND table_name = ?',
        <Object?>[table],
      )) {
        columns['${row['column_name']}'.toLowerCase()] =
            _plainType('${row['data_type']}');
      }
    case DVDatabaseEngine.mysql:
      for (final Map<String, Object?> row in await database.query(
        'SELECT column_name AS column_name, data_type AS data_type '
        'FROM information_schema.columns '
        'WHERE table_schema = DATABASE() AND table_name = ?',
        <Object?>[table],
      )) {
        final Object? name = row['column_name'] ?? row['COLUMN_NAME'];
        final Object? type = row['data_type'] ?? row['DATA_TYPE'];
        columns['$name'.toLowerCase()] = _plainType('$type');
      }
  }
  return columns;
}

String _plainType(String type) {
  final String lower = type.toLowerCase().replaceAll(RegExp(r'\(.*\)'), '').trim();
  return switch (lower) {
    'character varying' => 'varchar',
    _ => lower,
  };
}

/// The names of the indexes on [table], lower-cased.
Future<List<String>> dvTableIndexes(
  DVDatabaseAdapter database,
  DVDatabaseEngine engine,
  String table,
) async {
  final List<Map<String, Object?>> rows;
  switch (engine) {
    case DVDatabaseEngine.sqlite:
      rows = await database.query(
        'PRAGMA index_list(${_compilerFor(engine).table(table)})',
      );
      return <String>[for (final Map<String, Object?> r in rows) '${r['name']}'.toLowerCase()];
    case DVDatabaseEngine.postgres:
      rows = await database.query(
        'SELECT indexname FROM pg_indexes '
        'WHERE schemaname = current_schema() AND tablename = ?',
        <Object?>[table],
      );
      return <String>[for (final Map<String, Object?> r in rows) '${r['indexname']}'.toLowerCase()];
    case DVDatabaseEngine.mysql:
      rows = await database.query(
        'SELECT DISTINCT index_name AS index_name FROM information_schema.statistics '
        'WHERE table_schema = DATABASE() AND table_name = ?',
        <Object?>[table],
      );
      return <String>[
        for (final Map<String, Object?> r in rows)
          '${r['index_name'] ?? r['INDEX_NAME']}'.toLowerCase(),
      ];
  }
}

/// The name an index on [columns] of [table] is given: the same every time,
/// so asking twice makes one, and short enough for PostgreSQL's 63.
String dvIndexName(String table, List<String> columns, {bool unique = false}) {
  final String name = '${table}_${columns.join('_')}_${unique ? 'unique' : 'idx'}';
  if (name.length <= 60) return name;
  int hash = 0;
  for (final int unit in name.codeUnits) {
    hash = (hash * 31 + unit) & 0xFFFFFF;
  }
  return '${name.substring(0, 50)}_${hash.toRadixString(36)}';
}

/// The statement that makes the index [dvIndexName] names on [columns] of
/// [table], every name quoted as [engine] quotes one (double quotes when
/// none is named).
String dvIndexSql(
  String table,
  List<String> columns, {
  bool unique = false,
  DVDatabaseEngine? engine,
}) {
  final DVSqlCompiler sql = _compilerFor(engine);
  return 'CREATE ${unique ? 'UNIQUE ' : ''}INDEX '
      '${sql.identifier(dvIndexName(table, columns, unique: unique))} '
      'ON ${sql.table(table)} (${columns.map(sql.identifier).join(', ')})';
}

String _foreignKeyName(String table, String column) => 'fk_${table}_$column';

String _onDelete(Object? value) => switch ('$value'.toLowerCase()) {
  'cascade' => 'CASCADE',
  'setnull' || 'set null' => 'SET NULL',
  _ => 'RESTRICT',
};

String _foreignKeyClause(Map<Object?, Object?> fk, DVSqlCompiler sql) =>
    'FOREIGN KEY (${sql.identifier('${fk['column']}')}) '
    'REFERENCES ${sql.table('${fk['references']}')} '
    '(${sql.identifier('${fk['referencesColumn']}')}) '
    'ON DELETE ${_onDelete(fk['onDelete'])}';

/// [createSql] with the foreign keys inside its definition, which is the only
/// place SQLite takes one.
String _withForeignKeys(
  String createSql,
  List<Map<Object?, Object?>> keys,
  DVSqlCompiler sql,
) {
  if (keys.isEmpty) return createSql;
  final int close = createSql.lastIndexOf(')');
  return '${createSql.substring(0, close)}, '
      '${keys.map((Map<Object?, Object?> key) => _foreignKeyClause(key, sql)).join(', ')}${createSql.substring(close)}';
}

bool _isTextType(String type) => const <String>{
  'text', 'varchar', 'char', 'longtext', 'mediumtext', 'tinytext', 'clob',
  'character', 'string', '',
}.contains(type);

/// 'integer', 'real' or null (text-like or anything else) for a declared type.
String? _numericFamily(String declared) {
  final String type = _plainType(declared);
  if (const <String>{'bigint', 'integer', 'int', 'smallint', 'tinyint'}.contains(type)) {
    return 'integer';
  }
  if (const <String>{'double precision', 'double', 'real', 'float', 'numeric', 'decimal'}.contains(type)) {
    return 'real';
  }
  return null;
}

/// Makes the generated [tables] in [database] and brings tables made by an
/// earlier release up to date.
///
/// Every engine now does the same things: a new table is created with its
/// typed columns, its primary key and its foreign keys; a table that exists
/// gains the columns its model gained (a tenant column only when [tenant] or
/// [orphanExistingRows] says whose the existing rows are); each declared
/// index is created if it is not there; a foreign key is added to an
/// existing table where the engine can (not SQLite, which says so).
///
/// A column a model declares as a number that the table holds as text is
/// reported in [DVGeneratedSchemaReport.typeMismatches] and left alone.
/// [upgradeColumnTypes] converts it: PostgreSQL `ALTER ... TYPE ... USING`,
/// MySQL `MODIFY`, and SQLite by rebuilding the table, copying every row. The
/// change is `blocking` in the Schema Evolution vocabulary, so it is never
/// made unasked.
Future<DVGeneratedSchemaReport> dvApplyGeneratedSchema(
  DVDatabaseAdapter database,
  List<Map<String, Object?>> tables, {
  required DVDatabaseEngine engine,
  String? tenant,
  bool orphanExistingRows = false,
  bool upgradeColumnTypes = false,
}) async {
  final List<String> applied = <String>[];
  final List<String> created = <String>[];
  final List<String> added = <String>[];
  final List<String> needsTenant = <String>[];
  final List<String> indexes = <String>[];
  final List<String> failedIndexes = <String>[];
  final List<String> foreignKeys = <String>[];
  final List<String> foreignKeysNotAdded = <String>[];
  final List<String> failedForeignKeys = <String>[];
  final List<String> typeMismatches = <String>[];
  final List<String> upgraded = <String>[];
  final List<String> rekeyed = <String>[];

  final DVSqlCompiler sql = _compilerFor(engine);

  // A table is made after the tables its foreign keys name.
  final List<Map<String, Object?>> ordered = _byDependency(tables);

  for (final Map<String, Object?> table in ordered) {
    final Object? create = table['createSql'];
    if (create is! String) continue;
    final String name = '${table['table']}';
    final List<String> want = <String>[
      for (final Object? column
          in (table['columns'] as List<Object?>? ?? const <Object?>[]))
        '$column',
    ];
    // A foreign key needs a unique parent key. A parent made by an earlier
    // release has none, so one is made if its values allow it, and a key
    // that cannot be enforced is reported rather than left to fail the first
    // write that touches it.
    final List<Map<Object?, Object?>> keys = await _enforceableKeys(
      database,
      engine,
      <Map<Object?, Object?>>[
        for (final Object? k in (table['foreignKeys'] as List<Object?>? ?? const <Object?>[]))
          if (k is Map) k,
      ],
      failedForeignKeys,
      name,
    );

    final Map<String, String> before = await dvTableColumnTypes(database, engine, name);
    if (before.isEmpty) {
      await database.execute(
        _withForeignKeys(dvGeneratedSqlFor(create, engine), keys, sql),
      );
      applied.add(name);
      created.add(name);
    } else {
      applied.add(name);
      final List<String> missing =
          want.where((String c) => !before.containsKey(c.toLowerCase())).toList();
      final bool holdsTenantRows = missing.contains(dvTenantColumn) &&
          !orphanExistingRows &&
          tenant == null &&
          (await database.query('SELECT 1 FROM ${sql.table(name)} LIMIT 1')).isNotEmpty;
      if (holdsTenantRows) {
        // Nothing altered: the application running the old code still
        // works, which is the point of stopping before half of it.
        needsTenant.add(name);
        continue;
      }
      for (final String column in missing) {
        await database.execute(
          dvAddColumnSql(dvAddColumnFor(table, column), engine: engine),
        );
        added.add('$name.$column');
      }
      if (missing.contains(dvTenantColumn) && tenant != null) {
        await database.execute(
          'UPDATE ${sql.table(name)} SET ${sql.identifier(dvTenantColumn)} = ? '
          'WHERE ${sql.identifier(dvTenantColumn)} IS NULL',
          <Object?>[tenant],
        );
      }
      final List<String> mismatched = _textColumnsDeclaredNumeric(table, before);
      if (mismatched.isNotEmpty && upgradeColumnTypes) {
        await _upgradeTypes(database, engine, table, mismatched);
        upgraded.addAll(<String>[for (final String c in mismatched) '$name.$c']);
      } else {
        typeMismatches.addAll(<String>[for (final String c in mismatched) '$name.$c']);
      }
      if (table['tenantScoped'] == true &&
          await _singleColumnKey(database, engine, name) != null) {
        await _dropSingleColumnKey(database, engine, table);
        rekeyed.add(name);
      }
    }

    // Indexes: made when not there; one that cannot be made is reported.
    final Set<String> have = (await dvTableIndexes(database, engine, name)).toSet();
    for (final Object? entry in (table['indexes'] as List<Object?>? ?? const <Object?>[])) {
      if (entry is! Map) continue;
      final List<String> columns = <String>[for (final Object? c in entry['columns'] as List<Object?>) '$c'];
      final bool unique = entry['unique'] == true;
      final String indexName = dvIndexName(name, columns, unique: unique);
      if (have.contains(indexName.toLowerCase())) continue;
      try {
        await database.execute(
          dvIndexSql(name, columns, unique: unique, engine: engine),
        );
        indexes.add(indexName);
      } on Object catch (error) {
        failedIndexes.add('$indexName: $error');
      }
    }

    // Foreign keys on a table that already existed.
    if (before.isNotEmpty) {
      for (final Map<Object?, Object?> key in keys) {
        final String column = '${key['column']}';
        if (await _hasForeignKey(database, engine, name, column)) continue;
        if (engine == DVDatabaseEngine.sqlite) {
          foreignKeysNotAdded.add('$name.$column');
          continue;
        }
        try {
          await database.execute(
            'ALTER TABLE ${sql.table(name)} '
            'ADD CONSTRAINT ${sql.identifier(_foreignKeyName(name, column))} '
            '${_foreignKeyClause(key, sql)}',
          );
          foreignKeys.add('$name.$column');
        } on Object catch (error) {
          failedForeignKeys.add('$name.$column: $error');
        }
      }
    }
  }
  return DVGeneratedSchemaReport(
    applied: applied,
    created: created,
    added: added,
    needsTenant: needsTenant,
    indexes: indexes,
    failedIndexes: failedIndexes,
    foreignKeys: foreignKeys,
    foreignKeysNotAdded: foreignKeysNotAdded,
    failedForeignKeys: failedForeignKeys,
    typeMismatches: typeMismatches,
    upgraded: upgraded,
    rekeyed: rekeyed,
  );
}

/// Whether [table].[column] is a primary key or has a unique index on its own.
Future<bool> _isUniqueColumn(
  DVDatabaseAdapter database,
  DVDatabaseEngine engine,
  String table,
  String column,
) async {
  final DVSqlCompiler sql = _compilerFor(engine);
  switch (engine) {
    case DVDatabaseEngine.sqlite:
      final List<Map<String, Object?>> info =
          await database.query('PRAGMA table_info(${sql.table(table)})');
      final List<Map<String, Object?>> pk = <Map<String, Object?>>[
        for (final Map<String, Object?> r in info)
          if (r['pk'] is num && (r['pk']! as num) > 0) r,
      ];
      if (pk.length == 1 && '${pk.single['name']}'.toLowerCase() == column.toLowerCase()) {
        return true;
      }
      for (final Map<String, Object?> index in await database.query('PRAGMA index_list(${sql.table(table)})')) {
        if (index['unique'] != 1 && index['unique'] != true) continue;
        final List<Map<String, Object?>> columns =
            await database.query(
          // Named by SQLite or by whoever made the index, so quoted as it
          // is rather than checked as an identifier.
          'PRAGMA index_info("${'${index['name']}'.replaceAll('"', '""')}")',
        );
        if (columns.length == 1 && '${columns.single['name']}'.toLowerCase() == column.toLowerCase()) {
          return true;
        }
      }
      return false;
    case DVDatabaseEngine.postgres:
      return (await database.query(
        'SELECT 1 FROM pg_index i JOIN pg_class c ON c.oid = i.indrelid '
        'JOIN pg_namespace n ON n.oid = c.relnamespace '
        'WHERE c.relname = ? AND n.nspname = current_schema() '
        'AND i.indisunique AND i.indnatts = 1 AND '
        '(SELECT attname FROM pg_attribute WHERE attrelid = c.oid AND attnum = i.indkey[0]) = ?',
        <Object?>[table, column],
      )).isNotEmpty;
    case DVDatabaseEngine.mysql:
      return (await database.query(
        'SELECT 1 FROM information_schema.statistics s '
        'WHERE s.table_schema = DATABASE() AND s.table_name = ? AND s.column_name = ? '
        'AND s.non_unique = 0 AND (SELECT COUNT(*) FROM information_schema.statistics t '
        'WHERE t.table_schema = s.table_schema AND t.table_name = s.table_name '
        'AND t.index_name = s.index_name) = 1',
        <Object?>[table, column],
      )).isNotEmpty;
  }
}

/// The foreign keys of [table] that the database can enforce, making the
/// parent's key unique when it is not and the values allow it.
Future<List<Map<Object?, Object?>>> _enforceableKeys(
  DVDatabaseAdapter database,
  DVDatabaseEngine engine,
  List<Map<Object?, Object?>> keys,
  List<String> failed,
  String table,
) async {
  final List<Map<Object?, Object?>> usable = <Map<Object?, Object?>>[];
  for (final Map<Object?, Object?> key in keys) {
    final String parent = '${key['references']}';
    final String parentKey = '${key['referencesColumn']}';
    if ((await dvTableColumnTypes(database, engine, parent)).isEmpty) {
      // Not made yet: it comes later in this run, or is not part of it.
      usable.add(key);
      continue;
    }
    if (await _isUniqueColumn(database, engine, parent, parentKey)) {
      usable.add(key);
      continue;
    }
    try {
      await database.execute(
        dvIndexSql(parent, <String>[parentKey], unique: true, engine: engine),
      );
      usable.add(key);
    } on Object catch (error) {
      failed.add('$table.${key['column']}: $parent.$parentKey is not unique, so a foreign key cannot point at it ($error)');
    }
  }
  return usable;
}

List<Map<String, Object?>> _byDependency(List<Map<String, Object?>> tables) {
  final Map<String, Map<String, Object?>> byName = <String, Map<String, Object?>>{
    for (final Map<String, Object?> t in tables) '${t['table']}': t,
  };
  final List<Map<String, Object?>> out = <Map<String, Object?>>[];
  final Set<String> done = <String>{};
  void visit(Map<String, Object?> table, Set<String> path) {
    final String name = '${table['table']}';
    if (done.contains(name) || !path.add(name)) return;
    for (final Object? k in (table['foreignKeys'] as List<Object?>? ?? const <Object?>[])) {
      final Map<String, Object?>? parent = k is Map ? byName['${k['references']}'] : null;
      if (parent != null) visit(parent, path);
    }
    done.add(name);
    out.add(table);
  }
  for (final Map<String, Object?> t in tables) {
    visit(t, <String>{});
  }
  return out;
}

/// The columns the table holds as text that the model declares as numbers.
List<String> _textColumnsDeclaredNumeric(
  Map<String, Object?> table,
  Map<String, String> actual,
) {
  final Object? types = table['columnTypes'];
  if (types is! Map) return const <String>[];
  return <String>[
    for (final MapEntry<Object?, Object?> e in types.entries)
      if (e.value is Map &&
          _numericFamily('${(e.value! as Map)['type']}') != null &&
          _isTextType(actual['${e.key}'.toLowerCase()] ?? 'n/a'))
        '${e.key}',
  ];
}

Future<bool> _hasForeignKey(
  DVDatabaseAdapter database,
  DVDatabaseEngine engine,
  String table,
  String column,
) async {
  switch (engine) {
    case DVDatabaseEngine.sqlite:
      final List<Map<String, Object?>> rows =
          await database.query(
        'PRAGMA foreign_key_list(${_compilerFor(engine).table(table)})',
      );
      return rows.any((Map<String, Object?> r) => '${r['from']}'.toLowerCase() == column.toLowerCase());
    case DVDatabaseEngine.postgres:
      return (await database.query(
        'SELECT 1 FROM information_schema.table_constraints '
        "WHERE constraint_type = 'FOREIGN KEY' AND table_schema = current_schema() "
        'AND table_name = ? AND constraint_name = ?',
        <Object?>[table, _foreignKeyName(table, column)],
      )).isNotEmpty;
    case DVDatabaseEngine.mysql:
      return (await database.query(
        'SELECT 1 FROM information_schema.table_constraints '
        "WHERE constraint_type = 'FOREIGN KEY' AND table_schema = DATABASE() "
        'AND table_name = ? AND constraint_name = ?',
        <Object?>[table, _foreignKeyName(table, column)],
      )).isNotEmpty;
  }
}

/// Converts [columns] of [table] from text to the type [spec] declares.
Future<void> _upgradeTypes(
  DVDatabaseAdapter database,
  DVDatabaseEngine engine,
  Map<String, Object?> spec,
  List<String> columns,
) async {
  final DVSqlCompiler sql = _compilerFor(engine);
  final String table = '${spec['table']}';
  final String quotedTable = sql.table(table);
  final Map<Object?, Object?> types = spec['columnTypes']! as Map<Object?, Object?>;
  String declared(String column) => '${(types[column]! as Map)['type']}';
  switch (engine) {
    case DVDatabaseEngine.postgres:
      for (final String column in columns) {
        final String quoted = sql.identifier(column);
        await database.execute(
          'ALTER TABLE $quotedTable ALTER COLUMN $quoted TYPE ${declared(column)} '
          "USING NULLIF($quoted, '')::${declared(column)}",
        );
      }
    case DVDatabaseEngine.mysql:
      for (final String column in columns) {
        final String quoted = sql.identifier(column);
        await database.execute(
          "UPDATE $quotedTable SET $quoted = NULL WHERE $quoted = ''",
        );
        await database.execute(
          'ALTER TABLE $quotedTable MODIFY COLUMN $quoted ${declared(column)} NULL',
        );
      }
    case DVDatabaseEngine.sqlite:
      // SQLite cannot change a column's type: rebuild the table, converting
      // as the rows are copied, in one transaction.
      final String create = '${spec['createSql']}';
      final String fresh = sql.table('${table}__dv_new');
      // The table's name as the generator wrote it, quoted or, before
      // identifiers were quoted, bare.
      final RegExpMatch? header = RegExp(
        '^CREATE TABLE IF NOT EXISTS (?:"${RegExp.escape(table)}"|${RegExp.escape(table)}) \\(',
      ).firstMatch(create);
      if (header == null) {
        throw StateError('Cannot rebuild $table: its CREATE TABLE is not in the generated form.');
      }
      final List<String> old = (await dvTableColumnTypes(database, engine, table)).keys.toList();
      final List<String> copy = <String>[
        for (final Object? column in spec['columns']! as List<Object?>)
          if (old.contains('$column'.toLowerCase())) '$column',
      ];
      String select(String column) {
        final String quoted = sql.identifier(column);
        if (!columns.contains(column)) return quoted;
        final String cast = _numericFamily(declared(column)) == 'integer' ? 'INTEGER' : 'REAL';
        return "CAST(NULLIF($quoted, '') AS $cast)";
      }
      final List<Map<Object?, Object?>> keys = <Map<Object?, Object?>>[
        for (final Object? key in (spec['foreignKeys'] as List<Object?>? ?? const <Object?>[]))
          if (key is Map) key,
      ];
      final DVTransactional? transactional =
          database is DVTransactional ? database as DVTransactional : null;
      Future<void> rebuild() async {
        await database.execute('DROP TABLE IF EXISTS $fresh');
        await database.execute(
          _withForeignKeys('CREATE TABLE $fresh (${create.substring(header.end)}', keys, sql),
        );
        await database.execute(
          'INSERT INTO $fresh (${copy.map(sql.identifier).join(', ')}) '
          'SELECT ${copy.map(select).join(', ')} FROM $quotedTable',
        );
        await database.execute('DROP TABLE $quotedTable');
        await database.execute('ALTER TABLE $fresh RENAME TO $quotedTable');
      }
      if (transactional != null) {
        await transactional.transaction<void>(rebuild);
      } else {
        await rebuild();
      }
  }
}

/// The one column [table]'s primary key is on, or null when its key is on
/// several columns or it has none.
Future<String?> _singleColumnKey(
  DVDatabaseAdapter database,
  DVDatabaseEngine engine,
  String table,
) async {
  final DVSqlCompiler sql = _compilerFor(engine);
  final List<String> key;
  switch (engine) {
    case DVDatabaseEngine.sqlite:
      key = <String>[
        for (final Map<String, Object?> row
            in await database.query('PRAGMA table_info(${sql.table(table)})'))
          if (row['pk'] is num && (row['pk']! as num) > 0) '${row['name']}',
      ];
    case DVDatabaseEngine.postgres:
      key = <String>[
        for (final Map<String, Object?> row in await database.query(
          'SELECT k.column_name AS name FROM information_schema.table_constraints c '
          'JOIN information_schema.key_column_usage k '
          'ON k.constraint_name = c.constraint_name AND k.table_schema = c.table_schema '
          "WHERE c.table_name = ? AND c.table_schema = current_schema() "
          "AND c.constraint_type = 'PRIMARY KEY'",
          <Object?>[table],
        ))
          '${row['name']}',
      ];
    case DVDatabaseEngine.mysql:
      key = <String>[
        for (final Map<String, Object?> row in await database.query(
          'SELECT column_name AS name FROM information_schema.key_column_usage '
          "WHERE table_name = ? AND table_schema = DATABASE() AND constraint_name = 'PRIMARY'",
          <Object?>[table],
        ))
          '${row['name']}',
      ];
  }
  return key.length == 1 ? key.single : null;
}

/// Takes the single-column primary key off a table that became
/// tenant-scoped. SQLite cannot drop a key, so the table is rebuilt from the
/// generated definition (which has none) with its rows, in one transaction;
/// PostgreSQL and MySQL drop the constraint. The unique (dv_tenant, id) index
/// is made after this, with the table's other indexes.
Future<void> _dropSingleColumnKey(
  DVDatabaseAdapter database,
  DVDatabaseEngine engine,
  Map<String, Object?> spec,
) async {
  final DVSqlCompiler sql = _compilerFor(engine);
  final String table = '${spec['table']}';
  final String quotedTable = sql.table(table);
  switch (engine) {
    case DVDatabaseEngine.postgres:
      final List<Map<String, Object?>> found = await database.query(
        'SELECT constraint_name AS name FROM information_schema.table_constraints '
        "WHERE table_name = ? AND table_schema = current_schema() "
        "AND constraint_type = 'PRIMARY KEY'",
        <Object?>[table],
      );
      for (final Map<String, Object?> row in found) {
        await database.execute(
            'ALTER TABLE $quotedTable DROP CONSTRAINT ${sql.identifier('${row['name']}')}');
      }
    case DVDatabaseEngine.mysql:
      await database.execute('ALTER TABLE $quotedTable DROP PRIMARY KEY');
    case DVDatabaseEngine.sqlite:
      final String create = '${spec['createSql']}';
      final RegExpMatch? header = RegExp(
        '^CREATE TABLE IF NOT EXISTS (?:"${RegExp.escape(table)}"|${RegExp.escape(table)}) \\(',
      ).firstMatch(create);
      if (header == null) {
        throw StateError('Cannot rebuild $table: its CREATE TABLE is not in the generated form.');
      }
      final String fresh = sql.table('${table}__dv_new');
      final List<String> old = (await dvTableColumnTypes(database, engine, table)).keys.toList();
      final List<String> copy = <String>[
        for (final Object? column in spec['columns']! as List<Object?>)
          if (old.contains('$column'.toLowerCase())) '$column',
      ];
      final List<Map<Object?, Object?>> keys = <Map<Object?, Object?>>[
        for (final Object? key in (spec['foreignKeys'] as List<Object?>? ?? const <Object?>[]))
          if (key is Map) key,
      ];
      Future<void> rebuild() async {
        await database.execute('DROP TABLE IF EXISTS $fresh');
        await database.execute(
          _withForeignKeys('CREATE TABLE $fresh (${create.substring(header.end)}', keys, sql),
        );
        final String columns = copy.map(sql.identifier).join(', ');
        await database.execute(
            'INSERT INTO $fresh ($columns) SELECT $columns FROM $quotedTable');
        await database.execute('DROP TABLE $quotedTable');
        await database.execute('ALTER TABLE $fresh RENAME TO $quotedTable');
      }
      final DVTransactional? transactional =
          database is DVTransactional ? database as DVTransactional : null;
      if (transactional != null) {
        await transactional.transaction<void>(rebuild);
      } else {
        await rebuild();
      }
  }
}
