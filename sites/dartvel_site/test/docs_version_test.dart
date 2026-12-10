// A docs page that names the current release names the release that is
// current.
//
// The docs said "Dartvel 0.11.5 ships 24 spec sections", "(v0.11.5)" and
// "Maturity: v0.11.5" through two releases, because each was a number typed
// into a sentence. The current version is one constant, moved by
// tool/bump_version.dart with every other version, and a page that states it
// uses the constant. A version in history ("Since 0.11.5", "0.11.5 and
// earlier") is a fact about the past and stays written out.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_site/components/site.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('kDartvelVersion is the version dartvel_dev publishes', () {
    final RegExpMatch? declared = RegExp(r'^version:\s*(\S+)', multiLine: true)
        .firstMatch(File('../../packages/dartvel_dev/pubspec.yaml')
            .readAsStringSync());
    expect(kDartvelVersion, declared!.group(1));
  });

  test('the spec counts the docs state are the recorded ones', () {
    final Map<String, int> counted = <String, int>{};
    for (final Object? entry in (jsonDecode(
            File('../../docs/spec-status.json').readAsStringSync())
        as Map<String, Object?>)['sections']! as List<Object?>) {
      final Object? status = entry is Map ? entry['status'] : null;
      if (status is String) counted[status] = (counted[status] ?? 0) + 1;
    }
    expect(<int>[kSpecShipped, kSpecPartial, kSpecDesigned], <int>[
      counted['Shipped'] ?? 0,
      counted['Partial'] ?? 0,
      counted['Designed'] ?? 0,
    ]);
  });

  test('kPubPackages is the number of packages Dartvel publishes', () {
    // Every pubspec under packages/ and modules/ that is not `publish_to:
    // none`. The home page said six while pub.dev served ten.
    int published = 0;
    for (final String dir in <String>['../../packages', '../../modules']) {
      for (final FileSystemEntity entity in Directory(dir).listSync()) {
        final File pubspec = File('${entity.path}/pubspec.yaml');
        if (entity is! Directory || !pubspec.existsSync()) continue;
        if (!RegExp(r'^publish_to:\s*none', multiLine: true)
            .hasMatch(pubspec.readAsStringSync())) {
          published++;
        }
      }
    }
    expect(kPubPackages, published);
  });

  test('the Dart and Flutter floors are the ones the packages declare', () {
    final String core =
        File('../../packages/dartvel_core/pubspec.yaml').readAsStringSync();
    expect(RegExp(r'sdk:\s*">=([\d.]+)\.0 <').firstMatch(core)!.group(1),
        kDartFloor);
    // Dartvel's major.minor is Flutter's, so the release names its floor.
    expect(kDartvelVersion, startsWith('$kFlutterFloor.'));
  });

  test('no page types a count in words that a constant holds', () {
    // "Twenty-four shipped sections" was right on the day it was typed, and a
    // digit check cannot see it drift.
    final RegExp wordCount = RegExp(
        r"\b(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|"
        r"twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)"
        r"(?:[- ](?:one|two|three|four|five|six|seven|eight|nine))?"
        r" (?:more )?(?:are )?(?:shipped|partial|designed)\b",
        caseSensitive: false);
    final List<String> typed = <String>[
      for (final String page in <String>['index', 'features'])
        for (final (int, String) line in File('lib/pages/$page.dart')
            .readAsLinesSync()
            .indexed)
          if (!line.$2.trimLeft().startsWith('//') &&
              wordCount.hasMatch(line.$2))
            'lib/pages/$page.dart:${line.$1 + 1}: ${line.$2.trim()}',
    ];
    expect(typed, isEmpty, reason: typed.join('\n'));
  });

  test('no page or component types a Dartvel version as current', () {
    // The home page said "dartvel_dev 0.11.5 is on pub.dev" and showed 0.11.5
    // as the current version at 0.13.27, because this check only read docs/
    // and vs/. It reads every page and component now; comments are history.
    // A Dartvel-shaped version, not an address (10.0.0.0/8, 0.0.0.0) or
    // another package's constraint (^0.19.7).
    final RegExp version =
        RegExp(r'(?<![\w.:^/])v?0\.\d{1,2}\.\d{1,2}(?!\d|\.\d|/)');
    final RegExp history = RegExp(
        r'(Since|since|before|Before|until|Until) v?0\.\d+\.\d+|0\.\d+\.\d+ and earlier');
    final List<String> typed = <String>[
      for (final String dir in <String>['lib/pages', 'lib/components'])
        for (final FileSystemEntity e in Directory(dir).listSync(recursive: true))
          // The changelog is history by definition: it quotes CHANGELOG.md, which
          // names 0.13.x releases in the entry that moved to Flutter's numbers.
          if (e is File &&
              e.path.endsWith('.dart') &&
              !e.path.endsWith('components/docs_changelog.dart'))
            for (final (int, String) line in e
                .readAsLinesSync()
                .indexed
                .where(((int, String) l) =>
                    !l.$2.trimLeft().startsWith('//') &&
                    !l.$2.contains('const String kDartvelVersion') &&
                    version.hasMatch(l.$2.replaceAll(history, ''))))
              '${e.path}:${line.$1 + 1}: ${line.$2.trim()}',
    ];
    expect(typed, isEmpty, reason: typed.join('\n'));
  });

  test('no page types a spec count the constants already hold', () {
    // The home page showed 79 sections partial while the record said 80.
    final RegExp typedCount = RegExp(
        r"'\d+ spec sections|Stat\('\d+', 'sections (shipped|partial|designed)");
    final List<String> typed = <String>[
      for (final FileSystemEntity e in Directory('lib/pages').listSync(recursive: true))
        if (e is File && e.path.endsWith('.dart'))
          for (final (int, String) line in e.readAsLinesSync().indexed)
            if (typedCount.hasMatch(line.$2))
              '${e.path}:${line.$1 + 1}: ${line.$2.trim()}',
    ];
    expect(typed, isEmpty, reason: typed.join('\n'));
  });
}
