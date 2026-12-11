// The identity flags the native access page lists are the ones DV.Platform has.
//
// The page said six of them for a long time while the class grew to more than
// twenty, so the page about TV and headset targets hid the flags that detect
// them. A flag added to DVPlatform without a row on the page fails here, and
// so does a flag the page lists that no longer exists.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every `bool get isX` member of DVPlatform, from its source.
Set<String> platformFlags() {
  final String source =
      File('../../packages/dartvel_flutter/lib/dartvel_flutter.dart')
          .readAsStringSync();
  final int start = source.indexOf('\nclass DVPlatform {');
  expect(start, isNonNegative, reason: 'DVPlatform moved');
  final int end = source.indexOf('\n}\n', start);
  return <String>{
    for (final Match flag in RegExp(r'bool get (is[A-Z]\w*)')
        .allMatches(source.substring(start, end)))
      flag.group(1)!,
  };
}

void main() {
  final String page =
      File('lib/pages/docs/native-access.dart').readAsStringSync();

  test('the identity table names every flag DV.Platform has', () {
    final Set<String> flags = platformFlags();
    expect(flags, containsAll(<String>['isAndroid', 'isTizen', 'isHeadset']));
    final List<String> missing = <String>[
      for (final String flag in flags)
        if (!RegExp('\\b$flag\\b').hasMatch(page)) flag,
    ];
    expect(missing, isEmpty, reason: 'not on native-access.dart: $missing');
  });

  test('the identity table names no flag DV.Platform lacks', () {
    final Set<String> flags = platformFlags();
    final Set<String> listed = <String>{
      for (final Match flag in RegExp(r"<String>\['((?:is[A-Z]\w*(?:, )?)+)'")
          .allMatches(page))
        ...flag.group(1)!.split(', '),
    };
    expect(listed, isNotEmpty);
    expect(listed.difference(flags), isEmpty);
  });

  test('desktop namespaces are written in lowerCamel', () {
    expect(page, isNot(contains('DV.Platform.tray, Menus')));
    expect(page, isNot(contains("<String>['Window'")));
    expect(page, isNot(contains("<String>['Dialogs'")));
    expect(page, isNot(contains("<String>['DragDrop'")));
  });
}
