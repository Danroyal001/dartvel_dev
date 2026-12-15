/// Lifecycle observers of generated data models.
///
/// A model's observers are a member of the model -- `Order.observe(...)` --
/// not a companion class. This is the runtime that member calls and that the
/// generated `save()`, `destroy()` and `restore()` consult.
library dartvel_core.model_observers;

import 'dart:async';

import '../../dartvel.dart';

/// A hook that runs before a write and may change what is written.
///
/// Return null to keep [model] as it is, or return a model (usually
/// `model.copyWith(...)`) to write that one instead. Throw
/// [DVModelVetoed] to refuse the write; nothing is written and the exception
/// reaches the caller.
typedef DVModelBeforeHook<T> = FutureOr<T?> Function(T model);

/// A hook that runs before a delete or restore. It cannot change the model;
/// it can only let the operation go ahead or throw [DVModelVetoed].
typedef DVModelGuardHook<T> = FutureOr<void> Function(T model);

/// A hook that runs after the write happened.
typedef DVModelAfterHook<T> = FutureOr<void> Function(T model);

/// Thrown by an observer to refuse a write, delete or restore.
///
/// A refusal like any other: a backend function that lets it escape answers
/// with [status] (422 by default) and `{"error": message}`.
class DVModelVetoed extends DVRefusal {
  /// Refuses with a reason written for the reader.
  const DVModelVetoed(super.message, {super.status});
}

/// A registered set of observers. Cancel it to remove them.
class DVModelObservation {
  DVModelObservation._(this._remove);

  final void Function() _remove;
  bool _active = true;

  /// False once [cancel] has been called.
  bool get isActive => _active;

  /// Removes these observers. Safe to call twice.
  void cancel() {
    if (!_active) return;
    _active = false;
    _remove();
  }
}

class _Observer<T> {
  _Observer({
    this.saving,
    this.creating,
    this.updating,
    this.deleting,
    this.restoring,
    this.saved,
    this.created,
    this.updated,
    this.deleted,
    this.restored,
    required this.afterCommit,
  });

  final DVModelBeforeHook<T>? saving;
  final DVModelBeforeHook<T>? creating;
  final DVModelBeforeHook<T>? updating;
  final DVModelGuardHook<T>? deleting;
  final DVModelGuardHook<T>? restoring;
  final DVModelAfterHook<T>? saved;
  final DVModelAfterHook<T>? created;
  final DVModelAfterHook<T>? updated;
  final DVModelAfterHook<T>? deleted;
  final DVModelAfterHook<T>? restored;
  final bool afterCommit;
}

/// What a generated model's `observe`, `save`, `destroy` and `restore` call.
///
/// Application code uses `Model.observe(...)`; this class is the machinery
/// behind it.
abstract final class DVModelObservers {
  static final Map<Type, List<Object>> _observers = <Type, List<Object>>{};

  /// Registers the hooks of one observer of [T]. Observers run in
  /// registration order. With [afterCommit], the `created`, `updated`,
  /// `saved`, `deleted` and `restored` hooks wait for the open
  /// `DV.transaction` to commit and are dropped if it rolls back; with no
  /// transaction open they run at once.
  static DVModelObservation add<T>({
    DVModelBeforeHook<T>? saving,
    DVModelBeforeHook<T>? creating,
    DVModelBeforeHook<T>? updating,
    DVModelGuardHook<T>? deleting,
    DVModelGuardHook<T>? restoring,
    DVModelAfterHook<T>? saved,
    DVModelAfterHook<T>? created,
    DVModelAfterHook<T>? updated,
    DVModelAfterHook<T>? deleted,
    DVModelAfterHook<T>? restored,
    bool afterCommit = false,
  }) {
    final _Observer<T> observer = _Observer<T>(
      saving: saving,
      creating: creating,
      updating: updating,
      deleting: deleting,
      restoring: restoring,
      saved: saved,
      created: created,
      updated: updated,
      deleted: deleted,
      restored: restored,
      afterCommit: afterCommit,
    );
    (_observers[T] ??= <Object>[]).add(observer);
    return DVModelObservation._(() => _observers[T]?.remove(observer));
  }

  /// Removes every observer, of every model. For tests.
  static void clear() => _observers.clear();

  static List<_Observer<T>> _of<T>() {
    final List<Object>? found = _observers[T];
    if (found == null || found.isEmpty) return const <Never>[];
    return List<_Observer<T>>.of(found.cast<_Observer<T>>());
  }

  /// Runs `saving`, then `creating` ([isNew]) or `updating`, and returns the
  /// model to write: the one given, or the last replacement an observer
  /// returned.
  static Future<T> beforeSave<T>(T model, {required bool isNew}) async {
    T current = model;
    for (final _Observer<T> o in _of<T>()) {
      current = await o.saving?.call(current) ?? current;
      current = await (isNew ? o.creating : o.updating)?.call(current) ?? current;
    }
    return current;
  }

  /// Runs `created` ([isNew]) or `updated`, then `saved`, on [model].
  static Future<void> afterSave<T>(T model, {required bool isNew}) =>
      _after<T>(model, (_Observer<T> o) => <DVModelAfterHook<T>?>[
            isNew ? o.created : o.updated,
            o.saved,
          ]);

  /// Runs `deleting` on [model].
  static Future<void> beforeDelete<T>(T model) async {
    for (final _Observer<T> o in _of<T>()) {
      await o.deleting?.call(model);
    }
  }

  /// Runs `deleted` on [model].
  static Future<void> afterDelete<T>(T model) => _after<T>(
      model, (_Observer<T> o) => <DVModelAfterHook<T>?>[o.deleted]);

  /// Runs `restoring` on [model].
  static Future<void> beforeRestore<T>(T model) async {
    for (final _Observer<T> o in _of<T>()) {
      await o.restoring?.call(model);
    }
  }

  /// Runs `restored` on [model].
  static Future<void> afterRestore<T>(T model) => _after<T>(
      model, (_Observer<T> o) => <DVModelAfterHook<T>?>[o.restored]);

  static Future<void> _after<T>(
    T model,
    List<DVModelAfterHook<T>?> Function(_Observer<T> observer) hooks,
  ) async {
    for (final _Observer<T> o in _of<T>()) {
      for (final DVModelAfterHook<T>? hook in hooks(o)) {
        if (hook == null) continue;
        final DVContext? open =
            o.afterCommit ? DVTransactionRunner.activeContext : null;
        if (open != null) {
          open.afterCommit(() => hook(model));
        } else {
          await hook(model);
        }
      }
    }
  }
}
