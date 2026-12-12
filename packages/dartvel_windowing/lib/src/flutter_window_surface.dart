// The only place that touches Flutter's windowing API, which is @internal,
// behind a feature flag, and master-channel only.
// ignore_for_file: invalid_use_of_internal_member
part of 'windowing_native.dart';

/// Turns a Dartvel window into a real OS window.
class DVFlutterWindowSurfaceFactory implements DVWindowSurfaceFactory {
  const DVFlutterWindowSurfaceFactory();

  /// Enables Flutter's windowing feature for this application.
  ///
  /// The flag is a plain mutable `bool` the tool sets from
  /// `--dart-define=FLUTTER_ENABLED_FEATURE_FLAGS`, and it only injects that
  /// define on the master channel — `flutter config --enable-windowing`
  /// reports success on stable and changes nothing. Assigning it here means an
  /// application gets the same behaviour however it was built, and does not
  /// have to know the flag exists.
  static void enable() {
    if (_enabled) return;
    _enabled = true;
    isWindowingEnabled = true;
    // The binding chose its windowing owner when it was initialized, which is
    // before any application code runs, and with the flag still false it
    // chose the "unsupported" owner. Setting the flag afterwards does not
    // replace it, so every window controller threw "Windowing APIs are not
    // enabled" on stable. Installing the platform's owner now is what makes
    // the flag take effect.
    final binding = WidgetsBinding.instance;
    binding.windowingOwner = createDefaultWindowingOwner();
  }

  static bool _enabled = false;

  /// A surface that destroys through [destroyWindow] instead of a window controller, so the destroy path can
  /// be tested without an engine.
  @visibleForTesting
  static DVWindowSurface debugSurface(DVWindow window, {required void Function() destroyWindow}) =>
      _FlutterWindowSurface.withoutController(window, destroyWindow);

  /// Used when a window is opened without a size.
  ///
  /// `DVWindowOptions.size` is optional, so the gap has to be filled
  /// somewhere. It is filled here, visibly, rather than by making the Dartvel
  /// option required: a projector window's real size comes from the display it
  /// is going to, which is a separate question from what a window defaults to.
  static const Size defaultSize = Size(1280, 720);

  /// The size a window is asked for: a kiosk covers the display it owns,
  /// anything else gets what it asked for or the default.
  static Size preferredSizeFor(DVWindowRequest? request, List<DVDisplay> displays) {
    if (request?.kind == 'kiosk' && request?.displayId != null) {
      for (final DVDisplay d in displays) {
        if (d.id == request!.displayId) return d.bounds.size;
      }
    }
    return request?.size ?? defaultSize;
  }

  @override
  DVWindowSurface create(DVWindow window, Widget content) {
    final request = _DVWindowBindings.requestFor(window.nativeId);
    final size = preferredSizeFor(request, DV.Platform.window.displays.value);
    // WindowController (RegularWindowController before Flutter 3.50), and
    // the size is a request: the platform may not honour either. Flutter has
    // a controller per kind -- dialog, popup, tooltip, satellite -- and the
    // owned kinds are not wired up yet.
    // No constraints: DVWindowOptions.constraints is not carried
    // in the window.open payload yet, and passing null here would look like
    // it had been considered.
    final surface = _FlutterWindowSurface(
      window,
      content,
      WindowController(size: size, title: request?.title),
    );
    // Creating the controller realizes a new Flutter view, and on Linux the
    // embedder leaves its EGL context current on this (the GTK main) thread.
    // GTK's next paint then makes a GLX context current here, libglvnd
    // refuses, and the process ends with a GLX BadAccess. See _DVLinuxEgl.
    if (Platform.isLinux) _DVLinuxEgl.releaseCurrentContext();

    // A projector or stage display that must never take the keyboard. Set
    // now, while the GTK window is realized but not yet shown: Flutter shows
    // it on its first frame, and that map is when a window manager decides
    // whether to focus it.
    if (request != null && !request.takesFocus) surface.setTakesFocus(false);

    // Which display, as DVWindowOptions.display asked: Flutter's controller
    // takes no display, so without this the window manager puts the
    // projector on the operator's screen.
    final display = _DVWindowBindings.displayFor(request?.displayId);
    if (display != null) surface.placeOn(display, size: size);

    final pending = _DVWindowBindings.takePendingFullscreen(window.nativeId);
    if (pending.requested) {
      surface.setFullscreen(true,
          on: _DVWindowBindings.displayFor(pending.displayId));
    }
    return surface;
  }
}

class _FlutterWindowSurface implements DVWindowSurface, DVPlaceableSurface {
  _FlutterWindowSurface(this.window, this._child, WindowController this._controller)
      : _destroyWindow = _controller.destroy;

  /// A surface with no engine behind it, for tests: [destroyWindow] stands in for the controller's destroy.
  _FlutterWindowSurface.withoutController(this.window, void Function() destroyWindow)
      : _child = const SizedBox.shrink(),
        _controller = null,
        _destroyWindow = destroyWindow;

  @override
  final DVWindow window;
  final Widget _child;
  final WindowController? _controller;
  final void Function() _destroyWindow;

  @override
  Widget get content => Window(controller: _controller!, child: _child);

  /// The GtkWindow behind the controller, on Linux.
  ffi.Pointer<ffi.Void>? get _gtkWindow {
    final controller = _controller;
    return controller is WindowControllerLinux
        ? (controller as WindowControllerLinux).windowHandle
        : null;
  }

  /// The HWND behind the controller, on Windows.
  ffi.Pointer<ffi.Void>? get _win32Window {
    final controller = _controller;
    return controller is WindowControllerWin32 ? controller.windowHandle : null;
  }

  /// Moves the window onto [display]. Linux and Windows; elsewhere the OS
  /// places it.
  bool placeOn(DVDisplay display, {Size? size}) {
    final handle = _gtkWindow;
    if (handle != null) return _DVLinuxWindows.placeOn(handle, display, size: size);
    final win32 = _win32Window;
    return win32 != null && _DVWindowsWindows.placeOn(win32, display);
  }

  @override
  bool moveTo(DVDisplay display) => placeOn(display);

  @override
  ({Rect rect, bool fullscreen})? get nativeBounds {
    final win32 = _win32Window;
    if (win32 != null) {
      final rect = _DVWindowsWindows.boundsOf(win32);
      return rect == null ? null : (rect: rect, fullscreen: _DVWindowsWindows.isFullscreen(win32));
    }
    final gtk = _gtkWindow;
    if (gtk != null) return _DVLinuxWindows.boundsOf(gtk);
    return null;
  }

  /// Whether the window may take keyboard focus. Linux only; false
  /// elsewhere, where nothing applies it.
  bool setTakesFocus(bool takesFocus) {
    final handle = _gtkWindow;
    if (handle != null) return _DVLinuxWindows.setTakesFocus(handle, takesFocus);
    final win32 = _win32Window;
    return win32 != null && _DVWindowsWindows.setTakesFocus(win32, takesFocus);
  }

  @override
  bool setFullscreen(bool fullscreen, {DVDisplay? on}) {
    final handle = _gtkWindow;
    if (handle != null) {
      return fullscreen
          ? _DVLinuxWindows.fullscreen(handle, on)
          : _DVLinuxWindows.unfullscreen(handle);
    }
    final win32 = _win32Window;
    if (win32 != null) {
      return fullscreen
          ? _DVWindowsWindows.fullscreen(win32, on)
          : _DVWindowsWindows.unfullscreen(win32);
    }
    // Elsewhere Flutter's controller is the only way in, and it does not
    // promise to honour a display. Refused rather than fullscreened on
    // whichever display the window is on.
    if (fullscreen && on != null) return false;
    _controller!.setFullscreen(fullscreen);
    return true;
  }

  @override
  void destroy() {
    _destroyWindow();
    // Destroying a view runs the embedder's unrealize and dispose handlers on this (the GTK main) thread. Like the
    // realize handler (see create), they make the engine's EGL context current here to free the view's GL resources
    // and do not release it, and GDK's next GLX paint of any window -- the operator's, a moment later -- ends the
    // process with a BadAccess. Closing the projector took the whole desk with it. See _DVLinuxEgl.
    if (Platform.isLinux) _DVLinuxEgl.releaseAfterTeardown();
  }
}
