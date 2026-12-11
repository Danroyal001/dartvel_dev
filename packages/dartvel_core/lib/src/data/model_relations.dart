/// Relationships between data models: belongs-to, has-many, and eager loading.
///
/// A field named `<model>Id`, `<model>Key` or `<model>Slug` that refers to a
/// declared model is a relation (the rule Studio already reads). The model
/// that holds the key gets a typed predicate (`order.customer.equals(ada)`), a
/// lazy accessor (`order.customer`), and a foreign key in the schema; the
/// model it points at gets the inverse (`customer.orders`). `include` loads
/// related rows for a whole result in one extra statement per relation,
/// however many rows there are.
///
/// See Automatic relationships in NEW_SPEC.md and
/// `docs/proposals/2026-09-model-queries.md` section 1.6.
library dartvel_core.data.model_relations;

import 'dart:async';
import 'dart:convert';

import '../database/records.dart';
import '../database/sql_compiler.dart';
import 'model_query.dart';

/// What a relation was loaded as: the related model, or none.
///
/// Wrapped so "loaded, and there is none" is not confused with "not loaded".
final class DVLoaded<T extends Object> {
  const DVLoaded(this.value);

  final T? value;
}

/// Thrown by reading a relation that was neither included nor loaded.
///
/// It is not a null: a null would read as "this order has no customer".
class DVRelationNotLoadedError implements Exception {
  const DVRelationNotLoadedError(this.relation);

  final String relation;

  @override
  String toString() =>
      'DVRelationNotLoadedError: $relation was not loaded. Load it with '
      '`await ....load()`, or ask for it up front with `.include(...)` so one '
      'statement loads it for every row.';
}

/// Something `include` can load for a list of [M]s.
abstract interface class DVInclude<M> {
  Future<void> attach(List<M> models);
}

/// How many keys one statement names.
const int _keysPerStatement = 400;

/// The to-one side of a relation, seen from the model that holds the key
/// (`Order.customer`): a typed predicate, and the loader `include` runs.
final class DVBelongsTo<M extends Object, R extends Object>
    implements DVInclude<M> {
  const DVBelongsTo({
    required this.column,
    required this.foreignKeyOf,
    required this.keyOf,
    required this.targetKeyColumn,
    required this.target,
    required this.store,
    this.eager = false,
  });

  /// True for a model-typed field: the related model is the field itself,
  /// loaded with every read, so `include` has nothing to add.
  final bool eager;

  /// The column on the owner that holds the related model's key.
  final String column;

  /// The key an owner holds, or null for none.
  final Object? Function(M owner) foreignKeyOf;

  /// The key of a related model.
  final Object Function(R related) keyOf;

  /// The related model's key column.
  final String targetKeyColumn;

  /// A query over the related model.
  final DVQuery<R> Function() target;

  /// Remembers what was loaded for an owner.
  final void Function(M owner, R? related) store;

  String get _column => DVSqlCompiler.name(column);

  /// Owners whose key is [related]'s.
  DVWhere<M> equals(R related) =>
      DVWhere<M>.of(DVFilter.equals(_column, keyOf(related)));

  /// Owners whose key is one of [related]'s.
  DVWhere<M> oneOf(Iterable<R> related) => DVWhere<M>.of(
    DVFilter.inList(_column, <Object?>[for (final R r in related) keyOf(r)]),
  );

  /// Owners whose related model [predicate] picks:
  /// `Order.where((o) => o.customer.has((c) => c.region.equals('EU')))`. One
  /// statement, with the condition on the other model inside it.
  DVWhere<M> has(DVWhere<R> Function(DVRow<R> row) predicate) =>
      DVWhere<M>.of(
        target().where(predicate).asKeyCondition(column, targetKeyColumn).filter,
      );

  /// [condition], a condition on the related model, as the condition on the
  /// owner that picks the owners whose related model it picks. This is what a
  /// path (`order.customer.region.equals('EU')`) is: a field of the related
  /// model whose every condition goes through here. An owner pointing at
  /// nothing is never picked, whatever the condition says.
  DVFilter through(DVFilter condition) => target()
      .where((DVRow<R> _) => DVWhere<R>.of(condition))
      .asKeyCondition(column, targetKeyColumn)
      .filter;

  /// Owners that point at nothing.
  DVWhere<M> get isNull => DVWhere<M>.of(DVFilter.isNull(_column));

  /// Owners that point at something.
  DVWhere<M> get isNotNull => DVWhere<M>.of(DVFilter.isNotNull(_column));

  @override
  Future<void> attach(List<M> models) async {
    if (eager) return;
    final Set<Object> keys = <Object>{
      for (final M owner in models)
        if (foreignKeyOf(owner) case final Object key) key,
    };
    final Map<Object, R> found = <Object, R>{};
    final List<Object> pending = keys.toList();
    for (int from = 0; from < pending.length; from += _keysPerStatement) {
      final List<Object> chunk = pending.sublist(
        from,
        from + _keysPerStatement > pending.length
            ? pending.length
            : from + _keysPerStatement,
      );
      for (final R related in await target()
          .where(
            (DVRow<R> _) => DVWhere<R>.of(
              DVFilter.inList(DVSqlCompiler.name(targetKeyColumn), chunk),
            ),
          )
          .all()) {
        found[keyOf(related)] = related;
      }
    }
    for (final M owner in models) {
      final Object? key = foreignKeyOf(owner);
      store(owner, key == null ? null : found[key]);
    }
  }
}

/// The to-many side of a relation, seen from the model that is pointed at
/// (`Customer.orders`): the loader `include` runs.
final class DVHasMany<M extends Object, R extends Object>
    implements DVInclude<M> {
  const DVHasMany({
    required this.parentKeyOf,
    required this.parentKeyColumn,
    required this.childColumn,
    required this.childForeignKeyOf,
    required this.child,
    required this.store,
  });

  final Object Function(M parent) parentKeyOf;

  /// The column on the parent that holds its key.
  final String parentKeyColumn;

  /// The column on the child that holds the parent's key.
  final String childColumn;

  final Object? Function(R child) childForeignKeyOf;

  /// A query over the children.
  final DVQuery<R> Function() child;

  /// Remembers the children loaded for a parent.
  final void Function(M parent, List<R> children) store;

  /// Parents with at least one child [predicate] picks (all of them when no
  /// predicate is given):
  /// `Customer.where((c) => c.orders.any((o) => o.total > 100))`.
  DVWhere<M> any([DVWhere<R> Function(DVRow<R> row)? predicate]) => DVWhere<M>.of(
    (predicate == null ? child() : child().where(predicate))
        .asKeyCondition(parentKeyColumn, childColumn)
        .filter,
  );

  /// Parents none of whose children [predicate] picks (those with no child at
  /// all when no predicate is given).
  DVWhere<M> none([DVWhere<R> Function(DVRow<R> row)? predicate]) =>
      DVWhere<M>.of(DVFilter.not(any(predicate).filter));

  @override
  Future<void> attach(List<M> models) async {
    final List<Object> keys = <Object>{
      for (final M parent in models) parentKeyOf(parent),
    }.toList();
    final Map<Object, List<R>> grouped = <Object, List<R>>{};
    for (int from = 0; from < keys.length; from += _keysPerStatement) {
      final List<Object> chunk = keys.sublist(
        from,
        from + _keysPerStatement > keys.length
            ? keys.length
            : from + _keysPerStatement,
      );
      for (final R item in await child()
          .where(
            (DVRow<R> _) => DVWhere<R>.of(
              DVFilter.inList(DVSqlCompiler.name(childColumn), chunk),
            ),
          )
          .all()) {
        final Object? key = childForeignKeyOf(item);
        if (key != null) (grouped[key] ??= <R>[]).add(item);
      }
    }
    for (final M parent in models) {
      store(parent, grouped[parentKeyOf(parent)] ?? <R>[]);
    }
  }
}

/// One model's to-one relation, as `order.customer`: read what was included,
/// or load it.
final class DVRelation<M extends Object, R extends Object> {
  const DVRelation(this._owner, this._slot, this._fetch);

  final M _owner;
  final Expando<DVLoaded<R>> _slot;
  final Future<R?> Function() _fetch;

  /// Whether the related model has been loaded (it may be none).
  bool get isLoaded => _slot[_owner] != null;

  /// The related model, or null when there is none. Throws
  /// [DVRelationNotLoadedError] when it was neither included nor loaded.
  R? get value {
    final DVLoaded<R>? loaded = _slot[_owner];
    if (loaded == null) throw DVRelationNotLoadedError('$M relation to $R');
    return loaded.value;
  }

  /// Loads it with one statement, and remembers it.
  Future<R?> load() async {
    final R? related = await _fetch();
    _slot[_owner] = DVLoaded<R>(related);
    return related;
  }
}

/// One model's to-many relation, as `customer.orders`: a query scoped to the
/// owner, and the list `include` loaded.
final class DVRelationList<M extends Object, R extends Object> {
  const DVRelationList(this._owner, this._slot, this.query);

  final M _owner;
  final Expando<List<R>> _slot;

  /// Every related model, as a query: `customer.orders.query.count()`.
  final DVQuery<R> query;

  /// The related models narrowed by [predicate], as a query.
  DVQuery<R> where(DVWhere<R> Function(DVRow<R> row) predicate) =>
      query.where(predicate);

  /// Whether the list has been loaded.
  bool get isLoaded => _slot[_owner] != null;

  /// The loaded related models. Throws [DVRelationNotLoadedError] when they
  /// were neither included nor loaded.
  List<R> get items {
    final List<R>? loaded = _slot[_owner];
    if (loaded == null) throw DVRelationNotLoadedError('$M relation to $R');
    return loaded;
  }

  /// Loads them with one statement, and remembers them.
  Future<List<R>> load() async {
    final List<R> loaded = await query.all();
    _slot[_owner] = loaded;
    return loaded;
  }
}

/// The key a stored reference holds.
///
/// A column that held an embedded model as JSON text, from before a field
/// became a reference, is read as the key inside it: such rows keep reading
/// until they are next saved.
Object? dvReferenceKey(Object? stored, String keyColumn) {
  if (stored == null) return null;
  if (stored is String) {
    final String text = stored.trim();
    if (text.isEmpty) return null;
    if (text.startsWith('{')) {
      try {
        final Object? decoded = jsonDecode(text);
        if (decoded is Map) return decoded[keyColumn];
      } on FormatException {
        return text;
      }
    }
    return text;
  }
  return stored;
}

/// The models the stored references of a result point at, by key, fetched in
/// one statement per [_keysPerStatement] keys.
///
/// Soft-deleted models are included: a record that points at one still reads,
/// as it would if the reference were embedded.
Future<Map<Object, R>> dvLoadReferences<R extends Object>(
  Iterable<Object?> stored,
  DVQuery<R> Function() target,
  String keyColumn,
  Object Function(R related) keyOf,
) async {
  final Set<Object> keys = <Object>{
    for (final Object? value in stored)
      if (dvReferenceKey(value, keyColumn) case final Object key) key,
  };
  final Map<Object, R> found = <Object, R>{};
  if (keys.isEmpty) return found;
  // Loading a reference loads the references of what it loaded, and so on. A
  // cycle in the data (an order whose customer's favourite is that order)
  // would never end: it is stopped, and named.
  final int depth = (Zone.current[_referenceDepth] as int?) ?? 0;
  if (depth > _maxReferenceDepth) {
    throw StateError(
      'Dartvel: references are nested more than $_maxReferenceDepth deep while '
      'loading $R, which means the data points round in a circle. Make one '
      'side of it @DVModel.embedded(), or a key field rather than a model.',
    );
  }
  return runZoned(
    () => _loadReferenceChunks<R>(keys, target, keyColumn, keyOf, found),
    zoneValues: <Object, Object>{_referenceDepth: depth + 1},
  );
}

const int _maxReferenceDepth = 8;
final Object _referenceDepth = Object();

Future<Map<Object, R>> _loadReferenceChunks<R extends Object>(
  Set<Object> keys,
  DVQuery<R> Function() target,
  String keyColumn,
  Object Function(R related) keyOf,
  Map<Object, R> found,
) async {
  final List<Object> pending = keys.toList();
  for (int from = 0; from < pending.length; from += _keysPerStatement) {
    final List<Object> chunk = pending.sublist(
      from,
      from + _keysPerStatement > pending.length ? pending.length : from + _keysPerStatement,
    );
    for (final R related in await target().withDeleted
        .where((DVRow<R> _) => DVWhere<R>.of(DVFilter.inList(DVSqlCompiler.name(keyColumn), chunk)))
        .all()) {
      found[keyOf(related)] = related;
    }
  }
  return found;
}
