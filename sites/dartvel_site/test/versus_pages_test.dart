// The comparison pages stay in step with each other, with the Cloud page and
// with the calendar.
//
// A comparison goes stale in two ways. The other project moves (Expo renamed
// its services, Bubble's native apps left beta, Vapor stopped taking new
// customers) and so does Dartvel (the pages said Dartvel Cloud was not open
// for months after it was). These checks catch the part a machine can: a page
// that is not in the list, a list that names a page that is gone, a price
// typed in two places that has since changed in one, a "checked on" date that
// is old, and a sentence that was corrected once and crept back in.
import 'dart:io';

import 'package:dartvel_site/components/versus.dart';
import 'package:flutter_test/flutter_test.dart';

/// The comparison pages' own files, without the index.
List<File> versusFiles() => <File>[
  for (final FileSystemEntity entity in Directory('lib/pages/vs').listSync())
    if (entity is File &&
        entity.path.endsWith('.dart') &&
        !entity.path.endsWith('/index.dart'))
      entity,
]..sort((File a, File b) => a.path.compareTo(b.path));

String slugOf(File file) => file.path.split('/').last.replaceAll('.dart', '');

void main() {
  test('every comparison page is in kVersusPages, and the list names no page '
      'that is missing', () {
    final Set<String> onDisk = <String>{
      for (final File file in versusFiles()) '/vs/${slugOf(file)}',
    };
    final Set<String> listed = <String>{
      for (final VersusPage page in kVersusPages) page.path,
    };
    expect(listed, onDisk);
    expect(
      kVersusPages.length,
      listed.length,
      reason: 'a path is listed twice',
    );
  });

  test('the index names every page in its title or description', () {
    final String index = File('lib/pages/vs/index.dart').readAsStringSync();
    final String metadata = index.substring(0, index.indexOf('showAppBar'));
    final String flat = metadata.replaceAll(RegExp(r"'\s*\n\s*'"), '');
    for (final VersusPage page in kVersusPages) {
      expect(
        flat,
        contains(page.name),
        reason: '${page.path} is not named in the index title or description',
      );
    }
  });

  test('the index counts its pages from the list, not from a typed word', () {
    final String index = File('lib/pages/vs/index.dart').readAsStringSync();
    expect(index, contains(r'${kVersusPages.length} comparisons'));
    expect(index, isNot(contains('Eight comparisons')));
  });

  test('the Cloud hosting price the pages state is the one the Cloud page '
      'states', () {
    final String cloud = File('lib/pages/cloud.dart')
        .readAsStringSync()
        .replaceAll(r'\$', r'$');
    expect(
      cloud,
      contains(kCloudHostingFrom),
      reason:
          'cloud.dart no longer says "$kCloudHostingFrom"; update '
          'kCloudHostingFrom in lib/components/versus.dart and check every '
          'comparison page that uses it',
    );
  });

  test('every page ends with its own cross-links, says whether the comparison '
      'is fair, and has at least one checked date', () {
    for (final File file in versusFiles()) {
      final String source = file.readAsStringSync();
      final String slug = slugOf(file);
      expect(
        source,
        contains("VersusMore(current: '/vs/$slug')"),
        reason: '${file.path} links the wrong page or none at the foot',
      );
      expect(
        source,
        contains('VersusChecked('),
        reason: '${file.path} has no checked date',
      );
      expect(
        source,
        anyOf(contains('VersusFair('), contains('Objection(')),
        reason: '${file.path} never says whether the comparison is fair',
      );
    }
  });

  test('every checked date is a real date and none is older than 150 days', () {
    final RegExp checked = RegExp(
      r"VersusChecked\(\s*'[^']*',\s*'[^']*',\s*'(\d{4}-\d{2}-\d{2})'",
    );
    final DateTime today = DateTime.now();
    final List<String> stale = <String>[];
    int seen = 0;
    for (final File file in versusFiles()) {
      for (final Match match in checked.allMatches(file.readAsStringSync())) {
        seen++;
        final DateTime on = DateTime.parse(match.group(1)!);
        if (today.difference(on).inDays > 150) {
          stale.add('${file.path}: ${match.group(1)}');
        }
      }
    }
    expect(
      seen,
      greaterThan(kVersusPages.length),
      reason: 'the date pattern found too few VersusChecked lines',
    );
    expect(
      stale,
      isEmpty,
      reason:
          'These claims were last read against the other project more '
          'than 150 days ago. Re-read them, correct the page, then move '
          'the date.\n${stale.join('\n')}',
    );
  });

  test('sentences that were corrected do not come back', () {
    // Each of these was wrong or out of date on 10 December 2026.
    const Map<String, String> gone = <String, String>{
      'not open yet': 'Dartvel Cloud hosting is open; say what builds cover',
      'until Cloud opens': 'Dartvel Cloud hosting is open',
      'until Dartvel Cloud opens': 'Dartvel Cloud hosting is open',
      'EAS Build': 'Expo renamed its services in November 2026',
      'EAS Update': 'Expo renamed its services in November 2026',
      'EAS Submit': 'Expo renamed its services in November 2026',
      'EAS Hosting': 'Expo renamed its services in November 2026',
      'Vapor': 'Laravel Vapor no longer takes new signups',
      'whose editor is in':
          'Bubble native mobile left beta on 12 November 2026',
      'served immediately': 'the repo records conflict on this',
      'GraphQL subscriptions over SSE': 'model GraphQL fields are client-only',
      'Android TV, Apple TV': 'there is no Android TV build row',
      'v0.40': 'PocketBase is v0.43',
      'hiring pool': 'no source',
      'every host on earth': 'no source',
      'Mature, native look': 'no source',
      'Its strongest ground': 'no source',
      'An exported app imports only': 'no source',
    };
    final List<String> found = <String>[];
    for (final File file in versusFiles()) {
      final String source = file.readAsStringSync();
      for (final MapEntry<String, String> entry in gone.entries) {
        if (source.contains(entry.key)) {
          found.add('${file.path}: "${entry.key}" (${entry.value})');
        }
      }
    }
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
