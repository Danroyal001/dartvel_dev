// Closing a window releases the EGL context its teardown leaves current.
//
// Creating a second view leaves Flutter's Linux embedder's EGL context current on the GTK main thread, which is
// why DVWindowHost releases it after creating a controller (egl_release_live_test.dart). Destroying a view runs the
// embedder's unrealize and dispose handlers on the same thread, and they make that context current again to free
// the view's GL resources and do not release it. GDK's next paint of any window then makes a GLX context current,
// libglvnd refuses with BadAccess, and GDK ends the process: found on a virtual three-display Linux machine, where
// closing the projector window ended the operator's process (tool/sim in Media-Bits, docs/testing/displays.md).
//
// Live: a real EGL context made current on this thread by a stand-in for the controller's destroy, the way the
// embedder does. Needs libEGL with Mesa's surfaceless platform; skipped where there is none.
@TestOn('linux')
library;

import 'dart:ffi' as ffi;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_windowing/dartvel_windowing.dart';
import 'package:ffi/ffi.dart' as ffi show calloc;
import 'package:flutter_test/flutter_test.dart';

const int eglPlatformSurfacelessMesa = 0x31DD;
const int eglOpenGlEsApi = 0x30A0;
const int eglNone = 0x3038;
const int eglContextClientVersion = 0x3098;

typedef _Pointer = ffi.Pointer<ffi.Void>;

/// Just enough EGL to make a context current on this thread and ask which one is.
class _Egl {
  _Egl(ffi.DynamicLibrary lib)
      : _getPlatformDisplay = lib.lookupFunction<_Pointer Function(ffi.Uint32, _Pointer, ffi.Pointer<ffi.IntPtr>),
            _Pointer Function(int, _Pointer, ffi.Pointer<ffi.IntPtr>)>('eglGetPlatformDisplay'),
        _initialize = lib.lookupFunction<ffi.Uint32 Function(_Pointer, ffi.Pointer<ffi.Int32>, ffi.Pointer<ffi.Int32>),
            int Function(_Pointer, ffi.Pointer<ffi.Int32>, ffi.Pointer<ffi.Int32>)>('eglInitialize'),
        _bindApi = lib.lookupFunction<ffi.Uint32 Function(ffi.Uint32), int Function(int)>('eglBindAPI'),
        _createContext = lib.lookupFunction<_Pointer Function(_Pointer, _Pointer, _Pointer, ffi.Pointer<ffi.Int32>),
            _Pointer Function(_Pointer, _Pointer, _Pointer, ffi.Pointer<ffi.Int32>)>('eglCreateContext'),
        _makeCurrent = lib.lookupFunction<ffi.Uint32 Function(_Pointer, _Pointer, _Pointer, _Pointer),
            int Function(_Pointer, _Pointer, _Pointer, _Pointer)>('eglMakeCurrent'),
        currentContext = lib.lookupFunction<_Pointer Function(), _Pointer Function()>('eglGetCurrentContext'),
        _destroyContext = lib.lookupFunction<ffi.Uint32 Function(_Pointer, _Pointer), int Function(_Pointer, _Pointer)>('eglDestroyContext');

  final _Pointer Function(int, _Pointer, ffi.Pointer<ffi.IntPtr>) _getPlatformDisplay;
  final int Function(_Pointer, ffi.Pointer<ffi.Int32>, ffi.Pointer<ffi.Int32>) _initialize;
  final int Function(int) _bindApi;
  final _Pointer Function(_Pointer, _Pointer, _Pointer, ffi.Pointer<ffi.Int32>) _createContext;
  final int Function(_Pointer, _Pointer, _Pointer, _Pointer) _makeCurrent;
  final _Pointer Function() currentContext;
  final int Function(_Pointer, _Pointer) _destroyContext;

  late final _Pointer display;
  late final _Pointer context;

  void setUp() {
    display = _getPlatformDisplay(eglPlatformSurfacelessMesa, ffi.nullptr, ffi.nullptr);
    expect(display, isNot(ffi.nullptr), reason: 'no surfaceless EGL display');
    expect(_initialize(display, ffi.nullptr, ffi.nullptr), isNonZero);
    expect(_bindApi(eglOpenGlEsApi), isNonZero);
    final attributes = ffi.calloc<ffi.Int32>(3);
    attributes[0] = eglContextClientVersion;
    attributes[1] = 2;
    attributes[2] = eglNone;
    context = _createContext(display, ffi.nullptr, ffi.nullptr, attributes);
    ffi.calloc.free(attributes);
    expect(context, isNot(ffi.nullptr), reason: 'could not create an EGL context');
  }

  void makeContextCurrent() => expect(_makeCurrent(display, ffi.nullptr, ffi.nullptr, context), isNonZero);

  void tearDown() {
    _makeCurrent(display, ffi.nullptr, ffi.nullptr, ffi.nullptr);
    _destroyContext(display, context);
  }
}

void main() {
  ffi.DynamicLibrary? lib;
  try {
    lib = ffi.DynamicLibrary.open('libEGL.so.1');
  } on ArgumentError {
    lib = null;
  }
  final String? skip = lib == null ? 'no libEGL on this machine' : null;

  DVWindow window() => DVWindow(
        route: const DVRouteTarget('/projector'),
        kind: DVWindowKind.regular,
        presentation: DVWindowPresentation.window,
        degradation: DVWindowDegradation.none,
      );

  test('destroying a window releases the EGL context its teardown leaves current', () {
    final egl = _Egl(lib!)..setUp();
    addTearDown(egl.tearDown);
    // The embedder's unrealize handler: makes its context current to free the view's GL resources, and returns.
    final surface = DVFlutterWindowSurfaceFactory.debugSurface(window(), destroyWindow: egl.makeContextCurrent);

    surface.destroy();

    expect(egl.currentContext(), ffi.nullptr,
        reason: 'the context stayed current on the GTK main thread, so GDK\'s next GLX paint raises BadAccess');
  }, skip: skip);

  test('destroying a window with nothing left current changes nothing', () {
    final egl = _Egl(lib!)..setUp();
    addTearDown(egl.tearDown);
    var destroyed = 0;
    final surface = DVFlutterWindowSurfaceFactory.debugSurface(window(), destroyWindow: () => destroyed++);

    surface.destroy();

    expect(destroyed, 1);
    expect(egl.currentContext(), ffi.nullptr);
  }, skip: skip);
}
