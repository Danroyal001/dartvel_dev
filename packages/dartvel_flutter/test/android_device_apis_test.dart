// The decisions the Android device-API bindings make before they reach Java:
// which orientation constant a lock is, what the battery's sticky intent
// means, which brightness the window is really at, and which intent extras a
// calendar event becomes. Plain values, so they are tested here; the JNI
// calls themselves run on a phone (the demo APK) or not at all.
import 'package:dartvel_flutter/src/platform/android/android_device_apis.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('orientation', () {
    test(
      'portrait and landscape follow the sensor both ways; any hands it back',
      () {
        // ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT, _SENSOR_LANDSCAPE,
        // _UNSPECIFIED. The plain PORTRAIT constant would pin it upright and
        // refuse the phone turned the other way up.
        expect(dvAndroidOrientationFor('portrait'), 7);
        expect(dvAndroidOrientationFor('landscape'), 6);
        expect(dvAndroidOrientationFor('any'), -1);
      },
    );

    test('a name nobody knows is refused, not read as unlocked', () {
      expect(dvAndroidOrientationFor('sideways'), isNull);
    });
  });

  group('battery', () {
    test('level is level over scale; the status code becomes a state', () {
      expect(
        dvAndroidBatteryReading(level: 42, scale: 100, status: 2),
        <String, Object?>{'level': 0.42, 'state': 'charging'},
      );
      expect(
        dvAndroidBatteryReading(level: 200, scale: 255, status: 3)['state'],
        'discharging',
      );
      expect(
        dvAndroidBatteryReading(level: 80, scale: 100, status: 4)['state'],
        'notCharging',
      );
      expect(
        dvAndroidBatteryReading(level: 100, scale: 100, status: 5)['state'],
        'full',
      );
      expect(
        dvAndroidBatteryReading(level: 50, scale: 100, status: 1)['state'],
        'unknown',
      );
    });

    test(
      'a missing extra (-1) or a zero scale is no level, not an empty battery',
      () {
        expect(
          dvAndroidBatteryReading(
            level: -1,
            scale: 100,
            status: 3,
          ).containsKey('level'),
          isFalse,
        );
        expect(
          dvAndroidBatteryReading(
            level: 50,
            scale: 0,
            status: 3,
          ).containsKey('level'),
          isFalse,
        );
      },
    );
  });

  group('brightness', () {
    test("the window's own level wins; a negative one means the system's", () {
      expect(
        dvAndroidBrightness(window: 0.3, system: 255, systemMax: 255),
        0.3,
      );
      expect(
        dvAndroidBrightness(window: -1, system: 51, systemMax: 255),
        closeTo(0.2, 1e-9),
      );
    });

    test('no reading at all is null, never zero', () {
      expect(
        dvAndroidBrightness(window: -1, system: -1, systemMax: 255),
        isNull,
      );
    });

    test('setting null asks for the system brightness back', () {
      // WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE.
      expect(dvAndroidWindowBrightness(null), -1.0);
      expect(dvAndroidWindowBrightness(0.5), 0.5);
      expect(dvAndroidWindowBrightness(4), 1.0);
    });
  });

  group('calendar', () {
    test('the insert intent carries CalendarContract extras by name', () {
      final Map<String, Object> extras = dvAndroidCalendarExtras(
        <String, Object?>{
          'title': 'Stand-up',
          'start': 1000,
          'end': 2000,
          'allDay': false,
          'location': 'Uyo',
          'notes': null,
        },
      );
      expect(extras, <String, Object>{
        'title': 'Stand-up',
        'beginTime': 1000,
        'endTime': 2000,
        'allDay': false,
        'eventLocation': 'Uyo',
      });
    });

    test('the insert goes to the events table', () {
      expect(
        dvAndroidCalendarInsertUri,
        'content://com.android.calendar/events',
      );
    });
  });

  group('review', () {
    test('the Play listing first, the web page if no store app answers', () {
      expect(dvAndroidReviewUrls('digital.sigmadev.demo'), <String>[
        'market://details?id=digital.sigmadev.demo',
        'https://play.google.com/store/apps/details?id=digital.sigmadev.demo',
      ]);
    });
  });

  test('every device-API name is claimed as implemented on Android', () {
    expect(dvAndroidDeviceApiBindings, <String>{
      'screen.keepAwake',
      'screen.lockOrientation',
      'screen.brightness',
      'screen.setBrightness',
      'battery.read',
      'review.request',
      'calendar.add',
    });
  });
}
