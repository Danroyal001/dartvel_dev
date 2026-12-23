/// The Android half of `DV.Platform.alarms`: an `AlarmManager` alarm clock
/// and the receiver that rings it with the application closed, as Java the
/// build writes into the application.
///
/// Java for the reason the media bridge is Java: the alarm has to ring when
/// no Dart is running at all. The process may have been killed hours ago;
/// Android starts it for the receiver, and the receiver has milliseconds to
/// post the notification, far less than starting a Flutter engine. So the
/// receiver, the notification and the re-arming after a reboot are Java the
/// build compiles, and Dart only calls four static methods over JNI to
/// schedule, cancel, list and silence.
///
/// Written only for an application whose code uses alarms. Placement follows
/// call sites: an application that never sets one does not ask the person
/// for exact alarms, boot access or full-screen notifications.
library dartvel_cli.build.android_alarm_bridge;

import 'package:dartvel_core/dartvel.dart'
    show dvAndroidAlarmReceiverClass, dvAndroidAlarmsClass;

const String _dir = 'android/app/src/main/java/dev/dartvel/jni';

String _path(String jniClass) => '$_dir/${jniClass.split('/').last}.java';

final String dvAndroidAlarmsPath = _path(dvAndroidAlarmsClass);
final String dvAndroidAlarmReceiverPath = _path(dvAndroidAlarmReceiverClass);

/// Every path the bridge can write, for removing what a build that no longer
/// uses alarms left behind.
List<String> get dvAndroidAlarmAllPaths =>
    <String>[dvAndroidAlarmsPath, dvAndroidAlarmReceiverPath];

final RegExp _comment = RegExp(r'//[^\n]*|/\*[\s\S]*?\*/');
final RegExp _alarmCall = RegExp(r'\.\s*alarms\s*\.|\bDVAlarms\s*\(');

/// Whether [sources] -- the Dart files under `lib/` -- use alarms. Comments
/// do not count: a doc comment mentioning `DV.Platform.alarms` is not one.
bool dvAndroidUsesAlarms(Iterable<String> sources) {
  for (final String source in sources) {
    if (_alarmCall.hasMatch(source.replaceAll(_comment, ''))) return true;
  }
  return false;
}

/// The static methods the Dart side calls, as Java declares them. A test
/// checks every one is in the generated source, because a renamed method is
/// a NoSuchMethodError on the device and nowhere else.
const List<String> dvAndroidAlarmJavaMethods = <String>[
  'String schedule(String id, long at, String title, String body, '
      'boolean sound)',
  'boolean cancel(String id)',
  'String list()',
  'boolean silence(String id)',
];

/// What the manifest needs, and why each is there.
///
/// `SCHEDULE_EXACT_ALARM` up to API 32 and `USE_EXACT_ALARM` from 33 is the
/// pairing Android documents for alarm clocks and timers: from 33 the first
/// is denied by default on a fresh install, the second is granted at install
/// for exactly this use. Without either, `setAlarmClock` throws and the
/// receiver falls back to an inexact alarm, which can be minutes late.
const List<String> dvAndroidAlarmPermissions = <String>[
  'android.permission.POST_NOTIFICATIONS',
  'android.permission.USE_EXACT_ALARM',
  'android.permission.RECEIVE_BOOT_COMPLETED',
  'android.permission.USE_FULL_SCREEN_INTENT',
  'android.permission.VIBRATE',
];

const String _permStart = '    <!-- dartvel.alarms: start -->\n';
const String _permEnd = '    <!-- dartvel.alarms: end -->\n';
const String _appStart = '        <!-- dartvel.alarms.app: start -->\n';
const String _appEnd = '        <!-- dartvel.alarms.app: end -->\n';

String _removeBlock(String text, String start, String end) {
  final int from = text.indexOf(start);
  if (from < 0) return text;
  final int to = text.indexOf(end, from);
  if (to < 0) return text;
  return text.substring(0, from) + text.substring(to + end.length);
}

/// [manifest] with what alarms need when [used]: the permissions and the
/// receiver. Marked, so a second build rewrites rather than duplicates, and
/// an application that stops using alarms gets its manifest back as it was.
String dvAndroidAlarmManifest(String manifest, {required bool used}) {
  String out = _removeBlock(manifest, _permStart, _permEnd);
  out = _removeBlock(out, _appStart, _appEnd);
  if (!used) return out;

  final int application = out.indexOf('<application');
  final int close = out.indexOf('</application>');
  if (application < 0 || close < 0) return out;

  final StringBuffer perms = StringBuffer()..write(_permStart);
  if (!out.contains('"android.permission.SCHEDULE_EXACT_ALARM"')) {
    perms.writeln('    <uses-permission '
        'android:name="android.permission.SCHEDULE_EXACT_ALARM" '
        'android:maxSdkVersion="32"/>');
  }
  for (final String name in dvAndroidAlarmPermissions) {
    if (out.contains('"$name"')) continue;
    perms.writeln('    <uses-permission android:name="$name"/>');
  }
  perms.write(_permEnd);

  final int lineStart = out.lastIndexOf('\n', application) + 1;
  out =
      out.substring(0, lineStart) + perms.toString() + out.substring(lineStart);

  final int closeAt = out.indexOf('</application>');
  final int closeLine = out.lastIndexOf('\n', closeAt) + 1;
  final String receiver = '$_appStart'
      '        <!-- Rings DV.Platform.alarms with the application closed, and\n'
      '             puts them back after a reboot or a clock change. -->\n'
      '        <receiver\n'
      '            android:name="${dvAndroidAlarmReceiverClass.replaceAll('/', '.')}"\n'
      '            android:exported="true">\n'
      '            <intent-filter>\n'
      '                <action android:name="android.intent.action.BOOT_COMPLETED"/>\n'
      '                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>\n'
      '                <action android:name="android.intent.action.TIME_SET"/>\n'
      '                <action android:name="android.intent.action.TIMEZONE_CHANGED"/>\n'
      '            </intent-filter>\n'
      '        </receiver>\n'
      '$_appEnd';
  return out.substring(0, closeLine) + receiver + out.substring(closeLine);
}

/// The Java alarms need when [used], by path. Empty when it is not.
Map<String, String> dvAndroidAlarmSources({required bool used}) =>
    used
        ? <String, String>{
            dvAndroidAlarmsPath: _alarmsSource,
            dvAndroidAlarmReceiverPath: _receiverSource,
          }
        : const <String, String>{};

const String _header = '''
// GENERATED by dartvel build because the code under lib/ uses
// DV.Platform.alarms. Do not edit: the next build writes it again, and a
// build of an application that no longer uses alarms deletes it.
''';

const String _alarmsSource = '''
package dev.dartvel.jni;

$_header
import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.media.AudioAttributes;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import org.json.JSONArray;
import org.json.JSONObject;

/// The alarms, kept in SharedPreferences so the receiver can ring them and a
/// reboot can re-arm them with no Dart running. Dart calls the four public
/// static methods over JNI; the receiver calls the rest.
public final class DartvelAlarms {
  private DartvelAlarms() {}

  static final String PREFS = "dartvel.alarms";
  static final String KEY = "alarms";
  static final String CHANNEL_SOUND = "dartvel.alarms";
  static final String CHANNEL_SILENT = "dartvel.alarms.silent";
  static final String ACTION_RING = "dev.dartvel.jni.alarms.RING";
  static final String ACTION_STOP = "dev.dartvel.jni.alarms.STOP";
  static final String ACTION_SNOOZE = "dev.dartvel.jni.alarms.SNOOZE";
  static final String EXTRA_ID = "id";
  static final long SNOOZE_MS = 5L * 60L * 1000L;

  private static Context context() {
    return DartvelContext.context();
  }

  // --- what Dart calls ------------------------------------------------------

  /// Keeps the alarm and arms it. "platform": this alarm now rings with the
  /// application closed. Null when there is no Context to arm it with.
  public static synchronized String schedule(
      String id, long at, String title, String body, boolean sound) {
    Context context = context();
    if (context == null) return null;
    try {
      JSONObject alarm = new JSONObject();
      alarm.put("id", id);
      alarm.put("at", at);
      alarm.put("title", title);
      alarm.put("body", body);
      alarm.put("sound", sound);
      alarm.put("ringing", false);
      JSONArray all = load(context);
      put(all, alarm);
      save(context, all);
      cancelNotification(context, id);
      arm(context, alarm);
      return "platform";
    } catch (Exception error) {
      return null;
    }
  }

  public static synchronized boolean cancel(String id) {
    Context context = context();
    if (context == null) return false;
    remove(context, id);
    return true;
  }

  public static synchronized String list() {
    Context context = context();
    if (context == null) return null;
    return load(context).toString();
  }

  public static synchronized boolean silence(String id) {
    Context context = context();
    if (context == null) return false;
    cancelNotification(context, id);
    return true;
  }

  // --- what the receiver calls ----------------------------------------------

  static synchronized void ring(Context context, String id) {
    JSONArray all = load(context);
    JSONObject alarm = find(all, id);
    if (alarm == null) return;
    try {
      alarm.put("ringing", true);
    } catch (Exception ignored) {
    }
    save(context, all);
    post(context, alarm);
  }

  static synchronized void stop(Context context, String id) {
    remove(context, id);
  }

  static synchronized void snooze(Context context, String id) {
    JSONArray all = load(context);
    JSONObject alarm = find(all, id);
    cancelNotification(context, id);
    if (alarm == null) return;
    try {
      alarm.put("at", System.currentTimeMillis() + SNOOZE_MS);
      alarm.put("ringing", false);
    } catch (Exception ignored) {
    }
    save(context, all);
    arm(context, alarm);
  }

  /// After a reboot, an update or a clock change: every alarm armed again,
  /// and the ones whose time passed meanwhile rung now.
  static synchronized void rearmAll(Context context) {
    JSONArray all = load(context);
    long now = System.currentTimeMillis();
    for (int i = 0; i < all.length(); i++) {
      JSONObject alarm = all.optJSONObject(i);
      if (alarm == null) continue;
      if (alarm.optBoolean("ringing")) {
        post(context, alarm);
      } else if (alarm.optLong("at") <= now) {
        ring(context, alarm.optString("id"));
      } else {
        arm(context, alarm);
      }
    }
  }

  // --- AlarmManager ---------------------------------------------------------

  private static PendingIntent broadcast(Context context, String action, String id) {
    Intent intent = new Intent(context, DartvelAlarmReceiver.class);
    intent.setAction(action);
    intent.putExtra(EXTRA_ID, id);
    intent.setData(Uri.parse("dartvel-alarm://" + action + "/" + Uri.encode(id)));
    return PendingIntent.getBroadcast(context, (action + id).hashCode(), intent,
        PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
  }

  private static PendingIntent openApp(Context context, String id) {
    Intent launch = context.getPackageManager()
        .getLaunchIntentForPackage(context.getPackageName());
    if (launch == null) return null;
    launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
    return PendingIntent.getActivity(context, ("open" + id).hashCode(), launch,
        PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
  }

  /// setAlarmClock: exact, allowed to wake the device from Doze, and shown
  /// as the next alarm in the status bar -- the call alarm clocks are meant
  /// to use. Inexact only when exact alarms were taken away in Settings.
  private static void arm(Context context, JSONObject alarm) {
    AlarmManager manager =
        (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
    if (manager == null) return;
    String id = alarm.optString("id");
    long at = alarm.optLong("at");
    PendingIntent operation = broadcast(context, ACTION_RING, id);
    try {
      boolean exact = Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms();
      if (exact) {
        manager.setAlarmClock(
            new AlarmManager.AlarmClockInfo(at, openApp(context, id)), operation);
        return;
      }
    } catch (SecurityException refused) {
      // Fall through to the inexact alarm.
    }
    if (Build.VERSION.SDK_INT >= 23) {
      manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation);
    } else {
      manager.set(AlarmManager.RTC_WAKEUP, at, operation);
    }
  }

  private static void remove(Context context, String id) {
    JSONArray all = load(context);
    JSONArray kept = new JSONArray();
    for (int i = 0; i < all.length(); i++) {
      JSONObject alarm = all.optJSONObject(i);
      if (alarm != null && !id.equals(alarm.optString("id"))) kept.put(alarm);
    }
    save(context, kept);
    AlarmManager manager =
        (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
    if (manager != null) manager.cancel(broadcast(context, ACTION_RING, id));
    cancelNotification(context, id);
  }

  // --- the notification -----------------------------------------------------

  private static void channels(NotificationManager manager) {
    if (Build.VERSION.SDK_INT < 26) return;
    NotificationChannel sound = new NotificationChannel(
        CHANNEL_SOUND, "Alarms", NotificationManager.IMPORTANCE_HIGH);
    sound.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
        new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build());
    sound.enableVibration(true);
    sound.setVibrationPattern(new long[] {0, 600, 300, 600, 300, 600});
    sound.setBypassDnd(true);
    sound.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
    manager.createNotificationChannel(sound);
    NotificationChannel silent = new NotificationChannel(
        CHANNEL_SILENT, "Silent alarms", NotificationManager.IMPORTANCE_HIGH);
    silent.setSound(null, null);
    manager.createNotificationChannel(silent);
  }

  private static int icon(Context context) {
    int id = context.getResources().getIdentifier(
        "ic_launcher", "mipmap", context.getPackageName());
    if (id == 0) id = context.getApplicationInfo().icon;
    if (id == 0) id = android.R.drawable.ic_lock_idle_alarm;
    return id;
  }

  @SuppressWarnings("deprecation")
  private static void post(Context context, JSONObject alarm) {
    NotificationManager manager =
        (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
    if (manager == null) return;
    channels(manager);
    String id = alarm.optString("id");
    boolean sound = alarm.optBoolean("sound", true);
    Notification.Builder builder = Build.VERSION.SDK_INT >= 26
        ? new Notification.Builder(context, sound ? CHANNEL_SOUND : CHANNEL_SILENT)
        : new Notification.Builder(context);
    builder.setSmallIcon(icon(context))
        .setContentTitle(alarm.optString("title"))
        .setContentText(alarm.optString("body"))
        .setCategory(Notification.CATEGORY_ALARM)
        .setPriority(Notification.PRIORITY_MAX)
        .setVisibility(Notification.VISIBILITY_PUBLIC)
        .setOngoing(true)
        .setAutoCancel(false)
        .setDeleteIntent(broadcast(context, ACTION_STOP, id))
        .addAction(0, "Stop", broadcast(context, ACTION_STOP, id))
        .addAction(0, "Snooze 5 min", broadcast(context, ACTION_SNOOZE, id));
    if (Build.VERSION.SDK_INT < 26 && sound) {
      builder.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
          AudioManagerStream.ALARM);
      builder.setVibrate(new long[] {0, 600, 300, 600, 300, 600});
    }
    PendingIntent open = openApp(context, id);
    if (open != null) {
      builder.setContentIntent(open);
      builder.setFullScreenIntent(open, true);
    }
    Notification notification = builder.build();
    // Repeats the sound until somebody stops it, which is what makes it an
    // alarm and not a notification.
    if (sound) notification.flags |= Notification.FLAG_INSISTENT;
    try {
      manager.notify(PREFS, id.hashCode(), notification);
    } catch (SecurityException refused) {
      // Notifications switched off: nothing a receiver can do about it.
    }
  }

  private static void cancelNotification(Context context, String id) {
    NotificationManager manager =
        (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
    if (manager != null) manager.cancel(PREFS, id.hashCode());
  }

  /// AudioManager.STREAM_ALARM, named so the pre-26 path reads as what it is.
  private static final class AudioManagerStream {
    static final int ALARM = 4;
  }

  // --- storage --------------------------------------------------------------

  private static SharedPreferences prefs(Context context) {
    Context storage = Build.VERSION.SDK_INT >= 24
        ? context.createDeviceProtectedStorageContext()
        : context;
    return storage.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
  }

  static JSONArray load(Context context) {
    try {
      return new JSONArray(prefs(context).getString(KEY, "[]"));
    } catch (Exception broken) {
      return new JSONArray();
    }
  }

  private static void save(Context context, JSONArray all) {
    prefs(context).edit().putString(KEY, all.toString()).commit();
  }

  private static JSONObject find(JSONArray all, String id) {
    for (int i = 0; i < all.length(); i++) {
      JSONObject alarm = all.optJSONObject(i);
      if (alarm != null && id.equals(alarm.optString("id"))) return alarm;
    }
    return null;
  }

  private static void put(JSONArray all, JSONObject alarm) throws Exception {
    String id = alarm.getString("id");
    for (int i = 0; i < all.length(); i++) {
      JSONObject existing = all.optJSONObject(i);
      if (existing != null && id.equals(existing.optString("id"))) {
        all.put(i, alarm);
        return;
      }
    }
    all.put(alarm);
  }
}
''';

const String _receiverSource = '''
package dev.dartvel.jni;

$_header
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/// Rings an alarm, stops or snoozes it from its notification, and re-arms
/// every alarm after a reboot, an update or a clock change. Runs with no
/// Flutter engine: Android starts the process for it.
public final class DartvelAlarmReceiver extends BroadcastReceiver {
  @Override
  public void onReceive(Context context, Intent intent) {
    String action = intent == null ? null : intent.getAction();
    if (action == null) return;
    String id = intent.getStringExtra(DartvelAlarms.EXTRA_ID);
    switch (action) {
      case DartvelAlarms.ACTION_RING:
        if (id != null) DartvelAlarms.ring(context, id);
        break;
      case DartvelAlarms.ACTION_STOP:
        if (id != null) DartvelAlarms.stop(context, id);
        break;
      case DartvelAlarms.ACTION_SNOOZE:
        if (id != null) DartvelAlarms.snooze(context, id);
        break;
      default:
        // BOOT_COMPLETED, MY_PACKAGE_REPLACED, TIME_SET, TIMEZONE_CHANGED:
        // AlarmManager forgot, or its times moved.
        DartvelAlarms.rearmAll(context);
    }
  }
}
''';
