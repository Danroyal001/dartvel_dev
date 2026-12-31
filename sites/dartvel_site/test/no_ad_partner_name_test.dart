// dartvel.dev never names an ad partner in public text.
//
// Owner, 30 Dec 2026: ads are multi-demand, and no partner is named on a
// public page. The SigmaDev SSP ads module keeps its id in code and in its
// own README; the site's pages, components and static files do not show it.
// Comments are not page text, so they are skipped.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no public page text names Adbirt', () {
    final RegExp partner = RegExp('adbirt', caseSensitive: false);
    final List<String> hits = <String>[];
    for (final String root in <String>['lib', 'web']) {
      final Directory directory = Directory(root);
      if (!directory.existsSync()) continue;
      for (final FileSystemEntity entity in directory.listSync(recursive: true)) {
        if (entity is! File) continue;
        // Text files only: icons and fonts carry no page text.
        if (!RegExp(r'\.(dart|html|txt|json|xml|js|css|md|webmanifest|yaml)$').hasMatch(entity.path)) continue;
        // Generated from the pages above; checking the sources covers it.
        if (entity.path.startsWith('lib/dartvel_client/')) continue;
        final List<String> lines = entity.readAsLinesSync();
        for (int index = 0; index < lines.length; index++) {
          final String line = lines[index];
          if (line.trimLeft().startsWith('//')) continue;
          if (partner.hasMatch(line)) hits.add('${entity.path}:${index + 1}: ${line.trim()}');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });
}
