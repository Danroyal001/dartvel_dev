/// Win32 implementations of the `DV.Platform` bindings.
///
/// `dart:ffi` against user32 and kernel32 — no platform channels, per the
/// native integration rule. Registered only on Windows: the libraries do not
/// exist elsewhere and [register] reports false rather than throwing, so an
/// application can call it unconditionally at startup.
library dartvel_flutter.platform.windows.ffi;


import 'dart:ffi';
import 'dart:io' show Platform;

import 'package:ffi/ffi.dart';

import '../../../dartvel_flutter.dart' show DVAppLaunch, DVNativeBridge;
import '../desktop_permissions.dart';
import '../device_runtime.dart';
import 'windows_associations_ffi.dart';
import 'windows_capabilities.dart';
import 'windows_device_ffi.dart';
import 'windows_device_apis_ffi.dart';
import 'windows_dialogs_ffi.dart';
import 'windows_dnd_ffi.dart';
import 'windows_fonts_ffi.dart';
import 'windows_kiosk_ffi.dart';
import 'windows_launch_at_login_ffi.dart';
import 'windows_media_ffi.dart';
import 'windows_menus_ffi.dart';
import 'windows_printing_ffi.dart';
import 'windows_serial_ffi.dart';
import 'windows_shortcuts_ffi.dart';
import 'windows_tray_ffi.dart';
import 'windows_window_ffi.dart';

export 'windows_associations_ffi.dart' show DVWindowsAssociations;
export 'windows_capture_ffi.dart' show DVWindowsCamera, DVWindowsFrameEncoder;
export 'windows_device_ffi.dart' show DVWindowsDeviceProbes;
export 'windows_dialogs_ffi.dart' show DVWindowsDialog, DVWindowsDialogAutomation, DVWindowsDialogSeen, DVWindowsDialogs;
export 'windows_dnd_ffi.dart' show DVWindowsDragDrop;
export 'windows_kiosk_ffi.dart' show DVWindowsKiosk;
export 'windows_media_ffi.dart' show DVAudioOutput, DVWindowsMedia, DVWindowsMediaLibrary, DVWindowsPlayer;
export 'windows_menus_ffi.dart' show DVWindowsMenus;
export 'windows_printing_ffi.dart' show DVWindowsPrinting;
export 'windows_shortcuts_ffi.dart' show DVWindowsShortcuts;
export 'windows_tray_ffi.dart' show DVWindowsTray;

// user32
typedef _OpenClipboardNative = Int32 Function(IntPtr hWndNewOwner);
typedef _OpenClipboardDart = int Function(int hWndNewOwner);
typedef _CloseClipboardNative = Int32 Function();
typedef _CloseClipboardDart = int Function();
typedef _EmptyClipboardNative = Int32 Function();
typedef _EmptyClipboardDart = int Function();
typedef _SetClipboardDataNative = IntPtr Function(Uint32 format, IntPtr hMem);
typedef _SetClipboardDataDart = int Function(int format, int hMem);
typedef _GetClipboardDataNative = IntPtr Function(Uint32 format);
typedef _GetClipboardDataDart = int Function(int format);
typedef _GetSystemMetricsNative = Int32 Function(Int32 index);
typedef _GetSystemMetricsDart = int Function(int index);
typedef _SetWindowTextNative = Int32 Function(IntPtr hWnd, Pointer<Utf16> text);
typedef _SetWindowTextDart = int Function(int hWnd, Pointer<Utf16> text);
typedef _ShowWindowNative = Int32 Function(IntPtr hWnd, Int32 nCmdShow);
typedef _ShowWindowDart = int Function(int hWnd, int nCmdShow);
typedef _SetWindowPosNative = Int32 Function(IntPtr hWnd, IntPtr insertAfter,
    Int32 x, Int32 y, Int32 cx, Int32 cy, Uint32 flags);
typedef _SetWindowPosDart = int Function(int hWnd, int insertAfter, int x,
    int y, int cx, int cy, int flags);
typedef _GetActiveWindowNative = IntPtr Function();
typedef _GetActiveWindowDart = int Function();

// kernel32
typedef _GlobalAllocNative = IntPtr Function(Uint32 flags, IntPtr bytes);
typedef _GlobalAllocDart = int Function(int flags, int bytes);
typedef _GlobalLockNative = Pointer<Void> Function(IntPtr hMem);
typedef _GlobalLockDart = Pointer<Void> Function(int hMem);
typedef _GlobalUnlockNative = Int32 Function(IntPtr hMem);
typedef _GlobalUnlockDart = int Function(int hMem);

/// `CF_UNICODETEXT`. The ANSI format would mangle anything outside the active
/// code page, which is most of the world.
const int _cfUnicodeText = 13;

/// `GMEM_MOVEABLE`. The clipboard takes ownership of moveable global memory,
/// which is why the allocation is not freed here.
const int _gmemMoveable = 0x0002;

const int _smCxScreen = 0;
const int _smCyScreen = 1;

/// `SWP_NOMOVE | SWP_NOZORDER`: change the size and nothing else. Without
/// these the window jumps to 0,0 and to the front, neither of which was asked
/// for.
const int _swpNoMove = 0x0002;
const int _swpNoZOrder = 0x0004;

const int _swMaximize = 3;
const int _swMinimize = 6;
const int _swRestore = 9;

/// Registers the Windows bindings that are genuinely implemented.
class DVWindowsBindings {
  const DVWindowsBindings._();

  static bool _registered = false;
  static late DynamicLibrary _user32;
  static late DynamicLibrary _kernel32;

  static bool get isRegistered => _registered;

  static const Set<String> implemented = dvWindowsImplementedBindings;

  static bool register() {
    if (_registered) return true;
    if (!Platform.isWindows) return false;
    try {
      _user32 = DynamicLibrary.open('user32.dll');
      _kernel32 = DynamicLibrary.open('kernel32.dll');
    } on ArgumentError {
      return false;
    }

    // Playback through Media Foundation: nothing to register when the library
    // is not in the build (see windows_media_ffi.dart).
    DVWindowsMedia.register();

    DVNativeBridge.register('clipboard.copy', (Object? arguments) {
      final text = arguments is Map ? '${arguments['text'] ?? ''}' : '';
      return _copy(text);
    });
    DVNativeBridge.register('clipboard.paste', (Object? _) => _paste());
    DVNativeBridge.register('screen.geometry', (Object? _) => _geometry());

    DVNativeBridge.register('window.setTitle', (Object? arguments) {
      final map = arguments is Map ? arguments : const <Object?, Object?>{};
      return _setTitle('${map['title'] ?? ''}');
    });
    DVNativeBridge.register(
        'window.maximize', (Object? _) => _showWindow(_swMaximize));
    DVNativeBridge.register(
        'window.minimize', (Object? _) => _showWindow(_swMinimize));
    DVNativeBridge.register(
        'window.restore', (Object? _) => _showWindow(_swRestore));
    DVNativeBridge.register('window.setSize', (Object? arguments) {
      final map = arguments is Map ? arguments : const <Object?, Object?>{};
      final width = map['width'];
      final height = map['height'];
      // Refused rather than coerced: a resize to a nonsensical size is a
      // caller mistake, and clamping it hides the mistake behind a window
      // that is the wrong size for reasons nobody can see.
      if (width is! int || height is! int || width <= 0 || height <= 0) {
        throw ArgumentError(
          'window.setSize needs positive integer width and height, '
          'got width=$width height=$height.',
        );
      }
      return _setSize(width, height);
    });

    DVWindowsShortcuts.register(DVNativeBridge.register);
    DVWindowsKiosk.register(DVNativeBridge.register, user32: _user32, kernel32: _kernel32);
    DVWindowsMenus.register(DVNativeBridge.register, user32: _user32);
    DVWindowsTray.register(DVNativeBridge.register, user32: _user32);
    DVWindowsWindow.register(DVNativeBridge.register, user32: _user32);
    DVWindowsLaunchAtLogin.register(DVNativeBridge.register);
    // GetSystemPowerStatus and SetThreadExecutionState.
    DVWindowsDeviceApis.register(DVNativeBridge.register, kernel32: _kernel32);
    DVWindowsFonts.register(DVNativeBridge.register);
    DVWindowsPrinting.register(DVNativeBridge.register);
    // The serial port, which was the last desktop this was missing from.
    // Its own libraries -- kernel32 for the port, advapi32 for the registry
    // list -- opened inside, because a machine with no serial hardware still
    // has both and the empty list is the honest answer.
    DVWindowsSerial.register(DVNativeBridge.register);
    DVWindowsDialogs.register(DVNativeBridge.register, user32: _user32);
    DVWindowsDragDrop.register(DVNativeBridge.register, user32: _user32, kernel32: _kernel32);
    // Its own libraries: the registry is advapi32's and telling Explorer is
    // shell32's, and neither is opened for anything else here.
    try {
      DVWindowsAssociations.register(
        DVNativeBridge.register,
        advapi32: DynamicLibrary.open('advapi32.dll'),
        shell32: DynamicLibrary.open('shell32.dll'),
      );
    } on ArgumentError {
      // A Windows without advapi32 is not a Windows, but a binding that
      // could not open its library is better unregistered than registered
      // and throwing on the first call.
    }
    DVNativeBridge.register('deepLinks.initial', (Object? _) => DVAppLaunch.initialLink);
    DVNativeBridge.register('permissions.isGranted', DVDesktopPermissions.answer);
    DVNativeBridge.register('permissions.request', DVDesktopPermissions.answer);
    DVDeviceRuntime.probes = const DVWindowsDeviceProbes();
    DVDeviceRuntime.register(DVNativeBridge.register);

    _registered = true;
    return true;
  }

  /// Lets go of everything this platform holds.
  ///
  /// Awaited rather than fired off, because the shortcut pump is an isolate
  /// with an open port: left running, it keeps the Dart VM alive, and a test
  /// process that has finished its tests and cannot exit looks exactly like
  /// one that hung in a test.
  static Future<void> unregister() async {
    if (_registered) {
      await DVWindowsKiosk.release();
      await DVWindowsShortcuts.unregister();
      DVWindowsMenus.unregister();
      DVWindowsTray.unregister();
      DVWindowsWindow.unregister();
      DVWindowsDialogs.unregister();
      DVWindowsDragDrop.unregister();
      DVDeviceRuntime.unregister();
    }
    for (final name in implemented) {
      DVNativeBridge.unregister(name);
    }
    _registered = false;
  }

  static bool _copy(String text) {
    final openClipboard = _user32
        .lookupFunction<_OpenClipboardNative, _OpenClipboardDart>(
            'OpenClipboard');
    final closeClipboard = _user32
        .lookupFunction<_CloseClipboardNative, _CloseClipboardDart>(
            'CloseClipboard');
    final emptyClipboard = _user32
        .lookupFunction<_EmptyClipboardNative, _EmptyClipboardDart>(
            'EmptyClipboard');
    final setClipboardData = _user32
        .lookupFunction<_SetClipboardDataNative, _SetClipboardDataDart>(
            'SetClipboardData');
    final globalAlloc =
        _kernel32.lookupFunction<_GlobalAllocNative, _GlobalAllocDart>(
            'GlobalAlloc');
    final globalLock = _kernel32
        .lookupFunction<_GlobalLockNative, _GlobalLockDart>('GlobalLock');
    final globalUnlock = _kernel32
        .lookupFunction<_GlobalUnlockNative, _GlobalUnlockDart>('GlobalUnlock');

    if (openClipboard(0) == 0) return false;
    try {
      emptyClipboard();

      // UTF-16 code units plus a terminator, in moveable global memory.
      final units = text.codeUnits;
      final bytes = (units.length + 1) * 2;
      final handle = globalAlloc(_gmemMoveable, bytes);
      if (handle == 0) return false;

      final target = globalLock(handle).cast<Uint16>();
      if (target == nullptr) return false;
      for (var i = 0; i < units.length; i++) {
        target[i] = units[i];
      }
      target[units.length] = 0;
      globalUnlock(handle);

      // On success the clipboard owns the handle, so it must not be freed
      // here — freeing it is a use-after-free the moment anything pastes.
      return setClipboardData(_cfUnicodeText, handle) != 0;
    } finally {
      closeClipboard();
    }
  }

  static String? _paste() {
    final openClipboard = _user32
        .lookupFunction<_OpenClipboardNative, _OpenClipboardDart>(
            'OpenClipboard');
    final closeClipboard = _user32
        .lookupFunction<_CloseClipboardNative, _CloseClipboardDart>(
            'CloseClipboard');
    final getClipboardData = _user32
        .lookupFunction<_GetClipboardDataNative, _GetClipboardDataDart>(
            'GetClipboardData');
    final globalLock = _kernel32
        .lookupFunction<_GlobalLockNative, _GlobalLockDart>('GlobalLock');
    final globalUnlock = _kernel32
        .lookupFunction<_GlobalUnlockNative, _GlobalUnlockDart>('GlobalUnlock');

    if (openClipboard(0) == 0) return null;
    try {
      final handle = getClipboardData(_cfUnicodeText);
      if (handle == 0) return null;
      final data = globalLock(handle).cast<Utf16>();
      if (data == nullptr) return null;
      final text = data.toDartString();
      globalUnlock(handle);
      return text;
    } finally {
      closeClipboard();
    }
  }

  static Map<String, Object?> _geometry() {
    final getSystemMetrics = _user32
        .lookupFunction<_GetSystemMetricsNative, _GetSystemMetricsDart>(
            'GetSystemMetrics');
    return <String, Object?>{
      'width': getSystemMetrics(_smCxScreen),
      'height': getSystemMetrics(_smCyScreen),
    };
  }

  /// The process's own top-level window.
  ///
  /// `GetActiveWindow` is thread-scoped and returns 0 when the calling thread
  /// owns no active window — which is a real state, not an error, and the
  /// callers below report it as failure rather than guessing at another
  /// window. Guessing is how a binding ends up retitling somebody else's app.
  static int _ownWindow() => _user32
      .lookupFunction<_GetActiveWindowNative, _GetActiveWindowDart>(
          'GetActiveWindow')();

  static bool _setTitle(String title) {
    final hWnd = _ownWindow();
    if (hWnd == 0) return false;
    final setWindowText = _user32
        .lookupFunction<_SetWindowTextNative, _SetWindowTextDart>(
            'SetWindowTextW');
    final pointer = title.toNativeUtf16();
    try {
      return setWindowText(hWnd, pointer) != 0;
    } finally {
      calloc.free(pointer);
    }
  }

  static bool _setSize(int width, int height) {
    final hWnd = _ownWindow();
    if (hWnd == 0) return false;
    final setWindowPos = _user32
        .lookupFunction<_SetWindowPosNative, _SetWindowPosDart>(
            'SetWindowPos');
    // SWP_NOMOVE and SWP_NOZORDER because only the size was asked for. Without
    // them the window also jumps to 0,0 and to the front.
    return setWindowPos(hWnd, 0, 0, 0, width, height,
            _swpNoMove | _swpNoZOrder) !=
        0;
  }

  static bool _showWindow(int command) {
    final hWnd = _ownWindow();
    if (hWnd == 0) return false;
    _user32.lookupFunction<_ShowWindowNative, _ShowWindowDart>('ShowWindow')(
        hWnd, command);
    // ShowWindow returns the *previous* visibility, so a zero return means
    // "it was hidden before", not "this failed". Reporting it as failure
    // would make the first maximise of a fresh window look broken.
    return true;
  }
}
