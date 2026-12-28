/// Keep awake, orientation lock, brightness, the battery, the Play listing
/// and a calendar event, on Android through JNI.
///
/// The window calls (`addFlags`, `setAttributes`, `setRequestedOrientation`)
/// belong on Android's main thread. Since Flutter 3.29 Dart runs there on
/// Android (the UI and platform threads are merged), which is what
/// `android_background.dart` already relies on, so they are made directly. A
/// call that throws answers false, and the demo APK in the pull request that
/// added this is where that is checked on a real phone.
///
/// None of these needs a permission. The battery is read from the sticky
/// `ACTION_BATTERY_CHANGED` intent, which `registerReceiver(null, filter)`
/// answers without registering anything; the calendar event goes to the
/// calendar app through `ACTION_INSERT`, which does the writing itself.
library dartvel_flutter.platform.android.device_apis_jni;

import 'dart:async';

import 'package:jni/jni.dart';

import 'android_capabilities.dart' show dvAndroidOpenUrlIntentFlags;
import 'android_device_apis.dart';
import 'android_kiosk_jni.dart' show DVAndroidActivities;
import 'generated/android/app/Activity.dart';
import 'generated/android/content/Context.dart';
import 'generated/android/content/Intent.dart';
import 'generated/android/content/IntentFilter.dart';
import 'generated/android/net/Uri.dart';
import 'generated/android/provider/Settings.dart';
import 'generated/android/view/Window.dart';
import 'generated/android/view/WindowManager.dart';

/// Registers the device-API bindings on [context].
class DVAndroidDeviceApis {
  const DVAndroidDeviceApis._();

  static void register(
    Context context,
    void Function(String, FutureOr<Object?> Function(Object?)) register,
  ) {
    Map<Object?, Object?> argsOf(Object? arguments) =>
        arguments is Map ? arguments : const <Object?, Object?>{};

    register(
      'screen.keepAwake',
      (Object? arguments) => _keepAwake(argsOf(arguments)['on'] != false),
    );
    register('screen.lockOrientation', (Object? arguments) {
      final int? orientation = dvAndroidOrientationFor(
        '${argsOf(arguments)['orientation'] ?? ''}',
      );
      if (orientation == null) return false;
      return _withActivity(
        (Activity activity) => activity.requestedOrientation = orientation,
      );
    });
    register('screen.brightness', (Object? _) => _brightness(context));
    register('screen.setBrightness', (Object? arguments) {
      final Object? level = argsOf(arguments)['level'];
      return _setBrightness(level is num ? level.toDouble() : null);
    });
    register('battery.read', (Object? _) => _battery(context));
    register('review.request', (Object? _) => _review(context));
    register(
      'calendar.add',
      (Object? arguments) => _addEvent(context, argsOf(arguments)),
    );
  }

  /// Runs [work] on the resumed Activity; false when there is none or it
  /// throws.
  static bool _withActivity(void Function(Activity activity) work) {
    final Activity? activity = DVAndroidActivities.current;
    if (activity == null) return false;
    try {
      work(activity);
      return true;
    } on Object {
      return false;
    }
  }

  static bool _keepAwake(bool on) => _withActivity((Activity activity) {
    final Window? window = activity.window;
    if (window == null) throw StateError('the Activity has no window');
    if (on) {
      window.addFlags(dvAndroidFlagKeepScreenOn);
    } else {
      window.clearFlags(dvAndroidFlagKeepScreenOn);
    }
  });

  static double? _brightness(Context context) {
    double window = -1;
    final Activity? activity = DVAndroidActivities.current;
    try {
      final WindowManager$LayoutParams? attributes =
          activity?.window?.attributes;
      if (attributes != null) window = attributes.screenBrightness;
    } on Object {
      // The system's, below.
    }
    int system = -1;
    try {
      system = Settings$System.getInt(
        context.contentResolver,
        Settings$System.SCREEN_BRIGHTNESS,
        -1,
      );
    } on Object {
      // Nothing reports a level.
    }
    return dvAndroidBrightness(window: window, system: system, systemMax: 255);
  }

  static bool _setBrightness(double? level) =>
      _withActivity((Activity activity) {
        final Window? window = activity.window;
        final WindowManager$LayoutParams? attributes = window?.attributes;
        if (window == null || attributes == null)
          throw StateError('the Activity has no window');
        attributes.screenBrightness = dvAndroidWindowBrightness(level);
        window.attributes = attributes;
      });

  static Map<String, Object?> _battery(Context context) {
    final Intent? sticky = context.registerReceiver(
      null,
      IntentFilter.new$1(Intent.ACTION_BATTERY_CHANGED),
    );
    if (sticky == null) return const <String, Object?>{'state': 'unknown'};
    return dvAndroidBatteryReading(
      level: sticky.getIntExtra('level'.toJString(), -1),
      scale: sticky.getIntExtra('scale'.toJString(), -1),
      status: sticky.getIntExtra('status'.toJString(), 1),
    );
  }

  static bool _start(Context context, Intent intent) {
    intent.addFlags(dvAndroidOpenUrlIntentFlags);
    try {
      context.startActivity(intent);
      return true;
    } on Object {
      // ActivityNotFoundException: nothing on the phone takes it.
      return false;
    }
  }

  static bool _review(Context context) {
    final String? package = context.packageName?.toDartString(
      releaseOriginal: true,
    );
    if (package == null || package.isEmpty) return false;
    for (final String url in dvAndroidReviewUrls(package)) {
      if (_start(
        context,
        Intent.new$3(Intent.ACTION_VIEW, Uri.parse(url.toJString())),
      ))
        return true;
    }
    return false;
  }

  static bool _addEvent(Context context, Map<Object?, Object?> event) {
    final Intent intent = Intent.new$3(
      Intent.ACTION_INSERT,
      Uri.parse(dvAndroidCalendarInsertUri.toJString()),
    );
    for (final MapEntry<String, Object> extra in dvAndroidCalendarExtras(
      event,
    ).entries) {
      final JString key = extra.key.toJString();
      switch (extra.value) {
        case final bool value:
          intent.putExtra(key, value);
        case final int value:
          // beginTime and endTime are longs; CalendarContract reads them with
          // getLongExtra and an int extra would read as the default.
          intent.putExtra$5(key, value);
        case final String value:
          intent.putExtra$8(key, value.toJString());
      }
    }
    return _start(context, intent);
  }
}
