// dvLoadDeferredPages: what test/flutter_test_config.dart calls before each
// test file, so a widget test can show any generated page on Flutter 3.50.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('runs every loader, in order, then drops the cached page futures', () async {
    final List<String> ran = <String>[];
    int resets = 0;
    final void Function() unregister = dvRegisterDeferredPageReset(() => resets++);
    addTearDown(unregister);
    await dvLoadDeferredPages(<Future<void> Function()>[
      () async => ran.add('cart'),
      () async => ran.add('checkout'),
    ]);
    expect(ran, <String>['cart', 'checkout']);
    expect(resets, 1);
  });
}
