/// Typed queries on a data model: `Order.where((o) => o.totalCents > 100)`.
///
/// The model is the query surface. A generated model has static `where`,
/// `orderBy`, `query` and (for soft-delete models) `withDeleted`, each
/// returning an immutable [DVQuery]. The lambda a query takes runs once, when
/// the query is built, against a [DVRow] whose typed fields record what is
/// asked of them; a captured Dart value becomes a bound parameter. Nothing
/// runs until a terminal method (`all`, `first`, `count`, `sum`, ...) is
/// called, and then the filter, the order, the paging and the aggregate are
/// the database's: no row is loaded to be filtered in Dart.
///
/// See Models in NEW_SPEC.md and `docs/proposals/2026-09-model-queries.md`.
library dartvel_core.data.model_query;

import 'dart:convert';

import '../database/records.dart';
import '../database/sql_compiler.dart';
import '../observability/observability.dart' show DVObservability;
import 'model_relations.dart' show DVInclude;
import 'record_history.dart' show DVRecord, DVRecordTable;

/// Thrown by [DVQuery.first] when no record matches.
class DVNotFoundError implements Exception {
  const DVNotFoundError(this.model);

  /// The table the query read.
  final String model;

  @override
  String toString() => 'DVNotFoundError: no $model matches the query';
}

/// Thrown building a model from a stored record that lacks [field], which
/// the model declares non-nullable with no default: it was stored before
/// the field was required, or written around the model. Declare a default
/// or backfill the record.
///
/// A query, `find` and `all` leave such a record out, and report it once,
/// rather than fail: a page showing the model treats it as not there (a
/// 404), and every other record still shows.
class DVIncompleteRecordError extends StateError {
  DVIncompleteRecordError(this.model, this.field, this.key)
      : super('Dartvel: $model.$field is missing or null in record $key; '
            'declare a default or backfill the record.');

  final String model;
  final String field;
  final Object? key;
}

final Set<String> _reportedIncomplete = <String>{};

/// [records] built with [load], leaving out each one that lacks a field its
/// model cannot do without ([DVIncompleteRecordError]), reported once per
/// record per process so a page read often does not flood the log.
List<M> dvLoadEach<M>(Iterable<DVRecord> records, M Function(DVRecord) load) {
  final List<M> models = <M>[];
  for (final DVRecord record in records) {
    try {
      models.add(load(record));
    } on DVIncompleteRecordError catch (error) {
      if (_reportedIncomplete.length < 10000 &&
          _reportedIncomplete.add('${error.model}/${error.key}/${error.field}')) {
        DVObservability.logger.warn('${error.message} It is left out of what '
            'reads ${error.model} until then.');
      }
    }
  }
  return models;
}

/// The row a query lambda is given. A generated extension on `DVRow<Order>`
/// adds one typed member per field; nothing else is on it.
class DVRow<M> {
  const DVRow();
}

/// A condition on [M], built from typed fields and combined with `&`, `|`
/// and `~`.
///
/// Dart binds `&` tighter than `>`, so a comparison joined this way needs
/// parentheses: `(o.total > 100) & o.shippedAt.isNull`. Written without them
/// it is a compile error, never a wrong answer.
final class DVWhere<M> {
  /// Wraps [filter]; the typed fields are how application code gets one.
  const DVWhere.of(this.filter);

  /// The filter tree the database will run.
  final DVFilter filter;

  /// Both conditions.
  DVWhere<M> operator &(DVWhere<M> other) =>
      DVWhere<M>.of(DVFilter.all(<DVFilter>[filter, other.filter]));

  /// Either condition.
  DVWhere<M> operator |(DVWhere<M> other) =>
      DVWhere<M>.of(DVFilter.any(<DVFilter>[filter, other.filter]));

  /// The records this condition does not pick. A record where the answer is
  /// unknown (a null compared) is not picked either, as in SQL.
  DVWhere<M> operator ~() => DVWhere<M>.of(DVFilter.not(filter));
}

/// One sort key of a query: a field and a direction.
final class DVOrder<M> {
  const DVOrder(this.column, {this.descending = false, this.nullsFirst});

  final String column;
  final bool descending;

  /// Where records with no value go: true first, false last, null for the
  /// default (nulls are the smallest value: first ascending, last
  /// descending).
  final bool? nullsFirst;

  /// The same key with records that have no value put first.
  DVOrder<M> get putNullsFirst =>
      DVOrder<M>(column, descending: descending, nullsFirst: true);

  /// The same key with records that have no value put last.
  DVOrder<M> get nullsLast =>
      DVOrder<M>(column, descending: descending, nullsFirst: false);

  DVSort get _sort => DVSort(
    DVSqlCompiler.name(column),
    descending: descending,
    nullsFirst: nullsFirst,
  );
}

/// A field of [M] holding a [T], and what a query may ask of it.
abstract class DVField<M, T> {
  const DVField(this.column, {this.through});

  /// The column this field is stored in.
  final String column;

  /// Set when this is a field of another model reached through a relation
  /// (`order.customer.region`): turns a condition on that model into the
  /// condition on [M] that picks the records pointing at what it picks.
  final DVFilter Function(DVFilter condition)? through;

  /// [filter] as a condition on [M]: as it is, or through the relation.
  DVWhere<M> _where(DVFilter filter) =>
      DVWhere<M>.of(through == null ? filter : through!(filter));

  /// [value] as the database stores it.
  Object? encode(T value);

  /// What the database returned for this field, as a [T].
  T decode(Object? stored);

  String get _name => DVSqlCompiler.name(column);

  /// Records where this field equals [value].
  DVWhere<M> equals(T value) =>
      _where(DVFilter.equals(_name, encode(value)));

  /// Records where this field is set and differs from [value].
  DVWhere<M> notEquals(T value) =>
      _where(DVFilter.compare(_name, DVCompare.notEqual, encode(value)));

  /// Records where this field is one of [values]. None at all picks nothing.
  DVWhere<M> oneOf(Iterable<T> values) => _where(
    DVFilter.inList(_name, <Object?>[for (final T v in values) encode(v)]),
  );

  /// Records where this field is set and none of [values]. None at all picks
  /// every record that has the field.
  DVWhere<M> noneOf(Iterable<T> values) {
    final List<Object?> encoded = <Object?>[
      for (final T v in values) encode(v),
    ];
    return _where(
      encoded.isEmpty
          ? DVFilter.isNotNull(_name)
          : DVFilter.all(<DVFilter>[
              DVFilter.isNotNull(_name),
              DVFilter.not(DVFilter.inList(_name, encoded)),
            ]),
    );
  }

  /// Smallest first.
  DVOrder<M> get asc => DVOrder<M>(_ordered());

  /// Largest first.
  DVOrder<M> get desc => DVOrder<M>(_ordered(), descending: true);

  /// The column an ordering sorts by. A field reached through a relation lives
  /// in another table, and sorting by it takes a join the query does not make:
  /// sorting by the order's own column instead would look like it worked.
  String _ordered() {
    if (through != null) {
      throw UnsupportedError(
        'Cannot order by "$column" across a relation: it is a field of '
        'another model, which sorting needs a join for, and a query reads one '
        'table. Order by one of this model\'s own fields.',
      );
    }
    return _name;
  }

  /// Records where this field is [compare]d with [other], a field of the same
  /// record.
  DVWhere<M> _against(DVCompare compare, DVField<M, Object?> other) {
    if (through != null || other.through != null) {
      throw UnsupportedError(
        'Cannot compare "$column" with another field across a relation: the '
        'two live in different tables, and the comparison would run against '
        'the wrong one.',
      );
    }
    return _where(DVFilter.columns(_name, compare, other._name));
  }

  DVWhere<M> _compared(DVCompare compare, T value) =>
      _where(DVFilter.compare(_name, compare, encode(value)));
}

/// Adds `isNull` and `isNotNull` to the fields a model declares nullable, and
/// to those only.
mixin DVNullableField<M> {
  /// The column this field is stored in.
  String get column;

  /// The relation this field is reached through, if any.
  DVFilter Function(DVFilter condition)? get through;

  /// Records with no value for this field.
  DVWhere<M> get isNull => _nullness(DVFilter.isNull(DVSqlCompiler.name(column)));

  /// Records with a value for this field.
  DVWhere<M> get isNotNull =>
      _nullness(DVFilter.isNotNull(DVSqlCompiler.name(column)));

  DVWhere<M> _nullness(DVFilter filter) {
    final DVFilter Function(DVFilter condition)? relation = through;
    return DVWhere<M>.of(relation == null ? filter : relation(filter));
  }
}

/// A text field.
class DVTextField<M> extends DVField<M, String> {
  const DVTextField(super.column, {super.through});

  @override
  Object? encode(String value) => value;

  @override
  String decode(Object? stored) => '$stored';

  /// Records whose text contains [value]. `%` and `_` in [value] are
  /// themselves. Ignores case unless [caseSensitive].
  DVWhere<M> contains(String value, {bool caseSensitive = false}) =>
      _where(
        DVFilter.text(_name, DVTextMatch.contains, value,
            caseSensitive: caseSensitive),
      );

  /// Records whose text starts with [value].
  DVWhere<M> startsWith(String value, {bool caseSensitive = false}) =>
      _where(
        DVFilter.text(_name, DVTextMatch.startsWith, value,
            caseSensitive: caseSensitive),
      );

  /// Records whose text ends with [value].
  DVWhere<M> endsWith(String value, {bool caseSensitive = false}) =>
      _where(
        DVFilter.text(_name, DVTextMatch.endsWith, value,
            caseSensitive: caseSensitive),
      );
}

/// A text field the model declares nullable.
class DVNullableTextField<M> extends DVTextField<M> with DVNullableField<M> {
  const DVNullableTextField(super.column, {super.through});
}

/// A numeric field: `int`, `double` or `num`.
class DVNumberField<M, N extends num> extends DVField<M, N> {
  const DVNumberField(super.column, {super.through});

  @override
  Object? encode(N value) => value;

  @override
  N decode(Object? stored) {
    final num number = stored is num ? stored : num.parse('$stored');
    return (N == int ? number.toInt() : number.toDouble()) as N;
  }

  /// Greater than [value].
  DVWhere<M> operator >(num value) => _number(DVCompare.greater, value);

  /// Greater than or equal to [value].
  DVWhere<M> operator >=(num value) =>
      _number(DVCompare.greaterOrEqual, value);

  /// Less than [value].
  DVWhere<M> operator <(num value) => _number(DVCompare.less, value);

  /// Less than or equal to [value].
  DVWhere<M> operator <=(num value) =>
      _number(DVCompare.lessOrEqual, value);

  // A comparison takes any number: 2 against a double field is not a cast.
  DVWhere<M> _number(DVCompare compare, num value) =>
      _where(DVFilter.compare(_name, compare, value));

  /// From [low] to [high], both inclusive.
  DVWhere<M> between(num low, num high) => (this >= low) & (this <= high);

  /// Greater than another field of the same record.
  DVWhere<M> gtField(DVField<M, Object?> other) =>
      _against(DVCompare.greater, other);

  /// Less than another field of the same record.
  DVWhere<M> ltField(DVField<M, Object?> other) =>
      _against(DVCompare.less, other);

  /// Equal to another field of the same record.
  DVWhere<M> equalsField(DVField<M, Object?> other) =>
      _against(DVCompare.equal, other);
}

/// A numeric field the model declares nullable.
class DVNullableNumberField<M, N extends num> extends DVNumberField<M, N>
    with DVNullableField<M> {
  const DVNullableNumberField(super.column, {super.through});
}

/// A `DateTime` field, stored as ISO 8601 text.
///
/// Comparisons are text comparisons of that form, so they are right while
/// every value is written in one zone; UTC is the one to choose.
class DVDateField<M> extends DVField<M, DateTime> {
  const DVDateField(super.column, {super.through});

  @override
  Object? encode(DateTime value) => value.toIso8601String();

  @override
  DateTime decode(Object? stored) =>
      stored is DateTime ? stored : DateTime.parse('$stored');

  /// After [value].
  DVWhere<M> operator >(DateTime value) =>
      _compared(DVCompare.greater, value);

  /// At or after [value].
  DVWhere<M> operator >=(DateTime value) =>
      _compared(DVCompare.greaterOrEqual, value);

  /// Before [value].
  DVWhere<M> operator <(DateTime value) => _compared(DVCompare.less, value);

  /// At or before [value].
  DVWhere<M> operator <=(DateTime value) =>
      _compared(DVCompare.lessOrEqual, value);

  /// From [low] to [high], both inclusive.
  DVWhere<M> between(DateTime low, DateTime high) => (this >= low) & (this <= high);

  /// After another field of the same record.
  DVWhere<M> gtField(DVField<M, Object?> other) =>
      _against(DVCompare.greater, other);

  /// Before another field of the same record.
  DVWhere<M> ltField(DVField<M, Object?> other) =>
      _against(DVCompare.less, other);
}

/// A `DateTime` field the model declares nullable.
class DVNullableDateField<M> extends DVDateField<M> with DVNullableField<M> {
  const DVNullableDateField(super.column, {super.through});
}

/// A `bool` field, stored as 1 or 0.
class DVBoolField<M> extends DVField<M, bool> {
  const DVBoolField(super.column, {super.through});

  @override
  Object? encode(bool value) => value ? 1 : 0;

  @override
  bool decode(Object? stored) =>
      stored == true || stored == 1 || stored == '1' || stored == 'true';

  /// Records where this is true.
  DVWhere<M> get isTrue => equals(true);

  /// Records where this is false.
  DVWhere<M> get isFalse => equals(false);
}

/// A `bool` field the model declares nullable.
class DVNullableBoolField<M> extends DVBoolField<M> with DVNullableField<M> {
  const DVNullableBoolField(super.column, {super.through});
}

/// An enum field, stored as the value's name.
class DVEnumField<M, E extends Enum> extends DVField<M, E> {
  const DVEnumField(super.column, this.values, {super.through});

  /// Every value of the enum.
  final List<E> values;

  @override
  Object? encode(E value) => value.name;

  @override
  E decode(Object? stored) => values.byName('$stored');
}

/// An enum field the model declares nullable.
class DVNullableEnumField<M, E extends Enum> extends DVEnumField<M, E>
    with DVNullableField<M> {
  const DVNullableEnumField(super.column, super.values, {super.through});
}

/// Where a model's queries read: its table and how a record becomes a model.
/// The generated model supplies one; an application never builds it.
class DVQuerySource<M> {
  /// A source that turns records into models with [load], or -- for a model
  /// whose stored references have to be fetched first -- with [loadMany],
  /// which sees every record of a result at once so one statement loads each
  /// reference however many records there are.
  const DVQuerySource({
    required this.table,
    this.load,
    this.loadMany,
    this.required = const <String>[],
  })
    : assert(load != null || loadMany != null, 'give load or loadMany');

  /// The record table under the model, resolved when a query runs so the
  /// tenant it is scoped to is the one current then.
  final DVRecordTable Function() table;

  /// A stored record as the model, remembering the version it was read at.
  final M Function(DVRecord record)? load;

  /// All of a result's records as models, references loaded.
  final Future<List<M>> Function(List<DVRecord> records)? loadMany;

  /// The columns a record cannot be read back without: the fields the model
  /// declares non-nullable with no default. A record with one of them empty
  /// throws [DVIncompleteRecordError] when loaded, so queries leave it out in
  /// the database, and their counts, sums and pages agree with what they
  /// show.
  final List<String> required;
}

/// A page found by number, with the total count: `paginate`.
final class DVPaginator<M> {
  const DVPaginator({
    required this.items,
    required this.total,
    required this.perPage,
    required this.currentPage,
  });

  /// The records on this page.
  final List<M> items;

  /// How many records the query picks in all.
  final int total;

  final int perPage;

  /// The page number, from 1.
  final int currentPage;

  /// The last page number; 1 when there are no records.
  int get lastPage => total == 0 ? 1 : (total + perPage - 1) ~/ perPage;

  /// Whether a later page has records.
  bool get hasMorePages => currentPage < lastPage;

  /// The one-based position of the first record on this page, or null.
  int? get from => items.isEmpty ? null : (currentPage - 1) * perPage + 1;

  /// The one-based position of the last record on this page, or null.
  int? get to => items.isEmpty ? null : (currentPage - 1) * perPage + items.length;
}

/// A page found by number without counting: `simplePaginate`.
final class DVSimplePage<M> {
  const DVSimplePage({
    required this.items,
    required this.perPage,
    required this.currentPage,
    required this.hasMorePages,
  });

  final List<M> items;
  final int perPage;
  final int currentPage;

  /// Whether a record follows this page, learned by reading one more than
  /// the page holds.
  final bool hasMorePages;
}

/// A page found by the last record seen: `cursorPaginate`. Costs the same
/// however deep it goes, and does not skip or repeat a row when rows are
/// added or removed behind it.
final class DVCursorPage<M> {
  const DVCursorPage({
    required this.items,
    required this.perPage,
    required this.next,
  });

  final List<M> items;
  final int perPage;

  /// The cursor for the page after this one, or null on the last page. Opaque:
  /// pass it back as `after`.
  final String? next;

  bool get hasMorePages => next != null;
}

/// Thrown when a cursor is malformed or belongs to a different query
/// (DV-QUERY-014). Following it would skip or repeat rows without saying so.
class DVCursorError implements Exception {
  const DVCursorError(this.message);

  final String message;

  @override
  String toString() => 'DVCursorError (DV-QUERY-014): $message';
}

/// A query on [M]: immutable, lazy, and answered by the database.
///
/// Each builder returns a new query, so one can be kept and extended in two
/// directions. Nothing runs until a terminal method is called.
final class DVQuery<M> {
  /// A query over every record of [source].
  const DVQuery(this._source)
    : _where = null,
      _order = const <DVOrder<Never>>[],
      _limit = null,
      _offset = null,
      _withDeleted = false,
      _includes = const <Never>[];

  const DVQuery._(
    this._source,
    this._where,
    this._order,
    this._limit,
    this._offset,
    this._withDeleted,
    this._includes,
  );

  final DVQuerySource<M> _source;
  final DVFilter? _where;

  /// [_where] and, for each column the model cannot read a record without,
  /// that it has a value: what every read, count, sum and page uses, so a
  /// record the model cannot load is left out in the database rather than
  /// dropped after it was counted.
  DVFilter? get _readable {
    final List<String> required = _source.required;
    if (required.isEmpty) return _where;
    return DVFilter.all(<DVFilter>[
      ?_where,
      for (final String column in required) DVFilter.isNotNull(DVSqlCompiler.name(column)),
    ]);
  }
  final List<DVOrder<Object?>> _order;
  final int? _limit;
  final int? _offset;
  final bool _withDeleted;
  final List<DVInclude<M>> _includes;

  DVQuery<M> _copy({
    DVFilter? where,
    List<DVOrder<Object?>>? order,
    int? Function()? limit,
    int? Function()? offset,
    bool? withDeleted,
    List<DVInclude<M>>? includes,
  }) => DVQuery<M>._(
    _source,
    where ?? _where,
    order ?? _order,
    limit == null ? _limit : limit(),
    offset == null ? _offset : offset(),
    withDeleted ?? _withDeleted,
    includes ?? _includes,
  );

  /// Only the records [predicate] picks, together with any earlier `where`.
  DVQuery<M> where(DVWhere<M> Function(DVRow<M> row) predicate) {
    final DVFilter added = predicate(DVRow<M>()).filter;
    final DVFilter? before = _where;
    return _copy(
      where: before == null
          ? added
          : DVFilter.all(<DVFilter>[before, added]),
    );
  }

  /// Ordered by the keys [order] lists, replacing any earlier order.
  DVQuery<M> orderBy(List<DVOrder<M>> Function(DVRow<M> row) order) =>
      _copy(order: List<DVOrder<Object?>>.of(order(DVRow<M>())));

  /// At most [count] records.
  DVQuery<M> limit(int count) {
    if (count < 0) throw ArgumentError.value(count, 'count', 'is negative');
    return _copy(limit: () => count);
  }

  /// Skipping the first [count] records of the order.
  DVQuery<M> offset(int count) {
    if (count < 0) throw ArgumentError.value(count, 'count', 'is negative');
    return _copy(offset: () => count);
  }

  /// "[column] is the [keyColumn] of one of this query's records": the
  /// condition a relation makes of a query on the other model. Includes what
  /// the other model's table hides (another tenant's rows, soft-deleted ones).
  DVWhere<Object?> asKeyCondition(String column, String keyColumn) {
    final DVRecordTable table = _source.table();
    return DVWhere<Object?>.of(
      DVFilter.in_(
        DVSqlCompiler.name(column),
        table.table,
        DVSqlCompiler.name(keyColumn),
        // Never a null among the keys: one would make "not in" answer
        // unknown for every row.
        DVFilter.all(<DVFilter>[
          DVFilter.isNotNull(DVSqlCompiler.name(keyColumn)),
          table.visibleFilter(_where, withDeleted: _withDeleted),
        ]),
      ),
    );
  }

  /// Loads the related models [pick] names for every record the query
  /// returns, one extra statement per relation however many records there are:
  /// `Order.where(...).include((o) => [o.customer])`. Without it a relation
  /// is loaded one record at a time, on request.
  DVQuery<M> include(List<DVInclude<M>> Function(DVRow<M> row) pick) =>
      _copy(includes: <DVInclude<M>>[..._includes, ...pick(DVRow<M>())]);

  /// The records as models, with the included relations loaded.
  Future<List<M>> _models(Iterable<DVRecord> records) async {
    final List<DVRecord> list = records.toList();
    final Future<List<M>> Function(List<DVRecord>)? many = _source.loadMany;
    final List<M> models = many != null
        ? await many(list)
        : dvLoadEach<M>(list, _source.load!);
    if (models.isNotEmpty) {
      for (final DVInclude<M> include in _includes) {
        await include.attach(models);
      }
    }
    return models;
  }

  /// Soft-deleted records included.
  DVQuery<M> get withDeleted => _copy(withDeleted: true);

  List<DVSort> get _sorts => <DVSort>[
    for (final DVOrder<Object?> key in _order) key._sort,
  ];

  Future<List<DVRecord>> _select({int? limit}) => _source.table().select(
    where: _readable,
    orderBy: _sorts,
    limit: limit ?? _limit,
    offset: _offset,
    withDeleted: _withDeleted,
  );

  /// Every record the query picks.
  Future<List<M>> all() async => _models(await _select());

  /// The first record, or null when there is none. A record its model
  /// cannot read back ([DVIncompleteRecordError]) is passed over for the
  /// next one.
  Future<M?> firstOrNull() async {
    final List<DVRecord> records = await _select(limit: 1);
    if (records.isEmpty) return null;
    final M? first = (await _models(records)).firstOrNull;
    if (first != null || _limit == 1) return first;
    return (await _models(await _select())).firstOrNull;
  }

  /// The first record; throws [DVNotFoundError] when there is none.
  Future<M> first() async =>
      await firstOrNull() ?? (throw DVNotFoundError(_source.table().table));

  /// The record whose key is [key], if this query picks it.
  Future<M?> find(Object key) {
    final DVRecordTable table = _source.table();
    return where((DVRow<M> _) => DVWhere<M>.of(DVFilter.equals(table.key, key)))
        .firstOrNull();
  }

  /// How many records the query picks, counted by the database. Ignores
  /// `limit` and `offset`, as `count` over a page of results would not be
  /// the total.
  Future<int> count() => _source.table().countWhere(
    where: _readable,
    withDeleted: _withDeleted,
  );

  /// Whether the query picks any record.
  Future<bool> exists() async => (await _select(limit: 1)).isNotEmpty;

  Future<Object?> _aggregate(String function, DVField<M, Object?> field) =>
      _source.table().aggregate(
        function,
        DVSqlCompiler.name(field.column),
        where: _readable,
        withDeleted: _withDeleted,
      );

  /// [_order] with the key appended when it is not there, so the order is
  /// total: ties would otherwise page differently each time.
  List<DVOrder<Object?>> _totalOrder(String key) => <DVOrder<Object?>>[
    ..._order,
    if (!_order.any((DVOrder<Object?> o) => o.column == key))
      DVOrder<Object?>(key),
  ];

  static void _checkPaging(int page, int perPage) {
    if (page < 1) throw ArgumentError.value(page, 'page', 'starts at 1');
    if (perPage < 1) throw ArgumentError.value(perPage, 'perPage', 'is below 1');
  }

  /// Page [page] of [perPage] records with the total count: two statements,
  /// one for the count and one for the page. Ordered by the query's order
  /// and then the key, so a record is on one page only.
  Future<DVPaginator<M>> paginate({int page = 1, int perPage = 15}) async {
    _checkPaging(page, perPage);
    final DVRecordTable table = _source.table();
    final int total = await count();
    final List<DVRecord> records = await table.select(
      where: _readable,
      orderBy: <DVSort>[for (final DVOrder<Object?> o in _totalOrder(table.key)) o._sort],
      limit: perPage,
      offset: (page - 1) * perPage,
      withDeleted: _withDeleted,
    );
    return DVPaginator<M>(
      items: await _models(records),
      total: total,
      perPage: perPage,
      currentPage: page,
    );
  }

  /// Page [page] of [perPage] records without counting: one statement, which
  /// reads one record past the page to learn whether another follows.
  Future<DVSimplePage<M>> simplePaginate({int page = 1, int perPage = 15}) async {
    _checkPaging(page, perPage);
    final DVRecordTable table = _source.table();
    final List<DVRecord> records = await table.select(
      where: _readable,
      orderBy: <DVSort>[for (final DVOrder<Object?> o in _totalOrder(table.key)) o._sort],
      limit: perPage + 1,
      offset: (page - 1) * perPage,
      withDeleted: _withDeleted,
    );
    return DVSimplePage<M>(
      items: await _models(records.take(perPage)),
      perPage: perPage,
      currentPage: page,
      hasMorePages: records.length > perPage,
    );
  }

  /// [perPage] records after the cursor [after] (the first page when null),
  /// found by a keyset filter on the order rather than an offset.
  ///
  /// The cursor carries the last record's values for the order and the key,
  /// and a digest of the query it came from: one from a different query is a
  /// [DVCursorError]. It holds values the caller has already seen, so it is
  /// not a secret, and it is applied beneath the query's own conditions and
  /// the tenant scope, never instead of them.
  Future<DVCursorPage<M>> cursorPaginate({int perPage = 15, String? after}) async {
    if (perPage < 1) throw ArgumentError.value(perPage, 'perPage', 'is below 1');
    final DVRecordTable table = _source.table();
    final List<DVOrder<Object?>> order = _totalOrder(table.key);
    final String digest = _digest(order);
    DVFilter? narrowed = _readable;
    if (after != null) {
      final List<Object?> values = _readCursor(after, digest, order.length);
      final DVFilter beyond = _keyset(order, values);
      narrowed = narrowed == null
          ? beyond
          : DVFilter.all(<DVFilter>[narrowed, beyond]);
    }
    final List<DVRecord> records = await table.select(
      where: narrowed,
      orderBy: <DVSort>[for (final DVOrder<Object?> o in order) o._sort],
      limit: perPage + 1,
      withDeleted: _withDeleted,
    );
    final List<DVRecord> page = records.take(perPage).toList();
    String? next;
    if (records.length > perPage) {
      next = _writeCursor(digest, <Object?>[
        for (final DVOrder<Object?> o in order) _stored(page.last, o.column, table.key),
      ]);
    }
    return DVCursorPage<M>(
      items: await _models(page),
      perPage: perPage,
      next: next,
    );
  }

  /// Cursor pages of [size]; the name the model-queries design gives
  /// [cursorPaginate].
  Future<DVCursorPage<M>> page({int size = 15, String? after}) =>
      cursorPaginate(perPage: size, after: after);

  static Object? _stored(DVRecord record, String column, String key) =>
      column == key ? record.key : record.values[column];

  /// "Strictly after the row with [values]" in [order]: for each key, every
  /// earlier key equal and this one past.
  DVFilter _keyset(List<DVOrder<Object?>> order, List<Object?> values) {
    DVFilter same(DVOrder<Object?> o, Object? v) => v == null
        ? DVFilter.isNull(DVSqlCompiler.name(o.column))
        : DVFilter.equals(DVSqlCompiler.name(o.column), v);

    DVFilter past(DVOrder<Object?> o, Object? v) {
      final String column = DVSqlCompiler.name(o.column);
      final bool nullsFirst = o.nullsFirst ?? !o.descending;
      if (v == null) {
        // After a null: everything with a value when nulls come first, and
        // nothing when they come last.
        return nullsFirst ? DVFilter.isNotNull(column) : const DVFilter.any(<DVFilter>[]);
      }
      final DVFilter beyond = DVFilter.compare(
        column,
        o.descending ? DVCompare.less : DVCompare.greater,
        v,
      );
      // When nulls come last, they are after every value.
      return nullsFirst
          ? beyond
          : DVFilter.any(<DVFilter>[beyond, DVFilter.isNull(column)]);
    }

    return DVFilter.any(<DVFilter>[
      for (int i = 0; i < order.length; i++)
        DVFilter.all(<DVFilter>[
          for (int j = 0; j < i; j++) same(order[j], values[j]),
          past(order[i], values[i]),
        ]),
    ]);
  }

  /// A short fingerprint of what the cursor's keys mean: the conditions, the
  /// order and whether deleted rows are in.
  String _digest(List<DVOrder<Object?>> order) {
    final String shape = jsonEncode(<Object?>[
      _describe(_where),
      <Object?>[
        for (final DVOrder<Object?> o in order) '${o.column}/${o.descending}/${o.nullsFirst}',
      ],
      _withDeleted,
    ]);
    // Two seeds, so the fingerprint is 64 bits wide as it was, in arithmetic
    // a JavaScript number holds exactly.
    return _fnv1a(shape, 0x811c9dc5).toRadixString(36) +
        _fnv1a(shape, 0x9e3779b9).toRadixString(36);
  }

  /// 32-bit FNV-1a.
  ///
  /// Written without a 64-bit literal or product: dart2js numbers are doubles
  /// and refuse an integer literal it cannot represent exactly, which broke
  /// every web build from this one function. `hash * 0x01000193` is
  /// `hash * 0x193` plus `hash << 24`, and only the low byte of `hash` survives
  /// the shift out of 32 bits, so both terms stay under 2^41.
  static int _fnv1a(String text, int seed) {
    int hash = seed;
    for (final int unit in text.codeUnits) {
      hash = (hash ^ unit) & 0xffffffff;
      hash = (((hash & 0xff) * 0x1000000) + hash * 0x193) & 0xffffffff;
    }
    return hash;
  }

  static Object? _describe(DVFilter? filter) => switch (filter) {
    null => null,
    DVFieldFilter(:final field, :final compare, :final value) =>
      <Object?>['cmp', field, compare.name, '$value'],
    DVNullFilter(:final field, :final negate) => <Object?>['null', field, negate],
    DVAllFilter(:final filters) => <Object?>['all', for (final DVFilter f in filters) _describe(f)],
    DVAnyFilter(:final filters) => <Object?>['any', for (final DVFilter f in filters) _describe(f)],
    DVInFilter(:final field, :final values) => <Object?>['in', field, for (final Object? v in values) '$v'],
    DVNotFilter(:final filter) => <Object?>['not', _describe(filter)],
    DVSubqueryFilter(:final field, :final table, :final keyColumn, :final filter) =>
      <Object?>['in', field, table, keyColumn, _describe(filter)],
    DVTextFilter(:final field, :final match, :final value, :final caseSensitive) =>
      <Object?>['text', field, match.name, value, caseSensitive],
    DVColumnFilter(:final field, :final compare, :final other) =>
      <Object?>['col', field, compare.name, other],
  };

  static String _writeCursor(String digest, List<Object?> values) =>
      base64Url.encode(utf8.encode(jsonEncode(<String, Object?>{'d': digest, 'v': values})));

  static List<Object?> _readCursor(String cursor, String digest, int length) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(cursor))));
    } on Object {
      throw const DVCursorError('the cursor is not one this query issued');
    }
    if (decoded is! Map || decoded['v'] is! List || decoded['d'] is! String) {
      throw const DVCursorError('the cursor is not one this query issued');
    }
    if (decoded['d'] != digest) {
      throw const DVCursorError(
        'the cursor came from a different query (other conditions or order); '
        'following it would skip or repeat rows',
      );
    }
    final List<Object?> values = (decoded['v'] as List).cast<Object?>();
    if (values.length != length) {
      throw const DVCursorError('the cursor does not fit this query\'s order');
    }
    return values;
  }

  /// The sum of a numeric field, computed by the database; zero over no
  /// records. An `int` field gives an `int`, a `double` field a `double`.
  Future<N> sum<N extends num>(
    DVNumberField<M, N> Function(DVRow<M> row) field,
  ) async {
    final DVNumberField<M, N> picked = field(DVRow<M>());
    final Object? total = await _aggregate('sum', picked);
    return total == null ? picked.decode(0) : picked.decode(total);
  }

  /// The average of a numeric field; null over no records.
  Future<double?> avg(
    DVNumberField<M, num> Function(DVRow<M> row) field,
  ) async {
    final Object? average = await _aggregate('avg', field(DVRow<M>()));
    if (average == null) return null;
    return (average is num ? average : num.parse('$average')).toDouble();
  }

  /// The smallest value of a field; null over no records.
  Future<V?> min<V>(DVField<M, V> Function(DVRow<M> row) field) async {
    final DVField<M, V> picked = field(DVRow<M>());
    final Object? low = await _aggregate('min', picked);
    return low == null ? null : picked.decode(low);
  }

  /// The largest value of a field; null over no records.
  Future<V?> max<V>(DVField<M, V> Function(DVRow<M> row) field) async {
    final DVField<M, V> picked = field(DVRow<M>());
    final Object? high = await _aggregate('max', picked);
    return high == null ? null : picked.decode(high);
  }
}
