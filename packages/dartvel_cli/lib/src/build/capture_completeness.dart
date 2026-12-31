/// Whether the semantics capture covered every route.
///
/// `dartvel build web` reads the semantics tree of each route in a headless
/// browser and writes the crawler-visible HTML from it. Under resource
/// pressure that can come back short: one real build reported "Captured 1 of
/// 4" and then "web build successful", shipping three pages whose only
/// crawler-visible content was whatever the string-literal fallback could
/// scrape.
///
/// A build that quietly ships 75% of its SEO is worse than one that fails,
/// because the failure is invisible until someone checks a search result weeks
/// later.
library dartvel_cli.build.capture_completeness;

import 'dart:convert';
import 'dart:io';

/// What a capture run managed, and whether there was a browser for it.
///
/// The count alone could not tell a machine under load from a machine with no
/// Chrome on it, and those want opposite answers: one is worth failing a
/// build for and the other is the ordinary state of a slim CI image.
class DVCaptureRun {
  const DVCaptureRun({
    required this.captured,
    required this.browserAvailable,
    this.routeTimes = const <String, Duration>{},
    this.layoutTime = Duration.zero,
    this.cardTime = Duration.zero,
    this.cardOutcomes = const <Object, int>{},
    this.pages = 0,
    this.bootTime = Duration.zero,
    this.boots = 0,
    this.appCode = const <String, Set<String>>{},
  });

  /// Per route, the app's code files its tab had fetched by the end of its
  /// read (capture_deps.dart): what its capture depends on besides the rest
  /// of the web output.
  final Map<String, Set<String>> appCode;

  /// How many routes were read by loading the app afresh rather than moving
  /// an app already running in a tab, and the time those loads took.
  final int boots;
  final Duration bootTime;

  /// How long each route's read took, from opening it to its files written
  /// (layout widths included), for the build's timings.
  final Map<String, Duration> routeTimes;

  /// Of [routeTimes], the part spent laying the SSR-first document out at
  /// each width and scheme, summed over every route.
  final Duration layoutTime;

  /// Of [routeTimes], the part spent on link-preview cards: photographing
  /// each page and drawing its card (seo_cards.dart).
  final Duration cardTime;

  /// How many routes' cards were drawn, reused, the page's own image, off,
  /// or not drawn, by `DVSeoCardOutcome`.
  final Map<Object, int> cardOutcomes;

  /// How many pages the read kept open at once.
  final int pages;

  /// Routes whose semantics tree was read.
  final int captured;

  /// Whether a browser was launched at all.
  final bool browserAvailable;
}

/// The result of checking a capture run.
class DVCaptureVerdict {
  const DVCaptureVerdict({required this.ok, this.message});

  final bool ok;

  /// Null when there is nothing to say.
  final String? message;
}

/// Whether [captured] of [expected] routes is good enough to ship.
///
/// [browserAvailable] separates the two ways a capture comes back empty, which
/// used to be indistinguishable here and are not the same problem.
///
/// A browser that ran and came back short is resource pressure: the machine
/// can do this, it did not manage it this time, and rerunning fixes it. That
/// is worth failing a build for.
///
/// No browser at all is a fact about the machine. A slim CI image, a Docker
/// build stage and a locked-down laptop have no Chrome and never will, so
/// there is nothing to rerun and no memory to free -- and failing there makes
/// `dartvel build web` a command that only runs where somebody has already
/// installed a browser. The build still writes every page; what it loses is
/// the richer crawler-visible HTML, and the way to get that is `dartvel
/// prerender` on a machine that has a browser.
DVCaptureVerdict dvVerifyCapture({
  required int captured,
  required int expected,
  bool browserAvailable = true,
}) {
  // A project with no pages has nothing to prerender.
  if (expected <= 0) return const DVCaptureVerdict(ok: true);

  // Defensive: a miscount must not fail a build that captured everything.
  if (captured >= expected) return const DVCaptureVerdict(ok: true);

  if (!browserAvailable) {
    return const DVCaptureVerdict(
      ok: true,
      message: 'No browser, so every page carries the page-text form of its '
          'crawler-visible HTML rather than the semantics tree: the words are '
          'there, the headings, links and landmarks are not. Run `dartvel '
          'prerender` on a machine with Chrome to fill them in, or set '
          'DARTVEL_CHROME to one this machine can reach.',
    );
  }

  final int missing = expected - captured;
  return DVCaptureVerdict(
    ok: false,
    message: 'Captured $captured of $expected routes. $missing page(s) would '
        'ship with no crawler-visible content: a crawler, a link preview and a '
        'reader with scripting off would all see an empty body. This is '
        'usually resource pressure during the headless capture -- rerun the '
        'build, or free memory and disk on the machine running it.',
  );
}

/// The routes whose semantics tree is read: every one but those behind
/// sign-in.
///
/// A guarded route shows a signed-out browser nothing of its own -- it
/// redirects to sign in, or waits on a session check against the
/// application's API, which on a build machine may never answer. Its content
/// is not the crawler's to see either, so the capture does not ask for it.
List<String> dvRoutesToCapture({
  required List<String> routes,
  required Set<String> guarded,
}) =>
    <String>[
      for (final String route in routes)
        if (!guarded.contains(route)) route,
    ];

/// One read of one route: the tree the capture walked, and the levels of the
/// headings that were on the page with no text (which the tree leaves out).
class DVCaptureAttempt {
  const DVCaptureAttempt({
    required this.tree,
    this.emptyHeadingLevels = const <int>[],
  });

  /// The semantics tree as JSON, `[]` when nothing was drawn.
  final String tree;

  /// From `dvEmptyHeadingsScript`.
  final List<int> emptyHeadingLevels;
}

/// Whether a read of a route came back short: nothing drawn, or no level 1
/// heading anywhere in what was.
///
/// A missing h1 is the signal because it is the page's own: the shell (the
/// header, the footer, the docs sidebar) draws first and from the first
/// chunk, and the page's heading arrives with the page. A read that caught
/// the shell and not the page has no h1, and that is exactly what the
/// accessibility gate fails a build on. An h1 that was there with no text is
/// not short: its text is data the capture had no backend for, and reading
/// again draws the same empty heading.
bool dvCaptureLooksIncomplete(DVCaptureAttempt attempt) {
  if (attempt.emptyHeadingLevels.contains(1)) return false;
  final Object? decoded;
  try {
    decoded = jsonDecode(attempt.tree);
  } on FormatException {
    return true;
  }
  if (decoded is! List || decoded.isEmpty) return true;
  bool hasLevelOne(Object? node) {
    if (node is! Map) return false;
    final Object? level = node['level'];
    if (level is num && level.toInt() == 1) return true;
    final Object? children = node['children'];
    return children is List && children.any(hasLevelOne);
  }

  return !decoded.any(hasLevelOne);
}

/// How many more times a route that came back short is read.
const int dvCaptureRetries = 2;

/// Reads [route] with [capture], and reads it again, up to [retries] more
/// times, while what came back [dvCaptureLooksIncomplete]. [capture] is told
/// which attempt it is (0 first), so a retry can start from a fresh page and
/// wait longer. Each retry is said through [log], naming the route.
///
/// Returns the last read. A route still short after the retries is returned
/// as it is: the capture count and the accessibility gate judge it exactly as
/// they would have, so a route that never draws still fails the build.
Future<DVCaptureAttempt> dvCaptureWithRetries(
  String route,
  Future<DVCaptureAttempt> Function(int attempt) capture, {
  required void Function(String line) log,
  int retries = dvCaptureRetries,
}) async {
  DVCaptureAttempt result = await capture(0);
  for (int attempt = 1;
      attempt <= retries && dvCaptureLooksIncomplete(result);
      attempt++) {
    final String what = result.tree.trim() == '[]'
        ? 'nothing drawn'
        : 'no level 1 heading';
    log('   Capture of $route came back short ($what); reading it again '
        '(retry $attempt of $retries, fresh page, longer wait).');
    result = await capture(attempt);
  }
  if (retries > 0 && dvCaptureLooksIncomplete(result)) {
    log('   Capture of $route is still short after $retries retries; the '
        'gate judges it as it is.');
  }
  return result;
}

/// Whether a route's capture, as the build cache holds it ([outputs]: the
/// `tree.json` and `context.json` the build stores per route), is whole
/// enough to store or to reuse.
///
/// A short capture (nothing drawn, or no level 1 heading:
/// [dvCaptureLooksIncomplete]) is never stored, and one already stored is
/// read as a miss. Before this, one bad read of a loaded machine (a page's
/// header and footer, no body) was stored and replayed on every rebuild as
/// "unchanged, reused", and no number of reruns read the page again.
bool dvCaptureOutputsCacheable(Directory outputs) {
  final File tree = File('${outputs.path}/tree.json');
  if (!tree.existsSync()) return false;
  List<int> emptyHeadings = const <int>[];
  final File context = File('${outputs.path}/context.json');
  if (context.existsSync()) {
    try {
      final Object? decoded = jsonDecode(context.readAsStringSync());
      if (decoded is Map) {
        final Object? levels = decoded['emptyHeadingLevels'];
        if (levels is List) {
          emptyHeadings = <int>[for (final Object? level in levels) if (level is int) level];
        }
      }
    } on FormatException {
      // A context that cannot be read says nothing about the tree.
    }
  }
  return !dvCaptureLooksIncomplete(DVCaptureAttempt(
    tree: tree.readAsStringSync(),
    emptyHeadingLevels: emptyHeadings,
  ));
}
