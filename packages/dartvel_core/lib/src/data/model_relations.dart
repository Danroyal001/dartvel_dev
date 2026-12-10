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
  });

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

  /// Owners that point at nothing.
  DVWhere<M> get isNull => DVWhere<M>.of(DVFilter.isNull(_column));

  /// Owners that point at something.
  DVWhere<M> get isNotNull => DVWhere<M>.of(DVFilter.isNotNull(_column));

  @override
  Future<void> attach(List<M> models) async {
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
    required this.childColumn,
    required this.childForeignKeyOf,
    required this.child,
    required this.store,
  });

  final Object Function(M parent) parentKeyOf;

  /// The column on the child that holds the parent's key.
  final String childColumn;

  final Object? Function(R child) childForeignKeyOf;

  /// A query over the children.
  final DVQuery<R> Function() child;

  /// Remembers the children loaded for a parent.
  final void Function(M parent, List<R> children) store;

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
