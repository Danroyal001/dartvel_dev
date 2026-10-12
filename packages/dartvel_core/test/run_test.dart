library dartvel_core.run_test;

import 'package:test/test.dart';
import 'package:dartvel_core/dartvel_core.dart';

void main() {
  group('DV.run', () {
    test('DVEntry.app exists', () {
      expect(const DVAppEntry(), isA<DVEntry>());
    });

    test('DV.run returns a future', () {
      expect(DV.run([]), completes);
    });
  });
}
