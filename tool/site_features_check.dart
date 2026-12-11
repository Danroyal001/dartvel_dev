// The site's feature list must match what the repository says is Shipped.
//
//   dart run tool/site_features_check.dart
//
// sites/dartvel_site/lib/pages/features.dart is a hand-written list. It says
// of itself that it is "every section the repository records as Shipped, and
// nothing else", and when this check was written it listed 29 sections
// against 40 in docs/spec-status.json, under a heading that said thirty-three.
// Nothing compared them, so the page that promises not to get ahead of the
// code had instead fallen behind it, which is the same kind of untruth.
//
// Every entry names its spec section in the first tuple element, exactly as
// the section is titled in the index. Missing and extra are both failures:
// missing is a shipped feature the site does not mention, extra is the site
// claiming something the index does not.
//
// Exits non-zero and prints every problem rather than the first.
import 'dart:convert';
import 'dart:io';

// exitCode, not main's return value. The VM ignores what main returns, so
// this check printed its problems and exited 0 for as long as it had an int
// main: the site listed sections under the wrong status and CI stayed green.
void main(List<String> arguments) {
  exitCode = _check();
}

/// A section title as the site may print it. The site copy carries no em
/// dashes, so "XR — Spatial Presentation" is written with a colon there.
String _siteName(String section) => section.replaceAll(' — ', ': ');

int _check() {
  final Directory root = _repoRoot();
  final File index = File('${root.path}/docs/spec-status.json');
  final File page =
      File('${root.path}/sites/dartvel_site/lib/pages/features.dart');
  if (!index.existsSync()) return _fail(<String>['docs/spec-status.json not found']);
  if (!page.existsSync()) return _fail(<String>['features.dart not found']);

  final Map<String, Object?> decoded =
      jsonDecode(index.readAsStringSync()) as Map<String, Object?>;
  final Set<String> shipped = <String>{
    for (final Object? entry in decoded['sections']! as List)
      if (entry is Map && entry['status'] == 'Shipped')
        _siteName(entry['section']! as String),
  };

  // The first string of each `(area, surface, body)` tuple in the list.
  final RegExp tuple = RegExp(r"^  \(\n    '((?:[^'\\]|\\.)+)',", multiLine: true);
  final String source = page.readAsStringSync();
  // Two lists, one per status. The page is what is built and what is half
  // built, and a name in the wrong list is the lie this tool exists to catch.
  final List<String> listed = _tuplesIn(_listSource(source, 'shipped'), tuple);
  final List<String> listedPartial =
      _tuplesIn(_listSource(source, 'partial'), tuple);
  if (listed.isEmpty) {
    return _fail(<String>['found no feature tuples in features.dart; the '
        'scan no longer matches the file']);
  }
  final List<String> problems = <String>[];
  final Set<String> partialSections = <String>{
    for (final Object? entry in decoded['sections']! as List)
      if (entry is Map && entry['status'] == 'Partial')
        _siteName(entry['section']! as String),
  };
  if (listedPartial.isEmpty && partialSections.isNotEmpty) {
    problems.add('the page says partial sections are listed, and lists none');
  }
  for (final String section in partialSections) {
    if (!listedPartial.contains(section)) {
      problems.add('partial but not on the site: $section');
    }
  }
  for (final String area in listedPartial) {
    if (!partialSections.contains(area)) {
      problems.add('listed as partial on the site but not partial: $area');
    }
  }
  for (final String section in shipped) {
    if (!listed.contains(section)) {
      problems.add('shipped but not on the site: $section');
    }
  }
  for (final String area in listed) {
    if (!shipped.contains(area)) {
      problems.add('on the site but not shipped: $area');
    }
  }
  final Set<String> seen = <String>{};
  for (final String area in listed) {
    if (!seen.add(area)) problems.add('listed twice: $area');
  }

  // The heading states a number; it has to be the number.
  //
  // The number is written as a word, or interpolates one of the counts
  // declared in components/site.dart (kSpecShipped), and then that count is
  // held to the index.
  final RegExp heading = RegExp(
    r"Heading\('(?:([A-Za-z-]+)|\$(k\w+)) shipped sections?\.'",
  );
  final RegExpMatch? h = heading.firstMatch(source);
  if (h == null) {
    problems.add('the page heading no longer states the shipped count');
  } else if (h.group(2) != null) {
    final int? declared = _siteCount(root, h.group(2)!);
    if (declared != shipped.length) {
      problems.add('the heading says ${h.group(2)} = $declared shipped '
          'sections; the index has ${shipped.length}');
    }
  } else if (_word(shipped.length) != h.group(1)!.toLowerCase()) {
    problems.add('the heading says "${h.group(1)}" shipped sections; the '
        'index has ${shipped.length} (${_word(shipped.length)})');
  }

  // The sentence about partial sections states a number too.
  //
  // The count, not the sentence it sits in. This matched
  // "N more sections are partial" exactly, so rewriting that line to
  // "Twenty-one more are half done" failed the check while the page still
  // said the true number -- the check was pinning prose, and what it is for
  // is the number on the page agreeing with the index. Whoever rewrites the
  // copy next should not have to come here.
  final int partial = (decoded['sections']! as List)
      .where((Object? e) => e is Map && e['status'] == 'Partial')
      .length;
  final RegExpMatch? p =
      RegExp(r"'(?:([A-Za-z-]+)|\$(k\w+)) more\b").firstMatch(source);
  if (p == null) {
    problems.add('the page no longer states the partial count');
  } else if (p.group(2) != null) {
    final int? declared = _siteCount(root, p.group(2)!);
    if (declared != partial) {
      problems.add('the page says ${p.group(2)} = $declared partial '
          'sections; the index has $partial');
    }
  } else if (_word(partial) != p.group(1)!.toLowerCase()) {
    problems.add('the page says "${p.group(1)}" partial sections; the index '
        'has $partial (${_word(partial)})');
  }

  // And the docs page's count of frozen contracts with unfinished
  // implementations behind them. It said fourteen against eight, which is
  // the same untruth this check exists for: a number on the page that is not
  // the number.
  final File docs =
      File('${root.path}/sites/dartvel_site/lib/pages/docs/index.dart');
  final int frozen = (decoded['sections']! as List)
      .where((Object? e) =>
          e is Map && e['stability'] == 'Contract' && e['status'] != 'Shipped')
      .length;
  if (!docs.existsSync()) {
    problems.add('docs/index.dart not found');
  } else {
    final RegExpMatch? f =
        RegExp(r"'([A-Za-z-]+) sections are a frozen public contract")
            .firstMatch(docs.readAsStringSync());
    if (f == null) {
      problems.add('the docs page no longer states the frozen-contract count');
    } else if (_word(frozen) != f.group(1)!.toLowerCase()) {
      problems.add('the docs page says "${f.group(1)}" frozen contracts with '
          'an unfinished implementation; the index has $frozen '
          '(${_word(frozen)})');
    }
  }

  // The home page states both counts as figures. They are the first numbers a
  // visitor reads, so they are held to the index like the ones above.
  final File home =
      File('${root.path}/sites/dartvel_site/lib/pages/index.dart');
  if (!home.existsSync()) {
    problems.add('index.dart not found');
  } else {
    final String source = home.readAsStringSync();
    for (final (String label, int count) figure in <(String, int)>[
      ('sections shipped', shipped.length),
      ('sections partial', partial),
    ]) {
      // The figure is typed as a number, or interpolates one of the counts
      // declared in components/site.dart, and then that count is held.
      RegExpMatch? m =
          RegExp("Stat\\('(\\d+)', '${figure.$1}'\\)").firstMatch(source);
      final RegExpMatch? named =
          RegExp("Stat\\('\\\$(k\\w+)', '${figure.$1}'\\)").firstMatch(source);
      if (m == null && named != null) {
        m = RegExp('const int ${named.group(1)} = (\\d+);').firstMatch(
            File('${root.path}/sites/dartvel_site/lib/components/site.dart')
                .readAsStringSync());
      }
      if (m == null) {
        problems.add('the home page no longer states "${figure.$1}"');
      } else if (int.parse(m.group(1)!) != figure.$2) {
        problems.add('the home page says ${m.group(1)} ${figure.$1}; the '
            'index has ${figure.$2}');
      }
    }
    final RegExpMatch? h =
        RegExp(r"Heading\('(\d+) spec sections ship today\.'\)")
            .firstMatch(source);
    if (h != null && int.parse(h.group(1)!) != shipped.length) {
      problems.add('the home page heading says ${h.group(1)} sections ship; '
          'the index has ${shipped.length}');
    }
  }

  if (problems.isNotEmpty) return _fail(problems);
  stdout.writeln('site features: ${listed.length} listed, '
      '${shipped.length} shipped, in agreement.');
  return 0;
}

/// The value of `const int [name] = N;` in components/site.dart, or null.
int? _siteCount(Directory root, String name) {
  final RegExpMatch? m = RegExp('const int $name = (\\d+);').firstMatch(
    File('${root.path}/sites/dartvel_site/lib/components/site.dart')
        .readAsStringSync(),
  );
  return m == null ? null : int.parse(m.group(1)!);
}

/// The source of the `const List<...> [name] = <...>[ ... ];` literal.
String _listSource(String source, String name) {
  final int start = source.indexOf(RegExp('> $name = <[^\\n]*\\[\\n'));
  if (start < 0) return '';
  final int end = source.indexOf('\n];', start);
  return end < 0 ? '' : source.substring(start, end);
}

List<String> _tuplesIn(String source, RegExp tuple) => <String>[
      for (final RegExpMatch m in tuple.allMatches(source))
        m.group(1)!.replaceAll(r"\'", "'"),
    ];

int _fail(List<String> problems) {
  stderr.writeln('site features: ${problems.length} problem(s)');
  for (final String p in problems) {
    stderr.writeln('  $p');
  }
  return 1;
}

/// 40 as "forty", for the heading.
String _word(int n) {
  const List<String> ones = <String>['zero', 'one', 'two', 'three', 'four',
    'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve',
    'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen',
    'nineteen'];
  const List<String> tens = <String>['', '', 'twenty', 'thirty', 'forty',
    'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];
  if (n < 20) return ones[n];
  if (n < 100) {
    return n % 10 == 0 ? tens[n ~/ 10] : '${tens[n ~/ 10]}-${ones[n % 10]}';
  }
  return '$n';
}

Directory _repoRoot() {
  Directory dir = Directory.current;
  while (true) {
    if (File('${dir.path}/NEW_SPEC.md').existsSync()) return dir;
    final Directory parent = dir.parent;
    if (parent.path == dir.path) return Directory.current;
    dir = parent;
  }
}
