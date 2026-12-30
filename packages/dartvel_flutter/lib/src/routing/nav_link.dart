/// A link, rather than a tap handler someone remembered to wire.
///
/// The dartvel.dev header was hand-rolled twice and dead once, because a
/// `GestureDetector` on text is easy to write and easy to write wrongly:
/// `onTap: () => DV.Navigation.to(target)` compiles, runs, and navigates
/// nowhere. A link is a thing with behaviour.
///
/// Most of that behaviour does not exist in a Flutter app by default. The app
/// is a canvas, so there is no anchor for the browser or the OS to act on:
/// nothing shows the destination, nothing opens a new tab on a middle click,
/// nothing takes keyboard focus, and nothing previews where you are about to
/// go. Each is built here, and each works the same on every platform — a
/// desktop, a phone, a television and the web — rather than only where the
/// system happens to provide it.
library dartvel_flutter.routing.nav_link;

import 'dart:async';

import 'package:dartvel_core/dartvel.dart'
    show dvInteractionTapped, dvKioskAllowsExternalUrl;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:material_ui/material_ui.dart';

import '../../dartvel_flutter.dart'
    show DV, DVNavigation, DVRouteTarget, DartvelRouteState;
import '../accessibility/tooltips.dart' show dvDeriveLabel, dvTooltipWithin;
import '../widgets/browser_menu.dart' show DVBrowserMenu;
import 'client_hosts.dart' show dvIsOtherOrigin, dvPublicLocation;
import 'first_frame_gate.dart' show dvFirstFrameShown;
import '../modules/module_slots.dart' show dvModuleOfTarget, dvModuleSemanticsIdentifier;
import 'link_interception.dart' show DVLinkTarget, DVLinkTargets, DVPressedLink, dvSameTabSemanticsIdentifier;
import 'link_menu.dart' show DVLinkMenuScope, dvShowLinkMenu;
import 'link_summary_preview.dart' show DVLinkSummaryPreview;
import 'route_prefetch.dart' show DVRoutePrefetch;

export 'link_interception.dart' show DVLinkTarget, dvSameTabSemanticsIdentifier;
export 'copyright_link.dart';

/// When a link fetches the route it points at.
/// How long a link has to stay on screen before [DVLinkPreload.visible]
/// fetches what it points at.
const Duration dvLinkVisibleDelay = Duration(milliseconds: 300);

/// How long the page must have stopped scrolling before links that came on
/// screen are preloaded ([DVLinkPreload.visible]). A visitor still scrolling
/// has not chosen yet, and a page module instantiated mid-scroll drops frames.
const Duration dvLinkScrollSettle = Duration(milliseconds: 250);

enum DVLinkPreload {
  /// Never. For a link into something expensive that most visitors skip.
  none,

  /// When the pointer arrives. A hover precedes the click by a few hundred
  /// milliseconds, which is most of a page load.
  hover,

  /// When the link has been on screen for [dvLinkVisibleDelay], or when the
  /// pointer arrives, whichever comes first. The default.
  ///
  /// Hover on its own preloads nothing on a touch screen, where there is no
  /// pointer to arrive. NextFaster preloads a link that has stayed in the
  /// viewport for 300 ms: a link flicked past on the way down a page costs
  /// nothing, and one that stays long enough to be read is likely to be the
  /// next tap. Every page's loader is memoised, so ten links to one route
  /// still fetch it once.
  visible,

  /// As soon as the link is built, for the destination most visitors take.
  immediate,
}

/// Whether a link shows what it points at.
///
/// Every [DVNavLink] previews by default, with nothing for the app to
/// register or configure: a route of the app shows the page itself (or,
/// with no preview registered for it, a card from its server-rendered title
/// and description); a link to another site shows that site's title,
/// description, icon and image; a file, an email address or a phone number
/// shows what it is and where it goes.
class const DVLinkPreview({final Widget? child, final bool enabled = true}) {
  /// No preview: the one way to turn it off.
  static const none = DVLinkPreview(enabled: false);

  /// On a resting pointer, a keyboard focus, and a long press where there is
  /// no pointer. The default, because a link that shows you where you are
  /// going is better than one that does not, on every platform rather than
  /// one.
  static const auto = DVLinkPreview();

  /// A custom, interactive card laid out in the available preview space.
  const DVLinkPreview.widget(Widget child) : this(child: child);
}

/// Called with the destination when the pointer enters a link, and null when
/// it leaves.
typedef DVLinkPreviewCallback = void Function(String? path);

/// How long a pointer rests before the preview appears.
///
/// Resting on a link is a deliberate act: it says "show me this without
/// taking me there". Half a second was about the time a reader takes to
/// click, so the preview -- a whole page built in one frame -- was landing
/// in the frame the click needed, and the click felt slow.
const Duration dvLinkPreviewDelay = Duration(milliseconds: 900);

/// A navigable link to a route.
class DVNavLink extends StatefulWidget {
  const DVNavLink({
    super.key,
    required this.to,
    required this.child,
    this.preload = DVLinkPreload.visible,
    this.preview = DVLinkPreview.auto,
    this.onPreload,
    this.onPreview,
    this.openInNewTab,
    this.target = DVLinkTarget.auto,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
    this.enabled = true,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    this.track,
    this.tracked = true,
  }) : externalUrl = null,
       assert(true);

  /// A link that leaves the site.
  ///
  /// Everything a route link is — a real anchor a crawler follows and a
  /// screen reader announces, keyboard focus, Enter — pointed at another
  /// address. Without it there was no way to write a link to GitHub or
  /// pub.dev, and the obvious workaround is styled text that does nothing:
  /// it looks exactly like a working link and is dead.
  ///
  /// It opens rather than routes. The router has no route for another origin,
  /// and the web interceptor already leaves other origins to the browser, so
  /// this and that agree by construction.
  ///
  /// It does not preload: there is no destination widget for somebody else's
  /// site. It previews like every link, by default: a card with what the
  /// destination says about itself -- for another site its title,
  /// description, site name, icon and image, read by the app's own server
  /// (`/_dartvel/link-preview`); for a file, an email address or a phone
  /// number, what it is and where it goes. `preview: DVLinkPreview.none`
  /// turns it off.
  const DVNavLink.external(
    String url, {
    super.key,
    required this.child,
    this.preview = DVLinkPreview.auto,
    this.openInNewTab,
    this.target = DVLinkTarget.auto,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
    this.enabled = true,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    this.track,
    this.tracked = true,
  }) : externalUrl = url,
       to = const DVRouteTarget('/'),
       preload = DVLinkPreload.none,
       onPreload = null,
       onPreview = null;

  /// Where this goes when it leaves the site, or null for a route link.
  final String? externalUrl;

  /// Where it goes.
  final DVRouteTarget to;

  /// What it looks like.
  final Widget child;

  /// When to fetch the destination.
  final DVLinkPreload preload;

  /// Whether to show the destination on a rest or a long press.
  final DVLinkPreview preview;

  /// How to fetch the destination. Defaults to the route's own loader.
  final Future<void> Function()? onPreload;

  /// Where to report the destination, for a status strip or similar.
  final DVLinkPreviewCallback? onPreview;

  /// How to open the destination beside this one, for a middle or modifier
  /// click. Defaults to the platform's own way of doing it.
  final void Function(String path)? openInNewTab;

  /// Where it opens when followed normally: [DVLinkTarget.auto] (a route or
  /// a host of dartvel.hosts in this tab, as before), [DVLinkTarget.sameTab]
  /// or [DVLinkTarget.newTab]. A middle or modified click still opens beside.
  final DVLinkTarget target;

  /// The hit area around [child]. Padding here rather than on the child means
  /// the space around the label is clickable, so a click that looks
  /// on-target does not miss.
  final EdgeInsets padding;

  /// Whether it navigates. A disabled link still renders.
  final bool enabled;

  /// What a screen reader reads. Defaults to whatever [child] announces.
  final String? semanticLabel;

  /// The node this link focuses. Supplied where a caller wants to move focus
  /// to it, or read it; otherwise the link owns one.
  final FocusNode? focusNode;

  /// Whether this link takes focus when it appears. For the first link on a
  /// page a keyboard user has just arrived at.
  final bool autofocus;

  /// The event following this link is counted as -- `book_whatsapp` --
  /// instead of a click, in `dartvel.analytics.interactions` and in Google
  /// Analytics. Counted only with the visitor's consent.
  final String? track;

  /// False leaves this link out of interaction analytics.
  final bool tracked;

  @override
  State<DVNavLink> createState() => _DVNavLinkState();
}

class _DVNavLinkState extends State<DVNavLink> {
  /// Fetched once per link: a preload that refires on every pointer event
  /// turns a hover into a burst of requests.
  bool _preloaded = false;
  Timer? _previewTimer;
  Timer? _previewExitTimer;

  /// Whether a preview is waiting for an idle moment to be built.
  bool _previewPending = false;

  // For DVLinkPreload.visible: the scrollable the link sits in, and the timer
  // that runs while it is on screen.
  ScrollableState? _scrollable;
  Timer? _visibleTimer;
  bool _checkScheduled = false;
  OverlayEntry? _previewEntry;
  LocalHistoryEntry? _previewHistory;
  final GlobalKey _previewCardKey = GlobalKey();
  FocusNode? _ownedFocusNode;
  bool _focused = false;

  FocusNode get _focusNode =>
      widget.focusNode ??
      (_ownedFocusNode ??= FocusNode(debugLabel: 'DVNavLink'));

  @override
  void initState() {
    super.initState();
    // Flutter's menu rather than the browser's, on a page with no shell to
    // have turned the browser's off: the 404 page is often the first page.
    DVBrowserMenu.install();
    _VisiblePreloads.attach();
    _rememberTarget();
    if (widget.preload == DVLinkPreload.immediate) {
      // After the frame: a build must not start work that could rebuild it.
      // And after the first frame is on screen: on the web, frames build
      // behind the splash while the first one is held, and another page's
      // code and images fetched then compete with this one's.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(dvFirstFrameShown().then((_) {
          if (mounted) return _preload();
        })),
      );
    }
    if (widget.preload == DVLinkPreload.visible) {
      // After the frame, because whether the link is on screen is a question
      // about layout, and there is none until the first frame has run.
      // Behind a held first frame the link is laid out but nobody sees it.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(dvFirstFrameShown().then((_) => _watchVisibility())),
      );
    }
    if (widget.autofocus && widget.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.enabled) {
          _focusNode.requestFocus();
        }
      });
    }
  }

  // The web interceptor reads it when a keyboard or a screen reader follows
  // this link's anchor, which carries only the href.
  String? _rememberedHref;
  DVLinkTarget _rememberedTarget = DVLinkTarget.auto;

  void _rememberTarget() {
    _forgetTarget();
    if (widget.target == DVLinkTarget.auto) return;
    _rememberedHref = _href;
    _rememberedTarget = widget.target;
    DVLinkTargets.remember(_rememberedHref!, _rememberedTarget);
  }

  void _forgetTarget() {
    final String? href = _rememberedHref;
    if (href != null) DVLinkTargets.forget(href, _rememberedTarget);
    _rememberedHref = null;
  }

  @override
  void didUpdateWidget(DVNavLink oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target || oldWidget.to != widget.to || oldWidget.externalUrl != widget.externalUrl) {
      _rememberTarget();
    }
  }

  @override
  void dispose() {
    _forgetTarget();
    _stopWatching();
    _VisiblePreloads.detach(this);
    _previewTimer?.cancel();
    _previewPending = false;
    _removePreview();
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  Future<void> _preload() async {
    if (_preloaded || !widget.enabled || DVRoutePrefetch.offForCapture) return;
    _preloaded = true;
    _stopWatching();
    // The page as a document and the images it paints, alongside its code.
    // Not awaited: neither depends on the other, and a slow image must not
    // hold up the code the tap is waiting for.
    unawaited(_prefetchDocument());
    final loader =
        widget.onPreload ?? DVRoutePreloaders.forPath(widget.to.path);
    if (loader == null) return;
    try {
      await loader();
    } on Object catch (error, stack) {
      // Preloading is an optimisation, so a failure must not stop the tap
      // that follows. Reported rather than swallowed: a preload that silently
      // never works is a performance bug nobody can see.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'dartvel',
          context: ErrorDescription('preloading ${widget.to.path}'),
        ),
      );
    }
  }

  /// The route's prerendered document and its images, through the browser,
  /// and each image into Flutter's cache once the browser has it. Nothing
  /// off the web, where there is no document.
  Future<void> _prefetchDocument() async {
    final String path = widget.to.path;
    // A page another host serves (`dartvel.hosts`) is not on this origin:
    // asking this host for it is a 404, and the browser keys a prefetch by
    // URL, so it would not be used anyway.
    if (dvIsOtherOrigin(dvPublicLocation(path))) return;
    try {
      final List<String> images = await DVRoutePrefetch.fetch(path);
      // The link may be gone by the time the browser answers, and with it the
      // context the image cache needs -- and the page the images were for is
      // no longer one the visitor is about to open.
      if (!mounted) return;
      for (final String url in images) {
        unawaited(DVRoutePrefetch.precache(context, url));
      }
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'dartvel',
          context: ErrorDescription('prefetching the document for $path'),
        ),
      );
    }
  }

  /// Starts watching whether the link is on screen.
  ///
  /// The nearest scrollable only. A link inside a horizontal strip inside a
  /// vertical page is judged against the strip; the page's own scroll is not
  /// followed. Most links sit in one page-level scroll, and following every
  /// ancestor would cost every link on the page a listener per scrollable.
  void _watchVisibility() {
    if (!mounted || _preloaded) return;
    _scrollable = Scrollable.maybeOf(context);
    _scrollable?.position.addListener(_onScroll);
    _checkVisible();
  }

  /// A scroll moves the offset before the viewport lays out at it, so the
  /// link's position is only current after the frame -- checked then, once
  /// per frame however many scroll updates arrived.
  void _onScroll() {
    _VisiblePreloads.scrolled();
    if (_checkScheduled) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      _checkVisible();
    });
  }

  void _checkVisible() {
    if (!mounted || _preloaded) {
      _stopWatching();
      return;
    }
    if (_isOnScreen()) {
      _visibleTimer ??= Timer(dvLinkVisibleDelay, () {
        _visibleTimer = null;
        // Checked again at the end: a link that left and the scroll listener
        // has not reported yet is not one to fetch for.
        if (mounted && _isOnScreen()) _VisiblePreloads.add(this);
      });
    } else {
      _visibleTimer?.cancel();
      _visibleTimer = null;
    }
  }

  bool _isOnScreen() {
    final RenderObject? link = context.findRenderObject();
    if (link is! RenderBox || !link.attached || !link.hasSize) return false;
    final Rect bounds = link.localToGlobal(Offset.zero) & link.size;
    final RenderObject? viewport = _scrollable?.context.findRenderObject();
    final Rect visible =
        viewport is RenderBox && viewport.attached && viewport.hasSize
        ? viewport.localToGlobal(Offset.zero) & viewport.size
        : Offset.zero & MediaQuery.sizeOf(context);
    return bounds.overlaps(visible);
  }

  void _stopWatching() {
    _visibleTimer?.cancel();
    _visibleTimer = null;
    _scrollable?.position.removeListener(_onScroll);
    _scrollable = null;
  }

  void _enter(PointerEnterEvent _) {
    _previewExitTimer?.cancel();
    widget.onPreview?.call(widget.to.path);
    if (widget.preload == DVLinkPreload.hover ||
        widget.preload == DVLinkPreload.visible) {
      unawaited(_preload());
    }
    _schedulePreview();
  }

  void _exit(PointerExitEvent _) {
    widget.onPreview?.call(null);
    _previewTimer?.cancel();
    _previewPending = false;
    if (widget.preview.child != null && _previewEntry != null) {
      _previewExitTimer = Timer(
        const Duration(milliseconds: 150),
        _removePreview,
      );
    } else {
      _removePreview();
    }
  }

  void _schedulePreview() {
    if (!widget.preview.enabled || !widget.enabled) return;
    _previewTimer?.cancel();
    _previewPending = false;
    _previewTimer = Timer(dvLinkPreviewDelay, _previewWhenIdle);
  }

  /// Builds the preview when there is nothing else to do.
  ///
  /// Never in a frame the reader is waiting on: a press between the timer and
  /// the idle moment cancels it, and a navigation gets the frame to itself.
  ///
  /// A tooltip open on the link's words would make it wait forever: a shown
  /// tooltip keeps a frame callback registered for as long as it is on
  /// screen, and the scheduler runs no idle task while one is. So resting on
  /// the words showed the tooltip and never the card. The card carries the
  /// tooltip's words, so the bubble goes and the card takes its place.
  void _previewWhenIdle() {
    if (!_wouldPreview) return;
    Tooltip.dismissAllToolTips();
    _previewPending = true;
    unawaited(
      SchedulerBinding.instance.scheduleTask<void>(() {
        if (!_previewPending) return;
        _previewPending = false;
        _showPreview();
      }, Priority.idle),
    );
  }

  /// Whether resting here would open a card at all.
  bool get _wouldPreview {
    if (!mounted ||
        !widget.enabled ||
        !widget.preview.enabled ||
        _previewEntry != null) {
      return false;
    }
    // The build's page capture reads the page as a reader would see it with
    // nothing hovered; a card in it would be captured into the document.
    if (DVRoutePrefetch.offForCapture) return false;
    // Every link previews, registered or not: a link to another site, a file,
    // an address or a route with no registered preview gets a card saying
    // what is there (link_summary_preview.dart). A link off this app is never
    // the page on screen.
    if (_leavesApp) return true;
    // Not the page already on screen. The preview is that page built live, so
    // it shows nothing new, and a second copy of a page holding GlobalKeys
    // takes their content from the page itself.
    return !_isCurrentRoute;
  }

  /// What the card's address line says: where the link goes, and its name
  /// when it has one beyond its words -- "/services (Nails, lashes,
  /// massage)". The tooltip and the card are one thing, not a choice.
  String get _previewAddress {
    final String path = widget.to.path;
    final String? label = widget.semanticLabel?.trim();
    final String? name = label != null && label.isNotEmpty
        ? label
        : dvTooltipWithin(context);
    // Repeating the words the reader is resting on adds nothing.
    if (name == null || name == dvDeriveLabel(widget.child)) return path;
    return '$path ($name)';
  }

  /// Whether this link leaves the app: an external address, or a route
  /// another host of `dartvel.hosts` serves.
  bool get _leavesApp => widget.externalUrl != null || dvIsOtherOrigin(_href);

  /// The address line of a summary card: an email address or a number
  /// without its scheme, anything else as the link names it.
  String get _summaryAddress {
    final String href = _href;
    final Uri? uri = Uri.tryParse(href);
    final String scheme = uri?.scheme.toLowerCase() ?? '';
    if (uri != null && (scheme == 'mailto' || scheme == 'tel' || scheme == 'sms')) {
      return Uri.decodeComponent(uri.path);
    }
    return href;
  }

  /// The link's own name, for a card whose destination gives no title.
  String? get _linkName {
    final String? label = widget.semanticLabel?.trim();
    if (label != null && label.isNotEmpty) return label;
    return dvTooltipWithin(context) ?? dvDeriveLabel(widget.child);
  }

  void _showPreview() {
    if (!_wouldPreview) return;
    final WidgetBuilder? builder = widget.preview.child == null && !_leavesApp
        ? DVRoutePreviews.forPath(widget.to.path)
        : null;
    // A long press opens the card directly: its words replace the bubble.
    Tooltip.dismissAllToolTips();

    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero);
    final bool summary = widget.preview.child == null && builder == null;

    // The card goes into the root overlay, which sits under the MaterialApp's
    // theme and above every theme put below it: a module's, a page's, the one
    // a project wraps its routes in. Carried over from the link, so the card
    // -- its frame, its text, its address band and a destination built inside
    // it -- is drawn in the theme the link itself is drawn in, light or dark,
    // rather than in the framework's defaults. A card about another site
    // shows what that site says; it is never restyled in that site's colours.
    final OverlayState overlay = Overlay.of(context, rootOverlay: true);
    final CapturedThemes themes =
        InheritedTheme.capture(from: context, to: overlay.context);

    _previewEntry = OverlayEntry(
      builder: (BuildContext overlayContext) => themes.wrap(_DVLinkPreviewCard(
        anchor: Rect.fromLTWH(
          origin.dx,
          origin.dy,
          box.size.width,
          box.size.height,
        ),
        path: _previewAddress,
        cardKey: _previewCardKey,
        custom: widget.preview.child != null,
        summary: summary,
        child: summary
            ? DVLinkSummaryPreview(
                href: _href,
                address: _leavesApp ? _summaryAddress : _previewAddress,
                name: _linkName,
                internal: !_leavesApp,
              )
            : widget.preview.child == null
            ? Builder(builder: builder!)
            : MouseRegion(
                onEnter: (_) => _previewExitTimer?.cancel(),
                onExit: (_) => _removePreview(),
                child: widget.preview.child!,
              ),
      )),
    );
    overlay.insert(_previewEntry!);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_previewPointer);
    final route = ModalRoute.of(context);
    if (route != null) {
      _previewHistory = LocalHistoryEntry(
        onRemove: () {
          _previewHistory = null;
          _removePreview();
        },
      );
      route.addLocalHistoryEntry(_previewHistory!);
    }
  }

  // Observe without taking the gesture: an outside drag still scrolls the page.
  void _previewPointer(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerScrollEvent) {
      final box = _previewCardKey.currentContext?.findRenderObject();
      if (box is RenderBox &&
          (box.localToGlobal(.zero) & box.size).contains(event.position)) {
        return;
      }
      _removePreview();
    }
  }

  bool get _isCurrentRoute {
    final GoRouter? router = GoRouter.maybeOf(context);
    if (router == null) return false;
    final String current = router.routerDelegate.currentConfiguration.uri.path;
    String normal(String path) => path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
    return normal(current) == normal(DVNavigation.locationOf(widget.to));
  }

  void _removePreview() {
    _previewExitTimer?.cancel();
    if (_previewEntry == null) return;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_previewPointer);
    _previewEntry?.remove();
    _previewEntry?.dispose();
    _previewEntry = null;
    final history = _previewHistory;
    _previewHistory = null;
    history?.remove();
  }

  /// Whether this click means "beside this page" rather than "instead of it".
  /// Where this link points, as its anchor's href says it: the external
  /// URL, or the route's public location -- with dartvel.hosts, a path on
  /// this host without its mount, or an absolute URL on the host that owns
  /// the route. The route's own location when there are no hosts.
  String get _href =>
      widget.externalUrl ??
      dvPublicLocation(DVNavigation.locationOf(widget.to));

  bool get _wantsNewTab {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight) ||
        keys.contains(LogicalKeyboardKey.metaLeft) ||
        keys.contains(LogicalKeyboardKey.metaRight);
  }

  void _openBeside({bool fromPointer = false}) {
    _previewTimer?.cancel();
    _previewPending = false;
    _removePreview();
    // The browser opens a tab on a middle or modified click by itself, and
    // opening a second one is not a second intention.
    // A pointer click on the anchor is cancelled by the interceptor, because
    // the anchor under the mouse may be another link's, so a pointer opens
    // it here.
    if (DVLinkOpener.browserFollowsAnchors && !fromPointer) return;
    final String destination = _href;
    final void Function(String)? override = widget.openInNewTab;
    if (override != null) {
      override(destination);
    } else {
      DVLinkOpener.open(destination, newTab: true);
    }
  }

  /// Counts following this link, with the visitor's consent: its name, the
  /// page and where it goes (see `dartvel.analytics.interactions`).
  void _count() {
    final String? label = widget.semanticLabel?.trim();
    dvInteractionTapped(
      name: label != null && label.isNotEmpty
          ? label
          : dvTooltipWithin(context) ?? dvDeriveLabel(widget.child),
      destination: widget.externalUrl ?? _href,
      track: widget.track,
      untracked: !widget.tracked,
    );
  }

  void _activate({bool fromPointer = false}) {
    if (!widget.enabled) return;
    _count();
    _previewTimer?.cancel();
    _previewPending = false;
    _removePreview();
    // A route another host of dartvel.hosts owns is that host's page: left
    // for, in this tab, as a link off the site is, never routed here.
    if (widget.target == DVLinkTarget.newTab) {
      // Asked for a tab. Where the browser follows anchors, Enter and a screen
      // reader reach the anchor, which the interceptor marked target=_blank.
      if (DVLinkOpener.browserFollowsAnchors && !fromPointer) return;
      final void Function(String)? override = widget.openInNewTab;
      if (override != null) {
        override(_href);
      } else {
        DVLinkOpener.open(_href, newTab: true);
      }
      return;
    }
    final String? external =
        widget.externalUrl ?? (dvIsOtherOrigin(_href) ? _href : null);
    if (external != null) {
      // Opened, never routed. The router has no route for another origin.
      //
      // Where the browser follows anchors it has already opened this one, and
      // the interceptor marked it to open beside rather than instead of the
      // page. Opening it here too would send the reader's own tab after it.
      // A pointer's click on the anchor is cancelled, so a pointer opens it
      // here.
      if (DVLinkOpener.browserFollowsAnchors && !fromPointer) return;
      DVLinkOpener.open(external);
      return;
    }
    if (_wantsNewTab) {
      _openBeside(fromPointer: fromPointer);
      return;
    }
    DV.Navigation.navigate(widget.to);
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!widget.enabled) return;
    // A middle click is the reflex that costs nothing on a real site and does
    // nothing on a Flutter one. It is handled on the down event because a
    // middle button never produces a tap.
    if (event.buttons == kMiddleMouseButton) {
      _count();
      _openBeside(fromPointer: true);
      return;
    }
    // A right-click: the page's menu opens over it, and asks what it was on.
    if (event.buttons == kSecondaryMouseButton) {
      final String link = _href;
      DVPressedLinkTarget.press(link, event.position);
      // A menu, not a preview: the pointer is still over the link.
      _previewTimer?.cancel();
      _previewPending = false;
      _removePreview();
      // With no page menu above to ask -- the 404 page, a page with
      // selection off -- the link opens the menu itself, or a right-click
      // shows nothing: the browser's own menu is off so Flutter's can show.
      if (!DVLinkMenuScope.covers(context)) {
        dvShowLinkMenu(context, link, event.position);
      }
      return;
    }
    // A mouse's primary button follows the link on the press. A click is two
    // events a hundred-odd milliseconds apart, and a link that waits for the
    // second spends that time doing nothing; NextFaster navigates on
    // mousedown for exactly that reason.
    //
    // A mouse only. A finger that lands on a link is as often starting a
    // scroll as choosing the link, so touch still waits for the tap -- which
    // is why the GestureDetector below does not listen to the mouse at all.
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons == kPrimaryMouseButton) {
      if (_wantsNewTab) {
        _count();
        _openBeside(fromPointer: true);
        return;
      }
      // On the web this link is also an anchor, and the browser will send a
      // click when the button comes up. The record lets the interceptor know
      // that click has already been followed.
      if (widget.externalUrl == null) {
        DVPressedLink.record(_href);
      }
      _activate(fromPointer: true);
    }
  }

  /// Whether this link sits in a run of text: a widget placed in a paragraph
  /// (a WidgetSpan), whose paragraph is then above it in the render tree.
  static bool _inSentence(BuildContext context) =>
      context.findAncestorRenderObjectOfType<RenderParagraph>() != null;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // A screen reader should hear a link and its destination, not a piece
      // of tappable text.
      link: true,
      // A node of its own. Flutter merges what is not a container into its
      // parent's node when nothing conflicts, and plain paragraphs conflict
      // with nothing: a link directly in a page body took the page's text
      // as its name, and on the web its <a> covered the page (Tori and
      // Learnacer, Dartvel 3.47.7).
      //
      // Except inside a sentence (a WidgetSpan of a Text.rich). A paragraph
      // with placeholders reads its text and what they say as one node in
      // reading order, but a placeholder that is a node of its own is left
      // out of that order and put after all of the paragraph's text: "on
      // Our work." was read, and server-rendered, as "on ." then "Our
      // work" (sigmadev.digital on main after 3.47.8). There the link is
      // read in its place, as part of its sentence. Two links in one
      // sentence cannot both merge (two links never share a node); a
      // DVWidgetSpan keeps each of them in place (widget_span.dart).
      container: !_inSentence(context),
      // A link a module contributed to a slot (DVModuleLink) says whose it is,
      // so the captured page can drop it while the module is switched off.
      // A link to another site that asked for this tab says so, so the
      // server-rendered page does not open it beside (semantic_html.dart).
      identifier: switch (dvModuleOfTarget(widget.to)) {
        final String module => dvModuleSemanticsIdentifier(module),
        null => widget.externalUrl != null && widget.target == DVLinkTarget.sameTab
            ? dvSameTabSemanticsIdentifier
            : null,
      },
      linkUrl: Uri.tryParse(_href),
      label: widget.semanticLabel,
      // An explicit label replaces the child's text rather than being read
      // before it. Without this a screen reader announces both -- "Read more
      // about pricing, Read more" -- which is worse than the bare label the
      // caller was trying to improve on. So the child's own semantics are
      // excluded below, around the child alone.
      //
      // Not here with excludeSemantics: that also dropped the focus widget's
      // focusable and focused flags, and on the web the engine moves DOM
      // focus to a node only when it says it is focused. Tab visibly reached
      // each labelled menu link while document.activeElement and the
      // accessibility tree stayed on the control before it, so a screen
      // reader announced nothing (the CRM twin's menu, 22 Dec 2026).
      //
      // The tap is declared here for a labelled link, and the gesture
      // detector below is kept out of the tree, so there is one tap action.
      onTap: widget.semanticLabel != null && widget.enabled ? _activate : null,
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: _enter,
        onExit: _exit,
        child: Listener(
          onPointerDown: _onPointerDown,
          // FocusableActionDetector rather than InkWell. InkWell gives focus,
          // Enter/Space and a focus ring, and also requires a Material
          // ancestor — which a link, being a primitive, cannot demand of the
          // tree it is dropped into. It threw "No Material widget found" on
          // every page built without a Scaffold; the widget suite missed it
          // by wrapping each subject in one.
          //
          // FocusableActionDetector is the same behaviour from the widgets
          // layer: focus, hover, and an Actions map that Enter and Space
          // already dispatch ActivateIntent into.
          child: FocusableActionDetector(
            enabled: widget.enabled,
            focusNode: _focusNode,
            autofocus: widget.autofocus,
            mouseCursor: widget.enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onShowFocusHighlight: (bool value) {
              if (value != _focused && mounted) {
                setState(() => _focused = value);
                // A keyboard reader resting on a link gets its card as a
                // pointer does, after the same wait; moving on takes it away.
                if (value) {
                  _schedulePreview();
                } else {
                  _previewTimer?.cancel();
                  _previewPending = false;
                  _removePreview();
                }
              }
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (ActivateIntent intent) {
                  _activate();
                  return null;
                },
              ),
            },
            child: GestureDetector(
              behavior: .opaque,
              excludeFromSemantics: widget.semanticLabel != null,
              // Everything but the mouse. Its primary button is handled on the
              // press, above, and a release that also counted as a tap would
              // follow the link twice whenever the link outlives the
              // navigation -- a header link, the commonest kind. Keyboard and
              // screen-reader activation do not come through here as pointer
              // events and are unaffected.
              supportedDevices: const <PointerDeviceKind>{
                PointerDeviceKind.touch,
                PointerDeviceKind.stylus,
                PointerDeviceKind.invertedStylus,
                PointerDeviceKind.trackpad,
                PointerDeviceKind.unknown,
              },
              onTap: widget.enabled ? () => _activate(fromPointer: true) : null,
              onLongPress: widget.enabled ? _showPreview : null,
              child: DecoratedBox(
                // Focus nobody can see is focus nobody can follow. Drawn here
                // rather than taken from InkWell's focusColor, and from the
                // theme's own colour so it reads in light and dark.
                decoration: BoxDecoration(
                  color: _focused ? Theme.of(context).focusColor : null,
                  borderRadius: .circular(4),
                ),
                // Text in a selectable page sets the text cursor on itself, and
                // the innermost cursor wins: a link's own words showed the
                // I-beam over the hand ("Verify on Credly", 13 Nov 2026).
                child: DefaultSelectionStyle.merge(
                  mouseCursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
                  child: Padding(
                    padding: widget.padding,
                    child: widget.semanticLabel == null
                        ? widget.child
                        : ExcludeSemantics(child: widget.child),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The floating card showing where a link goes.
class _DVLinkPreviewCard extends StatelessWidget {
  const _DVLinkPreviewCard({
    required this.anchor,
    required this.path,
    required this.child,
    required this.cardKey,
    required this.custom,
    this.summary = false,
  });

  final Rect anchor;
  final String path;
  final Widget child;
  final GlobalKey cardKey;
  final bool custom;

  /// A summary card ([DVLinkSummaryPreview]) rather than a page: as tall as
  /// what it says, which changes when the destination's details arrive, so
  /// it is placed after it is measured.
  final bool summary;

  static const Size _size = Size(340, 240);

  @override
  Widget build(BuildContext context) {
    if (summary) return _summary(context);
    return _page(context);
  }

  Widget _summary(BuildContext context) {
    final media = MediaQuery.of(context);
    final EdgeInsets edges = media.padding +
        EdgeInsets.only(bottom: media.viewInsets.bottom) +
        const EdgeInsets.all(8);
    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _SummaryCardPlacement(anchor: anchor, edges: edges),
        child: IgnorePointer(
          // Same as a page card: a picture of a destination, not a control,
          // and not read into the middle of the page by a screen reader. The
          // link itself carries the name and the address.
          child: ExcludeSemantics(
            child: Material(
              key: cardKey,
              elevation: 12,
              borderRadius: .circular(12),
              clipBehavior: .antiAlias,
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _page(BuildContext context) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final safe = media.padding;
    final leftEdge = safe.left + 8;
    final topEdge = safe.top + 8;
    final rightEdge = screen.width - safe.right - 8;
    final bottomEdge =
        screen.height - safe.bottom - media.viewInsets.bottom - 8;
    final size = Size(
      _size.width.clamp(
        0.0,
        (rightEdge - leftEdge).clamp(0.0, double.infinity),
      ),
      _size.height.clamp(
        0.0,
        (bottomEdge - topEdge).clamp(0.0, double.infinity),
      ),
    );
    // Below the link where there is room, above it where there is not, and
    // never off the side.
    final below = anchor.bottom + 10;
    final top =
        (below + size.height > bottomEdge
                ? anchor.top - size.height - 10
                : below)
            .clamp(
              topEdge,
              (bottomEdge - size.height).clamp(topEdge, double.infinity),
            );
    final left = anchor.left.clamp(
      leftEdge,
      (rightEdge - size.width).clamp(leftEdge, double.infinity),
    );

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        ignoring: !custom,
        // It is a picture of a destination, not the destination. A stray tap
        // inside must not activate whatever it happens to be showing.
        // Nor may a screen reader read that picture into the middle of this
        // page. Said outright rather than left to IgnorePointer: on Flutter
        // 3.51 (main) the card's text reached the semantics tree, which it
        // did not on 3.47.
        child: ExcludeSemantics(
          excluding: !custom,
          child: Material(
            key: cardKey,
            elevation: 12,
            borderRadius: .circular(12),
            clipBehavior: .antiAlias,
            child: SizedBox.fromSize(
              size: size,
              child: custom
                  ? child
                  : Column(
                      crossAxisAlignment: .stretch,
                      children: <Widget>[
                        Expanded(
                          child: FittedBox(
                            fit: .cover,
                            alignment: .topLeft,
                            child: SizedBox(
                              width: 1200,
                              height: 850,
                              child: MediaQuery(
                                // The destination believes it has a full window, so
                                // it lays out the way it really would rather than
                                // collapsing into a card-sized shape.
                                data: MediaQuery.of(context)
                                    .copyWith(size: const Size(1200, 850)),
                                child: child,
                              ),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: Text(
                            path,
                            maxLines: 1,
                            overflow: .ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Places a summary card below its link where it fits, above it where it
/// does not, and never off the side.
class _SummaryCardPlacement extends SingleChildLayoutDelegate {
  _SummaryCardPlacement({required this.anchor, required this.edges});

  final Rect anchor;
  final EdgeInsets edges;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final double width = (constraints.maxWidth - edges.horizontal)
        .clamp(0.0, _DVLinkPreviewCard._size.width);
    final double height =
        (constraints.maxHeight - edges.vertical).clamp(0.0, double.infinity);
    return BoxConstraints(minWidth: width, maxWidth: width, maxHeight: height);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final double bottomEdge = size.height - edges.bottom;
    final double below = anchor.bottom + 10;
    final double top = (below + childSize.height > bottomEdge
            ? anchor.top - childSize.height - 10
            : below)
        .clamp(edges.top,
            (bottomEdge - childSize.height).clamp(edges.top, double.infinity));
    final double left = anchor.left.clamp(
        edges.left,
        (size.width - edges.right - childSize.width)
            .clamp(edges.left, double.infinity));
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_SummaryCardPlacement oldDelegate) =>
      anchor != oldDelegate.anchor || edges != oldDelegate.edges;
}

/// Opening a destination beside the current one.
///
/// On the web this is a new tab. Elsewhere there is nothing to open beside, so
/// the default does nothing rather than pretending — an app supplies its own
/// behaviour through [DVNavLink.openInNewTab] where it has one.
/// The link a right-click landed on, for the menu that opens over it.
///
/// A page's selection menu answered every right-click, so a link's own
/// actions were nowhere: the browser's menu has them and is off, so that
/// Flutter's can show at all. The menu asks here what was under the pointer.
abstract final class DVPressedLinkTarget {
  static String? _destination;
  static Offset? _where;

  /// How far the menu's corner may sit from the press and still be the menu
  /// that press opened.
  static const double _slack = 4;

  /// Records that [destination] was right-clicked at [where].
  static void press(String destination, Offset where) {
    _destination = destination;
    _where = where;
  }

  /// Where the link goes that a menu opening at [anchor] was clicked on, or
  /// null when that click was not on a link.
  ///
  /// Matched by position rather than by time: a menu belongs to one click,
  /// and a link pressed a moment ago must not put its address in the menu
  /// that a later click somewhere else opened.
  static String? at(Offset anchor) {
    final Offset? where = _where;
    if (where == null) return null;
    return (where - anchor).distance <= _slack ? _destination : null;
  }

  /// Forgets it: the menu closed, or the click was somewhere else.
  static void clear() {
    _destination = null;
    _where = null;
  }
}

/// Leaves this page for the host of `dartvel.hosts` that owns the internal
/// [location], when that is not the host the page was loaded from, and says
/// whether it did.
///
/// A mounted host shows only its mount, and the primary host is not where a
/// mounted route lives. Routing to such a location here would draw the page
/// under an address this host does not serve: a reload, a shared link and a
/// new tab would all be a 404 or a redirect. So it is opened, in this tab,
/// at its public URL. False without hosts, off the web, and for a route this
/// host owns, which the router shows.
bool dvLeaveForOwningHost(String location) {
  if (dvIsOtherOrigin(location)) return false;
  final String url = dvPublicLocation(location);
  if (!dvIsOtherOrigin(url)) return false;
  DVLinkOpener.open(url);
  return true;
}

class DVLinkOpener {
  const DVLinkOpener._();

  static void Function(String path, {bool newTab})? _opener;

  static bool _browserFollowsAnchors = false;

  /// Install the platform's way of doing it. Called by the generated router.
  ///
  /// [browserFollowsAnchors] says the platform activates the anchor in the
  /// semantics tree on the same click the widget sees, which is true on the
  /// web and false everywhere else. Where it is true the widget must not open
  /// the link as well: both went to the same address in the same tab, so two
  /// navigations looked like one, and it only became visible when either of
  /// them opened a tab.
  static void install(
    void Function(String path, {bool newTab}) opener, {
    bool browserFollowsAnchors = false,
  }) {
    _opener = opener;
    _browserFollowsAnchors = browserFollowsAnchors;
  }

  /// Whether the platform follows an anchor on its own.
  static bool get browserFollowsAnchors => _browserFollowsAnchors;

  /// Open [path], in this tab unless [newTab].
  ///
  /// The two are different intentions and were one function: following a
  /// footer link should replace the page, and a middle click should not.
  ///
  /// A running kiosk policy is asked first. This is the one funnel every
  /// external link goes through off the web, so a `routes.external` that is
  /// not consulted here is not enforced anywhere: the browser opens over the
  /// lobby display and the person in front of it has a machine. Nothing is
  /// thrown -- a link the kiosk does not offer should do nothing when it is
  /// tapped, which is what the policy asked for, and an exception out of a
  /// tap handler on an unattended display is a red screen nobody can clear.
  static void open(String path, {bool newTab = false}) {
    if (!dvKioskAllowsExternalUrl(path)) return;
    _opener?.call(path, newTab: newTab);
  }

  @visibleForTesting
  static void reset() {
    _opener = null;
    _browserFollowsAnchors = false;
  }
}

/// Route loaders, so a link can fetch what it points at.
///
/// Dartvel pages are deferred: each carries a `loadLibrary()` that fetches its
/// bundle on first navigation. Registering those here lets a link do it early,
/// which is the whole trick — the same work, moved to the moment the pointer
/// arrives rather than the moment the click lands.
class DVRoutePreloaders {
  const DVRoutePreloaders._();

  static final Map<String, Future<void> Function()> _loaders =
      <String, Future<void> Function()>{};

  /// Register the loader for a path. Called by the generated router.
  static void register(String path, Future<void> Function() loader) =>
      _loaders[path] = loader;

  /// The loader for a path, or null when nothing registered one.
  static Future<void> Function()? forPath(String path) => _loaders[path];

  /// Forget everything, for tests and for a router being replaced.
  static void clear() => _loaders.clear();

  @visibleForTesting
  static int get count => _loaders.length;
}

/// Builds a route's preview for the concrete [location] a link names, with the
/// [params] taken from it.
typedef DVLocationPreviewBuilder = Widget Function(
  BuildContext context,
  String location,
  Map<String, String> params,
);

/// Route builders, so a link can show what it points at.
///
/// Every route can have a preview. A route with parameters is registered by
/// its pattern (`/articles/:slug`) and previews any path it matches, with the
/// parameters in its [DartvelRouteState]. A guarded route is registered with
/// [registerGuarded] and previews only what is public about it -- its title
/// and that it needs signing in -- so hovering a link never shows a signed-out
/// reader what the guard protects.
class DVRoutePreviews {
  const DVRoutePreviews._();

  static final Map<String, WidgetBuilder> _builders = <String, WidgetBuilder>{};
  static final Map<String, DVLocationPreviewBuilder> _locationBuilders =
      <String, DVLocationPreviewBuilder>{};
  static final Map<String, String?> _guarded = <String, String?>{};

  /// Register the builder for a path or pattern. Called by the generated
  /// router.
  static void register(String path, WidgetBuilder builder) =>
      _builders[path] = builder;

  /// Register a builder for a pattern that is given the concrete location a
  /// link names and the parameters taken from it.
  static void registerForLocation(
    String pattern,
    DVLocationPreviewBuilder builder,
  ) => _locationBuilders[pattern] = builder;

  /// Mark a path or pattern as guarded: its preview is a card naming
  /// [title], never the page. Wins over any builder registered for it.
  static void registerGuarded(String path, {String? title}) =>
      _guarded[path] = title;

  /// The preview for a concrete [path], or null when no route answers it.
  static WidgetBuilder? forPath(String location) {
    // A link may carry a query; the route is the path.
    final String path = location.split('?').first.split('#').first;
    final String? pattern = _patternFor(path, <String>{
      ..._builders.keys,
      ..._locationBuilders.keys,
      ..._guarded.keys,
    });
    if (pattern == null) return null;
    if (_guarded.containsKey(pattern)) {
      final String? title = _guarded[pattern];
      return (BuildContext context) => DVGuardedRoutePreview(title: title);
    }
    final Map<String, String> params = _paramsFor(path, pattern);
    final DVLocationPreviewBuilder? forLocation = _locationBuilders[pattern];
    if (forLocation != null) {
      return (BuildContext context) => forLocation(context, location, params);
    }
    final WidgetBuilder builder = _builders[pattern]!;
    if (params.isEmpty) return builder;
    return (BuildContext context) => DartvelRouteState(
      params: params,
      query: const <String, String>{},
      child: Builder(builder: builder),
    );
  }

  /// The registered pattern that answers [path]: an exact path first, then
  /// the pattern with the most fixed segments.
  static String? _patternFor(String path, Set<String> patterns) {
    if (patterns.contains(path)) return path;
    String? best;
    int bestFixed = -1;
    for (final String pattern in patterns) {
      if (!_matches(path, pattern)) continue;
      final int fixed = _segments(pattern)
          .where(
            (String segment) =>
                !segment.startsWith(':') && !segment.startsWith('*'),
          )
          .length;
      if (fixed > bestFixed) {
        best = pattern;
        bestFixed = fixed;
      }
    }
    return best;
  }

  static List<String> _segments(String path) =>
      path.split('/').where((String segment) => segment.isNotEmpty).toList();

  static bool _matches(String path, String pattern) {
    final List<String> pathSegments = _segments(path);
    final List<String> patternSegments = _segments(pattern);
    for (int index = 0; index < patternSegments.length; index++) {
      final String segment = patternSegments[index];
      if (segment.startsWith('*')) return true;
      if (index >= pathSegments.length) return false;
      if (segment.startsWith(':')) continue;
      if (segment != pathSegments[index]) return false;
    }
    return pathSegments.length == patternSegments.length;
  }

  static Map<String, String> _paramsFor(String path, String pattern) {
    final List<String> pathSegments = _segments(path);
    final List<String> patternSegments = _segments(pattern);
    return <String, String>{
      for (
        int index = 0;
        index < patternSegments.length && index < pathSegments.length;
        index++
      )
        if (patternSegments[index].startsWith(':'))
          patternSegments[index].substring(1): Uri.decodeComponent(
            pathSegments[index],
          ),
    };
  }

  /// Forget everything, for tests and for a router being replaced.
  static void clear() {
    _builders.clear();
    _locationBuilders.clear();
    _guarded.clear();
  }

  @visibleForTesting
  static int get count => <String>{
    ..._builders.keys,
    ..._locationBuilders.keys,
    ..._guarded.keys,
  }.length;
}

/// The preview of a guarded route: its public title and that it needs
/// signing in. Nothing the guard protects is built.
class DVGuardedRoutePreview extends StatelessWidget {
  const DVGuardedRoutePreview({super.key, this.title});

  /// The route's public title, from its `@DVPage(title:)`, if it has one.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (title != null && title!.isNotEmpty)
            Text(title!, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.lock_outline, size: 16, color: theme.hintColor),
              const SizedBox(width: 6),
              Text(
                'Sign in to view this page.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The links [DVLinkPreload.visible] has found worth fetching, held while the
/// page scrolls and fetched one at a time once it has stopped.
///
/// A visitor still scrolling has not chosen anything, and each preload costs
/// the page's code module (fetched, compiled and instantiated on the main
/// thread), its document and its images. A list of 178 tool cards on
/// tools.sigmadev.digital started about 150 of them mid-scroll on a cold
/// visit, with one 833 ms freeze (13 Nov 2026). Any page scroll postpones the
/// queue by [dvLinkScrollSettle]; each link is checked again on its way out,
/// so one the visitor scrolled away from is left for when it returns.
abstract final class _VisiblePreloads {
  static final List<_DVNavLinkState> _queue = <_DVNavLinkState>[];
  static Timer? _settle;
  static bool _running = false;

  /// Links on screen anywhere in the app. When the last goes, so does every
  /// timer of the queue: nothing of it may outlive the page.
  static int _links = 0;

  // The wait for one preload and the gap after it, cancellable so the last
  // link leaving can end them.
  static Timer? _wait;
  static Completer<void>? _waiting;

  /// A preload that never answers must not hold up every link after it.
  static const Duration _patience = Duration(seconds: 10);

  static void attach() => _links++;

  static void detach(_DVNavLinkState link) {
    _queue.remove(link);
    _links--;
    if (_links <= 0) {
      _links = 0;
      _settle?.cancel();
      _settle = null;
      _endWait();
    }
  }

  static void _endWait() {
    _wait?.cancel();
    _wait = null;
    final Completer<void>? waiting = _waiting;
    _waiting = null;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }

  /// [work], or [limit], whichever ends first; or sooner if the last link
  /// leaves.
  static Future<void> _within(Duration limit, [Future<void>? work]) {
    final Completer<void> waiting = Completer<void>();
    _waiting = waiting;
    _wait = Timer(limit, _endWait);
    work?.whenComplete(() {
      if (identical(_waiting, waiting)) _endWait();
    });
    return waiting.future;
  }

  static void scrolled() {
    _settle?.cancel();
    _settle = Timer(dvLinkScrollSettle, () {
      _settle = null;
      unawaited(_drain());
    });
  }

  static void add(_DVNavLinkState link) {
    if (!_queue.contains(link)) _queue.add(link);
    unawaited(_drain());
  }

  static Future<void> _drain() async {
    if (_running || _settle != null) return;
    _running = true;
    try {
      while (_queue.isNotEmpty && _settle == null) {
        final _DVNavLinkState link = _queue.removeAt(0);
        if (!link.mounted || link._preloaded || !link._isOnScreen()) continue;
        await _within(_patience, link._preload());
        // A frame between one link's work and the next.
        if (_queue.isNotEmpty) await _within(const Duration(milliseconds: 16));
      }
    } finally {
      _running = false;
    }
  }
}
