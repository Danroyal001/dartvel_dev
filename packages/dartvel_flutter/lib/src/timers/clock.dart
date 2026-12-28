/// `DVClock`: the time of day as a page shows it.
///
/// A web build captures each page once, in Chrome, and the web-server binary
/// serves that capture as the page's server-rendered document
/// (`dartvel.web.ssrFirst`). Anything a page draws from `DateTime.now()` --
/// a lock-screen clock, "good evening", a night wallpaper -- is drawn at the
/// moment of the build and served for as long as that build is live, while
/// the visitor's app draws its own moment. The two disagree at the handover:
/// Wahala's welcome page was captured at 21:40 with the night wallpaper and
/// handed over to a midday app (a 16.6 % handover pixel diff, 27 Dec 2026).
///
/// [DVClock.now] is the same instant, [DVClock.renderInstant], in the
/// build's capture and in the frame the app hands over in, so the document
/// and the app agree; it is the real time once the app has taken over. Off
/// the web, where there is no document to match, it is the real time from
/// the first frame. [DVClockBuilder] rebuilds what depends on it when it
/// goes live, and on every tick after.
///
/// What a page lays out from the time (a wallpaper, a sentence that can wrap
/// differently) should not come from the clock at all on a server-rendered
/// page: going live after the handover would move or recolour it in front of
/// the visitor. Use the clock for what changes in place -- the digits, the
/// date -- and the theme or the page's own data for the rest.
library dartvel_flutter.timers.clock;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../lists/capture_flag_stub.dart' if (dart.library.js_interop) '../lists/capture_flag_web.dart';
import '../routing/first_frame_gate.dart' show dvFirstFrameShown, dvFirstFrameWasShown;

/// The time of day for what a page shows.
final class DVClock {
  DVClock._();

  /// What [now] is until the app has taken over from the server-rendered
  /// document, and always in the build's capture. Fixed, so two builds of
  /// the same code capture the same page and a build diffs cleanly against
  /// the live site: 1 January 2026, 08:41 UTC.
  static final DateTime renderInstant = DateTime.utc(2026, 1, 1, 8, 41);

  /// Where the real time comes from. Tests set it.
  @visibleForTesting
  static DateTime Function() source = DateTime.now;

  /// True while the build's capture reads the page (`window.__dvCapture`):
  /// the clock never goes live there. Tests set it.
  @visibleForTesting
  static bool capturing = dvCaptureRequested();

  static bool _live = false;
  static bool _waiting = false;
  static final ValueNotifier<bool> _changes = ValueNotifier<bool>(false);

  /// Whether [now] is the real time.
  static bool get live {
    if (_live) return true;
    if (capturing) return false;
    if (dvFirstFrameWasShown) return _live = true;
    _waitForHandover();
    return false;
  }

  /// The time: [renderInstant] until the app has taken over from the
  /// document (and in the capture), then the real time.
  static DateTime now() => live ? source() : renderInstant;

  /// Notifies once, when [now] becomes the real time.
  static Listenable get changes => _changes;

  static void _waitForHandover() {
    if (_waiting) return;
    _waiting = true;
    unawaited(dvFirstFrameShown().then((_) {
      if (capturing || _live) return;
      _live = true;
      _changes.value = true;
    }));
  }

  /// Forgets that the clock went live, between tests.
  @visibleForTesting
  static void resetForTest() {
    _live = false;
    _waiting = false;
    _changes.value = false;
    source = DateTime.now;
    capturing = false;
  }
}

/// Builds what depends on the time of day from [DVClock.now]: rebuilt when
/// the clock goes live after the handover, and on every [tick] after that,
/// on the boundary (a minute's tick lands on the minute).
class DVClockBuilder extends StatefulWidget {
  const DVClockBuilder({super.key, required this.builder, this.tick});

  /// Builds the time-dependent part from the time.
  final Widget Function(BuildContext context, DateTime now) builder;

  /// How often a live clock rebuilds; null builds once per state.
  final Duration? tick;

  @override
  State<DVClockBuilder> createState() => _DVClockBuilderState();
}

class _DVClockBuilderState extends State<DVClockBuilder> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    DVClock.changes.addListener(_onLive);
    if (DVClock.live) _schedule();
  }

  @override
  void didUpdateWidget(DVClockBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tick != widget.tick) {
      _timer?.cancel();
      _timer = null;
      if (DVClock.live) _schedule();
    }
  }

  void _onLive() {
    if (!mounted) return;
    setState(() {});
    _schedule();
  }

  void _schedule() {
    final Duration? tick = widget.tick;
    if (tick == null || tick <= Duration.zero) return;
    final int period = tick.inMicroseconds;
    final int into = DVClock.now().microsecondsSinceEpoch % period;
    _timer?.cancel();
    _timer = Timer(Duration(microseconds: period - into), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    DVClock.changes.removeListener(_onLive);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DVClock.now());
}
