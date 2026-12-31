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

/// The routes whose semantics tree is read signed out: every one but those
/// behind sign-in.
///
/// A guarded route shows a signed-out browser nothing of its own -- it
/// redirects to sign in, or waits on a session check against the
/// application's API, which on a build machine may never answer. Its content
/// is not the crawler's to see either, so this pass does not ask for it. A
/// web-server build reads it in a second pass, signed in as a stand-in
/// session, for signed-in readers (guarded_capture.dart).
List<String> dvRoutesToCapture({
  required List<String> routes,
  required Set<String> guarded,
}) =>
    <String>[
      for (final String route in routes)
        if (!guarded.contains(route)) route,
    ];
