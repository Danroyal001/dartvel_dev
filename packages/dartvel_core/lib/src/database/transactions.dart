/// Real SQL transactions: BEGIN, COMMIT, ROLLBACK, savepoints, and a retry
/// when the database picks a deadlock victim.
///
/// The adapters in this package hold one connection each. A transaction is
/// therefore a stretch of that connection's time, and the one rule that
/// keeps it honest is that nothing else may use the connection meanwhile: a
/// statement from another request that slipped in between `BEGIN` and
/// `COMMIT` would be written, or rolled back, as part of this transaction.
/// [DVTransactionGate] enforces it. The body runs in a zone that marks it as
/// inside; a statement from anywhere else waits until the transaction is
/// over, and two transactions queue behind one another.
library dartvel_core.database.transactions;

import 'dart:async';

/// A database that can run work as one atomic unit.
///
/// `DV.transaction` uses it when the configured database offers it: the
/// writes of the body then commit together or not at all, beside the
/// compensation log that reverses what a database cannot (a file, a charge).
abstract interface class DVTransactional {
  /// Runs [body] between BEGIN and COMMIT; a throw rolls back every
  /// statement it ran and rethrows.
  ///
  /// Called inside a transaction, it is a savepoint instead: its failure
  /// undoes only its own statements, and the outer transaction decides
  /// whether to go on.
  ///
  /// [attempts] runs the body again, from a clean rollback, when it fails
  /// with an error [retryIf] accepts -- by default [isRetryable], the
  /// database's own "you were the deadlock victim, try again". A body that is
  /// run again must be safe to run again. Retrying applies to the outermost
  /// transaction; a savepoint is not retried on its own.
  Future<T> transaction<T>(
    Future<T> Function() body, {
    int attempts = 1,
    bool Function(Object error)? retryIf,
  });

  /// Whether [error] is the database asking for the transaction to be run
  /// again: a deadlock, a serialization failure, a lock wait that timed out.
  bool isRetryable(Object error);
}

class _Transaction {
  _Transaction();

  final Completer<void> done = Completer<void>();
  bool open = true;
  int savepoints = 0;
}

/// The lock and the zone that make one connection's transactions safe. One
/// per adapter.
class DVTransactionGate {
  /// A gate that sends transaction control through [raw] -- the adapter's own
  /// statement call, which does not wait on the gate -- and classifies errors
  /// with [retryable].
  DVTransactionGate({
    required this.raw,
    required this.retryable,
    this.begin = 'BEGIN',
  });

  final Future<void> Function(String sql) raw;
  final bool Function(Object error) retryable;

  /// The statement that opens a transaction.
  final String begin;

  final Object _zoneKey = Object();
  _Transaction? _active;

  bool get _inside {
    final Object? scope = Zone.current[_zoneKey];
    return scope is _Transaction && scope.open && identical(scope, _active);
  }

  /// Runs [action] now when no transaction is open or the caller is inside
  /// it, and otherwise after the open one ends. Every statement of the
  /// adapter goes through here.
  Future<R> guard<R>(Future<R> Function() action) async {
    while (true) {
      final _Transaction? active = _active;
      if (active == null || _inside) return action();
      await active.done.future;
    }
  }

  /// See [DVTransactional.transaction].
  Future<T> run<T>(
    Future<T> Function() body, {
    int attempts = 1,
    bool Function(Object error)? retryIf,
  }) async {
    if (attempts < 1) {
      throw ArgumentError.value(attempts, 'attempts', 'is below 1');
    }
    if (_inside) return _savepoint(Zone.current[_zoneKey]! as _Transaction, body);

    for (int attempt = 1; ; attempt++) {
      // One transaction at a time on the connection.
      while (_active != null) {
        await _active!.done.future;
      }
      final _Transaction tx = _active = _Transaction();
      Object? failure;
      StackTrace? trace;
      T? result;
      try {
        await raw(begin);
        result = await runZoned(body, zoneValues: <Object, Object>{_zoneKey: tx});
        tx.open = false;
        await raw('COMMIT');
      } catch (error, stack) {
        failure = error;
        trace = stack;
        tx.open = false;
        try {
          await raw('ROLLBACK');
        } on Object {
          // Nothing left to undo, or the connection is gone: the original
          // failure is the one worth reporting.
        }
      } finally {
        tx.open = false;
        _active = null;
        tx.done.complete();
      }
      if (failure == null) return result as T;
      final bool again =
          attempt < attempts && (retryIf?.call(failure) ?? retryable(failure));
      if (!again) Error.throwWithStackTrace(failure, trace!);
      // A short, growing pause so the transaction that won can finish.
      await Future<void>.delayed(Duration(milliseconds: 10 * attempt));
    }
  }

  Future<T> _savepoint<T>(_Transaction tx, Future<T> Function() body) async {
    final String name = 'dv_sp_${++tx.savepoints}';
    await raw('SAVEPOINT $name');
    try {
      final T result = await body();
      await raw('RELEASE SAVEPOINT $name');
      return result;
    } catch (_) {
      try {
        await raw('ROLLBACK TO SAVEPOINT $name');
        await raw('RELEASE SAVEPOINT $name');
      } on Object {
        // The enclosing transaction is aborted as well; it will roll back.
      }
      rethrow;
    }
  }
}
