// The Studio guide states facts that drift: which screens Studio has, and how
// many rows of docs/studio/PARITY.md are Done, Partial and Missing. Both are
// read from the repository here, so a screen added to Studio, or a verdict
// changed in PARITY.md, fails this test until the page says it too.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final String page = File('lib/pages/docs/studio.dart').readAsStringSync();

/// The id and label of every screen Studio's server documents, in rail order,
/// and the readable aliases that open them.
({List<(String, String)> screens, Map<String, String> aliases})
studioScreens() {
  final String source = File(
    '../../packages/dartvel_core/lib/src/admin/studio_document.dart',
  ).readAsStringSync();
  final int start = source.indexOf(
    'const List<DVStudioScreenSpec> dvStudioScreens',
  );
  final String list = source.substring(start, source.indexOf('];', start));
  final String aliasSource = source.substring(
    source.indexOf('const Map<String, String> dvStudioScreenAliases'),
    source.indexOf('};', source.indexOf('dvStudioScreenAliases')),
  );
  return (
    screens: <(String, String)>[
      for (final RegExpMatch m in RegExp(
        r"id: '([\w-]+)',\s*label: '([^']+)'",
      ).allMatches(list))
        (m[1]!, m[2]!),
    ],
    aliases: <String, String>{
      for (final RegExpMatch m in RegExp(
        r"'(\w+)': '(\w+)'",
      ).allMatches(aliasSource))
        m[2]!: m[1]!,
    },
  );
}

/// Done, Partial and Missing rows per tool in PARITY.md.
Map<String, List<int>> parityCounts() {
  final Map<String, List<int>> counts = <String, List<int>>{};
  String? tool;
  for (final String line in File(
    '../../docs/studio/PARITY.md',
  ).readAsLinesSync()) {
    if (line.startsWith('## Against ')) {
      tool = line.substring('## Against '.length).trim();
      counts[tool] = <int>[0, 0, 0];
    } else if (line.startsWith('## ')) {
      tool = null;
    }
    if (tool == null || !line.startsWith('| ')) continue;
    final List<String> cells = line.split('|');
    final String verdict = cells[2].trim();
    if (verdict.startsWith('**Done')) counts[tool]![0]++;
    if (verdict.startsWith('**Partial')) counts[tool]![1]++;
    if (verdict.startsWith('**Missing')) counts[tool]![2]++;
  }
  return counts;
}

void main() {
  test(
    'the screen table lists every Studio screen, by its rail name and address',
    () {
      final screens = studioScreens();
      expect(screens.screens, hasLength(25));
      final List<(String, String)> rows = <(String, String)>[
        for (final RegExpMatch m in RegExp(
          r"<String>\[\s*'([^']+)',\s*'(/__studio[^']*)',",
        ).allMatches(page))
          // A part of one screen with a row of its own, such as App icon at
          // /__studio/platforms/icon, is not another screen.
          if (screens.screens.any(((String, String) s) => s.$2 == m[1]) ||
              !RegExp(r'^/__studio/\w+/').hasMatch(m[2]!))
            (m[1]!, m[2]!),
      ];
      expect(
        rows.map(((String, String) r) => r.$1).toList(),
        screens.screens.map(((String, String) s) => s.$2).toList(),
      );
      for (int i = 0; i < rows.length; i++) {
        final String id = screens.screens[i].$1;
        final String address = rows[i].$2;
        final String? alias = screens.aliases[id];
        expect(
          id == 'pages'
              ? address == '/__studio'
              : address == '/__studio/$id' ||
                    address == '/__studio/$alias' ||
                    address.startsWith('/__studio/$id/'),
          isTrue,
          reason:
              '${rows[i].$1} is at $address, Studio serves it at /__studio/$id',
        );
      }
    },
  );

  test('the heading states the number of screens', () {
    expect(
      page,
      contains(
        "title: 'The ${studioScreens().screens.length} screens on the rail'",
      ),
    );
  });

  test('the parity counts are the rows of PARITY.md', () {
    final Map<String, List<int>> counts = parityCounts();
    expect(counts.keys, <String>['Figma', 'Webflow', 'Bubble', 'Power Apps']);
    for (final MapEntry<String, List<int>> tool in counts.entries) {
      final Match? row = RegExp(
        "<String>\\['${tool.key}', '(\\d+)', '(\\d+)', '(\\d+)'\\]",
      ).firstMatch(page);
      expect(row, isNotNull, reason: '${tool.key} has no row on the page');
      expect(
        <int>[for (int i = 1; i <= 3; i++) int.parse(row![i]!)],
        tool.value,
        reason: tool.key,
      );
    }
    final List<int> total = <int>[
      for (int i = 0; i < 3; i++)
        counts.values.fold(0, (int sum, List<int> c) => sum + c[i]),
    ];
    final int rows = total.reduce((int a, int b) => a + b);
    // Adjacent string literals are one sentence: join the source's line breaks.
    final String flat = page.replaceAll(RegExp(r"'\s*\n\s*'"), '');
    expect(flat, contains('PARITY.md lists $rows features'));
    expect(
      flat,
      contains(
        'where ${total[1]} rows of $rows are Partial and '
        '${total[2]} are Missing',
      ),
    );
  });
}
