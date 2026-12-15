// The site does not read as a phone framework.
//
// The owner, on the Cloud page: "dartvel is beyond iphone and android, stop
// making it look like those are the only platforms we support". And on the
// home page, which listed twelve targets while docs/build-targets.md records
// fifteen that build: the list is checked against that file, so the next
// target that builds cannot be left off it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The targets docs/build-targets.md's main table marks as building, each
/// once. A target verified on several hosts has a row per host -- web-server
/// has six -- and is still one target.
List<String> buildingTargets() {
  final List<String> lines = File('../../docs/build-targets.md').readAsLinesSync();
  final int header = lines.indexWhere((String l) => l.startsWith('| Target | Status | Evidence |'));
  final List<String> targets = <String>[];
  for (final String line in lines.skip(header + 2)) {
    if (!line.startsWith('|')) break;
    final List<String> cells = line.split('|');
    if (!cells[2].contains('✅')) continue;
    final String target = RegExp('`([^`]+)`').firstMatch(cells[1])!.group(1)!;
    if (!targets.contains(target)) targets.add(target);
  }
  return targets;
}

/// The paid targets `dartvel build` names, from dvPaidTargets, without the
/// `-tui` spellings that are another name for a `-cli` target.
List<String> paidTargets() {
  final String source = File(
    '../../packages/dartvel_cli/lib/src/build/build_target.dart',
  ).readAsStringSync();
  List<String> keysOf(String declaration) {
    final int start = source.indexOf(declaration);
    final int end = source.indexOf('};', start);
    return <String>[
      for (final RegExpMatch m in RegExp(
        r"^  '([a-z-]+)':",
        multiLine: true,
      ).allMatches(source.substring(start, end)))
        m.group(1)!,
    ];
  }

  final List<String> aliases = keysOf(
    'const Map<String, String> dvPaidTargetAliases',
  );
  return <String>[
    for (final String target in keysOf(
      'const Map<String, String> dvPaidTargets',
    ))
      if (!aliases.contains(target)) target,
  ];
}

const List<String> numbers = <String>[
  'Zero', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight',
  'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen',
  'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen', 'Twenty',
];

void main() {
  test('the home page names every target that builds, and counts them', () {
    final List<String> targets = buildingTargets();
    expect(targets, contains('web-server'));
    final String home = File('lib/pages/index.dart').readAsStringSync();
    for (final String target in targets) {
      expect(home, contains("'$target',"), reason: '$target builds and is not listed');
    }
    expect(home, contains("Heading('${numbers[targets.length]} targets build today.'"));
    expect(home, contains("Figure('${targets.length}', 'targets that build')"));
  });

  test('the home page lists every paid target', () {
    final List<String> targets = paidTargets();
    expect(targets, containsAll(<String>['visionos', 'mcu', 'linux-cli']));
    final String home = File('lib/pages/index.dart').readAsStringSync();
    for (final String target in targets) {
      expect(home, contains("'$target',"), reason: '$target is paid and not listed');
    }
  });

  test('the Cloud page leads with more than phones, and says cloud builds once', () {
    final String cloud = File('lib/pages/cloud.dart').readAsStringSync();
    expect(cloud, isNot(contains('iPhone and Android')));
    expect(cloud, isNot(contains("Eyebrow('CLOUD BUILDS')")));
    final RegExpMatch hero = RegExp(r"Heading\(\s*'([^']+)',\s*level: 1").firstMatch(cloud)!;
    final String heading = hero.group(1)!;
    // Named from what Cloud has built end to end as well as the desktops,
    // since the heading claims only targets CI has built there.
    final int named = <String>[
      'Android', 'iOS', 'Apple TV', 'Samsung', 'Linux', 'extensions',
      'macOS', 'Windows', 'web',
    ].where(heading.contains).length;
    expect(named, greaterThanOrEqualTo(4), reason: heading);
  });
}
