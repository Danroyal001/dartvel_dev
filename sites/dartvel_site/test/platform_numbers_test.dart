// The Platform card says what each platform binds, and the number comes from
// counting the source.
//
// The card said "63 on Linux and 36 on Android" and "iOS, which has 7" while
// tool/binding_coverage.dart counted 69, 61 and 41: each figure was right on
// the day somebody counted it. The tool is the count, so the card and the
// Platform record in docs/spec-status.json are held to its output.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_site/pages/features.dart' show partial;
import 'package:flutter_test/flutter_test.dart';

Map<String, int> bound(String output) => <String, int>{
  for (final RegExpMatch m in RegExp(
    r'^(linux|android|web|windows|macos|ios)\s+(\d+) of (\d+)',
    multiLine: true,
  ).allMatches(output))
    m.group(1)!: int.parse(m.group(2)!),
  'declared': int.parse(
    RegExp(r'^(\d+) binding names declared', multiLine: true)
        .firstMatch(output)!
        .group(1)!,
  ),
};

void main() {
  final ProcessResult run = Process.runSync(
    'dart',
    <String>['tool/binding_coverage.dart'],
    workingDirectory: '../..',
  );
  final Map<String, int> counted = bound('${run.stdout}');

  test('the coverage tool ran and counted six platforms', () {
    expect(run.exitCode, 0, reason: '${run.stderr}');
    expect(counted.keys, containsAll(<String>[
      'linux', 'android', 'web', 'windows', 'macos', 'ios', 'declared',
    ]));
  });

  test('the Platform card quotes the counted numbers', () {
    final String card = partial
        .firstWhere(((String, String, String) c) => c.$1 == 'Platform')
        .$3;
    expect(card, contains('${counted['linux']} on Linux'));
    expect(card, contains('${counted['android']} on Android'));
    expect(card, contains('of ${counted['declared']} names'));
    expect(card, contains('${counted['ios']} iOS bindings'));
  });

  test('the Platform record in spec-status.json quotes them too', () {
    final String record = () {
      for (final Object? entry
          in (jsonDecode(File('../../docs/spec-status.json').readAsStringSync())
                  as Map<String, Object?>)['sections']!
              as List<Object?>) {
        if (entry is Map && entry['section'] == 'Platform') {
          return '${entry['absent']}';
        }
      }
      throw StateError('no Platform entry');
    }();
    expect(record, contains('declares ${counted['declared']} names'));
    for (final String platform in <String>[
      'Linux', 'Android', 'web', 'Windows', 'macOS', 'iOS',
    ]) {
      expect(
        record,
        contains('$platform ${counted[platform.toLowerCase()]}'),
        reason: platform,
      );
    }
  });
}
