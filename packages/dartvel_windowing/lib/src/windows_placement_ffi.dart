part of 'windowing_native.dart';

// WINDOWPLACEMENT: where a window is when it is not maximised, so leaving full
// screen puts it back exactly.
final class _WindowPlacement extends ffi.Struct {
  @ffi.Uint32()
  external int length;
  @ffi.Uint32()
  external int flags;
  @ffi.Uint32()
  external int showCmd;
  @ffi.Int32()
  external int minX;
  @ffi.Int32()
  external int minY;
  @ffi.Int32()
  external int maxX;
  @ffi.Int32()
  external int maxY;
  external _Rect normal;
}

/// The Win32 numbers behind full screen, kept apart from the calls so what
/// they do can be tested on any machine.
abstract final class DVWindowsFullscreen {
  /// `WS_OVERLAPPEDWINDOW`: the title bar, borders and system buttons.
  static const int overlappedWindow = 0x00CF0000;

  /// `WS_EX_NOACTIVATE`: a window clicking on never becomes the active one.
  static const int noActivate = 0x08000000;

  /// The window style for full screen: the frame taken away, everything else
  /// (visible, clipping, DPI behaviour) left as it was.
  static int fullscreenStyle(int style) => style & ~overlappedWindow;

  /// The extended style for a window that must never take the keyboard.
  static int extendedStyle(int style, {required bool takesFocus}) =>
      takesFocus ? style & ~noActivate : style | noActivate;

  /// The rectangle a window covers to fill [monitor]: the whole monitor,
  /// taskbar included, in physical pixels.
  static ({int left, int top, int width, int height}) coverage(Rect monitor) => (
        left: monitor.left.round(),
        top: monitor.top.round(),
        width: monitor.width.round(),
        height: monitor.height.round(),
      );

  /// Whether a window now at [window] (null: could not be read) has to be put
  /// again to cover [cover]. Moving onto a monitor with another scale sends
  /// WM_DPICHANGED during the move, and Flutter resizes the window to the
  /// rectangle Windows suggests; a pixel of rounding is not a miss.
  static bool needsReissue(Rect? window, ({int left, int top, int width, int height}) cover) {
    if (window == null) return true;
    const double slack = 1;
    return (window.left - cover.left).abs() > slack ||
        (window.top - cover.top).abs() > slack ||
        (window.width - cover.width).abs() > slack ||
        (window.height - cover.height).abs() > slack;
  }

  /// Where a window of [width] x [height] goes to sit centred on [monitor]
  /// (never off its top-left corner when it is larger than the monitor).
  static ({int left, int top}) centred(Rect monitor, int width, int height) => (
        left: (monitor.left + ((monitor.width - width) / 2).clamp(0, double.infinity)).round(),
        top: (monitor.top + ((monitor.height - height) / 2).clamp(0, double.infinity)).round(),
      );
}

typedef _WinGetLongNative = ffi.IntPtr Function(ffi.IntPtr, ffi.Int32);
typedef _WinGetLong = int Function(int, int);
typedef _WinSetLongNative = ffi.IntPtr Function(ffi.IntPtr, ffi.Int32, ffi.IntPtr);
typedef _WinSetLong = int Function(int, int, int);
typedef _WinSetPosNative = ffi.Int32 Function(
    ffi.IntPtr, ffi.IntPtr, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Uint32);
typedef _WinSetPos = int Function(int, int, int, int, int, int, int);
typedef _WinHwndIntNative = ffi.Int32 Function(ffi.IntPtr);
typedef _WinHwndInt = int Function(int);
typedef _WinShowNative = ffi.Int32 Function(ffi.IntPtr, ffi.Int32);
typedef _WinShow = int Function(int, int);
typedef _WinGetRectNative = ffi.Int32 Function(ffi.IntPtr, ffi.Pointer<_Rect>);
typedef _WinGetRect = int Function(int, ffi.Pointer<_Rect>);
typedef _WinPlacementNative = ffi.Int32 Function(ffi.IntPtr, ffi.Pointer<_WindowPlacement>);
typedef _WinPlacement = int Function(int, ffi.Pointer<_WindowPlacement>);
typedef _WinMonitorFromNative = ffi.IntPtr Function(ffi.IntPtr, ffi.Uint32);
typedef _WinMonitorFrom = int Function(int, int);
typedef _WinMonitorInfoNative = ffi.Int32 Function(ffi.IntPtr, ffi.Pointer<_MonitorInfoEx>);
typedef _WinMonitorInfo = int Function(int, ffi.Pointer<_MonitorInfoEx>);

/// What a window was before it went full screen.
final class _SavedWindow {
  _SavedWindow(this.style, this.placement);
  final int style;
  final ffi.Pointer<_WindowPlacement> placement;
}

/// Placing windows on a display and filling it, with Win32.
///
/// Flutter's own `setFullscreen(display:)` is not used: it names displays by
/// Flutter's ids, which say nothing of where a monitor is, and the answer to
/// "which monitor is the projector" is already Windows' own device name (the
/// id `window.displays` reports). So the monitor is looked up by that name and
/// the window is made a borderless window exactly the size of it, which is
/// what every video player and presentation program does and is the one way
/// that works on every graphics driver.
class _DVWindowsWindows {
  const _DVWindowsWindows._();

  static const int _gwlStyle = -16;
  static const int _gwlExStyle = -20;
  static const int _swpNoSize = 0x0001;
  static const int _swpNoMove = 0x0002;
  static const int _swpNoZOrder = 0x0004;
  static const int _swpNoActivate = 0x0010;
  static const int _swpFrameChanged = 0x0020;
  static const int _swpShowWindow = 0x0040;
  static const int _swpNoOwnerZOrder = 0x0200;
  static const int _swRestore = 9;
  static const int _monitorDefaultToNearest = 2;

  static ffi.DynamicLibrary? _user32;
  static final Map<int, _SavedWindow> _saved = <int, _SavedWindow>{};

  static ffi.DynamicLibrary? _load() {
    if (_user32 != null) return _user32;
    try {
      _user32 = ffi.DynamicLibrary.open('user32.dll');
    } on ArgumentError {
      _user32 = null;
    }
    return _user32;
  }

  static int _handle(ffi.Pointer<ffi.Void> window) => window.address;

  /// The monitor with the Windows device name [id] (`\\.\DISPLAY2`), as a
  /// rectangle in physical pixels, or null when no such monitor is attached.
  static Rect? monitorRect(String id) {
    for (final Map<String, Object?> row in _DVWindowsDisplays.enumerate()) {
      if (row['id'] != id) continue;
      return Rect.fromLTWH(
        (row['x']! as num).toDouble(),
        (row['y']! as num).toDouble(),
        (row['width']! as num).toDouble(),
        (row['height']! as num).toDouble(),
      );
    }
    return null;
  }

  /// The monitor [window] is mostly on, in physical pixels.
  static Rect? monitorRectOf(int handle) {
    final user32 = _load();
    if (user32 == null) return null;
    final monitorFrom = user32.lookupFunction<_WinMonitorFromNative, _WinMonitorFrom>('MonitorFromWindow');
    final info = user32.lookupFunction<_WinMonitorInfoNative, _WinMonitorInfo>('GetMonitorInfoW');
    final monitor = monitorFrom(handle, _monitorDefaultToNearest);
    if (monitor == 0) return null;
    final data = ffi.calloc<_MonitorInfoEx>();
    try {
      data.ref.cbSize = ffi.sizeOf<_MonitorInfoEx>();
      if (info(monitor, data) == 0) return null;
      final r = data.ref.rcMonitor;
      return Rect.fromLTRB(r.left.toDouble(), r.top.toDouble(), r.right.toDouble(), r.bottom.toDouble());
    } finally {
      ffi.calloc.free(data);
    }
  }

  /// The window's rectangle on the virtual desktop, in physical pixels.
  static Rect? boundsOf(ffi.Pointer<ffi.Void> window) {
    final user32 = _load();
    if (user32 == null || window == ffi.nullptr) return null;
    final getRect = user32.lookupFunction<_WinGetRectNative, _WinGetRect>('GetWindowRect');
    final rect = ffi.calloc<_Rect>();
    try {
      if (getRect(_handle(window), rect) == 0) return null;
      final r = rect.ref;
      return Rect.fromLTRB(r.left.toDouble(), r.top.toDouble(), r.right.toDouble(), r.bottom.toDouble());
    } finally {
      ffi.calloc.free(rect);
    }
  }

  static bool isFullscreen(ffi.Pointer<ffi.Void> window) => _saved.containsKey(_handle(window));

  /// Moves [window] onto [target], centred, at the size it has. False when the
  /// monitor is not attached.
  static bool placeOn(ffi.Pointer<ffi.Void> window, DVDisplay target) {
    final user32 = _load();
    final monitor = monitorRect(target.id);
    if (user32 == null || window == ffi.nullptr || monitor == null) return false;
    final handle = _handle(window);
    final current = boundsOf(window);
    if (current == null) return false;
    if (_saved.containsKey(handle)) {
      // Full screen already: the new monitor is simply filled instead.
      return fullscreen(window, target);
    }
    final isZoomed = user32.lookupFunction<_WinHwndIntNative, _WinHwndInt>('IsZoomed');
    final show = user32.lookupFunction<_WinShowNative, _WinShow>('ShowWindow');
    if (isZoomed(handle) != 0) show(handle, _swRestore);
    final at = DVWindowsFullscreen.centred(monitor, current.width.round(), current.height.round());
    final setPos = user32.lookupFunction<_WinSetPosNative, _WinSetPos>('SetWindowPos');
    return setPos(handle, 0, at.left, at.top, 0, 0, _swpNoSize | _swpNoZOrder | _swpNoActivate) != 0;
  }

  /// Makes [window] a borderless window the size of [target] (or of the
  /// monitor it is on, when [target] is null).
  static bool fullscreen(ffi.Pointer<ffi.Void> window, DVDisplay? target) {
    final user32 = _load();
    if (user32 == null || window == ffi.nullptr) return false;
    final handle = _handle(window);
    final monitor = target != null ? monitorRect(target.id) : monitorRectOf(handle);
    if (monitor == null) return false;
    final getLong = user32.lookupFunction<_WinGetLongNative, _WinGetLong>('GetWindowLongPtrW');
    final setLong = user32.lookupFunction<_WinSetLongNative, _WinSetLong>('SetWindowLongPtrW');
    final setPos = user32.lookupFunction<_WinSetPosNative, _WinSetPos>('SetWindowPos');
    final isZoomed = user32.lookupFunction<_WinHwndIntNative, _WinHwndInt>('IsZoomed');
    final show = user32.lookupFunction<_WinShowNative, _WinShow>('ShowWindow');
    final getPlacement = user32.lookupFunction<_WinPlacementNative, _WinPlacement>('GetWindowPlacement');

    if (!_saved.containsKey(handle)) {
      final placement = ffi.calloc<_WindowPlacement>();
      placement.ref.length = ffi.sizeOf<_WindowPlacement>();
      getPlacement(handle, placement);
      _saved[handle] = _SavedWindow(getLong(handle, _gwlStyle), placement);
      // A maximised window ignores being moved: restore it first. Its
      // placement (maximised) was saved, so leaving full screen goes back.
      if (isZoomed(handle) != 0) show(handle, _swRestore);
    }
    final style = _saved[handle]!.style;
    setLong(handle, _gwlStyle, DVWindowsFullscreen.fullscreenStyle(style));
    final cover = DVWindowsFullscreen.coverage(monitor);
    const flags = _swpNoOwnerZOrder | _swpFrameChanged | _swpShowWindow;
    if (setPos(handle, 0, cover.left, cover.top, cover.width, cover.height, flags) == 0) return false;
    // A move onto a monitor with another scale is answered by WM_DPICHANGED,
    // which resizes the window to what Windows suggests (a projector window a
    // third smaller, or back over the edge onto the operator screen). The
    // second call is made at the new scale and lands where it was sent.
    for (var attempt = 0; attempt < 2; attempt++) {
      if (!DVWindowsFullscreen.needsReissue(boundsOf(window), cover)) return true;
      setPos(handle, 0, cover.left, cover.top, cover.width, cover.height, flags);
    }
    return !DVWindowsFullscreen.needsReissue(boundsOf(window), cover);
  }

  /// Gives the window its frame and its place back.
  static bool unfullscreen(ffi.Pointer<ffi.Void> window) {
    final user32 = _load();
    if (user32 == null || window == ffi.nullptr) return false;
    final handle = _handle(window);
    final saved = _saved.remove(handle);
    if (saved == null) return true;
    final setLong = user32.lookupFunction<_WinSetLongNative, _WinSetLong>('SetWindowLongPtrW');
    final setPos = user32.lookupFunction<_WinSetPosNative, _WinSetPos>('SetWindowPos');
    final setPlacement = user32.lookupFunction<_WinPlacementNative, _WinPlacement>('SetWindowPlacement');
    setLong(handle, _gwlStyle, saved.style);
    setPlacement(handle, saved.placement);
    ffi.calloc.free(saved.placement);
    return setPos(handle, 0, 0, 0, 0, 0,
            _swpNoMove | _swpNoSize | _swpNoZOrder | _swpNoOwnerZOrder | _swpFrameChanged) !=
        0;
  }

  /// A window that never becomes the active one when clicked or shown, so a
  /// projector window never takes a keystroke meant for the operator's.
  static bool setTakesFocus(ffi.Pointer<ffi.Void> window, bool takesFocus) {
    final user32 = _load();
    if (user32 == null || window == ffi.nullptr) return false;
    final handle = _handle(window);
    final getLong = user32.lookupFunction<_WinGetLongNative, _WinGetLong>('GetWindowLongPtrW');
    final setLong = user32.lookupFunction<_WinSetLongNative, _WinSetLong>('SetWindowLongPtrW');
    final setPos = user32.lookupFunction<_WinSetPosNative, _WinSetPos>('SetWindowPos');
    final style = getLong(handle, _gwlExStyle);
    setLong(handle, _gwlExStyle, DVWindowsFullscreen.extendedStyle(style, takesFocus: takesFocus));
    return setPos(handle, 0, 0, 0, 0, 0,
            _swpNoMove | _swpNoSize | _swpNoZOrder | _swpNoActivate | _swpFrameChanged) !=
        0;
  }

  /// Whether [window] refuses to be the active window (for a test to read
  /// back what [setTakesFocus] did).
  static bool refusesFocus(ffi.Pointer<ffi.Void> window) {
    final user32 = _load();
    if (user32 == null || window == ffi.nullptr) return false;
    final getLong = user32.lookupFunction<_WinGetLongNative, _WinGetLong>('GetWindowLongPtrW');
    return getLong(_handle(window), _gwlExStyle) & DVWindowsFullscreen.noActivate != 0;
  }
}
