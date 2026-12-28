// A window pinned to a display: sent there full screen, kept there, put back
// out of the way when the display is unplugged and sent back when it returns.
//
// What the church lives with is a projector that is plugged in after the
// program starts, unplugged between services and plugged back in, and an
// operator window that must never end up in front of the room. The decisions
// are tested here without a window, a display or a clock: the pin is driven by
// hand and told what the displays are.
import 'dart:ui' show Rect;

import 'package:dartvel_flutter/src/windowing/display_pin.dart';
import 'package:dartvel_flutter/src/windowing/displays.dart';
import 'package:flutter_test/flutter_test.dart';

DVDisplay display(String id, {bool primary = false, double left = 0, double width = 1920, double dpr = 1}) =>
    DVDisplay(
      id: id,
      name: 'Display $id',
      bounds: Rect.fromLTWH(left, 0, width / dpr, 1080 / dpr),
      devicePixelRatio: dpr,
      refreshRate: 60,
      isPrimary: primary,
      hasLayout: true,
    );

final DVDisplay operatorScreen = display(r'\\.\DISPLAY1', primary: true);
final DVDisplay projector = display(r'\\.\DISPLAY2', left: 1920);

/// A window that records what it was asked to do.
class RecordingTarget implements DVPinTarget {
  final List<String> calls = <String>[];
  bool accepts = true;

  @override
  Future<bool> fullscreen(bool on, {String? displayId}) async {
    calls.add('fullscreen:$on${displayId == null ? '' : ':$displayId'}');
    return accepts;
  }

  @override
  Future<bool> moveTo(String displayId) async {
    calls.add('moveTo:$displayId');
    return accepts;
  }
}

/// A window that can also say where it really is, in physical pixels.
class VerifyingTarget extends RecordingTarget implements DVPinVerifiable {
  Rect? rect;
  void Function(String? displayId)? onFullscreen;

  @override
  Future<bool> fullscreen(bool on, {String? displayId}) async {
    final bool done = await super.fullscreen(on, displayId: displayId);
    onFullscreen?.call(displayId);
    return done;
  }

  @override
  Future<Rect?> placedRect() async => rect;
}

void main() {
  group('the plan for a pinned window', () {
    test('a display that is there and not yet used means: go there', () {
      final DVPinPlan plan = DVPinPlanner.plan(
        hint: DVDisplayHint.secondary,
        displays: <DVDisplay>[operatorScreen, projector],
        placedOn: null,
      );
      expect(plan, isA<DVPinPlace>());
      expect((plan as DVPinPlace).display.id, projector.id);
    });

    test('already there and nothing changed means: leave it alone', () {
      final DVPinPlan plan = DVPinPlanner.plan(
        hint: DVDisplayHint.secondary,
        displays: <DVDisplay>[operatorScreen, projector],
        placedOn: DVPinPlacement.of(projector),
      );
      expect(plan, isA<DVPinStay>());
    });

    test('the same display at a new resolution is placed again', () {
      final DVPinPlacement before = DVPinPlacement.of(projector);
      final DVDisplay changed = display(projector.id, left: 1920, width: 1280);
      final DVPinPlan plan = DVPinPlanner.plan(
        hint: DVDisplayHint.secondary,
        displays: <DVDisplay>[operatorScreen, changed],
        placedOn: before,
      );
      expect(plan, isA<DVPinPlace>());
    });

    test('the display went away: step out of full screen onto the primary, never stay on a dead screen', () {
      final DVPinPlan plan = DVPinPlanner.plan(
        hint: DVDisplayHint.secondary,
        displays: <DVDisplay>[operatorScreen],
        placedOn: DVPinPlacement.of(projector),
      );
      expect(plan, isA<DVPinRelease>());
      expect((plan as DVPinRelease).fallback?.id, operatorScreen.id);
    });

    test('never placed and the display is not there: wait, do nothing', () {
      final DVPinPlan plan = DVPinPlanner.plan(
        hint: DVDisplayHint.secondary,
        displays: <DVDisplay>[operatorScreen],
        placedOn: null,
      );
      expect(plan, isA<DVPinStay>());
    });

    test('a hint for one named display does not fall back to another', () {
      final DVPinPlan plan = DVPinPlanner.plan(
        hint: DVDisplayHint.byId(r'\\.\DISPLAY3'),
        displays: <DVDisplay>[operatorScreen, projector],
        placedOn: null,
      );
      expect(plan, isA<DVPinStay>(), reason: 'the projector is not DISPLAY3');
    });
  });

  group('a pin watching the displays', () {
    test('goes full screen on its display at once when it is there', () async {
      final RecordingTarget window = RecordingTarget();
      final DVDisplayPin pin = DVDisplayPin.forTest(
        window,
        DVDisplayHint.secondary,
        read: () async => <DVDisplay>[operatorScreen, projector],
      );
      await pin.check();
      expect(window.calls, <String>['fullscreen:true:${projector.id}']);
      expect(pin.status.value, DVPinStatus.placed);
      expect(pin.display.value?.id, projector.id);
    });

    test('waits for a projector that is plugged in later, then goes to it', () async {
      final RecordingTarget window = RecordingTarget();
      List<DVDisplay> now = <DVDisplay>[operatorScreen];
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary, read: () async => now);
      await pin.check();
      expect(window.calls, isEmpty);
      expect(pin.status.value, DVPinStatus.waiting);

      now = <DVDisplay>[operatorScreen, projector];
      await pin.check();
      expect(window.calls, <String>['fullscreen:true:${projector.id}']);
      expect(pin.status.value, DVPinStatus.placed);
    });

    test('a check with nothing changed asks the window for nothing', () async {
      final RecordingTarget window = RecordingTarget();
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary,
          read: () async => <DVDisplay>[operatorScreen, projector]);
      await pin.check();
      window.calls.clear();
      await pin.check();
      await pin.check();
      expect(window.calls, isEmpty);
    });

    test('unplugging leaves full screen and moves to the primary; plugging back goes full screen again', () async {
      final RecordingTarget window = RecordingTarget();
      List<DVDisplay> now = <DVDisplay>[operatorScreen, projector];
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary, read: () async => now);
      await pin.check();
      window.calls.clear();

      now = <DVDisplay>[operatorScreen];
      await pin.check();
      expect(window.calls, <String>['fullscreen:false', 'moveTo:${operatorScreen.id}']);
      expect(pin.status.value, DVPinStatus.waiting);

      window.calls.clear();
      now = <DVDisplay>[operatorScreen, projector];
      await pin.check();
      expect(window.calls, <String>['fullscreen:true:${projector.id}']);
      expect(pin.status.value, DVPinStatus.placed);
    });

    test('a window that refuses is tried again at the next check, not believed placed', () async {
      final RecordingTarget window = RecordingTarget()..accepts = false;
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary,
          read: () async => <DVDisplay>[operatorScreen, projector]);
      await pin.check();
      expect(pin.status.value, DVPinStatus.waiting);
      window.accepts = true;
      await pin.check();
      expect(pin.status.value, DVPinStatus.placed);
      expect(window.calls, hasLength(2));
    });

    test('a disposed pin does nothing more', () async {
      final RecordingTarget window = RecordingTarget();
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary,
          read: () async => <DVDisplay>[operatorScreen, projector]);
      pin.dispose();
      await pin.check();
      expect(window.calls, isEmpty);
    });

    test('the same pin can be asked for another display, remembered by id', () async {
      final RecordingTarget window = RecordingTarget();
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary,
          read: () async => <DVDisplay>[operatorScreen, projector, display(r'\\.\DISPLAY3', left: 3840)]);
      await pin.check();
      window.calls.clear();
      await pin.moveToHint(DVDisplayHint.byId(r'\\.\DISPLAY3'));
      expect(window.calls, <String>['fullscreen:true:\\\\.\\DISPLAY3']);
      expect(pin.display.value?.id, r'\\.\DISPLAY3');
    });
  });

  // What Windows reports (EnumDisplayMonitors + GetMonitorInfo +
  // GetDpiForMonitor, read by dartvel_windowing): origins and sizes in physical
  // pixels, the scale beside them, and the primary flag. A church PC is often a
  // laptop at 125% or 150% with the projector at 100%, the projector left of
  // the laptop (negative origin) or right of it, plugged in after the desk.
  group('Windows display lists', () {
    List<DVDisplay> windows(List<Map<String, Object?>> rows) => DVDisplays.decode(rows);
    Map<String, Object?> monitor(int n, {required int x, int y = 0, int width = 1920, int height = 1080, double scale = 1, bool primary = false}) =>
        <String, Object?>{'id': '\\\\.\\DISPLAY$n', 'name': '\\\\.\\DISPLAY$n', 'x': x, 'y': y, 'width': width, 'height': height, 'devicePixelRatio': scale, 'isPrimary': primary};

    final List<(String, List<Map<String, Object?>>, String)> layouts = <(String, List<Map<String, Object?>>, String)>[
      ('laptop primary on the left, projector on the right', <Map<String, Object?>>[monitor(1, x: 0, primary: true), monitor(2, x: 1920)], r'\\.\DISPLAY2'),
      ('projector on the left, so at a negative origin', <Map<String, Object?>>[monitor(1, x: 0, primary: true), monitor(2, x: -1920)], r'\\.\DISPLAY2'),
      ('primary listed second, on the right', <Map<String, Object?>>[monitor(1, x: 0), monitor(2, x: 1920, primary: true)], r'\\.\DISPLAY1'),
      ('laptop at 150% (2880x1620), projector at 100% above it', <Map<String, Object?>>[monitor(1, x: 0, width: 2880, height: 1620, scale: 1.5, primary: true), monitor(2, x: 480, y: -1080)], r'\\.\DISPLAY2'),
      ('laptop at 125% (1920x1080), projector at 100% 1024x768 on the right', <Map<String, Object?>>[monitor(1, x: 0, scale: 1.25, primary: true), monitor(2, x: 1920, width: 1024, height: 768)], r'\\.\DISPLAY2'),
    ];

    for (final (String name, List<Map<String, Object?>> rows, String projectorId) in layouts) {
      test('$name: automatic is the projector, never the operator screen, and a window that covers it is left alone', () async {
        final List<DVDisplay> displays = windows(rows);
        expect(displays.where((DVDisplay d) => d.isPrimary), hasLength(1));
        final DVDisplay target = DVDisplays.resolve(displays, DVDisplayHint.secondary).display!;
        expect(target.id, projectorId);
        final Map<String, Object?> row = rows.firstWhere((Map<String, Object?> r) => r['id'] == projectorId);
        final Rect monitorRect = Rect.fromLTWH((row['x']! as num).toDouble(), (row['y']! as num).toDouble(), (row['width']! as num).toDouble(), (row['height']! as num).toDouble());
        expect(target.physicalBounds, monitorRect, reason: 'the physical rectangle is the monitor Windows reported');

        final VerifyingTarget window = VerifyingTarget();
        final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary, read: () async => displays);
        await pin.check();
        expect(window.calls, <String>['fullscreen:true:$projectorId']);
        window.rect = monitorRect;
        window.calls.clear();
        await pin.check();
        expect(window.calls, isEmpty, reason: 'a window that covers its monitor (at any scale) is not placed again');
        expect(pin.status.value, DVPinStatus.placed);
      });
    }

    test('a window Windows put back on the operator screen after it was placed is sent to the projector again', () async {
      final List<DVDisplay> displays = windows(<Map<String, Object?>>[monitor(1, x: 0, scale: 1.5, width: 2880, height: 1620, primary: true), monitor(2, x: 2880)]);
      final VerifyingTarget window = VerifyingTarget();
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary, read: () async => displays);
      await pin.check();
      // What the operator saw: the output on the main monitor, at the size
      // a DPI change gave it, while the pin said "placed".
      window.rect = const Rect.fromLTWH(0, 0, 1280, 720);
      window.calls.clear();
      await pin.check();
      expect(window.calls, <String>[r'fullscreen:true:\\.\DISPLAY2']);
    });

    test('a window half moved by a DPI change (right monitor, wrong size) is placed again', () async {
      final List<DVDisplay> displays = windows(<Map<String, Object?>>[monitor(1, x: 0, scale: 1.5, width: 2880, height: 1620, primary: true), monitor(2, x: 2880)]);
      final VerifyingTarget window = VerifyingTarget();
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary, read: () async => displays);
      await pin.check();
      window.rect = const Rect.fromLTWH(2880, 0, 1280, 720);
      window.calls.clear();
      await pin.check();
      expect(window.calls, <String>[r'fullscreen:true:\\.\DISPLAY2']);
    });

    test('placed before the window existed (no rectangle yet): checked again once it has one', () async {
      final List<DVDisplay> displays = windows(<Map<String, Object?>>[monitor(1, x: 0, primary: true), monitor(2, x: -1920)]);
      final VerifyingTarget window = VerifyingTarget();
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary, read: () async => displays);
      await pin.check();
      window.calls.clear();
      await pin.check();
      expect(window.calls, isEmpty, reason: 'nothing to read yet: no reason to ask again');
      window.rect = const Rect.fromLTWH(0, 0, 960, 540);
      window.onFullscreen = (String? id) => window.rect = const Rect.fromLTWH(-1920, 0, 1920, 1080);
      await pin.check();
      expect(window.calls, <String>[r'fullscreen:true:\\.\DISPLAY2'], reason: 'the window opened on the primary: send it');
      expect(pin.status.value, DVPinStatus.placed);
    });

    test('after placing, a window that is not where it was sent is reported waiting, not placed', () async {
      final List<DVDisplay> displays = windows(<Map<String, Object?>>[monitor(1, x: 0, primary: true), monitor(2, x: 1920)]);
      final VerifyingTarget window = VerifyingTarget()..rect = const Rect.fromLTWH(0, 0, 960, 540);
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary, read: () async => displays);
      await pin.check();
      expect(window.calls, <String>[r'fullscreen:true:\\.\DISPLAY2']);
      expect(pin.status.value, DVPinStatus.waiting, reason: 'Windows said yes but the window is still on the operator screen');
    });

    test('the projector appears late (plugged in after the desk): the window goes to it', () async {
      List<DVDisplay> now = windows(<Map<String, Object?>>[monitor(1, x: 0, scale: 1.25, primary: true)]);
      final VerifyingTarget window = VerifyingTarget()..rect = const Rect.fromLTWH(100, 100, 1200, 675);
      final DVDisplayPin pin = DVDisplayPin.forTest(window, DVDisplayHint.secondary, read: () async => now);
      await pin.check();
      expect(window.calls, isEmpty);
      now = windows(<Map<String, Object?>>[monitor(1, x: 0, scale: 1.25, primary: true), monitor(2, x: -1024, width: 1024, height: 768)]);
      window.onFullscreen = (String? id) => window.rect = const Rect.fromLTWH(-1024, 0, 1024, 768);
      await pin.check();
      expect(window.calls, <String>[r'fullscreen:true:\\.\DISPLAY2']);
      expect(pin.status.value, DVPinStatus.placed);
    });
  });
}
