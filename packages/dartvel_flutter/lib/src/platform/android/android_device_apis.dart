/// The decisions the Android device-API bindings make before they reach Java.
///
/// Plain values, so they can be tested on a machine with no phone: which
/// `ActivityInfo` constant a lock is, what the battery's sticky intent means,
/// which brightness the window is really at, and which extras a calendar
/// event becomes. The JNI calls are in `android_device_apis_jni.dart`.
library dartvel_flutter.platform.android.device_apis;

/// The device-API names Android binds.
const Set<String> dvAndroidDeviceApiBindings = <String>{
  'screen.keepAwake',
  'screen.lockOrientation',
  'screen.brightness',
  'screen.setBrightness',
  'battery.read',
  'review.request',
  'calendar.add',
};

/// `WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON`.
const int dvAndroidFlagKeepScreenOn = 0x00000080;

/// The `ActivityInfo.SCREEN_ORIENTATION_*` constant for a lock name, or null
/// for a name nobody knows.
///
/// The sensor variants, so portrait is either way up and landscape either
/// side: the plain constants pin one rotation and refuse the phone held the
/// other way.
int? dvAndroidOrientationFor(String name) => switch (name) {
      'portrait' => 7, // SCREEN_ORIENTATION_SENSOR_PORTRAIT
      'landscape' => 6, // SCREEN_ORIENTATION_SENSOR_LANDSCAPE
      'any' => -1, // SCREEN_ORIENTATION_UNSPECIFIED
      _ => null,
    };

/// What `ACTION_BATTERY_CHANGED`'s extras mean.
///
/// `level` over `scale` is the fraction; a missing extra is -1 and a zero
/// scale is a battery that reports nothing, and both leave the level out
/// rather than reporting an empty battery. `status` is
/// `BatteryManager.BATTERY_STATUS_*`.
Map<String, Object?> dvAndroidBatteryReading({
  required int level,
  required int scale,
  required int status,
}) =>
    <String, Object?>{
      if (level >= 0 && scale > 0) 'level': (level / scale).clamp(0.0, 1.0),
      'state': switch (status) {
        2 => 'charging',
        3 => 'discharging',
        4 => 'notCharging',
        5 => 'full',
        _ => 'unknown',
      },
    };

/// The brightness this app's window is shown at, 0 to 1.
///
/// The window's own `screenBrightness` when the app set one; a negative
/// value there means it follows the system, whose setting is read from
/// `Settings.System.SCREEN_BRIGHTNESS` (0 to [systemMax], 255 on most
/// phones). Null when neither says anything.
double? dvAndroidBrightness({
  required double window,
  required int system,
  required int systemMax,
}) {
  if (window >= 0) return window.clamp(0.0, 1.0);
  if (system < 0 || systemMax <= 0) return null;
  return (system / systemMax).clamp(0.0, 1.0);
}

/// The window's `screenBrightness` for [level]: null is
/// `BRIGHTNESS_OVERRIDE_NONE` (-1), which gives it back to the system.
double dvAndroidWindowBrightness(double? level) => level == null ? -1.0 : level.clamp(0.0, 1.0).toDouble();

/// Where an insert intent for a calendar event points:
/// `CalendarContract.Events.CONTENT_URI`.
const String dvAndroidCalendarInsertUri = 'content://com.android.calendar/events';

/// The `CalendarContract` extras for an event from `DVCalendarEvent.toMap`.
/// Empty values are left out, so the form shows its own placeholder.
Map<String, Object> dvAndroidCalendarExtras(Map<Object?, Object?> event) {
  final Map<String, Object> extras = <String, Object>{};
  void text(String key, Object? value) {
    if (value is String && value.isNotEmpty) extras[key] = value;
  }

  text('title', event['title']);
  if (event['start'] is int) extras['beginTime'] = event['start']! as int;
  if (event['end'] is int) extras['endTime'] = event['end']! as int;
  extras['allDay'] = event['allDay'] == true;
  text('eventLocation', event['location']);
  text('description', event['notes']);
  return extras;
}

/// The app's Play listing, as the store app and then as a web page.
///
/// Google's in-app review sheet needs the Play Core library linked into the
/// app and only appears for an app installed from Play; the listing works
/// for every install and is where the person rates it.
List<String> dvAndroidReviewUrls(String packageName) => <String>[
      'market://details?id=$packageName',
      'https://play.google.com/store/apps/details?id=$packageName',
    ];
