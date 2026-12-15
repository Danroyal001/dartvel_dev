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
}
