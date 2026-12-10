// The changelog page is CHANGELOG.md.
//
// lib/components/docs_changelog.dart is generated from the repository's
// CHANGELOG.md. When a release is written there, or an entry changes, this
// fails and names the script that rewrites the page's data.
import 'dart:io';

import 'package:dartvel_site/components/docs_changelog.dart';
import 'package:dartvel_site/components/site.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/changelog_reference.dart';

void main() {
  test('the generated changelog matches CHANGELOG.md', () {
    expect(
      File(kChangelogOutput).readAsStringSync(),
      changelogSource(File(kChangelogSource).readAsStringSync()),
      reason: 'Run: dart run tool/changelog_reference.dart',
    );
  });

  test('the newest release is the one this site says is current', () {
    expect(
      kChangelog.first.version,
      kDartvelVersion,
      reason:
          'CHANGELOG.md has no entry for the current release, or the '
          'generated file is stale.',
    );
  });

  test('the list runs from the current release down to 3.47.0, newest first', () {
    expect(kChangelog.last.version, '3.47.0');
    final List<List<int>> numbers = <List<int>>[
      for (final DocsChangelogRelease release in kChangelog)
        <int>[
          for (final String part in release.version.split('.')) int.parse(part),
        ],
    ];
    for (int i = 1; i < numbers.length; i++) {
      final List<int> newer = numbers[i - 1];
      final List<int> older = numbers[i];
      final int order = newer[0] != older[0]
          ? newer[0].compareTo(older[0])
          : newer[1] != older[1]
          ? newer[1].compareTo(older[1])
          : newer[2].compareTo(older[2]);
      expect(
        order,
        greaterThan(0),
        reason:
            '${kChangelog[i - 1].version} must come after ${kChangelog[i].version}',
      );
    }
  });

  test('every release has a date and at least one entry', () {
    for (final DocsChangelogRelease release in kChangelog) {
      expect(
        release.date,
        matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')),
        reason: release.version,
      );
      expect(release.items, isNotEmpty, reason: release.version);
      for (final DocsChangelogItem item in release.items) {
        expect(item.summary.trim(), isNotEmpty, reason: release.version);
        expect(
          item.summary,
          isNot(contains('**')),
          reason:
              '${release.version}: Markdown emphasis must not reach the page',
        );
      }
    }
  });

  test('the material_ui move is marked as a breaking change', () {
    final DocsChangelogRelease release = kChangelog.firstWhere(
      (DocsChangelogRelease r) => r.version == '3.50.0',
    );
    expect(
      release.items
          .where((DocsChangelogItem item) => item.breaking)
          .map((i) => i.summary),
      contains(contains('material_ui')),
    );
  });

  test(
    'the parser takes a bold lead-in, a first sentence and a breaking mark',
    () {
      final List<ChangelogRelease> releases = parseChangelog('''
## Unreleased

## 3.9.1 — 2030-01-02

- **Faster builds.** The build cache is shared. It lives in one folder.
- A plain entry with no bold. Its second sentence stays out.
- **Breaking:** A flag changed its name. Use the new one.
- **Cost:** about two seconds. More text.

## 3.9.0 — 2030-01-01

- Something else.

## 0.13.1 — 2020-01-01

- Never shown.
''');
      expect(releases.map((ChangelogRelease r) => r.version), <String>[
        '3.9.1',
        '3.9.0',
      ]);
      expect(releases.first.items.map((ChangelogItem i) => i.summary), <String>[
        'Faster builds.',
        'A plain entry with no bold.',
        'A flag changed its name.',
        'Cost: about two seconds.',
      ]);
      expect(releases.first.items.map((ChangelogItem i) => i.breaking), <bool>[
        false,
        false,
        true,
        false,
      ]);
    },
  );
}
