// Every paid build target the CLI knows is named on the build targets page.
//
// The page described microcontrollers in a paragraph and left them out of the
// table for months, and gave the terminal targets without their -tui names.
// The list is read from the CLI's own table, so a target added there and not
// documented fails here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The names in `dvPaidTargets`, from the CLI's source.
List<String> paidTargets() {
  final String source = File(
    '../../packages/dartvel_cli/lib/src/build/build_target.dart',
  ).readAsStringSync();
  final int start = source.indexOf('const Map<String, String> dvPaidTargets');
  expect(start, isNonNegative, reason: 'dvPaidTargets moved');
  final int end = source.indexOf('};', start);
  return <String>[
    for (final Match name in RegExp(
      r"^\s+'([a-z][a-z-]*)':",
      multiLine: true,
    ).allMatches(source.substring(start, end)))
      name.group(1)!,
  ];
}

void main() {
  test('the build page names every paid target', () {
    final String page = File('lib/pages/docs/building.dart').readAsStringSync();
    final List<String> targets = paidTargets();
    expect(targets, containsAll(<String>['visionos', 'telegram', 'mcu']));
    final List<String> missing = <String>[
      for (final String target in targets)
        if (!RegExp('(?<![a-z-])$target(?![a-z-])').hasMatch(page)) target,
    ];
    expect(missing, isEmpty, reason: 'not on building.dart: $missing');
  });
}
