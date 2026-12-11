// DV.FileStorage inside DV.transaction: the specification's own example puts
// `DV.FileStorage.put` in a transaction, and a failure has to take the file
// back with the rest.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => DV.FileStorage.configure(DVMemoryFileStorageAdapter()));

  Future<String?> read(String key) async =>
      await DV.FileStorage.exists(key) ? utf8.decode(await DV.FileStorage.get(key)) : null;

  test('a receipt written before the transaction fails is not left in the bucket', () async {
    await expectLater(
      DV.transaction((DVContext context) async {
        await DV.FileStorage.put('orders/1/receipt.json', utf8.encode('{}'));
        throw StateError('the inventory ran out');
      }),
      throwsStateError,
    );
    expect(await DV.FileStorage.exists('orders/1/receipt.json'), isFalse);
  });

  test('a replaced file comes back and a deleted one is restored', () async {
    await DV.FileStorage.put('logo.png', utf8.encode('old'));
    await DV.FileStorage.put('draft.txt', utf8.encode('keep'));
    await expectLater(
      DV.transaction((DVContext context) async {
        await DV.FileStorage.put('logo.png', utf8.encode('new'));
        await DV.FileStorage.delete('draft.txt');
        throw StateError('no');
      }),
      throwsStateError,
    );
    expect(await read('logo.png'), 'old');
    expect(await read('draft.txt'), 'keep');
  });

  test('a transaction that commits keeps its files, and storage outside one is unchanged', () async {
    await DV.transaction((DVContext context) async {
      await DV.FileStorage.put('a.txt', utf8.encode('a'));
    });
    await DV.FileStorage.put('b.txt', utf8.encode('b'));
    await DV.FileStorage.delete('b.txt');
    expect(await read('a.txt'), 'a');
    expect(await read('b.txt'), isNull);
  });
}
