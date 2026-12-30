/// Whether a link activation belongs to the router or to the browser.
///
/// Separated from the DOM so it can be tested off the web. The listener's job
/// is to read the event; this decides what it means, and the decisions are
/// the kind that break silently — a ctrl-click that stops opening a tab, or an
/// external link the application swallows, is not something a screenshot or a
/// smoke test notices.
library dartvel_flutter.routing.link_interception;

import 'package:dartvel_core/dartvel.dart' show DVExternalSignIn, dvKioskAllowsExternalUrl;
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'client_hosts.dart' show dvInstalledHosts;

/// Where a link opens when it is followed normally (a plain click, a tap,
/// Enter, a screen reader). A middle or modified click is the reader's own
/// instruction and is never overridden.
enum DVLinkTarget {
  /// What a link does by default: a route of this app, or a page on another
  /// host of `dartvel.hosts`, in this tab, as between two pages of one site.
  auto,

  /// In this tab, wherever it points. For a site that spans subdomains or
  /// domains it does not list in `dartvel.hosts`, so they read as one site.
  sameTab,

  /// In a new tab, wherever it points, a page of this app included.
  newTab,
}

/// The [DVLinkTarget] of each link on screen, by the href its anchor carries.
///
/// The web interceptor reads it when a keyboard or a screen reader activates
/// an anchor: the anchor is the semantics tree's and carries only an href, so
/// the link's choice has to be looked up rather than read off the element.
/// Links register while mounted and only when they chose something other than
/// [DVLinkTarget.auto]; two links to one address with different choices
/// resolve to the one mounted last.
/// The semantics identifier of a link to another site that asked to open in
/// this tab ([DVLinkTarget.sameTab]). The page served before Flutter takes
/// over reads it and writes that link with no `target=_blank`, as the running
/// app follows it.
const String dvSameTabSemanticsIdentifier = 'dartvel:same-tab';

class DVLinkTargets {
  const DVLinkTargets._();

  static final Map<String, List<DVLinkTarget>> _byHref = <String, List<DVLinkTarget>>{};

  /// Called by a link when it mounts or changes. Returns nothing to undo;
  /// [forget] with the same pair does that.
  static void remember(String href, DVLinkTarget target) {
    if (target == DVLinkTarget.auto) return;
    (_byHref[href] ??= <DVLinkTarget>[]).add(target);
  }

  /// Called by a link when it unmounts or changes.
  static void forget(String href, DVLinkTarget target) {
    if (target == DVLinkTarget.auto) return;
    final List<DVLinkTarget>? targets = _byHref[href];
    if (targets == null) return;
    targets.remove(target);
    if (targets.isEmpty) _byHref.remove(href);
  }

  /// What the links on screen pointing at [href] asked for.
  static DVLinkTarget of(String href) => _byHref[href]?.last ?? DVLinkTarget.auto;

  @visibleForTesting
  static void reset() => _byHref.clear();
}

/// What the browser reported about a link activation.
class DVLinkActivation {
  const DVLinkActivation({
    required this.href,
    required this.currentUrl,
    this.target,
    this.hasDownload = false,
    this.button = 0,
    this.withModifier = false,
    this.alreadyHandled = false,
    this.linkTarget = DVLinkTarget.auto,
  });

  /// The anchor's `href`, exactly as written.
  final String href;

  /// The address the document is currently at, for resolving [href].
  final String currentUrl;

  /// The anchor's `target`, if it set one.
  final String? target;

  /// Whether the anchor carries `download`.
  final bool hasDownload;

  /// Which mouse button, where a mouse was involved. 0 is primary.
  final int button;

  /// Whether ctrl, meta, shift or alt was held.
  final bool withModifier;

  /// Whether another handler has already called `preventDefault`.
  final bool alreadyHandled;

  /// Where the link on screen asked to open ([DVLinkTargets]).
  final DVLinkTarget linkTarget;
}

/// The path to route to, or null when the browser should be left alone.
///
/// Null is the answer for everything the router cannot honour. A modified
/// click means open in a tab, a window, or download, and a router has no way
/// to do any of those; a second button means the same. `target` and
/// `download` are explicit instructions to the browser. Another origin or
/// another protocol is not this application's to serve, and `mailto:` and
/// `tel:` are not navigations at all. A bare fragment on the current page is a
/// scroll rather than a route.
String? dvRoutedLinkPath(DVLinkActivation activation) {
  if (activation.alreadyHandled) return null;
  // Asked to open beside: the browser opens it, from the marked anchor.
  if (activation.linkTarget == DVLinkTarget.newTab) return null;
  if (activation.button != 0) return null;
  if (activation.withModifier) return null;
  if (activation.hasDownload) return null;

  final String? target = activation.target;
  if (target != null && target.isNotEmpty && target != '_self') return null;

  final Uri? destination = Uri.tryParse(activation.href);
  if (destination == null) return null;
  if (destination.hasScheme &&
      destination.scheme != 'http' &&
      destination.scheme != 'https') {
    return null;
  }

  final Uri? here = Uri.tryParse(activation.currentUrl);
  if (here == null) return null;
  final Uri resolved = here.resolveUri(destination);
  if (!dvSameOrigin(resolved, here)) return null;
  // Only the server serves an external sign-in: the start redirects to the
  // provider and the callback sets the session cookie. The router has no page
  // there, so a keyboard or screen-reader activation routed in-app would
  // never sign anyone in.
  if (resolved.path == DVExternalSignIn.basePath ||
      resolved.path.startsWith('${DVExternalSignIn.basePath}/')) {
    return null;
  }

  if (resolved.path == here.path && resolved.fragment.isNotEmpty) return null;

  return resolved.path +
      (resolved.hasQuery ? '?${resolved.query}' : '') +
      (resolved.fragment.isEmpty ? '' : '#${resolved.fragment}');
}

/// Whether this activation leaves the site, and so belongs in its own tab.
///
/// A link to pub.dev is not a page of this application and never comes back
/// into it: replacing the document means the reader has left, and the way
/// back is the button that reloads everything they were part-way through.
/// Opening beside is what a site does, and it is the browser that should do
/// it — the anchor is already in the document and the click is already a user
/// gesture, which is the difference between a tab and a blocked popup.
///
/// So this is not "should the router open a tab". It is "should the anchor be
/// marked `target=_blank` and the browser left to it", and the answer is no
/// for everything the browser already has an instruction about. A download, a
/// ctrl-click, a middle click and an explicit `target` each mean something
/// more specific than "open it", and overriding any of them takes a choice
/// away from the reader.
///
/// `mailto:` and `tel:` are excluded because they are not navigations. A tab
/// that opens, hands the URL to a mail client and is left behind empty is a
/// worse outcome than the one it replaced.
///
/// This and [dvRoutedLinkPath] never both answer yes: one is a page of this
/// application and the other is not.
bool dvLinkLeavesTheSite(DVLinkActivation activation) {
  if (activation.alreadyHandled) return false;
  if (activation.button != 0) return false;
  if (activation.withModifier) return false;
  if (activation.hasDownload) return false;

  final String? target = activation.target;
  if (target != null && target.isNotEmpty && target != '_self') return false;

  // The link said where it opens.
  if (activation.linkTarget == DVLinkTarget.sameTab) return false;
  if (activation.linkTarget == DVLinkTarget.newTab) return true;

  final Uri? destination = Uri.tryParse(activation.href);
  if (destination == null) return false;
  // A scheme that is not the web's is not a page anywhere, so it is not a
  // page somewhere else either.
  if (destination.hasScheme &&
      destination.scheme != 'http' &&
      destination.scheme != 'https') {
    return false;
  }

  final Uri? here = Uri.tryParse(activation.currentUrl);
  if (here == null) return false;
  final Uri resolved = here.resolveUri(destination);
  if (dvSameOrigin(resolved, here)) return false;
  // Another host of this application (dartvel.hosts) is not somewhere else:
  // the reader follows the link in this tab, as between two pages.
  return dvInstalledHosts.isEmpty || dvInstalledHosts.match(resolved.host) == null;
}

/// Whether [first] and [second] are on the same web origin.
///
/// `Uri.origin` throws for anything but http and https, and a browser
/// extension's pages are `chrome-extension://` addresses, so an address
/// without a web origin is simply not on the same one.
bool dvSameWebOrigin(Uri first, Uri second) {
  bool web(Uri address) =>
      (address.isScheme('http') || address.isScheme('https')) &&
      address.host.isNotEmpty;
  return web(first) && web(second) && first.origin == second.origin;
}

/// Whether [first] and [second] are the same origin, whatever the scheme.
///
/// Web addresses compare as [dvSameWebOrigin] does. Anything else with an
/// authority (a browser extension's `chrome-extension://id/...` pages) is the
/// same origin when scheme and authority match, as the browser counts it.
bool dvSameOrigin(Uri first, Uri second) {
  if (dvSameWebOrigin(first, second)) return true;
  if (first.isScheme('http') || first.isScheme('https')) return false;
  return first.scheme == second.scheme &&
      first.authority.isNotEmpty &&
      first.authority == second.authority;
}

/// Whether the running kiosk policy refuses this activation, so the browser
/// must not be allowed to act on the anchor.
///
/// Asked before anything else the interceptor decides, because the answer
/// changes what happens to the event rather than where it goes. On the web
/// the anchor is real and the browser follows it on the same click the widget
/// sees; a kiosk that decided afterwards would have decided after the tab
/// opened.
///
/// Only addresses that leave the application are judged. A route of this
/// application -- a relative href, or an absolute one back to the same origin
/// -- is `routes.allow`'s question, and a fragment is a scroll. `mailto:` and
/// `tel:` are judged even though they are not navigations: both hand the
/// address to another application, and a kiosk whose way out is the
/// contact-us link has no way out closed at all.
bool dvKioskRefusesLink(DVLinkActivation activation) {
  final Uri? destination = Uri.tryParse(activation.href);
  if (destination == null) return false;
  if (!destination.hasScheme) return false;

  final Uri? here = Uri.tryParse(activation.currentUrl);
  if (here != null &&
      (destination.scheme == 'http' || destination.scheme == 'https') &&
      dvSameWebOrigin(here.resolveUri(destination), here)) {
    return false;
  }

  return !dvKioskAllowsExternalUrl(activation.href);
}

/// How long a press's navigation waits for the click its release sends.
///
/// A click follows its press by one button's travel: a hundred-odd
/// milliseconds, a few hundred for a slow hand. A record older than this
/// belongs to a release that landed somewhere else and never produced a click,
/// and it must not swallow a genuine click on the same link later.
const Duration dvPressClickWindow = Duration(seconds: 2);

/// The route a mouse press has already followed.
///
/// A link navigates on the press. On the web it is also a real anchor, and
/// the browser fires `click` on it when the button comes up, which the
/// interceptor would route a second time -- guards, redirects and page loads
/// all run twice. The browser only sends that click when the press and the
/// release land on the same element, so it happens exactly for links that
/// survive the navigation: a header, a sidebar, a tab strip.
///
/// The link records what its press followed; the interceptor consumes the
/// record before routing. Kept here, off the DOM, so the decision can be
/// tested on the VM.
class DVPressedLink {
  const DVPressedLink._();

  static String? _path;
  static DateTime? _at;

  /// Called by a link when a press has navigated to [path].
  static void record(String path, {DateTime? now}) {
    _path = path;
    _at = now ?? DateTime.now();
  }

  /// Whether a click on [path] is the one a press already followed.
  ///
  /// True at most once per press -- any consultation clears the record -- and
  /// never for a record older than [dvPressClickWindow].
  static bool consume(String path, {DateTime? now}) {
    final String? recorded = _path;
    final DateTime? at = _at;
    _path = null;
    _at = null;
    if (recorded == null || at == null) return false;
    return recorded == path &&
        (now ?? DateTime.now()).difference(at) <= dvPressClickWindow;
  }

  @visibleForTesting
  static void reset() {
    _path = null;
    _at = null;
  }
}

/// Whether a click on an anchor in the semantics tree is Flutter's to handle.
///
/// The anchors a link renders on the web are placed by semantics updates, not
/// by the compositor, and inside a scrolled view they can be left where they
/// were drawn before the scroll. The element under the mouse is then a
/// different link from the one on screen, and following its `href` opens the
/// wrong page. So a pointer click belongs to the link Flutter's own hit test
/// found, which has already acted on the press, as url_launcher's Link does.
///
/// A click with a [detail] of 0 was not made by a pointer: it is a screen
/// reader or a keyboard activating the anchor itself, and that anchor is the
/// right one.
bool dvPointerOwnsClick({
  required bool pointer,
  required int detail,
  required bool inSemanticsTree,
}) =>
    pointer && detail > 0 && inSemanticsTree;
