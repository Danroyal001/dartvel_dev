/// macOS implementations of the `DV.Platform` bindings.
///
/// `dart:ffi` against the Objective-C runtime and CoreGraphics — no platform
/// channels, per the native integration rule.
///
/// Two different techniques, chosen per binding rather than uniformly:
///
///   * `screen.geometry` uses CoreGraphics, which is plain C. No messaging, no
///     selectors, no struct returns.
///   * The clipboard uses `objc_msgSend`, because `NSPasteboard` has no C API.
///
/// Only pointer-returning messages are sent. `objc_msgSend` needs a different
/// entry point for struct returns on some ABIs (`objc_msgSend_stret`), and
/// calling the wrong one corrupts the stack rather than failing — so anything
/// returning a struct, such as `NSScreen.frame`, is served from CoreGraphics
/// instead.
library dartvel_flutter.platform.macos.ffi;

import 'dart:ffi';
import 'dart:io' show Platform;

import 'package:dartvel_core/dartvel.dart'
    show
        dvHomeWidgetAppGroup,
        dvHomeWidgetAppleReloadClass,
        dvHomeWidgetAppleReloadSelector;
import 'package:ffi/ffi.dart';

import '../../../dartvel_flutter.dart' show DVAppLaunch, DVNativeBridge;
import '../desktop_permissions.dart';
import '../device_runtime.dart';
import 'macos_device_apis_ffi.dart';
import 'macos_associations_ffi.dart';
import 'macos_capabilities.dart';
import 'macos_device_ffi.dart';
import 'macos_dialogs_ffi.dart';
import 'macos_dnd_ffi.dart';
import 'macos_fonts_ffi.dart';
import 'macos_kiosk_ffi.dart';
import 'macos_launch_at_login_ffi.dart';
import 'macos_menus_ffi.dart';
import 'macos_printing_ffi.dart';
import 'macos_serial.dart';
import 'macos_shortcuts_ffi.dart';
import 'macos_tray_ffi.dart';
import 'macos_window_ffi.dart';

export 'macos_associations_ffi.dart' show DVMacosAssociations;
export 'macos_device_ffi.dart' show DVMacosDeviceProbes;
export 'macos_dialogs_ffi.dart' show DVMacosDialog, DVMacosDialogAutomation, DVMacosDialogSeen, DVMacosDialogs;
export 'macos_dnd_ffi.dart' show DVMacosDragDrop;
export 'macos_kiosk_ffi.dart' show DVMacosKiosk;
export 'macos_menus_ffi.dart' show DVMacosMenus;
export 'macos_printing_ffi.dart' show DVMacosPrinting;
export 'macos_shortcuts_ffi.dart' show DVMacosShortcuts;
export 'macos_tray_ffi.dart' show DVMacosTray;

// The Objective-C runtime, in libobjc.
typedef _ObjcGetClassNative = Pointer<Void> Function(Pointer<Utf8> name);
typedef _ObjcGetClassDart = Pointer<Void> Function(Pointer<Utf8> name);
typedef _SelRegisterNameNative = Pointer<Void> Function(Pointer<Utf8> name);
typedef _SelRegisterNameDart = Pointer<Void> Function(Pointer<Utf8> name);

// objc_msgSend, cast per call site. Objective-C messaging is variadic at the
// C level, so each distinct signature needs its own typed view of the same
// symbol.
typedef _MsgSend0Native = Pointer<Void> Function(
    Pointer<Void> receiver, Pointer<Void> selector);
typedef _MsgSend0Dart = Pointer<Void> Function(
    Pointer<Void> receiver, Pointer<Void> selector);
typedef _MsgSend1Native = Pointer<Void> Function(
    Pointer<Void> receiver, Pointer<Void> selector, Pointer<Void> a);
typedef _MsgSend1Dart = Pointer<Void> Function(
    Pointer<Void> receiver, Pointer<Void> selector, Pointer<Void> a);
typedef _MsgSend2BoolNative = Bool Function(Pointer<Void> receiver,
    Pointer<Void> selector, Pointer<Void> a, Pointer<Void> b);
typedef _MsgSend2BoolDart = bool Function(Pointer<Void> receiver,
    Pointer<Void> selector, Pointer<Void> a, Pointer<Void> b);
typedef _MsgSendUtf8Native = Pointer<Utf8> Function(
    Pointer<Void> receiver, Pointer<Void> selector);
typedef _MsgSendUtf8Dart = Pointer<Utf8> Function(
    Pointer<Void> receiver, Pointer<Void> selector);
typedef _MsgSendStrNative = Pointer<Void> Function(
    Pointer<Void> receiver, Pointer<Void> selector, Pointer<Utf8> a);
typedef _MsgSendStrDart = Pointer<Void> Function(
    Pointer<Void> receiver, Pointer<Void> selector, Pointer<Utf8> a);
typedef _MsgSendIntNative = Int64 Function(
    Pointer<Void> receiver, Pointer<Void> selector);
typedef _MsgSendIntDart = int Function(
    Pointer<Void> receiver, Pointer<Void> selector);
typedef _MsgSendVoid2Native = Void Function(Pointer<Void> receiver,
    Pointer<Void> selector, Pointer<Void> a, Pointer<Void> b);
typedef _MsgSendVoid2Dart = void Function(Pointer<Void> receiver,
    Pointer<Void> selector, Pointer<Void> a, Pointer<Void> b);

// CoreGraphics — plain C.
typedef _CGMainDisplayIDNative = Uint32 Function();
typedef _CGMainDisplayIDDart = int Function();
typedef _CGDisplayPixelsNative = IntPtr Function(Uint32 display);
typedef _CGDisplayPixelsDart = int Function(int display);

/// Registers the macOS bindings that are genuinely implemented.
class DVMacosBindings {
  const DVMacosBindings._();

  static bool _registered = false;
  static late DynamicLibrary _objc;
  static late DynamicLibrary _coreGraphics;

  static bool get isRegistered => _registered;

  static const Set<String> implemented = dvMacosImplementedBindings;

  static bool register() {
    if (_registered) return true;
    if (!Platform.isMacOS) return false;
    try {
      _objc = DynamicLibrary.open('/usr/lib/libobjc.A.dylib');
      _coreGraphics = DynamicLibrary.open(
          '/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics');
      // AppKit has to be loaded for NSPasteboard to exist as a class; nothing
      // is called from it directly.
      DynamicLibrary.open(
          '/System/Library/Frameworks/AppKit.framework/AppKit');
    } on ArgumentError {
      return false;
    }

    DVNativeBridge.register('clipboard.copy', (Object? arguments) {
      final text = arguments is Map ? '${arguments['text'] ?? ''}' : '';
      return _copy(text);
    });
    DVNativeBridge.register('clipboard.paste', (Object? _) => _paste());
    DVNativeBridge.register('screen.geometry', (Object? _) => _geometry());

    DVMacosKiosk.register(DVNativeBridge.register, objc: _objc);
    DVMacosShortcuts.register(DVNativeBridge.register);
    // An IOKit power assertion while the screen is to stay on.
    DVMacosKeepAwake.register(DVNativeBridge.register);
    DVMacosMenus.register(DVNativeBridge.register, objc: _objc);
    DVMacosTray.register(DVNativeBridge.register, objc: _objc);
    DVMacosWindow.register(DVNativeBridge.register, objc: _objc);
    DVMacosLaunchAtLogin.register(DVNativeBridge.register, objc: _objc);
    DVMacosFonts.register(DVNativeBridge.register);
    DVMacosPrinting.register(DVNativeBridge.register);
    DVMacosDialogs.register(DVNativeBridge.register, objc: _objc);
    DVMacosDragDrop.register(DVNativeBridge.register, objc: _objc);
    // CoreFoundation for the strings and the bundle, LaunchServices (inside
    // CoreServices) for the handler calls.
    try {
      DVMacosAssociations.register(
        DVNativeBridge.register,
        coreFoundation: DynamicLibrary.open(
            '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation'),
        services: DynamicLibrary.open(
            '/System/Library/Frameworks/CoreServices.framework/CoreServices'),
      );
    } on ArgumentError {
      // A macOS without CoreServices is not a macOS, but a binding that
      // could not open its framework is better unregistered than registered
      // and throwing on the first call.
    }
    DVNativeBridge.register('deepLinks.initial', (Object? _) => DVAppLaunch.initialLink);

    // What a home-screen widget shows. macOS packages the same WidgetKit
    // extension iOS does, in the same separate process, so the same thing
    // crosses: data, into the App Group container, and never the tree.
    DVNativeBridge.register('homeWidgets.publish', (Object? arguments) {
      final map = arguments is Map ? arguments : const <Object?, Object?>{};
      final key = '${map['key'] ?? ''}';
      if (key.isEmpty) return false;
      return _publishWidget(key, '${map['text'] ?? ''}');
    });
    DVNativeBridge.register('permissions.isGranted', DVDesktopPermissions.answer);
    DVNativeBridge.register('permissions.request', DVDesktopPermissions.answer);
    DVDeviceRuntime.probes = const DVMacosDeviceProbes();
    DVDeviceRuntime.register(DVNativeBridge.register);
    DVMacosSerial.register(DVNativeBridge.register);

    _registered = true;
    return true;
  }

  static void unregister() {
    if (_registered) {
      DVMacosKiosk.release();
      DVMacosShortcuts.unregister();
      DVMacosDialogs.unregister();
      DVMacosDragDrop.unregister();
      DVMacosTray.unregister();
      DVMacosWindow.unregister();
      DVMacosMenus.unregister();
      DVDeviceRuntime.unregister();
    }
    for (final name in implemented) {
      DVNativeBridge.unregister(name);
    }
    _registered = false;
  }

  static Pointer<Void> _class(String name) {
    final getClass = _objc
        .lookupFunction<_ObjcGetClassNative, _ObjcGetClassDart>(
            'objc_getClass');
    final pointer = name.toNativeUtf8();
    try {
      return getClass(pointer);
    } finally {
      calloc.free(pointer);
    }
  }

  static Pointer<Void> _selector(String name) {
    final register = _objc
        .lookupFunction<_SelRegisterNameNative, _SelRegisterNameDart>(
            'sel_registerName');
    final pointer = name.toNativeUtf8();
    try {
      return register(pointer);
    } finally {
      calloc.free(pointer);
    }
  }

  /// An `NSString` holding [value], autoreleased by the runtime.
  static Pointer<Void> _nsString(String value) {
    final send = _objc
        .lookupFunction<_MsgSendStrNative, _MsgSendStrDart>('objc_msgSend');
    final utf8 = value.toNativeUtf8();
    try {
      return send(_class('NSString'),
          _selector('stringWithUTF8String:'), utf8);
    } finally {
      calloc.free(utf8);
    }
  }

  /// The App Group defaults, made once and kept.
  ///
  /// `alloc`/`initWithSuiteName:` returns an object this code owns and
  /// nothing here runs under ARC, so one per publish would leak one per
  /// publish -- and a widget is refreshed on a timer.
  static Pointer<Void>? _groupDefaults;
  static bool _groupDefaultsTried = false;

  /// Leaves [text] under [key] in the container the widget extension reads.
  ///
  /// The group comes from the application's own bundle id, the same rule the
  /// build writes into the extension's entitlements, so two Dartvel
  /// applications on one Mac cannot end up reading each other's.
  ///
  /// It cannot make the widget redraw now: `WidgetCenter` is Swift-only and
  /// has no Objective-C class to message, so the surface picks the value up
  /// on the timeline its provider asked for.
  static bool _publishWidget(String key, String text) {
    final defaults = _defaultsForGroup();
    if (defaults == null) return false;

    final sendVoid2 = _objc
        .lookupFunction<_MsgSendVoid2Native, _MsgSendVoid2Dart>('objc_msgSend');
    // setObject:forKey: returns void, so there is no result to check. What
    // can still be wrong is the entitlement, which nothing here reports and
    // which shows only as a widget reading an empty container.
    sendVoid2(defaults, _selector('setObject:forKey:'), _nsString(text),
        _nsString(key));
    _reloadWidgets();
    return true;
  }

  /// Asks WidgetKit to redraw now, where the application was built to allow
  /// it.
  ///
  /// `WidgetCenter` is Swift-only and has no Objective-C class, so this
  /// cannot reach it; what it reaches is a small Swift class `dartvel build`
  /// compiles into the application, which can. An application built with
  /// plain `flutter build` has no such class, and nil from `objc_getClass`
  /// is the honest answer there rather than an error -- the widget then
  /// picks the value up on the timeline its provider asked for, which is
  /// what every publish did before this existed.
  static void _reloadWidgets() {
    final cls = _class(dvHomeWidgetAppleReloadClass);
    if (cls == nullptr) return;
    final send0 =
        _objc.lookupFunction<_MsgSend0Native, _MsgSend0Dart>('objc_msgSend');
    send0(cls, _selector(dvHomeWidgetAppleReloadSelector));
  }

  static Pointer<Void>? _defaultsForGroup() {
    if (_groupDefaultsTried) return _groupDefaults;
    _groupDefaultsTried = true;

    final send0 =
        _objc.lookupFunction<_MsgSend0Native, _MsgSend0Dart>('objc_msgSend');
    final send1 =
        _objc.lookupFunction<_MsgSend1Native, _MsgSend1Dart>('objc_msgSend');
    final sendUtf8 = _objc
        .lookupFunction<_MsgSendUtf8Native, _MsgSendUtf8Dart>('objc_msgSend');

    final bundle = send0(_class('NSBundle'), _selector('mainBundle'));
    if (bundle == nullptr) return null;
    final identifier = send0(bundle, _selector('bundleIdentifier'));
    if (identifier == nullptr) return null;
    final utf8 = sendUtf8(identifier, _selector('UTF8String'));
    if (utf8 == nullptr) return null;

    final String group = dvHomeWidgetAppGroup(utf8.toDartString());
    final allocated = send0(_class('NSUserDefaults'), _selector('alloc'));
    if (allocated == nullptr) return null;
    final defaults =
        send1(allocated, _selector('initWithSuiteName:'), _nsString(group));
    // Nil is what a suite this process cannot open answers with, and that is
    // the honest "this application has no widget container".
    if (defaults == nullptr) return null;
    _groupDefaults = defaults;
    return defaults;
  }

  static bool _copy(String text) {
    final send0 =
        _objc.lookupFunction<_MsgSend0Native, _MsgSend0Dart>('objc_msgSend');
    final sendBool = _objc
        .lookupFunction<_MsgSend2BoolNative, _MsgSend2BoolDart>(
            'objc_msgSend');
    final sendInt = _objc
        .lookupFunction<_MsgSendIntNative, _MsgSendIntDart>('objc_msgSend');

    final pasteboard =
        send0(_class('NSPasteboard'), _selector('generalPasteboard'));
    if (pasteboard == nullptr) return false;

    // clearContents must come first, and returns the new change count. The
    // pasteboard rejects writes made without it.
    sendInt(pasteboard, _selector('clearContents'));

    return sendBool(
      pasteboard,
      _selector('setString:forType:'),
      _nsString(text),
      _nsString('public.utf8-plain-text'),
    );
  }

  static String? _paste() {
    final send0 =
        _objc.lookupFunction<_MsgSend0Native, _MsgSend0Dart>('objc_msgSend');
    final send1 =
        _objc.lookupFunction<_MsgSend1Native, _MsgSend1Dart>('objc_msgSend');
    final sendUtf8 = _objc
        .lookupFunction<_MsgSendUtf8Native, _MsgSendUtf8Dart>('objc_msgSend');

    final pasteboard =
        send0(_class('NSPasteboard'), _selector('generalPasteboard'));
    if (pasteboard == nullptr) return null;

    final value = send1(pasteboard, _selector('stringForType:'),
        _nsString('public.utf8-plain-text'));
    // Empty pasteboard, or nothing of this type on it. Null rather than an
    // empty string, so a caller can tell the two apart.
    if (value == nullptr) return null;

    final utf8 = sendUtf8(value, _selector('UTF8String'));
    if (utf8 == nullptr) return null;
    return utf8.toDartString();
  }

  /// The main display's pixel dimensions.
  ///
  /// CoreGraphics rather than `NSScreen.frame`, deliberately: the latter
  /// returns a struct, and a struct return through `objc_msgSend` needs
  /// `objc_msgSend_stret` on some ABIs. Calling the wrong one corrupts the
  /// stack rather than failing cleanly, and this needs no messaging at all.
  static Map<String, Object?> _geometry() {
    final mainDisplay = _coreGraphics
        .lookupFunction<_CGMainDisplayIDNative, _CGMainDisplayIDDart>(
            'CGMainDisplayID')();
    final wide = _coreGraphics
        .lookupFunction<_CGDisplayPixelsNative, _CGDisplayPixelsDart>(
            'CGDisplayPixelsWide');
    final high = _coreGraphics
        .lookupFunction<_CGDisplayPixelsNative, _CGDisplayPixelsDart>(
            'CGDisplayPixelsHigh');
    return <String, Object?>{
      'width': wide(mainDisplay),
      'height': high(mainDisplay),
    };
  }
}
