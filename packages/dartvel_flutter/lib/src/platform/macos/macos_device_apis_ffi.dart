/// Keep awake on macOS: an IOKit power assertion,
/// `kIOPMAssertPreventUserIdleDisplaySleep`, held while the app wants it and
/// released after. Not checked on a Mac: none was available when it was
/// written.
library dartvel_flutter.platform.macos.device_apis;

import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

class DVMacosKeepAwake {
  DVMacosKeepAwake._();

  static int? _assertion;
  static const int _kCFStringEncodingUTF8 = 0x08000100;
  static const int _kIOPMAssertionLevelOn = 255;

  static DynamicLibrary get _cf => DynamicLibrary.open(
    '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation',
  );
  static DynamicLibrary get _iokit =>
      DynamicLibrary.open('/System/Library/Frameworks/IOKit.framework/IOKit');

  static Pointer<Void> _cfString(String value) {
    final Pointer<Utf8> text = value.toNativeUtf8();
    try {
      return _cf.lookupFunction<
        Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Uint32),
        Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, int)
      >('CFStringCreateWithCString')(nullptr, text, _kCFStringEncodingUTF8);
    } finally {
      calloc.free(text);
    }
  }

  static void _release(Pointer<Void> ref) {
    if (ref != nullptr)
      _cf.lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('CFRelease')(ref);
  }

  static bool set(bool on) {
    try {
      if (!on) {
        final int? held = _assertion;
        _assertion = null;
        if (held == null) return true;
        return _iokit.lookupFunction<Int32 Function(Uint32), int Function(int)>(
              'IOPMAssertionRelease',
            )(held) ==
            0;
      }
      if (_assertion != null) return true;
      final Pointer<Void> type = _cfString('PreventUserIdleDisplaySleep');
      final Pointer<Void> name = _cfString(
        'The app asked to keep the screen on',
      );
      final Pointer<Uint32> id = calloc<Uint32>();
      try {
        final int result = _iokit
            .lookupFunction<
              Int32 Function(
                Pointer<Void>,
                Uint32,
                Pointer<Void>,
                Pointer<Uint32>,
              ),
              int Function(Pointer<Void>, int, Pointer<Void>, Pointer<Uint32>)
            >(
              'IOPMAssertionCreateWithName',
            )(type, _kIOPMAssertionLevelOn, name, id);
        if (result != 0) return false;
        _assertion = id.value;
        return true;
      } finally {
        calloc.free(id);
        _release(type);
        _release(name);
      }
    } on Object {
      return false;
    }
  }

  static void register(
    void Function(String, FutureOr<Object?> Function(Object?)) register,
  ) {
    register(
      'screen.keepAwake',
      (Object? arguments) =>
          set(!(arguments is Map && arguments['on'] == false)),
    );
  }
}
