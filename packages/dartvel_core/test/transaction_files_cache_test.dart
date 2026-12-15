// What a failed DV.transaction does about the files and cache entries it wrote.
//
// The specification puts `DV.FileStorage.put` inside a transaction and says it
// is reversed with the rest. Until now only record history reversed anything:
// a receipt written before the failure stayed in the bucket, and a cache entry
// built from rows the rollback removed went on being served.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart' show DVCacheRuntime;
import 'package:test/test.dart';

List<int> bytes(String text) => utf8.encode(text);

Future<String?> text(DVFileStorageAdapter files, String key) async =>
    await files.exists(key) ? utf8.decode(await files.get(key)) : null;

void main() {
  late DVTransactionRunner transaction;
  late DVMemoryFileStorageAdapter files;

  setUp(() {
    transaction = DVTransactionRunner();
    files = DVMemoryFileStorageAdapter();
    DVCacheRuntime.configure(DVMemoryCacheAdapter());
  });

  group('files', () {
    test('a file created in a transaction that fails is gone', () async {
      await expectLater(
        transaction<void>((DVContext context) async {
          await dvTransactionalPut(files, 'orders/1/receipt.json', bytes('{}'));
          expect(await files.exists('orders/1/receipt.json'), isTrue, reason: 'it is there while the work goes on');
          throw StateError('the charge failed');
        }),
        throwsStateError,
      );
      expect(await files.exists('orders/1/receipt.json'), isFalse);
    });

    test('a file that is replaced comes back as it was', () async {
      await files.put('logo.png', bytes('old'));
      await expectLater(
        transaction<void>((DVContext context) async {
          await dvTransactionalPut(files, 'logo.png', bytes('new'));
          expect(await text(files, 'logo.png'), 'new');
          throw StateError('no');
        }),
        throwsStateError,
      );
      expect(await text(files, 'logo.png'), 'old');
    });

    test('a file that is deleted comes back', () async {
      await files.put('draft.txt', bytes('keep me'));
      await expectLater(
        transaction<void>((DVContext context) async {
          await dvTransactionalDelete(files, 'draft.txt');
          expect(await files.exists('draft.txt'), isFalse);
          throw StateError('no');
        }),
        throwsStateError,
      );
      expect(await text(files, 'draft.txt'), 'keep me');
    });

    test('deleting a file that was never there is not an error, and leaves nothing behind on rollback', () async {
      await expectLater(
        transaction<void>((DVContext context) async {
          await dvTransactionalDelete(files, 'ghost.txt');
          throw StateError('no');
        }),
        throwsStateError,
      );
      expect(await files.exists('ghost.txt'), isFalse);
    });

    test('a committed transaction keeps every change', () async {
      await files.put('a.txt', bytes('old'));
      await files.put('b.txt', bytes('gone soon'));
      await transaction<void>((DVContext context) async {
        await dvTransactionalPut(files, 'a.txt', bytes('new'));
        await dvTransactionalPut(files, 'c.txt', bytes('created'));
        await dvTransactionalDelete(files, 'b.txt');
      });
      expect(await text(files, 'a.txt'), 'new');
      expect(await text(files, 'c.txt'), 'created');
      expect(await files.exists('b.txt'), isFalse);
    });

    test('several writes to one key unwind in reverse, to the original', () async {
      await files.put('k', bytes('v0'));
      await expectLater(
        transaction<void>((DVContext context) async {
          await dvTransactionalPut(files, 'k', bytes('v1'));
          await dvTransactionalPut(files, 'k', bytes('v2'));
          await dvTransactionalDelete(files, 'k');
          await dvTransactionalPut(files, 'k', bytes('v3'));
          throw StateError('no');
        }),
        throwsStateError,
      );
      expect(await text(files, 'k'), 'v0');
    });

    test('a nested transaction joins, so the outer failure reverses its files too', () async {
      await expectLater(
        transaction<void>((DVContext outer) async {
          await transaction<void>((DVContext inner) async {
            await dvTransactionalPut(files, 'inner.txt', bytes('x'));
          });
          expect(await files.exists('inner.txt'), isTrue);
          throw StateError('outer fails');
        }),
        throwsStateError,
      );
      expect(await files.exists('inner.txt'), isFalse);
    });

    test('outside a transaction a write is just a write', () async {
      await dvTransactionalPut(files, 'plain.txt', bytes('x'));
      await dvTransactionalDelete(files, 'plain.txt');
      expect(await files.exists('plain.txt'), isFalse);
    });

    test('a failed write inside a transaction leaves what the transaction found', () async {
      await files.put('victim.txt', bytes('original'));
      final _Failing failing = _Failing(files);
      await expectLater(
        transaction<void>((DVContext context) async {
          await dvTransactionalPut(failing, 'victim.txt', bytes('new'));
        }),
        throwsA(isA<DVFileStorageException>()),
      );
      expect(await text(files, 'victim.txt'), 'original');
    });
  });

  group('cache', () {
    test('an entry set in a transaction that fails is dropped, not served', () async {
      await expectLater(
        transaction<void>((DVContext context) async {
          await DV_cache.set('totals', 99, tags: <String>['orders']);
          expect(await DV_cache.get<int>('totals'), 99, reason: 'the transaction sees its own write');
          throw StateError('no');
        }),
        throwsStateError,
      );
      expect(await DV_cache.has('totals'), isFalse);
    });

    test('an entry that was overwritten is dropped too, so the next read recomputes it', () async {
      await DV_cache.set('totals', 1);
      await expectLater(
        transaction<void>((DVContext context) async {
          await DV_cache.set('totals', 2);
          throw StateError('no');
        }),
        throwsStateError,
      );
      expect(await DV_cache.has('totals'), isFalse, reason: 'a cache entry cannot be restored with its remaining ttl, so it is dropped');
    });

    test('a committed transaction keeps its entries', () async {
      await transaction<void>((DVContext context) async {
        await DV_cache.set('totals', 7);
      });
      expect(await DV_cache.get<int>('totals'), 7);
    });

    test('outside a transaction set is just set', () async {
      await DV_cache.set('k', 'v');
      expect(await DV_cache.get<String>('k'), 'v');
    });

    test('a view on another store is reversed on that store', () async {
      final DVMemoryCacheAdapter other = DVMemoryCacheAdapter();
      final DVCacheView sessions = DV_cache.withAdapter(other);
      await expectLater(
        transaction<void>((DVContext context) async {
          await sessions.set('s', 'x');
          throw StateError('no');
        }),
        throwsStateError,
      );
      expect(await sessions.has('s'), isFalse);
    });
  });
}

const DVCache DV_cache = DVCache();

/// An adapter whose first write fails, as a bucket having a bad moment does;
/// the rollback's own write goes through.
class _Failing implements DVFileStorageAdapter {
  _Failing(this._inner);

  final DVFileStorageAdapter _inner;
  bool _failed = false;

  @override
  Future<void> put(String key, List<int> bytes, {String? contentType}) async {
    if (_failed) return _inner.put(key, bytes, contentType: contentType);
    _failed = true;
    throw const DVFileStorageException('test', 'put', 'victim.txt');
  }

  @override
  Future<List<int>> get(String key) => _inner.get(key);

  @override
  Future<void> delete(String key) => _inner.delete(key);

  @override
  Future<bool> exists(String key) => _inner.exists(key);

  @override
  Future<List<String>> list({String prefix = ''}) => _inner.list(prefix: prefix);
}
