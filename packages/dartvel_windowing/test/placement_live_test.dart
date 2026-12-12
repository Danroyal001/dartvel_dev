// Placing a real GTK window on a chosen display and filling it, on a virtual
// two-monitor X server under a window manager: the Linux half of what
// `window.moveTo`, `window.setFullscreen` and `window.bounds` do, and the same
// Dart orchestration (DVDisplayPin) that drives Windows.
//
// Live: needs GTK 3, an X display with two monitors and a window manager
// (Media-Bits' tool/virtual_two_display and openbox). Skipped without them.
@TestOn('linux')
library;

import 'dart:ffi' as ffi;
import 'dart:io' show Platform, Process, sleep;
import 'dart:ui' show Rect;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_windowing/dartvel_windowing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ffi.DynamicLibrary? gtk;
  String? skip;
  if (Platform.environment['DISPLAY'] == null) {
    skip = 'no X display';
  } else {
    try {
      gtk = ffi.DynamicLibrary.open('libgtk-3.so.0');
    } on ArgumentError {
      skip = 'no GTK 3';
    }
  }

  test('a window is moved onto the second display, filled, and handed back', () async {
    final lib = gtk!;
    final init = lib.lookupFunction<ffi.Int32 Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>),
        int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>)>('gtk_init_check');
    expect(init(ffi.nullptr, ffi.nullptr), isNonZero);
    final newWindow = lib.lookupFunction<ffi.Pointer<ffi.Void> Function(ffi.Int32), ffi.Pointer<ffi.Void> Function(int)>('gtk_window_new');
    final showAll = lib.lookupFunction<ffi.Void Function(ffi.Pointer<ffi.Void>), void Function(ffi.Pointer<ffi.Void>)>('gtk_widget_show_all');
    final setSize = lib.lookupFunction<ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Int32, ffi.Int32), void Function(ffi.Pointer<ffi.Void>, int, int)>('gtk_window_set_default_size');
    final pending = lib.lookupFunction<ffi.Int32 Function(), int Function()>('gtk_events_pending');
    final iterate = lib.lookupFunction<ffi.Int32 Function(), int Function()>('gtk_main_iteration');
    void settle() {
      final end = DateTime.now().add(const Duration(seconds: 2));
      while (DateTime.now().isBefore(end)) {
        while (pending() != 0) {
          iterate();
        }
        sleep(const Duration(milliseconds: 50));
      }
    }

    final window = newWindow(0);
    setSize(window, 640, 480);
    showAll(window);
    settle();

    final List<DVDisplay> displays = DVDisplays.decode(DVWindowHost.debugEnumerateDisplays());
    expect(displays.length, greaterThanOrEqualTo(2), reason: 'needs two virtual monitors');
    final DVDisplay second = displays.firstWhere((d) => !d.isPrimary);
    final DVDisplay first = displays.firstWhere((d) => d.isPrimary);

    expect(DVWindowHost.debugFullscreenLinux(window, second), isTrue);
    settle();
    final bounds = DVWindowHost.debugBoundsLinux(window)!;
    expect(bounds.fullscreen, isTrue);
    expect(bounds.rect.left, second.bounds.left, reason: 'on the second monitor, not the first');
    expect(bounds.rect.width, second.bounds.width * second.devicePixelRatio);

    expect(DVWindowHost.debugUnfullscreenLinux(window), isTrue);
    settle();
    expect(DVWindowHost.debugPlaceOnLinux(window, first), isTrue);
    settle();
    final back = DVWindowHost.debugBoundsLinux(window)!;
    expect(back.fullscreen, isFalse);
    expect(back.rect.left, lessThan(second.bounds.left), reason: 'back on the first monitor');
  }, skip: skip ?? false);
}

  test('a pin keeps a real window on the second display through an unplug and a replug', () async {
    final lib = gtk!;
    final init = lib.lookupFunction<ffi.Int32 Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>),
        int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>)>('gtk_init_check');
    expect(init(ffi.nullptr, ffi.nullptr), isNonZero);
    final newWindow = lib.lookupFunction<ffi.Pointer<ffi.Void> Function(ffi.Int32), ffi.Pointer<ffi.Void> Function(int)>('gtk_window_new');
    final showAll = lib.lookupFunction<ffi.Void Function(ffi.Pointer<ffi.Void>), void Function(ffi.Pointer<ffi.Void>)>('gtk_widget_show_all');
    final pending = lib.lookupFunction<ffi.Int32 Function(), int Function()>('gtk_events_pending');
    final iterate = lib.lookupFunction<ffi.Int32 Function(), int Function()>('gtk_main_iteration');
    void settle() {
      final end = DateTime.now().add(const Duration(milliseconds: 1500));
      while (DateTime.now().isBefore(end)) {
        while (pending() != 0) {
          iterate();
        }
        sleep(const Duration(milliseconds: 50));
      }
    }

    final window = newWindow(0);
    showAll(window);
    settle();
    final target = _GtkTarget(window, settle);
    List<DVDisplay> read() => DVDisplays.decode(DVWindowHost.debugEnumerateDisplays());
    final pin = DVDisplayPin.forTest(target, DVDisplayHint.secondary, read: () async => read());

    await pin.check();
    settle();
    expect(pin.status.value, DVPinStatus.placed, reason: 'the second monitor is there');
    var bounds = DVWindowHost.debugBoundsLinux(window)!;
    expect(bounds.fullscreen, isTrue);
    final second = read().firstWhere((d) => !d.isPrimary);
    expect(bounds.rect.left, second.bounds.left);

    // The projector cable is pulled out.
    expect(Process.runSync('xrandr', <String>['--output', 'DUMMY1', '--off']).exitCode, 0);
    await pin.check();
    settle();
    expect(pin.status.value, DVPinStatus.waiting);
    bounds = DVWindowHost.debugBoundsLinux(window)!;
    expect(bounds.fullscreen, isFalse, reason: 'never full screen on a screen that is not there');
    expect(bounds.rect.left, lessThan(1920), reason: "it sits on the operator's screen");

    // And plugged back in.
    expect(Process.runSync('xrandr', <String>['--output', 'DUMMY1', '--auto', '--right-of', 'DUMMY0']).exitCode, 0);
    settle();
    await pin.check();
    settle();
    expect(pin.status.value, DVPinStatus.placed);
    bounds = DVWindowHost.debugBoundsLinux(window)!;
    expect(bounds.fullscreen, isTrue);
    expect(bounds.rect.left, 1920);
    pin.dispose();
  }, skip: skip ?? false);
}

/// A GTK window as a pin sees it.
class _GtkTarget implements DVPinTarget {
  _GtkTarget(this.window, this.settle);

  final ffi.Pointer<ffi.Void> window;
  final void Function() settle;

  DVDisplay? _display(String? id) =>
      DVDisplays.decode(DVWindowHost.debugEnumerateDisplays()).where((d) => d.id == id).firstOrNull;

  @override
  Future<bool> fullscreen(bool on, {String? displayId}) async {
    if (!on) return DVWindowHost.debugUnfullscreenLinux(window);
    final display = _display(displayId);
    return display != null && DVWindowHost.debugFullscreenLinux(window, display);
  }

  @override
  Future<bool> moveTo(String displayId) async {
    settle();
    final display = _display(displayId);
    return display != null && DVWindowHost.debugPlaceOnLinux(window, display);
  }
}
