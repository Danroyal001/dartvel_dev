part of 'windowing_native.dart';

/// One OS surface rendering one window's route.
abstract class DVWindowSurface {
  /// The window this surface presents.
  DVWindow get window;

  /// What the window renders.
  Widget get content;

  /// Puts the window fullscreen on [on], or wherever it is when [on] is null,
  /// or takes it out of fullscreen. False when the platform cannot do it on
  /// that display, so the caller can refuse rather than fill the wrong one.
  bool setFullscreen(bool fullscreen, {DVDisplay? on});

  /// Releases the OS window. Called when the window leaves the manager's list.
  void destroy();
}

/// Creates the surface for a window.
///
/// The seam exists so the reconciler can be tested without an engine: building
/// a real window controller in a headless test would reach Flutter's windowing
/// FFI and take the process with it.
abstract class DVWindowSurfaceFactory {
  /// Builds the surface for [window], rendering [content].
  DVWindowSurface create(DVWindow window, Widget content);
}

/// Keeps the live OS surfaces in step with [DVWindowManager]'s window list.
///
/// Two rules carry the weight here, and both were measured rather than
/// assumed — see `docs/proposals/2026-09-multiwindow-stable-probe.md`.
///
/// **Nothing is created before the first frame.** Building a window controller
/// while the engine is still coming up does not throw; it ends the process
/// with an X `BadAccess`, on Flutter master even for a single window. Windows
/// asked for early are held until [markFirstFrame] and created then, so no
/// application can get the timing wrong by calling `open()` from `main`.
///
/// **A degraded window never gets a surface.** `DVWindowManager.open` always
/// presents the route, navigating to it when a window cannot be created. A
/// surface for that window would present the same route twice.
///
/// **A closed window is destroyed after its last frame, not before.** The
/// surface leaves [live] at once, so its content leaves the widget tree on the
/// next build, but the OS window is destroyed only once the engine has
/// rastered a frame built after that (the [rasterFence]). Destroying it in the
/// same turn raced the raster thread: Flutter's Linux embedder clears the
/// view renderer's frame mutex when GTK disposes the view, while the raster
/// thread can still hold it presenting the view's last frame, and
/// `g_mutex_clear() called on uninitialised or locked mutex` ends the process
/// (flutter/flutter#196679; closing the projector repeatedly in Media-Bits'
/// test rig). The embedder is Google's prebuilt library, so the window layer
/// is where this is avoided; the raster thread is a single queue, so a frame
/// rastered after the removal means every earlier present has finished.
class DVWindowSurfaces {
  DVWindowSurfaces({
    required DVWindowSurfaceFactory factory,
    required Widget Function(DVWindow window) contentFor,
    Future<void> Function()? rasterFence,
    this.closeTimeout = const Duration(seconds: 1),
  })  : _factory = factory,
        _contentFor = contentFor,
        _rasterFence = rasterFence ?? dvRasterFence;

  final DVWindowSurfaceFactory _factory;
  final Widget Function(DVWindow window) _contentFor;
  final Future<void> Function() _rasterFence;

  /// The longest a closed window waits for the fence before it is destroyed
  /// anyway, so a frame that never comes cannot keep a window on screen.
  final Duration closeTimeout;

  /// Closed surfaces whose OS window is waiting for its last frame.
  final List<DVWindowSurface> _closing = <DVWindowSurface>[];
  final List<Future<void>> _closings = <Future<void>>[];

  /// Completes when every window closed so far has been destroyed.
  Future<void> get settled async {
    while (_closings.isNotEmpty) {
      await Future.wait(List<Future<void>>.of(_closings));
    }
  }

  final List<DVWindowSurface> _live = <DVWindowSurface>[];
  List<DVWindow> _pending = <DVWindow>[];
  bool _firstFrame = false;

  /// The surfaces currently presenting, in the order their windows opened.
  List<DVWindowSurface> get live => List<DVWindowSurface>.unmodifiable(_live);

  /// Whether the first frame has rendered and windows may now be created.
  bool get isReady => _firstFrame;

  /// Records that the first frame has rendered, and creates whatever was
  /// asked for before it.
  void markFirstFrame() {
    if (_firstFrame) return;
    _firstFrame = true;
    final pending = _pending;
    _pending = <DVWindow>[];
    sync(pending);
  }

  /// Reconciles against [windows], creating and destroying surfaces so the
  /// live set matches.
  ///
  /// Safe to call on every rebuild: a window that already has a surface keeps
  /// the one it has rather than being recreated, because recreating it would
  /// flash the projector black mid-service.
  void sync(List<DVWindow> windows) {
    final wanted = windows.where((w) => !w.isVirtual).toList(growable: false);

    if (!_firstFrame) {
      _pending = wanted;
      return;
    }

    for (final surface in _live.toList()) {
      if (!wanted.contains(surface.window)) {
        _live.remove(surface);
        _close(surface);
      }
    }

    for (final window in wanted) {
      if (_live.any((s) => identical(s.window, window))) continue;
      _live.add(_factory.create(window, _contentFor(window)));
    }
  }

  /// Takes [surface] out of play and destroys its OS window after the next
  /// frame. The fence starts now, before the rebuild that drops the content,
  /// so the frame it waits for is built without it.
  void _close(DVWindowSurface surface) {
    _closing.add(surface);
    late final Future<void> closing;
    closing = Future<void>.sync(_rasterFence)
        .timeout(closeTimeout, onTimeout: () {})
        .catchError((Object _) {})
        .whenComplete(() {
      if (_closing.remove(surface)) surface.destroy();
      _closings.remove(closing);
    });
    _closings.add(closing);
  }

  /// The surface presenting the window with [nativeId], if one exists yet.
  DVWindowSurface? forNativeId(String? nativeId) {
    if (nativeId == null) return null;
    for (final surface in _live) {
      if (surface.window.nativeId == nativeId) return surface;
    }
    return null;
  }

  /// Destroys every surface. For teardown and for tests.
  void dispose() {
    for (final surface in _live) {
      surface.destroy();
    }
    _live.clear();
    // The process is ending: nothing renders any more, so there is no frame
    // to wait for.
    for (final surface in List<DVWindowSurface>.of(_closing)) {
      _closing.remove(surface);
      surface.destroy();
    }
    _pending = <DVWindow>[];
  }
}

/// Completes once the engine has rastered a frame whose build began after
/// this call.
///
/// Rastering is one queue, so when that frame is done every earlier present,
/// the one of a view that was just taken out of the tree included, is done
/// too. Frame timings are reported in batches, so this takes up to about a
/// tenth of a second. A frame is asked for, so it completes on an idle app.
Future<void> dvRasterFence() {
  final binding = SchedulerBinding.instance;
  // Timeline.now and FrameTiming's stamps are the same monotonic clock.
  final int since = Timeline.now;
  final done = Completer<void>();
  late final TimingsCallback callback;
  callback = (List<FrameTiming> timings) {
    for (final timing in timings) {
      if (timing.timestampInMicroseconds(FramePhase.buildStart) >= since) {
        binding.removeTimingsCallback(callback);
        if (!done.isCompleted) done.complete();
        return;
      }
    }
  };
  binding.addTimingsCallback(callback);
  binding.scheduleFrame();
  return done.future.whenComplete(() => binding.removeTimingsCallback(callback));
}

/// What a surface that can be placed on a display and read back offers, beyond
/// [DVWindowSurface]. A separate interface so a surface that never learned to
/// (a test's, a platform's without the calls) is still a surface.
abstract class DVPlaceableSurface {
  /// Moves the window onto [display], leaving it as large as it was. False
  /// where the platform cannot.
  bool moveTo(DVDisplay display);

  /// Where the window is on the virtual desktop, in physical pixels, and
  /// whether it is full screen; null where the platform cannot say.
  ({Rect rect, bool fullscreen})? get nativeBounds;
}
