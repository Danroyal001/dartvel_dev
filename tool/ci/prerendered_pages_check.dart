/// Checks the pages a server rendered for a crawler.
///
///     dart tool/ci/prerendered_pages_check.dart /tmp/diag 4
///
/// Three things, and each of them has been wrong at some point. There have to
/// be as many pages as routes asked for; no two of them may share a title,
/// because that is what a server rendering one page for every route looks
/// like; and each has to carry the page's own text, because a page that
/// renders only under JavaScript is a page a crawler sees empty.
///
/// The text is in `<div class="dv-fallback">`. It used to be inside the
/// page's `<noscript>`, and measuring that element would now pass on every
/// page whatever it says: what is left in there is one style rule, which is
/// not nothing and is not the page either.
library;

import 'dart:io';

void main(List<String> arguments) {
  exitCode = _run(arguments);
}

int _run(List<String> arguments) {
  final String directory = arguments.isEmpty ? '/tmp/diag' : arguments.first;
  final int expected =
      arguments.length > 1 ? int.tryParse(arguments[1]) ?? 4 : 4;

  final List<File> files = Directory(directory)
      .listSync()
      .whereType<File>()
      .where((File f) {
        final String name = f.uri.pathSegments.last;
        return name.startsWith('page') && name.endsWith('.html');
      })
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  final List<String?> titles = <String?>[];
  int failures = 0;
  for (final File file in files) {
    final String html = file.readAsStringSync();
    final String? title = RegExp(r'<title>(.*?)</title>', dotAll: true)
        .firstMatch(html)
        ?.group(1)
        ?.trim();
    final int text = dvPageTextLength(html);
    titles.add(title);
    stdout.writeln('${file.path.padRight(34)} '
        '${(title ?? 'null').padRight(34)} text:$text');
    if (text == 0) {
      stdout.writeln('::error::a route came back with no crawler-visible text');
      failures++;
    }
  }

  if (files.length != expected) {
    stdout.writeln('::error::expected $expected pages, got ${files.length}');
    failures++;
  }
  if (titles.toSet().length != titles.length) {
    stdout.writeln('::error::two routes share a title, so they are not being '
        'rendered per route: $titles');
    failures++;
  }
  return failures == 0 ? 0 : 1;
}

/// How much of [html] a crawler can read without running anything.
///
/// The block the build writes, which is `<div class="dv-fallback">` — with
/// the path stamped on it when the build knew one, so the tag is matched
/// with its attributes rather than exactly. Matching it exactly is how this
/// started reading zero on every page the moment the stamp was added.
///
/// The `<noscript>` beside it is deliberately not counted: what is left in
/// there is one style rule that turns the block back on for a reader with no
/// scripting, and counting it would pass every page in a build that had
/// stopped writing text at all.
///
/// Read to the block's own end -- the layout divs inside it and the handover
/// script after it are not where it stops -- and without its stylesheet,
/// which is not text anybody reads.
int dvPageTextLength(String html) {
  final RegExpMatch? match = RegExp(
          r'<div class="dv-fallback"[^>]*>(.*?)</div>\s*'
          r'(?:<script>.*?</script>\s*)?(?:<!-- /dartvel:text -->|</body>)',
          dotAll: true)
      .firstMatch(html);
  return match
          ?.group(1)
          ?.replaceAll(RegExp(r'<style\b.*?</style>', dotAll: true), '')
          .trim()
          .length ??
      0;
}
