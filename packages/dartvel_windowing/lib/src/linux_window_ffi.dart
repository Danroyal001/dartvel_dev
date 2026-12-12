part of 'windowing_native.dart';

// GdkRectangle: four ints, logical (unscaled) pixels.
final class _GdkRectangle extends ffi.Struct {
  @ffi.Int32()
  external int x;
  @ffi.Int32()
  external int y;
  @ffi.Int32()
  external int width;
  @ffi.Int32()
  external int height;
}

/// Puts a GTK toplevel on a chosen display, and fullscreens it there.
///
/// Flutter's `WindowController.setFullscreen(display:)` ignores the
/// display on Linux (its own TODO says so) and calls plain
/// `gtk_window_fullscreen`, which fullscreens the window on whichever monitor
/// the window manager happened to place it on. For a projector output that is
/// the operator's own screen, in front of the room. So the window is moved onto
/// the display first and then fullscreened with
/// `gtk_window_fullscreen_on_monitor`, which sets `_NET_WM_FULLSCREEN_MONITORS`
/// for a window manager that honours it and is a plain fullscreen on the
/// monitor the window is now on for one that does not.
///
/// The display is matched to a GDK monitor by its origin: `window.displays`
/// reports XRandR monitors in X pixels, GDK reports the same monitors in
/// logical pixels with a scale factor, and the origin times the scale is the
/// one thing both agree on without trusting that the two lists are in the
/// same order.
class _DVLinuxWindows {
  const _DVLinuxWindows._();

  static ffi.DynamicLibrary? _gtk;

  static ffi.DynamicLibrary? _load() {
    if (_gtk != null) return _gtk;
    try {
      // The process already has GTK loaded (the runner is a GTK app), so this
      // resolves to the same copy rather than loading a second one.
      _gtk = ffi.DynamicLibrary.open('libgtk-3.so.0');
    } on ArgumentError {
      _gtk = null;
    }
    return _gtk;
  }

  /// The GDK monitor index showing [target], or null when none does.
  static int? monitorIndexFor(ffi.Pointer<ffi.Void> window, DVDisplay target) {
    final gtk = _load();
    if (gtk == null || window == ffi.nullptr) return null;
    final getDisplay = gtk.lookupFunction<
        ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>),
        ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>)>(
      'gtk_widget_get_display',
    );
    final monitorCount = gtk.lookupFunction<
        ffi.Int32 Function(ffi.Pointer<ffi.Void>),
        int Function(ffi.Pointer<ffi.Void>)>('gdk_display_get_n_monitors');
    final monitorAt = gtk.lookupFunction<
        ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>, ffi.Int32),
        ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>, int)>(
      'gdk_display_get_monitor',
    );
    final geometryOf = gtk.lookupFunction<
        ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Pointer<_GdkRectangle>),
        void Function(ffi.Pointer<ffi.Void>, ffi.Pointer<_GdkRectangle>)>(
      'gdk_monitor_get_geometry',
    );
    final scaleOf = gtk.lookupFunction<
        ffi.Int32 Function(ffi.Pointer<ffi.Void>),
        int Function(ffi.Pointer<ffi.Void>)>('gdk_monitor_get_scale_factor');

    final display = getDisplay(window);
    if (display == ffi.nullptr) return null;
    final rect = ffi.calloc<_GdkRectangle>();
    try {
      final count = monitorCount(display);
      for (var index = 0; index < count; index++) {
        final monitor = monitorAt(display, index);
        if (monitor == ffi.nullptr) continue;
        geometryOf(monitor, rect);
        final scale = scaleOf(monitor);
        if (rect.ref.x * scale == target.bounds.left.round() &&
            rect.ref.y * scale == target.bounds.top.round()) {
          return index;
        }
      }
      return null;
    } finally {
      ffi.calloc.free(rect);
    }
  }

  /// Moves [window] onto [target], centred if it fits. False when [target] is
  /// not a monitor GDK knows, so the caller can refuse rather than guess.
  static bool placeOn(ffi.Pointer<ffi.Void> window, DVDisplay target,
      {Size? size}) {
    final gtk = _load();
    final index = monitorIndexFor(window, target);
    if (gtk == null || index == null) return false;
    final move = gtk.lookupFunction<
        ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Int32, ffi.Int32),
        void Function(ffi.Pointer<ffi.Void>, int, int)>('gtk_window_move');
    final bounds = target.bounds;
    final width = size?.width ?? 0;
    final height = size?.height ?? 0;
    final left = width > 0 && width < bounds.width
        ? bounds.left + (bounds.width - width) / 2
        : bounds.left;
    final top = height > 0 && height < bounds.height
        ? bounds.top + (bounds.height - height) / 2
        : bounds.top;
    move(window, left.round(), top.round());
    return true;
  }

  /// Fullscreens [window] on [target], or wherever it is when [target] is
  /// null. False when [target] is not a monitor GDK knows.
  static bool fullscreen(ffi.Pointer<ffi.Void> window, DVDisplay? target) {
    final gtk = _load();
    if (gtk == null || window == ffi.nullptr) return false;
    if (target == null) {
      gtk.lookupFunction<ffi.Void Function(ffi.Pointer<ffi.Void>),
          void Function(ffi.Pointer<ffi.Void>)>('gtk_window_fullscreen')(window);
      return true;
    }
    final index = monitorIndexFor(window, target);
    if (index == null) return false;
    placeOn(window, target);
    final screenOf = gtk.lookupFunction<
        ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>),
        ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>)>(
      'gtk_window_get_screen',
    );
    final fullscreenOnMonitor = gtk.lookupFunction<
        ffi.Void Function(
            ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>, ffi.Int32),
        void Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>, int)>(
      'gtk_window_fullscreen_on_monitor',
    );
    fullscreenOnMonitor(window, screenOf(window), index);
    return true;
  }

  /// Lets [window] take keyboard focus, or keeps it from ever taking it.
  ///
  /// Two settings, because there are two moments a window gets focus.
  /// `gtk_window_set_accept_focus` sets WM_HINTS input to False, so a window
  /// manager does not give it focus when it is clicked or activated, and GDK
  /// ignores the WM_TAKE_FOCUS a manager sends instead.
  /// `gtk_window_set_focus_on_map` sets `_NET_WM_USER_TIME` to 0 when the
  /// window is mapped, which tells an EWMH manager not to focus it on map.
  /// Without the second a manager focuses the window as it appears, before the
  /// first matters.
  static bool setTakesFocus(ffi.Pointer<ffi.Void> window, bool takesFocus) {
    final gtk = _load();
    if (gtk == null || window == ffi.nullptr) return false;
    final acceptFocus = gtk.lookupFunction<
        ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Int32),
        void Function(ffi.Pointer<ffi.Void>, int)>('gtk_window_set_accept_focus');
    final focusOnMap = gtk.lookupFunction<
        ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Int32),
        void Function(ffi.Pointer<ffi.Void>, int)>('gtk_window_set_focus_on_map');
    acceptFocus(window, takesFocus ? 1 : 0);
    focusOnMap(window, takesFocus ? 1 : 0);
    return true;
  }

  /// Where [window] is, in X pixels, and whether it is full screen.
  static ({Rect rect, bool fullscreen})? boundsOf(ffi.Pointer<ffi.Void> window) {
    final gtk = _load();
    if (gtk == null || window == ffi.nullptr) return null;
    final position = ffi.calloc<ffi.Int32>(2);
    final size = ffi.calloc<ffi.Int32>(2);
    try {
      gtk.lookupFunction<
          ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Int32>, ffi.Pointer<ffi.Int32>),
          void Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Int32>, ffi.Pointer<ffi.Int32>)>(
        'gtk_window_get_position',
      )(window, position, position + 1);
      gtk.lookupFunction<
          ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Int32>, ffi.Pointer<ffi.Int32>),
          void Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Int32>, ffi.Pointer<ffi.Int32>)>(
        'gtk_window_get_size',
      )(window, size, size + 1);
      final gdkWindow = gtk.lookupFunction<ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>),
          ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>)>('gtk_widget_get_window')(window);
      var fullscreen = false;
      if (gdkWindow != ffi.nullptr) {
        // GDK_WINDOW_STATE_FULLSCREEN
        fullscreen = gtk.lookupFunction<ffi.Int32 Function(ffi.Pointer<ffi.Void>),
                int Function(ffi.Pointer<ffi.Void>)>('gdk_window_get_state')(gdkWindow) &
                (1 << 4) !=
            0;
      }
      return (
        rect: Rect.fromLTWH(position[0].toDouble(), position[1].toDouble(), size[0].toDouble(), size[1].toDouble()),
        fullscreen: fullscreen,
      );
    } finally {
      ffi.calloc.free(position);
      ffi.calloc.free(size);
    }
  }

  /// Leaves fullscreen.
  static bool unfullscreen(ffi.Pointer<ffi.Void> window) {
    final gtk = _load();
    if (gtk == null || window == ffi.nullptr) return false;
    gtk.lookupFunction<ffi.Void Function(ffi.Pointer<ffi.Void>),
        void Function(ffi.Pointer<ffi.Void>)>('gtk_window_unfullscreen')(window);
    return true;
  }
}

/// Releases an EGL context Flutter's Linux embedder left current on the GTK
/// main thread.
///
/// Measured, not assumed (see the multi-window probe): when a second view is
/// realized while the engine is running, the embedder's realize handler makes
/// its EGL context current on the main thread and does not release it. The
/// next time GTK paints a window it makes GDK's own **GLX** paint context
/// current on that thread, and libglvnd refuses to make a GLX context current
/// on a thread where an EGL context is current: it raises `BadAccess` on
/// `X_GLXMakeContextCurrent` locally, and GDK's X error handler ends the
/// process. Whether that paint comes before or after the engine next tidies
/// up is timing -- a window manager's reparent and configure make it come
/// first, which is why the two windows survived a bare X server and died
/// under openbox.
///
/// libglvnd is how every current Linux distribution ships both Mesa and the
/// NVIDIA driver, so this is not a software-GL quirk. Dart runs on the GTK main
/// thread on Linux, so releasing the context right after the window is
/// created, from Dart, restores what GDK needs. The engine makes its context
/// current again whenever it uses it.
class _DVLinuxEgl {
  const _DVLinuxEgl._();

  static ffi.DynamicLibrary? _egl;
  static bool _loadFailed = false;

  /// Releases the context now and again on the next few turns of the event loop. The embedder finishes tearing a
  /// view down in steps, some of them queued behind the call that destroyed it, and each one that makes the context
  /// current leaves it there; a release that ran before the last step would not be enough.
  static void releaseAfterTeardown() {
    releaseCurrentContext();
    for (final delay in const <Duration>[Duration.zero, Duration(milliseconds: 50), Duration(milliseconds: 250)]) {
      Timer(delay, releaseCurrentContext);
    }
  }

  /// Releases the calling thread's current EGL context, if there is one.
  /// True when one was released.
  static bool releaseCurrentContext() {
    if (_loadFailed) return false;
    try {
      _egl ??= ffi.DynamicLibrary.open('libEGL.so.1');
    } on ArgumentError {
      _loadFailed = true;
      return false;
    }
    final egl = _egl!;
    final currentContext = egl.lookupFunction<ffi.Pointer<ffi.Void> Function(),
        ffi.Pointer<ffi.Void> Function()>('eglGetCurrentContext');
    if (currentContext() == ffi.nullptr) return false;
    final currentDisplay = egl.lookupFunction<ffi.Pointer<ffi.Void> Function(),
        ffi.Pointer<ffi.Void> Function()>('eglGetCurrentDisplay');
    final makeCurrent = egl.lookupFunction<
        ffi.Uint32 Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>,
            ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>),
        int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>,
            ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>)>('eglMakeCurrent');
    // EGL_NO_SURFACE and EGL_NO_CONTEXT are both null.
    return makeCurrent(currentDisplay(), ffi.nullptr, ffi.nullptr, ffi.nullptr) != 0;
  }
}
