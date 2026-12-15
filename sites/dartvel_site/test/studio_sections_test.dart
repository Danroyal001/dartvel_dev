// What the Studio page counts is what Studio and its parity file say.
//
// The page said "All ten sections" while Studio served fifteen screens, and
// "a job takes them again whenever Studio changes" while the job could not
// run. Three numbers can drift the same way, so each is held to its source:
// the screen count to the list the server serves, the pictures to the files,
// and the parity tally to the tables in docs/studio/PARITY.md.
import 'dart:io';

import 'package:dartvel_site/components/studio_sections.dart';
import 'package:flutter_test/flutter_test.dart';

/// The labels of `dvStudioScreens`, the screens Studio's server serves.
List<String> studioScreenLabels() {
  final String source = File(
    '../../packages/dartvel_core/lib/src/admin/studio_document.dart',
  ).readAsStringSync();
  // Only dvStudioScreens: the sign-in and setup pages declared after it are
  // the exceptions to the rail, not screens on it.
  final int start = source.indexOf(
    'const List<DVStudioScreenSpec> dvStudioScreens',
  );
  final String list = source.substring(start, source.indexOf('];', start));
  return <String>[
    for (final Match m in RegExp(
      r"DVStudioScreenSpec\(\s*id: '[^']+',\s*label: '([^']+)'",
    ).allMatches(list))
      m[1]!,
  ];
}

/// How many verdict cells of each kind the four "Against ..." tables hold.
Map<String, int> parityVerdicts() {
  final Map<String, int> counts = <String, int>{
    'Done': 0,
    'Partial': 0,
    'Missing': 0,
  };
  bool inComparison = false;
  for (final String line in File(
    '../../docs/studio/PARITY.md',
  ).readAsLinesSync()) {
    if (line.startsWith('## ')) inComparison = line.startsWith('## Against ');
    if (!inComparison || !line.startsWith('|')) continue;
    final List<String> cells = line.split('|');
    if (cells.length < 4) continue;
    final Match? verdict = RegExp(r'^\s*\*\*(Done|Partial|Missing)')
        .firstMatch(cells[2]);
    if (verdict != null) counts[verdict[1]!] = counts[verdict[1]!]! + 1;
  }
  return counts;
}

void main() {
  test('the page counts the screens Studio serves', () {
    expect(kStudioScreenCount, studioScreenLabels().length);
  });

  test('every picture is of a screen Studio serves, and the file exists', () {
    final List<String> labels = studioScreenLabels();
    for (final StudioSection section in kStudioSections) {
      expect(labels, contains(section.label), reason: section.label);
      expect(File(section.asset).existsSync(), isTrue, reason: section.asset);
    }
  });

  test('the page names every screen that has no picture, and only those', () {
    final Set<String> pictured = <String>{
      for (final StudioSection section in kStudioSections) section.label,
    };
    final List<String> without = <String>[
      for (final String label in studioScreenLabels())
        if (!pictured.contains(label)) label,
    ]..sort();
    expect(without, isNotEmpty, reason: 'then the page can drop the sentence');
    final String source = File('lib/pages/studio.dart').readAsStringSync();
    final String flat = source
        .replaceAll(RegExp(r"'\s*\n\s*'"), '')
        .replaceAll(RegExp(r'\s+'), ' ');
    final RegExpMatch sentence = RegExp(r"'([A-Z][^']* have no picture yet\.)")
        .firstMatch(flat)!;
    // "Analytics, Components, GitHub, Platforms and Shortcuts have no picture yet."
    final List<String> named =
        sentence[1]!
            .replaceAll(' have no picture yet.', '')
            .split(RegExp(r', | and '))
          ..sort();
    expect(named, without);
    expect(source, isNot(contains('All ten sections')));
    expect(source, isNot(contains('takes them again whenever Studio changes')));
  });

  test('the parity tally is the one in PARITY.md', () {
    final Map<String, int> counts = parityVerdicts();
    expect(
      counts.values.reduce((int a, int b) => a + b),
      greaterThan(50),
      reason: 'the tables were not read',
    );
    expect(kStudioParityDone, counts['Done']);
    expect(kStudioParityPartial, counts['Partial']);
    expect(kStudioParityMissing, counts['Missing']);
  });

  test('the page links the parity file and the Studio guide', () {
    expect(kStudioParityUrl, endsWith('/docs/studio/PARITY.md'));
    final String source = File('lib/pages/studio.dart').readAsStringSync();
    expect(source, contains('kStudioParityUrl'));
    expect(source, contains("'/docs/studio'"));
    expect(source, contains('It is not yet a '));
    expect(source, isNot(contains('Planned: that document')));
  });
}
