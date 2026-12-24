/// The opt-in "To the bottom / Back to top" button for long pages.
///
/// dartvel.dev had it as a component of its own, so other Dartvel sites did
/// not (owner, 13 Nov 2026). An app turns it on with an attribute, not by
/// nesting a widget: `@DVFunctionalWidget(pageScrollToTop: true)`, or
/// `pageScrollToTop: true` on a DVClassWidget or DartvelLayout. [DVPageScrollFrame]
/// is what generated code and those classes put round the page; the button
/// takes the app theme's colours, light and dark.
library;

import 'dart:math' as math;

import 'package:dartvel_core/dartvel.dart' show DVOffSwitches;
import 'package:material_ui/material_ui.dart';

import '../accessibility/reduced_motion.dart';
import 'page_viewport.dart' show DVPageViewportScope, DVPageViewportState;

/// Gives the page inside it a scroll controller of its own, and a round
/// button at the bottom right that jumps to the bottom, or back to the top
/// once the reader is there.
///
/// The page's main scroll view picks the controller up as its
/// PrimaryScrollController on every platform, desktop web included, where
/// Flutter would otherwise leave that to mobile. Scroll views that are not
/// the page (a sidebar) say `primary: false`. A page shorter than
/// [minimumScroll] of scrolling gets no button: it would only cover it.
class DVPageScrollFrame extends StatefulWidget {
  const DVPageScrollFrame({super.key, required this.child, this.minimumScroll = 400});

  final Widget child;

  /// How far a page must scroll before the button is worth showing.
  final double minimumScroll;

  @override
  State<DVPageScrollFrame> createState() => _DVPageScrollFrameState();
}

class _DVPageScrollFrameState extends State<DVPageScrollFrame> {
  final ScrollController _controller = ScrollController();

  /// Whether the server turned the button off (DARTVEL_OFF=page-scroll-button).
  bool get _switchedOff => DVOffSwitches.current.isOff(DVOffSwitches.pageScrollButton);

  /// The page shell this frame hands its button to, when there is one.
  DVPageViewportState? _host;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // DARTVEL_OFF=page-scroll-button: no button and no tap target.
    if (_switchedOff) return;
    final DVPageViewportState? host = DVPageViewportScope.maybeOf(context);
    if (identical(host, _host)) return;
    _host?.removeJumpFrame(_controller);
    _host = host?..addJumpFrame(_controller);
  }

  @override
  void dispose() {
    _host?.removeJumpFrame(_controller);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_switchedOff) return widget.child;
    final Widget primary = PrimaryScrollController(
      controller: _controller,
      automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
      child: widget.child,
    );
    // Inside a page shell the shell draws the button, outside its scroll
    // view: the page may be one the shell scrolls, where a button inside
    // would scroll away with it.
    if (_host != null) return primary;
    return NotificationListener<ScrollMetricsNotification>(
      // A page that grows as it loads changes how far there is to go without
      // scrolling, which the controller alone does not report.
      onNotification: (ScrollMetricsNotification _) {
        setState(() {});
        return false;
      },
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: primary),
          Positioned.fill(
            child: ListenableBuilder(
              listenable: _controller,
              builder: (BuildContext context, Widget? _) {
                final ScrollPosition? position = _controller.positions.length == 1 ? _controller.position : null;
                return DVPageJumpCorner(
                  position: position,
                  child: position == null
                      ? const SizedBox.shrink()
                      : DVPageJumpButton.forPosition(position, minimumScroll: widget.minimumScroll),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Places the jump button at the bottom right of the scroll view it moves,
/// 20 points in, and above the safe area: filling the area the button floats
/// over, it lets every tap outside the button through.
///
/// It used to sit 20 points from the bottom right of the window, so on a
/// phone it covered the last tab of an app's bottom navigation bar and sat in
/// the home indicator's gesture area (owner, 23 Dec 2026). The bottom of the
/// page's scroll view is above any bar the page has below it -- a Scaffold's
/// bottomNavigationBar, a tab bar in a Column -- in every app, with nothing
/// for the app to say. A bar drawn over the scroll view (`extendBody`) gives
/// the view a bottom padding instead, and so does the safe area; a bar below
/// the view already stands clear of the safe area, so the larger of the two
/// counts, not their sum.
///
/// Measured from the last frame's layout, which is the current one by the
/// time the button shows (a page has no button until it has been laid out),
/// and checked again after every frame it is rebuilt in.
class DVPageJumpCorner extends StatefulWidget {
  const DVPageJumpCorner({super.key, required this.position, required this.child});

  /// The scroll view the button moves, or null while there is none.
  final ScrollPosition? position;

  final Widget child;

  /// How far in from the corner the button sits.
  static const double margin = 20;

  @override
  State<DVPageJumpCorner> createState() => _DVPageJumpCornerState();
}

class _DVPageJumpCornerState extends State<DVPageJumpCorner> {
  /// How far above the bottom and in from the right of this area the scroll
  /// view's usable corner is, as last measured.
  EdgeInsets? _inset;
  bool _checkPending = false;

  /// The scroll view's usable corner, or null when it has not been laid out.
  EdgeInsets? _measure() {
    final BuildContext? scrollContext = widget.position?.context.notificationContext;
    final RenderObject? view = scrollContext?.findRenderObject();
    final RenderBox? area = context.findAncestorRenderObjectOfType<RenderBox>();
    if (scrollContext == null || view is! RenderBox || area == null) return null;
    if (!view.attached || !area.attached || !view.hasSize || !area.hasSize) return null;
    final double viewBottom = view.localToGlobal(view.size.bottomRight(Offset.zero)).dy;
    final double areaBottom = area.localToGlobal(area.size.bottomRight(Offset.zero)).dy;
    // Read without depending on it: the scroll view's own MediaQuery, whose
    // bottom padding is the safe area, or a bar drawn over the view.
    final EdgeInsets padding =
        scrollContext.getInheritedWidgetOfExactType<MediaQuery>()?.data.padding ?? EdgeInsets.zero;
    return EdgeInsets.only(
      right: MediaQuery.paddingOf(context).right,
      bottom: math.max(areaBottom - viewBottom, padding.bottom).clamp(0.0, double.infinity),
    );
  }

  static bool _same(EdgeInsets a, EdgeInsets b) =>
      (a.right - b.right).abs() < 0.5 && (a.bottom - b.bottom).abs() < 0.5;

  /// A bar that comes or goes, a turned phone or a page that moved into a new
  /// scroll view changes the corner after this build: look again once laid out.
  void _checkAfterFrame() {
    if (_checkPending) return;
    _checkPending = true;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      _checkPending = false;
      if (!mounted) return;
      final EdgeInsets? measured = _measure();
      final EdgeInsets? shown = _inset;
      if (measured != null && (shown == null || !_same(measured, shown))) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    // The window's safe area until the scroll view can be measured. Depending
    // on it also rebuilds this when the window turns or resizes.
    final EdgeInsets window = MediaQuery.paddingOf(context);
    final EdgeInsets inset = _measure() ?? _inset ?? EdgeInsets.only(right: window.right, bottom: window.bottom);
    _inset = inset;
    _checkAfterFrame();
    return Stack(
      children: <Widget>[
        Positioned(
          right: DVPageJumpCorner.margin + inset.right,
          bottom: DVPageJumpCorner.margin + inset.bottom,
          child: widget.child,
        ),
      ],
    );
  }
}

/// The round button itself, for [position]: nothing while the page is
/// shorter than [minimumScroll] of scrolling, "To the bottom" until the
/// reader is there, then "Back to top".
class DVPageJumpButton extends StatelessWidget {
  const DVPageJumpButton._({required this.toTop, required this.onTap});

  static Widget forPosition(ScrollPosition position, {double minimumScroll = 400}) {
    if (!position.hasContentDimensions || position.maxScrollExtent < minimumScroll) {
      return const SizedBox.shrink();
    }
    final bool atBottom = position.pixels >= position.maxScrollExtent - _slack;
    return Builder(
      builder: (BuildContext context) => DVPageJumpButton._(
        toTop: atBottom,
        onTap: () {
          final double target = atBottom ? 0 : position.maxScrollExtent;
          if (dvReducedMotion(context)) {
            position.jumpTo(target);
          } else {
            position.animateTo(target, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
          }
        },
      ),
    );
  }

  /// Within this of the bottom counts as there.
  static const double _slack = 24;

  final bool toTop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colours = Theme.of(context).colorScheme;
    final String label = toTop ? 'Back to top' : 'To the bottom';
    return Tooltip(
      message: label,
      // The Semantics below names the button; Tooltip would publish the same
      // message again and a screen reader would read the name twice.
      excludeFromSemantics: true,
      // A node of its own (container): without it Flutter merges the name,
      // the role and the tap up into the nearest node above, which here is the
      // page shell spanning the window, and that node took every click on the
      // page (sigmadev.digital, 3.47.11 to 3.47.13: a click on the logo
      // scrolled to the bottom, the next back to the top).
      child: Semantics(
        container: true,
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          key: const ValueKey<String>('dv-page-scroll'),
          color: colours.surface,
          shape: CircleBorder(side: BorderSide(color: colours.outlineVariant)),
          elevation: 3,
          child: InkWell(
            customBorder: const CircleBorder(),
            mouseCursor: SystemMouseCursors.click,
            onTap: onTap,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(toTop ? Icons.arrow_upward : Icons.arrow_downward, size: 20, color: colours.onSurface),
            ),
          ),
        ),
      ),
    );
  }
}
