// Writes the changelog page's data from the repository's CHANGELOG.md.
//
//   dart run tool/changelog_reference.dart
//
// CHANGELOG.md is the one place a release is written down. This keeps each
// release from 3.47.0 on (the first release on Flutter's version numbers),
// newest first, and from each top-level entry its bold lead-in, or its first
// sentence when it has none. The result lands in
// lib/components/docs_changelog.dart, and test/docs_changelog_test.dart fails
// when that file is stale: write a release into CHANGELOG.md and the test
// names this script.
import 'dart:io';

/// The changelog, relative to the site.
const String kChangelogSource = '../../CHANGELOG.md';

/// The generated file, relative to the site.
const String kChangelogOutput = 'lib/components/docs_changelog.dart';

/// A lead-in longer than this is cut at a word, so one entry cannot fill the page.
const int kLeadLimit = 220;

final RegExp _header = RegExp(
  r'^## (\d+)\.(\d+)\.(\d+) — (\d{4}-\d{2}-\d{2})$',
);

/// One entry of a release, as the page shows it.
class ChangelogItem {
  const ChangelogItem(this.summary, {required this.breaking});

  final String summary;
  final bool breaking;
}

/// One released version and what it changed.
class ChangelogRelease {
  ChangelogRelease(this.version, this.date);

  final String version;
  final String date;
  final List<ChangelogItem> items = <ChangelogItem>[];
}

/// The releases in [changelog], newest first, from the first one numbered 3.x
/// down to 3.47.0. An "Unreleased" heading above them is not a release, and
/// the heading below 3.47.0 ends the list: older entries are 0.x history.
List<ChangelogRelease> parseChangelog(String changelog) {
  final List<ChangelogRelease> releases = <ChangelogRelease>[];
  ChangelogRelease? current;
  final List<String> entry = <String>[];

  void closeEntry() {
    final ChangelogRelease? release = current;
    if (release != null && entry.isNotEmpty) {
      release.items.add(_item(entry.join(' ')));
    }
    entry.clear();
  }

  for (final String line in changelog.split('\n')) {
    if (line.startsWith('## ')) {
      closeEntry();
      final RegExpMatch? match = _header.firstMatch(line);
      if (match == null) {
        // "Unreleased" above the first release is skipped; below, it ends the list.
        if (releases.isNotEmpty) break;
        current = null;
        continue;
      }
      final int major = int.parse(match.group(1)!);
      if (major < 3) {
        if (releases.isNotEmpty) break;
        current = null;
        continue;
      }
      current = ChangelogRelease(
        '${match.group(1)}.${match.group(2)}.${match.group(3)}',
        match.group(4)!,
      );
      releases.add(current);
      continue;
    }
    if (current == null) continue;
    if (line.startsWith('- ')) {
      closeEntry();
      entry.add(line.substring(2).trim());
    } else if (entry.isNotEmpty &&
        line.startsWith('  ') &&
        line.trim().isNotEmpty) {
      // A wrapped line, or a sub-entry: both belong to the entry above.
      entry.add(line.trim());
    } else if (line.trim().isEmpty) {
      closeEntry();
    }
  }
  closeEntry();
  return <ChangelogRelease>[
    for (final ChangelogRelease release in releases)
      if (release.items.isNotEmpty) release,
  ];
}

/// The summary of one entry, and whether it is a breaking change.
ChangelogItem _item(String entry) {
  String text = entry;
  bool breaking = false;
  String lead = '';
  if (text.startsWith('**')) {
    final int close = text.indexOf('**', 2);
    if (close > 0) {
      lead = text.substring(2, close).trim();
      text = text.substring(close + 2).trim();
    }
  }
  if (lead.toLowerCase().startsWith('breaking')) {
    breaking = true;
    // "Breaking:" says what kind of entry this is; the sentence after it is
    // what changed.
    lead = _firstSentence(text);
  } else if (lead.endsWith(':') && lead.length <= 20 && text.isNotEmpty) {
    // A label such as "Cost:" or "Security:" says nothing alone; the sentence
    // after it is the entry.
    lead = '$lead ${_firstSentence(text)}';
  } else if (lead.isEmpty) {
    lead = _firstSentence(text);
    breaking = RegExp(r'\bBreaking\b').hasMatch(lead);
  }
  return ChangelogItem(_tidy(lead), breaking: breaking);
}

/// Up to the first full stop that ends a sentence: one followed by a space and
/// a capital letter or a backtick, or by the end of the text. A stop inside a
/// file name or an identifier is not one.
String _firstSentence(String text) {
  bool inCode = false;
  for (int i = 0; i < text.length; i++) {
    final String c = text[i];
    if (c == '`') inCode = !inCode;
    if (inCode) continue;
    if ((c == '.' || c == ':') &&
        (i + 1 == text.length || text[i + 1] == ' ')) {
      if (c == ':') continue;
      final String rest = i + 2 < text.length ? text[i + 2] : '';
      if (i + 1 == text.length ||
          rest == rest.toUpperCase() && rest != rest.toLowerCase() ||
          rest == '`') {
        return text.substring(0, i + 1);
      }
    }
  }
  return text;
}

/// [text] without Markdown emphasis or links, ending in a full stop, cut at a
/// word when it runs past [kLeadLimit].
String _tidy(String text) {
  String out = text
      .replaceAll('**', '')
      .replaceAllMapped(
        RegExp(r'\[([^\]]+)\]\([^)]*\)'),
        (Match m) => m.group(1)!,
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (out.length > kLeadLimit) {
    int cut = out.lastIndexOf(' ', kLeadLimit);
    if (cut < 0) cut = kLeadLimit;
    // Never end inside an inline code span.
    final String head = out.substring(0, cut);
    if ('`'.allMatches(head).length.isOdd) {
      cut = head.lastIndexOf('`');
    }
    out = '${out.substring(0, cut).trimRight()}...';
  } else if (!out.endsWith('.') && !out.endsWith('?') && !out.endsWith('!')) {
    out = out.endsWith(':') ? '${out.substring(0, out.length - 1)}.' : '$out.';
  }
  return out;
}

/// The Dart source of the generated file, from [changelog].
String changelogSource(String changelog) {
  final StringBuffer out = StringBuffer()
    ..writeln(
      '// GENERATED by tool/changelog_reference.dart from CHANGELOG.md.',
    )
    ..writeln('// Run: dart run tool/changelog_reference.dart')
    ..writeln()
    ..writeln('/// One entry of a release: what changed, in a sentence.')
    ..writeln('class const DocsChangelogItem(')
    ..writeln('  final String summary, {')
    ..writeln('  final bool breaking = false,')
    ..writeln('});')
    ..writeln()
    ..writeln('/// One release and its entries.')
    ..writeln('class const DocsChangelogRelease(')
    ..writeln('  final String version,')
    ..writeln('  final String date,')
    ..writeln('  final List<DocsChangelogItem> items,')
    ..writeln(');')
    ..writeln()
    ..writeln('/// Every release from 3.47.0 on, newest first.')
    ..writeln(
      'const List<DocsChangelogRelease> kChangelog = <DocsChangelogRelease>[',
    );
  for (final ChangelogRelease release in parseChangelog(changelog)) {
    out
      ..writeln('  DocsChangelogRelease(')
      ..writeln("    ${_literal(release.version)},")
      ..writeln("    ${_literal(release.date)},")
      ..writeln('    <DocsChangelogItem>[');
    for (final ChangelogItem item in release.items) {
      out.writeln(
        '      DocsChangelogItem(${_literal(item.summary)}${item.breaking ? ', breaking: true' : ''}),',
      );
    }
    out
      ..writeln('    ],')
      ..writeln('  ),');
  }
  out.writeln('];');
  return out.toString();
}

String _literal(String text) {
  final String escaped = text
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$')
      .replaceAll('\n', r'\n');
  return "'$escaped'";
}

void main() {
  final String source = File(kChangelogSource).readAsStringSync();
  File(kChangelogOutput).writeAsStringSync(changelogSource(source));
  stdout.writeln('wrote $kChangelogOutput');
}
