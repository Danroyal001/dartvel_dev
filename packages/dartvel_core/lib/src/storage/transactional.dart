/// File writes that a failed `DV.transaction` takes back.
///
/// `DV.FileStorage.put` and `delete` call these, so a file written before a
/// transaction fails is gone again, one it replaced is back, and one it deleted
/// is restored. A write made outside a transaction is only a write.
library dartvel_core.storage.transactional;

import '../transaction/transaction.dart';
import 'adapters.dart';

/// Writes [bytes] to [key] on [adapter]; inside a `DV.transaction`, also
/// registers what undoes it.
///
/// What the key held before is read first -- only inside a transaction, so a
/// plain write costs what it always did -- and a rollback puts it back, or
/// deletes the key when there was nothing. The content type the object had is
/// not kept: an adapter does not report it. Nested transactions join, so the
/// outermost one decides.
Future<void> dvTransactionalPut(
  DVFileStorageAdapter adapter,
  String key,
  List<int> bytes, {
  String? contentType,
}) async {
  final DVContext? transaction = DVTransactionRunner.activeContext;
  if (transaction == null) {
    await adapter.put(key, bytes, contentType: contentType);
    return;
  }
  final List<int>? before = await adapter.exists(key) ? await adapter.get(key) : null;
  // Registered before the write, not after: a store that wrote and then failed
  // to answer leaves the object behind, and the inverse of "put" is safe to run
  // whether or not the put took.
  transaction.compensate(() => _restore(adapter, key, before));
  await adapter.put(key, bytes, contentType: contentType);
}

/// Deletes [key] from [adapter]; inside a `DV.transaction`, also registers its
/// restoration, so a rollback brings the file back.
Future<void> dvTransactionalDelete(DVFileStorageAdapter adapter, String key) async {
  final DVContext? transaction = DVTransactionRunner.activeContext;
  if (transaction == null) {
    await adapter.delete(key);
    return;
  }
  final List<int>? before = await adapter.exists(key) ? await adapter.get(key) : null;
  if (before == null) return;
  transaction.compensate(() => _restore(adapter, key, before));
  await adapter.delete(key);
}

Future<void> _restore(DVFileStorageAdapter adapter, String key, List<int>? before) async {
  if (before == null) {
    if (await adapter.exists(key)) await adapter.delete(key);
  } else {
    await adapter.put(key, before);
  }
}
