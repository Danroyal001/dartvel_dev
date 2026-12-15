/// Every section of the specification, against the index that records it.
///
/// `docs/spec-status.json` is where this repository says how much of each
/// section is built, and `tool/spec_status_check.dart` holds an entry to the
/// evidence it cites. Neither asks the question one step earlier: whether
/// there is an entry at all.
///
/// A section added to the specification and not to the index is invisible to
/// every check downstream. It cannot be Partial or Shipped or anything else,
/// because nothing is tracking it -- and the way that reads, to somebody
/// looking at the index, is that the feature does not exist rather than that
/// nobody recorded it.
///
/// The other direction matters too. An entry whose heading has been renamed
/// or removed goes on reporting a status for a section that is not in the
/// specification any more.
library;

import 'dart:convert';

/// The top-level headings of [markdown], in order.
///
/// `#` only. This specification uses `##` for the subsections inside a
/// feature -- Policy, Sessions, Bindings, Security, Deliberately absent --
/// and those recur under many features, so counting them would compare two
/// different things.
///
/// Fenced code blocks are skipped. A YAML sample's `# comment` is not a
/// heading, and a check that thought it was would demand an index entry for
/// somebody's comment.
List<String> dvSpecHeadings(String markdown) {
  final List<String> headings = <String>[];
  bool fenced = false;

  for (final String line in const LineSplitter().convert(markdown)) {
    final String trimmed = line.trimLeft();
    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      fenced = !fenced;
      continue;
    }
    if (fenced) continue;

    final RegExpMatch? match = RegExp(r'^#\s+(.+?)\s*$').firstMatch(line);
    if (match != null) headings.add(match.group(1)!);
  }
  return headings;
}

/// A section name reduced to what two spellings of it have in common.
///
/// Case and punctuation only. Nothing more aggressive: dropping words would
/// let a heading match an entry about something else, which is worse than
/// asking somebody to keep two strings the same.
String dvNormaliseSection(String name) => name
    .toLowerCase()
    .replaceAll(RegExp('[^a-z0-9 ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Sections of the specification with no index entry, and entries with no
/// section.
({List<String> unlisted, List<String> unheaded}) dvSpecCoverage({
  required List<String> headings,
  required List<String> sections,
}) {
  final Set<String> listed = sections.map(dvNormaliseSection).toSet();
  final Set<String> written = headings.map(dvNormaliseSection).toSet();

  return (
    unlisted: headings
        .where((String h) => !listed.contains(dvNormaliseSection(h)))
        .toList(growable: false),
    unheaded: sections
        .where((String s) => !written.contains(dvNormaliseSection(s)))
        .toList(growable: false),
  );
}

/// A section's two labels, as the specification prints them.
typedef DVSpecLabel = ({String stability, String status});

/// The `Stability: X · Status: Y` line under each `#` heading of [markdown].
///
/// The specification prints the pair and `docs/spec-status.json` records it,
/// and two places holding one fact is where a fact goes stale. This is the
/// reading half of the comparison `tool/spec_status_check.dart` makes.
///
/// A label is attributed to the nearest preceding `#` heading, and only while
/// no `##` has intervened: a subsection may carry its own labels, and reading
/// one of those as its parent's would report a pair the section never claimed.
/// Fenced code blocks are skipped, for the same reason [dvSpecHeadings] skips
/// them — a sample that prints a status line is not a status.
Map<String, DVSpecLabel> dvSpecLabels(String markdown) {
  final Map<String, DVSpecLabel> labels = <String, DVSpecLabel>{};
  final RegExp label =
      RegExp(r'^Stability:\s*`(\w+)`\s*·\s*Status:\s*`(\w+)`\s*$');
  String? section;
  bool fenced = false;

  for (final String line in const LineSplitter().convert(markdown)) {
    final String trimmed = line.trimLeft();
    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      fenced = !fenced;
      continue;
    }
    if (fenced) continue;

    final RegExpMatch? heading = RegExp(r'^#\s+(.+?)\s*$').firstMatch(line);
    if (heading != null) {
      section = heading.group(1)!;
      continue;
    }
    // Any deeper heading ends the section's own preamble.
    if (line.startsWith('#')) {
      section = null;
      continue;
    }

    final RegExpMatch? match = label.firstMatch(line.trim());
    if (match == null || section == null) continue;
    labels.putIfAbsent(
      section,
      () => (stability: match.group(1)!, status: match.group(2)!),
    );
    section = null;
  }
  return labels;
}

/// A subsection's own label, with the h1 it sits under and where it is.
typedef DVSpecSubLabel = ({
  String section,
  String heading,
  String stability,
  String status,
  int line,
});

/// The labels printed directly under `##` and deeper headings.
///
/// A section the index calls Shipped can hold a subsection that prints
/// `Status: Designed` -- State did, with signals outside Flutter; Forms did,
/// with autosave -- and the h1 label said nothing about it. The label has to
/// be the first non-blank line after its heading, as the h1 label is. Fenced
/// samples are skipped.
List<DVSpecSubLabel> dvSpecSubsectionLabels(String markdown) {
  final List<DVSpecSubLabel> labels = <DVSpecSubLabel>[];
  final RegExp label =
      RegExp(r'^Stability:\s*`(\w+)`\s*·\s*Status:\s*`(\w+)`\s*$');
  String? section;
  String? heading;
  bool fenced = false;
  int number = 0;

  for (final String line in const LineSplitter().convert(markdown)) {
    number++;
    final String trimmed = line.trimLeft();
    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      fenced = !fenced;
      continue;
    }
    if (fenced) continue;

    final RegExpMatch? top = RegExp(r'^#\s+(.+?)\s*$').firstMatch(line);
    if (top != null) {
      section = top.group(1)!;
      heading = null;
      continue;
    }
    final RegExpMatch? deeper = RegExp(r'^#{2,}\s+(.+?)\s*$').firstMatch(line);
    if (deeper != null) {
      heading = deeper.group(1)!;
      continue;
    }
    if (line.trim().isEmpty || heading == null || section == null) continue;

    final RegExpMatch? match = label.firstMatch(line.trim());
    if (match != null) {
      labels.add((
        section: section,
        heading: heading,
        stability: match.group(1)!,
        status: match.group(2)!,
        line: number,
      ));
    }
    heading = null;
  }
  return labels;
}

/// The subsections that are less built than the section holding them.
///
/// Only a Shipped section can be contradicted: a Partial or Designed one
/// already says that some of it is missing.
List<String> dvSubsectionContradictions({
  required Map<String, String> statusBySection,
  required List<DVSpecSubLabel> subsections,
}) {
  final List<String> problems = <String>[];
  for (final DVSpecSubLabel sub in subsections) {
    if (statusBySection[sub.section] != 'Shipped') continue;
    if (sub.status == 'Shipped') continue;
    problems.add(
      '${sub.section}: labelled Shipped, but its subsection '
      '"${sub.heading}" (NEW_SPEC.md line ${sub.line}) prints '
      '${sub.status}. Mark the section Partial and name the subsection '
      'in its absent text.',
    );
  }
  return problems;
}

/// Whether an entry's `absent` text still admits something is missing.
///
/// A Shipped entry's text is a history of what was fixed, and it kept saying
/// "Absent:" and "Not built:" under a Shipped label -- Routing, Authorization,
/// Database, Admin and Deployment all did. The words are the cue; a sentence
/// that begins "Nothing ..." is exempt because "Nothing this section lists is
/// unbuilt" is the opposite claim in the same words.
bool dvAbsentContradictsShipped(String absent) {
  final String cleaned =
      absent.replaceAll(RegExp(r'Nothing[^.]*\.', caseSensitive: false), ' ');
  return RegExp(
    r'absent:|absent from|also absent|still absent|not built|not yet built|'
    r'still to build|\bunbuilt\b|designed and not built|designed, not built',
    caseSensitive: false,
  ).hasMatch(cleaned);
}

/// The API symbol an evidence entry names, or null for a path.
///
/// An entry that starts `symbol:` names a thing the section promises, for
/// example `symbol:DV.FileStorage.signedRoute`. A path proves a file exists,
/// which is how a Shipped section survived a promised member nobody wrote.
String? dvEvidenceSymbol(String evidence) =>
    evidence.startsWith('symbol:') ? evidence.substring(7).trim() : null;

/// Whether [symbol] is declared or used in one of [sources].
///
/// A lone name must be a whole word somewhere. `Owner.member` needs `member`
/// as a whole word in a source that also has the owner: the owner as a word,
/// or, for a `DV.Namespace` getter, any word starting `DVNamespace` (the
/// class behind `DV.Auth` is `DVAuth`). A member that exists only in an
/// unrelated source is not the promise.
bool dvSymbolExists(String symbol, Iterable<String> sources) {
  final List<String> parts = symbol.split('.').where((String p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return false;
  final RegExp word = RegExp(r'[A-Za-z_][A-Za-z0-9_]*');
  final String last = parts.last;
  final String? owner = parts.length >= 2 ? parts[parts.length - 2] : null;
  final bool ownerIsNamespace = parts.length >= 2 && parts.first == 'DV' && parts.length == 3;

  for (final String source in sources) {
    final Set<String> words = word.allMatches(source).map((RegExpMatch m) => m.group(0)!).toSet();
    if (!words.contains(last)) continue;
    if (owner == null || owner == 'DV') return true;
    if (words.contains(owner)) return true;
    if (ownerIsNamespace && words.any((String w) => w.startsWith('DV$owner'))) {
      return true;
    }
  }
  return false;
}
