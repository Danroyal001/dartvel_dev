// The server's DV: `DV.transaction` and the file calls of `DV.FileStorage`,
// which the specification's own example (a file put inside a transaction) needs
// on the side where transactions are used.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' hide DV;
import 'package:dartvel_core/dv.dart';
import 'package:dartvel_core/framework.dart' show DVCacheRuntime;
import 'package:test/test.dart';

void main() {
  late DVMemoryFileStorageAdapter files;

  setUp(() {
    files = DVMemoryFileStorageAdapter();
    DV.FileStorage.configure(files);
    DVCacheRuntime.configure(DVMemoryCacheAdapter());
  });

  test('DV.FileStorage reads and writes the store it is configured with', () async {
    await DV.FileStorage.put('a/b.txt', utf8.encode('hello'));
    expect(await files.exists('a/b.txt'), isTrue);
    expect(utf8.decode(await DV.FileStorage.get('a/b.txt')), 'hello');
    expect(await DV.FileStorage.exists('a/b.txt'), isTrue);
    expect(await DV.FileStorage.list(prefix: 'a/'), <String>['a/b.txt']);
    await DV.FileStorage.delete('a/b.txt');
    expect(await DV.FileStorage.exists('a/b.txt'), isFalse);
  });

  test('the spec example: a receipt put in DV.transaction is gone when it fails', () async {
    await expectLater(
      DV.transaction((DVContext context) async {
        await DV.FileStorage.put('orders/1/receipt.json', utf8.encode('{}'));
        await DV.Cache.set('orders:1', 'built', tags: <String>['orders']);
        throw StateError('charge failed');
      }),
      throwsStateError,
    );
    expect(await DV.FileStorage.exists('orders/1/receipt.json'), isFalse);
    expect(await DV.Cache.has('orders:1'), isFalse);
  });

  test('and kept when it commits, with afterCommit run after', () async {
    final List<String> order = <String>[];
    final String result = await DV.transaction((DVContext context) async {
      await DV.FileStorage.put('orders/2/receipt.json', utf8.encode('{}'));
      await DV.Cache.set('orders:2', 'built');
      context.afterCommit(() => order.add('after'));
      order.add('body');
      return 'done';
    });
    expect(result, 'done');
    expect(order, <String>['body', 'after']);
    expect(await DV.FileStorage.exists('orders/2/receipt.json'), isTrue);
    expect(await DV.Cache.has('orders:2'), isTrue);
  });
}
