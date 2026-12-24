/// `dartvel.android.launcher: true`: the app can be chosen as the phone's
/// home screen.
///
/// Android lists an app under Settings > Apps > Default apps > Home app only
/// when its launcher activity also answers MAIN with the HOME and DEFAULT
/// categories. And from Android 11 an app sees other installed apps only after
/// it declares, in `<queries>`, which ones it looks for; a launcher that does
/// not declare MAIN/LAUNCHER sees an empty drawer. The native folders are
/// build output, so both have to come from pubspec.yaml or a launcher cannot
/// be built with Dartvel at all.
///
/// Both blocks are marked, as the app-shortcuts block is, so a later build
/// replaces them and turning the setting off removes them.
library dartvel_cli.build.android_home_launcher;

const String _filterStart = '            <!-- dartvel.android.launcher: begin -->';
const String _filterEnd = '            <!-- dartvel.android.launcher: end -->';
const String _queriesStart = '    <!-- dartvel.android.launcher queries: begin -->';
const String _queriesEnd = '    <!-- dartvel.android.launcher queries: end -->';
/// The banner attribute this file writes: the launcher icon, or the TV banner
/// `dvWriteAndroidTvBanner` drew.
final RegExp _bannerWritten = RegExp(r' android:banner="@(?:mipmap/ic_launcher|drawable/dv_tv_banner)"');

/// Whether `dartvel.android.launcher` is true in [dartvel] (the `dartvel:` map
/// from pubspec.yaml).
bool dvAndroidHomeLauncherEnabled(Map<Object?, Object?> dartvel) {
  final Object? android = dartvel['android'];
  return android is Map && android['launcher'] == true;
}

String _strip(String manifest, String start, String end) =>
    manifest.replaceAll(RegExp('\n${RegExp.escape(start)}.*?${RegExp.escape(end)}', dotAll: true), '');

/// [manifest] with the HOME intent filter in its launcher activity and the
/// `<queries>` declaration, or with neither when [enabled] is false.
String dvAndroidHomeLauncherManifest(String manifest,
    {required bool enabled, String banner = '@mipmap/ic_launcher'}) {
  String out = _strip(_strip(manifest, _filterStart, _filterEnd), _queriesStart, _queriesEnd)
      .replaceFirst(_bannerWritten, '');
  if (!enabled) return out;

  // The TV app row shows a banner; without one it shows nothing. The app's
  // icon, unless the application already names a banner of its own.
  final int app = out.indexOf('<application');
  if (app >= 0 && !out.substring(app, out.indexOf('>', app)).contains('android:banner=')) {
    out = out.replaceFirst('<application', '<application android:banner="$banner"');
  }

  // The HOME filter, inside the activity that already answers LAUNCHER.
  final int launcher = out.indexOf('android.intent.category.LAUNCHER');
  if (launcher < 0) return out;
  final int close = out.indexOf('</activity>', launcher);
  if (close < 0) return out;
  final int closeLine = out.lastIndexOf('\n', close) + 1;
  const String filter = '$_filterStart\n'
      '            <intent-filter>\n'
      '                <action android:name="android.intent.action.MAIN"/>\n'
      '                <category android:name="android.intent.category.HOME"/>\n'
      '                <category android:name="android.intent.category.DEFAULT"/>\n'
      '            </intent-filter>\n'
      // Android TV lists apps that answer LEANBACK_LAUNCHER in its app row.
      '            <intent-filter>\n'
      '                <action android:name="android.intent.action.MAIN"/>\n'
      '                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>\n'
      '            </intent-filter>\n'
      '$_filterEnd\n';
  out = '${out.substring(0, closeLine)}$filter${out.substring(closeLine)}';

  // <queries> belongs to <manifest>, before <application>.
  final int application = out.indexOf('<application');
  if (application < 0) return out;
  final int applicationLine = out.lastIndexOf('\n', application) + 1;
  const String queries = '$_queriesStart\n'
      '    <queries>\n'
      '        <intent>\n'
      '            <action android:name="android.intent.action.MAIN"/>\n'
      '            <category android:name="android.intent.category.LAUNCHER"/>\n'
      '        </intent>\n'
      '        <!-- The other home apps: without them isDefaultLauncher sees only itself. -->\n'
      '        <intent><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.HOME"/></intent>\n'
      '        <!-- The apps behind each dock role (DV.Platform.apps.defaultFor). -->\n'
      '        <intent><action android:name="android.intent.action.DIAL"/><data android:scheme="tel"/></intent>\n'
      '        <intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="smsto"/></intent>\n'
      '        <intent><action android:name="android.intent.action.VIEW"/><category android:name="android.intent.category.BROWSABLE"/><data android:scheme="https"/></intent>\n'
      '        <intent><action android:name="android.media.action.STILL_IMAGE_CAMERA"/></intent>\n'
      '        <intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="mailto"/></intent>\n'
      '        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="geo"/></intent>\n'
      '        <!-- The screens that choose the home app (requestDefaultLauncher). -->\n'
      '        <intent><action android:name="android.settings.HOME_SETTINGS"/></intent>\n'
      '        <intent><action android:name="android.settings.MANAGE_DEFAULT_APPS_SETTINGS"/></intent>\n'
      '        <intent><action android:name="android.app.role.action.REQUEST_ROLE"/></intent>\n'
      '    </queries>\n'
      '    <!-- Pulling the notification shade down on a swipe (DV.Platform.apps.expandNotifications). -->\n'
      '    <uses-permission android:name="android.permission.EXPAND_STATUS_BAR"/>\n'
      '    <!-- Closing an app from Recents (DV.Platform.apps.closeApp): a normal permission, granted at install. -->\n'
      '    <uses-permission android:name="android.permission.KILL_BACKGROUND_PROCESSES"/>\n'
      // A TV has no touchscreen; required features would keep it off one.
      '    <uses-feature android:name="android.software.leanback" android:required="false"/>\n'
      '    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>\n'
      '$_queriesEnd\n';
  return '${out.substring(0, applicationLine)}$queries${out.substring(applicationLine)}';
}

// The wallpaper. A home app sits on the phone's wallpaper: the window asks
// for it (windowShowWallpaper) and draws no background of its own, from the
// first instant (LaunchTheme) and after (NormalTheme), and Flutter's surface
// is transparent so the frame does not paint over it. Without the first, the
// time between pressing home and the first frame is a black screen.

const String _styleStart = '        <!-- dartvel.android.launcher wallpaper: begin -->';
const String _styleEnd = '        <!-- dartvel.android.launcher wallpaper: end -->';
const String _styleBlock = '$_styleStart\n'
    '        <item name="android:windowShowWallpaper">true</item>\n'
    '        <item name="android:windowBackground">@android:color/transparent</item>\n'
    '$_styleEnd\n';

/// The res folders whose styles.xml carries the window themes: light and dark,
/// and from API 31 (Android 12) the launch theme's own files.
const List<String> dvAndroidHomeLauncherStylesFolders = <String>['values', 'values-night', 'values-v31', 'values-night-v31'];

/// Flutter's own window backgrounds, put back when the setting is turned off.
const Map<String, String> _flutterBackgrounds = <String, String>{
  'LaunchTheme': '@drawable/launch_background',
  'NormalTheme': '?android:colorBackground',
};

/// [styles] (a res/values*/styles.xml) with LaunchTheme and NormalTheme
/// showing the wallpaper, or with Flutter's backgrounds when [enabled] is
/// false.
String dvAndroidHomeLauncherStyles(String styles, {required bool enabled}) {
  String out = _strip(styles, _styleStart, _styleEnd);
  for (final MapEntry<String, String> theme in _flutterBackgrounds.entries) {
    final RegExpMatch? open = RegExp('<style\\s+name="${theme.key}"[^>]*>').firstMatch(out);
    if (open == null) continue;
    final int close = out.indexOf('</style>', open.end);
    if (close < 0) continue;
    String body = out.substring(open.end, close);
    final RegExp background = RegExp(r'\n[ \t]*<item\s+name="android:windowBackground">[^<]*</item>');
    if (enabled) {
      body = body.replaceAll(background, '');
      final int closeLine = body.lastIndexOf('\n') + 1;
      body = '${body.substring(0, closeLine)}$_styleBlock${body.substring(closeLine)}';
    } else if (!background.hasMatch(body)) {
      final int closeLine = body.lastIndexOf('\n') + 1;
      body = '${body.substring(0, closeLine)}        <item name="android:windowBackground">${theme.value}</item>\n${body.substring(closeLine)}';
    }
    out = '${out.substring(0, open.end)}$body${out.substring(close)}';
  }
  return out;
}

const String _flutterActivityLine = 'class MainActivity : FlutterActivity()';
const String _wallpaperAndBack = '    // dartvel.android.launcher: the phone\'s wallpaper shows through the app.\n'
    '    override fun getBackgroundMode(): io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode =\n'
    '        io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode.transparent\n'
    '\n'
    '    // The home app is never closed by Back: Back on its first page does nothing,\n'
    '    // as on every launcher, and the next press of home is not a cold start.\n'
    '    override fun popSystemNavigator(): Boolean = true\n';
/// The activity Dartvel 3.47.8 wrote: Home, Recents and the signals around them,
/// before app shortcuts, package changes, the shade, the lock and badges.
const String _activity3478 = 'class MainActivity : FlutterActivity() {\n'
    '$_wallpaperAndBack'
    '\n'
    '    // What the system tells a home app, told to the app as it happens over the\n'
    '    // channel DVApps listens on: Home, Recents, and the signals around them\n'
    '    // (DV.Platform.apps.homeAppSignals). Android 10 and later neither pause nor\n'
    '    // resume a home app that is already in front when Home is pressed, so the\n'
    '    // app cannot wait for a resume to find out. The Home and Recents stamps are\n'
    '    // kept on the intent too, for a press the engine was not there to hear.\n'
    '    companion object {\n'
    '        // The running activity, for the opt-in Recents service in this process.\n'
    '        @JvmStatic var dartvelCurrent: MainActivity? = null\n'
    '        // Until when a Home is the Recents service\'s own (it presses Home to\n'
    '        // close the system\'s Recents), not a press the app should answer.\n'
    '        @JvmStatic var dartvelHomeFromServiceUntil = 0L\n'
    '    }\n'
    '\n'
    '    fun dartvelSystemKey(name: String, pressedAt: Long = android.os.SystemClock.elapsedRealtime(), detail: String = "") {\n'
    '        val messenger = flutterEngine?.dartExecutor?.binaryMessenger ?: return\n'
    '        io.flutter.plugin.common.BasicMessageChannel(messenger, "dev.dartvel/system_keys", io.flutter.plugin.common.StringCodec.INSTANCE)\n'
    '            .send(if (detail.isEmpty()) "\$name:\$pressedAt" else "\$name:\$pressedAt:\$detail")\n'
    '    }\n'
    '\n'
    '    // Home pressed while the home app is in front (or bringing it back) arrives\n'
    '    // as a new intent and nothing else. DV.Platform.apps.homePresses hears it,\n'
    '    // so a launcher can close its drawer and go back to its first page. The\n'
    '    // opt-in Recents service brings the app forward the same way, naming why.\n'
    '    override fun onNewIntent(intent: android.content.Intent) {\n'
    '        val pressedAt = android.os.SystemClock.elapsedRealtime()\n'
    '        val recentsFrom = intent.getStringExtra("dev.dartvel.recentsFrom")\n'
    '        if (recentsFrom != null) {\n'
    '            intent.putExtra("dev.dartvel.recentsPressedAt", pressedAt)\n'
    '            setIntent(intent)\n'
    '            dartvelHomeFromServiceUntil = 0L\n'
    '            dartvelSystemKey("recentsReplaced", pressedAt, recentsFrom)\n'
    '        } else if (intent.hasCategory(android.content.Intent.CATEGORY_HOME)) {\n'
    '            if (pressedAt < dartvelHomeFromServiceUntil) {\n'
    '                dartvelHomeFromServiceUntil = 0L\n'
    '                dartvelSystemKey("homeByService", pressedAt)\n'
    '            } else {\n'
    '                intent.putExtra("dev.dartvel.homePressedAt", pressedAt)\n'
    '                setIntent(intent)\n'
    '                dartvelSystemKey("home", pressedAt)\n'
    '            }\n'
    '        }\n'
    '        super.onNewIntent(intent)\n'
    '    }\n'
    '\n'
    '    // ACTION_CLOSE_SYSTEM_DIALOGS, with its reason ("recentapps", "homekey",\n'
    '    // "assist"...), heard for as long as the app runs. Where the phone\'s own\n'
    '    // launcher sends "recentapps" for the Recents button and then shows\n'
    '    // nothing over another home app (HiOS can), DV.Platform.apps.recentsPresses\n'
    '    // lets the app show its own Recents.\n'
    '    private val dartvelSystemKeys = object : android.content.BroadcastReceiver() {\n'
    '        override fun onReceive(context: android.content.Context, broadcast: android.content.Intent) {\n'
    '            val pressedAt = android.os.SystemClock.elapsedRealtime()\n'
    '            val reason = broadcast.getStringExtra("reason") ?: ""\n'
    '            dartvelSystemKey("closeSystemDialogs", pressedAt, reason)\n'
    '            if (reason == "recentapps") {\n'
    '                intent?.putExtra("dev.dartvel.recentsPressedAt", pressedAt)\n'
    '                dartvelSystemKey("recents", pressedAt)\n'
    '            }\n'
    '        }\n'
    '    }\n'
    '\n'
    '    override fun onCreate(savedInstanceState: android.os.Bundle?) {\n'
    '        super.onCreate(savedInstanceState)\n'
    '        dartvelCurrent = this\n'
    '        val filter = android.content.IntentFilter(android.content.Intent.ACTION_CLOSE_SYSTEM_DIALOGS)\n'
    '        if (android.os.Build.VERSION.SDK_INT >= 33) {\n'
    '            registerReceiver(dartvelSystemKeys, filter, android.content.Context.RECEIVER_NOT_EXPORTED)\n'
    '        } else {\n'
    '            registerReceiver(dartvelSystemKeys, filter)\n'
    '        }\n'
    '    }\n'
    '\n'
    '    override fun onDestroy() {\n'
    '        try { unregisterReceiver(dartvelSystemKeys) } catch (alreadyGone: IllegalArgumentException) {}\n'
    '        if (dartvelCurrent === this) dartvelCurrent = null\n'
    '        super.onDestroy()\n'
    '    }\n'
    '\n'
    '    // What the app asks the activity: whether the person turned the opt-in\n'
    '    // Recents service on, and the settings page where they do.\n'
    '    override fun configureFlutterEngine(flutterEngine: io.flutter.embedding.engine.FlutterEngine) {\n'
    '        super.configureFlutterEngine(flutterEngine)\n'
    '        io.flutter.plugin.common.BasicMessageChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.dartvel/home_app", io.flutter.plugin.common.StringCodec.INSTANCE)\n'
    '            .setMessageHandler { question, reply ->\n'
    '                when (question) {\n'
    '                    "recentsService.isOn" -> {\n'
    '                        val on = android.provider.Settings.Secure.getString(contentResolver, "enabled_accessibility_services") ?: ""\n'
    '                        reply.reply(if (on.split(\':\').any { it.startsWith("\$packageName/") && it.endsWith("DartvelRecentsService") }) "true" else "false")\n'
    '                    }\n'
    '                    "recentsService.settings" -> {\n'
    '                        val service = android.content.ComponentName(packageName, "\$packageName.DartvelRecentsService")\n'
    '                        val declared = try {\n'
    '                            packageManager.getServiceInfo(service, 0); true\n'
    '                        } catch (notBuilt: android.content.pm.PackageManager.NameNotFoundException) { false }\n'
    // Android lets only system apps open one service's own switch; the list
    // opens scrolled to this service and highlighted where Settings reads the
    // extras, and as before where it does not.
    '                        if (declared) startActivity(android.content.Intent(android.provider.Settings.ACTION_ACCESSIBILITY_SETTINGS)\n'
    '                            .putExtra(":settings:fragment_args_key", service.flattenToString())\n'
    '                            .putExtra(":settings:show_fragment_args", android.os.Bundle().apply { putString(":settings:fragment_args_key", service.flattenToString()) }))\n'
    '                        reply.reply(if (declared) "true" else "false")\n'
    '                    }\n'
    '                    else -> reply.reply(null)\n'
    '                }\n'
    '            }\n'
    '    }\n'
    '\n'
    '    override fun onPause() {\n'
    '        dartvelSystemKey("pause")\n'
    '        super.onPause()\n'
    '    }\n'
    '\n'
    '    override fun onStop() {\n'
    '        dartvelSystemKey("stop")\n'
    '        super.onStop()\n'
    '    }\n'
    '\n'
    '    override fun onUserLeaveHint() {\n'
    '        dartvelSystemKey("userLeaveHint")\n'
    '        super.onUserLeaveHint()\n'
    '    }\n'
    '\n'
    '    override fun onWindowFocusChanged(hasFocus: Boolean) {\n'
    '        super.onWindowFocusChanged(hasFocus)\n'
    '        dartvelSystemKey("focus", detail = if (hasFocus) "gained" else "lost")\n'
    '    }\n'
    '\n'
    '    // Back reached the activity (before Flutter and the app answer it).\n'
    '    @Suppress("OVERRIDE_DEPRECATION")\n'
    '    override fun onBackPressed() {\n'
    '        dartvelSystemKey("back")\n'
    '        super.onBackPressed()\n'
    '    }\n'
    '}';

/// The activity Dartvel 0.13.51 wrote: it stamped Home and Recents on the
/// intent and left the app to read the stamp on a resume Android never sends.
const String _activity01351 = 'class MainActivity : FlutterActivity() {\n'
    '$_wallpaperAndBack'
    '\n'
    '    // Home pressed while the home app is in front (or bringing it back) arrives\n'
    '    // as a new intent and nothing else. Stamped here and kept as the intent,\n'
    '    // DV.Platform.apps.homePresses reads it when the app resumes, so a launcher\n'
    '    // can close its drawer and go back to its first page.\n'
    '    override fun onNewIntent(intent: android.content.Intent) {\n'
    '        if (intent.hasCategory(android.content.Intent.CATEGORY_HOME)) {\n'
    '            intent.putExtra("dev.dartvel.homePressedAt", android.os.SystemClock.elapsedRealtime())\n'
    '            setIntent(intent)\n'
    '        }\n'
    '        super.onNewIntent(intent)\n'
    '    }\n'
    '\n'
    '    // The Recents button pressed while the home app is in front. Some phones\n'
    '    // (HiOS among them) host Recents in their own launcher and show nothing\n'
    '    // when another app is the home app; the press still arrives as the\n'
    '    // system\'s "recentapps" broadcast. Stamped on the intent for\n'
    '    // DV.Platform.apps.recentsPresses, so the app can show its own recent apps.\n'
    '    private val dartvelSystemKeys = object : android.content.BroadcastReceiver() {\n'
    '        override fun onReceive(context: android.content.Context, broadcast: android.content.Intent) {\n'
    '            if (broadcast.getStringExtra("reason") == "recentapps") {\n'
    '                intent?.putExtra("dev.dartvel.recentsPressedAt", android.os.SystemClock.elapsedRealtime())\n'
    '            }\n'
    '        }\n'
    '    }\n'
    '\n'
    '    override fun onStart() {\n'
    '        super.onStart()\n'
    '        val filter = android.content.IntentFilter(android.content.Intent.ACTION_CLOSE_SYSTEM_DIALOGS)\n'
    '        if (android.os.Build.VERSION.SDK_INT >= 33) {\n'
    '            registerReceiver(dartvelSystemKeys, filter, android.content.Context.RECEIVER_NOT_EXPORTED)\n'
    '        } else {\n'
    '            registerReceiver(dartvelSystemKeys, filter)\n'
    '        }\n'
    '    }\n'
    '\n'
    '    override fun onStop() {\n'
    '        try { unregisterReceiver(dartvelSystemKeys) } catch (alreadyGone: IllegalArgumentException) {}\n'
    '        super.onStop()\n'
    '    }\n'
    '}';


/// [_activity01351], for the test that an activity it wrote is updated.
const String dvAndroidHomeLauncherActivity01351ForTest = _activity01351;

/// What earlier Dartvel versions wrote, recognised as Dartvel's own so a
/// build brings it up to date rather than reporting it as someone's edit.
final List<String> _earlierActivities = <String>[
  'class MainActivity : FlutterActivity() {\n$_wallpaperAndBack}',
  _activity01351,
  _activity3478,
  _transparentActivityBeforeForceStop,
];

/// [activity] (MainActivity.kt) with a transparent Flutter surface, or as
/// Flutter wrote it when [enabled] is false. Null when [enabled] and the
/// activity is not Flutter's own any more: Dartvel does not rewrite an
/// activity someone has changed.
String? dvAndroidHomeLauncherActivity(String activity, {required bool enabled}) {
  for (final String earlier in _earlierActivities) {
    if (activity.contains(earlier)) activity = activity.replaceFirst(earlier, _transparentActivity);
  }
  final bool ours = activity.contains(_transparentActivity);
  if (!enabled) return ours ? activity.replaceFirst(_transparentActivity, _flutterActivityLine) : activity;
  if (ours) return activity;
  final RegExp plain = RegExp('^${RegExp.escape(_flutterActivityLine)}[ \\t]*\$', multiLine: true);
  if (!plain.hasMatch(activity)) return null;
  return activity.replaceFirst(plain, _transparentActivity);
}

// The opt-in Recents service. A home app can never be the phone's Recents:
// that is the system's own or the phone maker's launcher
// (config_recentsComponentName), and the Recents button goes to it. An
// accessibility service the person turns on once in Settings can see the
// Recents key, the Recents button being pressed, or the system's Recents
// window opening, and bring the home app forward to show its own instead.

const String _serviceStart = '        <!-- dartvel.android.recentsService: begin -->';
const String _serviceEnd = '        <!-- dartvel.android.recentsService: end -->';

/// Whether `dartvel.android.recentsService` is true in [dartvel], on an app
/// that is also a home app (`dartvel.android.launcher: true`).
bool dvAndroidRecentsServiceEnabled(Map<Object?, Object?> dartvel) {
  final Object? android = dartvel['android'];
  return android is Map && android['launcher'] == true && android['recentsService'] == true;
}

/// [manifest] with the Recents service declared in `<application>`, or
/// without it when [enabled] is false.
String dvAndroidRecentsServiceManifest(String manifest, {required bool enabled}) {
  final String out = _strip(manifest, _serviceStart, _serviceEnd);
  if (!enabled) return out;
  final int close = out.indexOf('</application>');
  if (close < 0) return out;
  final int closeLine = out.lastIndexOf('\n', close) + 1;
  const String service = '$_serviceStart\n'
      '        <service\n'
      '            android:name=".DartvelRecentsService"\n'
      '            android:exported="true"\n'
      '            android:label="@string/dartvel_recents_service_label"\n'
      '            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">\n'
      '            <intent-filter>\n'
      '                <action android:name="android.accessibilityservice.AccessibilityService"/>\n'
      '            </intent-filter>\n'
      '            <meta-data android:name="android.accessibilityservice" android:resource="@xml/dartvel_recents_service"/>\n'
      '        </service>\n'
      '$_serviceEnd\n';
  return '${out.substring(0, closeLine)}$service${out.substring(closeLine)}';
}

/// res/xml/dartvel_recents_service.xml: what the service asks the system for.
/// Window changes and clicks (the Recents window opening, the Recents button)
/// and key events (the Recents key, where the phone sends it). It can also
/// read a window's buttons (canRetrieveWindowContent), which Force stop needs
/// to press them; the service reads a screen only while it is closing an app
/// (DV.Platform.apps.forceStop), and the description Settings shows says so.
const String dvAndroidRecentsServiceConfig = '<?xml version="1.0" encoding="utf-8"?>\n'
    '<!-- Written by dartvel build (dartvel.android.recentsService). -->\n'
    '<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"\n'
    '    android:accessibilityEventTypes="typeWindowStateChanged|typeViewClicked"\n'
    '    android:accessibilityFeedbackType="feedbackGeneric"\n'
    '    android:accessibilityFlags="flagRequestFilterKeyEvents|flagReportViewIds"\n'
    '    android:canRequestFilterKeyEvents="true"\n'
    '    android:canRetrieveWindowContent="true"\n'
    '    android:notificationTimeout="0"\n'
    '    android:description="@string/dartvel_recents_service_description"\n'
    '    android:summary="@string/dartvel_recents_service_summary"/>\n';

/// res/values/dartvel_recents_service.xml: what Settings shows the person
/// before they turn the service on. [appName] is the app's own name.
String dvAndroidRecentsServiceStrings(String appName) {
  final String name = appName.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll("'", r"\'").replaceAll('"', r'\"');
  return '<?xml version="1.0" encoding="utf-8"?>\n'
      '<!-- Written by dartvel build (dartvel.android.recentsService). -->\n'
      '<resources>\n'
      '    <string name="dartvel_recents_service_label">$name Recents</string>\n'
      '    <string name="dartvel_recents_service_summary">Show $name\\\'s recent apps when you press Recents</string>\n'
      '    <string name="dartvel_recents_service_description">While $name is your home app, pressing the Recents button shows $name\\\'s own recent apps instead of the phone\\\'s. It can also lock the screen when you double-tap the home screen. When you close an app in $name\\\'s Recents and its setting Force stop apps when closing them is on, it opens that app\\\'s App info page in Settings and presses Force stop and OK for you. For that it can read what is on the screen, but it looks at the screen only while it is doing this, and it keeps and sends nothing. Otherwise it only notices the Recents button and which window opens, and it does not read what you type.</string>\n'
      '</resources>\n';
}

/// DartvelRecentsService.kt, in the app's [package], beside its MainActivity.
String dvAndroidRecentsServiceSource(String package) => 'package $package\n'
    '\n'
    '// Written by dartvel build (dartvel.android.recentsService). Edits are replaced.\n'
    '//\n'
    '// While this app is the phone\'s home app, the Recents button shows the app\'s\n'
    '// own Recents: this service sees the Recents key, the Recents button pressed\n'
    '// or the system\'s Recents window opening, and brings the app forward. It\n'
    '// also tells the app each window that opens, for a diagnostics screen.\n'
    'class DartvelRecentsService : android.accessibilityservice.AccessibilityService() {\n'
    '    // The phone names its own Recents; nothing is guessed per brand.\n'
    '    private val systemRecents: String? by lazy {\n'
    '        val system = android.content.res.Resources.getSystem()\n'
    '        val id = system.getIdentifier("config_recentsComponentName", "string", "android")\n'
    '        if (id == 0) null else android.content.ComponentName.unflattenFromString(system.getString(id))?.packageName\n'
    '    }\n'
    '    private var replacedAt = 0L\n'
    '\n'
    '    // While the person has the service on, the app can lock the screen through it\n'
    '    // (DV.Platform.apps.lockScreen); turned off, nothing is left to call.\n'
    '    override fun onServiceConnected() {\n'
    '        super.onServiceConnected()\n'
    '        MainActivity.dartvelGlobalAction = { action -> performGlobalAction(action) }\n'
    '        MainActivity.dartvelForceStop = { target, done -> dartvelForceStop(target, done) }\n'
    '    }\n'
    '\n'
    '    override fun onUnbind(intent: android.content.Intent?): Boolean {\n'
    '        MainActivity.dartvelGlobalAction = null\n'
    '        MainActivity.dartvelForceStop = null\n'
    '        return super.onUnbind(intent)\n'
    '    }\n'
    '\n'
    '    private fun isHomeApp(): Boolean {\n'
    '        val home = android.content.Intent(android.content.Intent.ACTION_MAIN).addCategory(android.content.Intent.CATEGORY_HOME)\n'
    '        return packageManager.resolveActivity(home, android.content.pm.PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo?.packageName == packageName\n'
    '    }\n'
    '\n'
    '    private fun showOurRecents(from: String) {\n'
    '        val now = android.os.SystemClock.elapsedRealtime()\n'
    '        // One press can be seen three ways (key, button, window): answer once.\n'
    '        if (now - replacedAt < 1500 || !isHomeApp()) return\n'
    '        replacedAt = now\n'
    '        // Home first: the system\'s Recents stays drawn over a home app that is\n'
    '        // only brought forward under it. Then, once Home has landed, the app is\n'
    '        // told why it is in front, so it shows its own Recents.\n'
    '        MainActivity.dartvelHomeFromServiceUntil = now + 30000\n'
    '        performGlobalAction(GLOBAL_ACTION_HOME)\n'
    '        android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({\n'
    '            startActivity(\n'
    '                android.content.Intent(this, MainActivity::class.java)\n'
    '                    .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK or android.content.Intent.FLAG_ACTIVITY_SINGLE_TOP or android.content.Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)\n'
    '                    .putExtra("dev.dartvel.recentsFrom", from)\n'
    '            )\n'
    '        }, 600)\n'
    '    }\n'
    '\n'
    '    override fun onKeyEvent(event: android.view.KeyEvent): Boolean {\n'
    '        if (event.keyCode != android.view.KeyEvent.KEYCODE_APP_SWITCH || !isHomeApp()) return false\n'
    '        if (event.action == android.view.KeyEvent.ACTION_UP) showOurRecents("key")\n'
    '        return true\n'
    '    }\n'
    '\n'
    '    override fun onAccessibilityEvent(event: android.view.accessibility.AccessibilityEvent) {\n'
    '        val from = event.packageName?.toString() ?: return\n'
    '        val what = event.className?.toString() ?: ""\n'
    '        if (event.eventType == android.view.accessibility.AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {\n'
    '            MainActivity.dartvelCurrent?.dartvelSystemKey("window", detail = "\$from/\$what")\n'
    '            if (from != packageName && from == systemRecents && what.contains("Recents")) showOurRecents("window")\n'
    '        } else if (event.eventType == android.view.accessibility.AccessibilityEvent.TYPE_VIEW_CLICKED && from == "com.android.systemui") {\n'
    '            val label = event.contentDescription?.toString() ?: event.text.joinToString(" ")\n'
    '            MainActivity.dartvelCurrent?.dartvelSystemKey("click", detail = "\$from/\$label")\n'
    '            if (label == systemUiText("accessibility_recent")) showOurRecents("button")\n'
    '        }\n'
    '    }\n'
    '\n'
    '    // The Recents button\'s own name, in the phone\'s language, from System UI.\n'
    '    private fun systemUiText(name: String): String? = try {\n'
    '        val resources = packageManager.getResourcesForApplication("com.android.systemui")\n'
    '        val id = resources.getIdentifier(name, "string", "com.android.systemui")\n'
    '        if (id == 0) null else resources.getString(id)\n'
    '    } catch (notThere: android.content.pm.PackageManager.NameNotFoundException) { null }\n'
    '\n'
    '    // Force stop (DV.Platform.apps.forceStop). While a close is under way the\n'
    '    // service opens the app\'s App info page, presses Force stop and then the\n'
    '    // dialog\'s button, checks on the phone that the app is stopped, and goes\n'
    '    // back. It reads a screen only between the call and its answer.\n'
    '    private val forceStopHandler = android.os.Handler(android.os.Looper.getMainLooper())\n'
    '    private var forceStopping = false\n'
    '\n'
    '    // Force stop, FORCE STOP and Force-stop are one label once squashed.\n'
    '    private fun squash(text: CharSequence?): String = (text?.toString() ?: "").lowercase().filter { it.isLetterOrDigit() }\n'
    '\n'
    '    private fun walkNodes(node: android.view.accessibility.AccessibilityNodeInfo?, depth: Int, visit: (android.view.accessibility.AccessibilityNodeInfo) -> Unit) {\n'
    '        if (node == null || depth > 25) return\n'
    '        visit(node)\n'
    '        for (index in 0 until node.childCount) walkNodes(node.getChild(index), depth + 1, visit)\n'
    '    }\n'
    '\n'
    '    private fun clickableOrSelf(node: android.view.accessibility.AccessibilityNodeInfo): android.view.accessibility.AccessibilityNodeInfo {\n'
    '        var up: android.view.accessibility.AccessibilityNodeInfo? = node\n'
    '        var levels = 0\n'
    '        while (up != null && levels < 4) {\n'
    '            if (up.isClickable) return up\n'
    '            up = up.parent\n'
    '            levels++\n'
    '        }\n'
    '        return node\n'
    '    }\n'
    '\n'
    '    // The Force stop button of an App info page: by resource id first, then by\n'
    '    // its label (the labels of the phones tested; a phone with another word\n'
    '    // is answered as buttonNotFound, never guessed).\n'
    '    private fun findForceStop(root: android.view.accessibility.AccessibilityNodeInfo): android.view.accessibility.AccessibilityNodeInfo? {\n'
    '        val ids = listOf("force_stop", "forcestop")\n'
    '        val labels = listOf("forcestop")\n'
    '        var byId: android.view.accessibility.AccessibilityNodeInfo? = null\n'
    '        var byLabel: android.view.accessibility.AccessibilityNodeInfo? = null\n'
    '        walkNodes(root, 0) { node ->\n'
    '            val id = (node.viewIdResourceName ?: "").lowercase()\n'
    '            if (byId == null && ids.any { id.contains(it) }) byId = clickableOrSelf(node)\n'
    '            if (byLabel == null && (labels.contains(squash(node.text)) || labels.contains(squash(node.contentDescription)))) byLabel = clickableOrSelf(node)\n'
    '        }\n'
    '        return byId ?: byLabel\n'
    '    }\n'
    '\n'
    '    // The dialog\'s confirming button: an AlertDialog\'s positive button is\n'
    '    // android:id/button1 on AOSP and the skins built on it; else a button\n'
    '    // worded as a confirmation.\n'
    '    private fun findConfirm(root: android.view.accessibility.AccessibilityNodeInfo): android.view.accessibility.AccessibilityNodeInfo? {\n'
    '        val positive = root.findAccessibilityNodeInfosByViewId("android:id/button1")?.firstOrNull { it.isEnabled }\n'
    '        if (positive != null) return positive\n'
    '        val labels = listOf("ok", "forcestop", "yes", "stop")\n'
    '        var found: android.view.accessibility.AccessibilityNodeInfo? = null\n'
    '        walkNodes(root, 0) { node ->\n'
    '            if (found == null && node.isClickable && node.isEnabled && (node.className?.toString() ?: "").contains("Button") && labels.contains(squash(node.text))) found = node\n'
    '        }\n'
    '        return found\n'
    '    }\n'
    '\n'
    '    fun dartvelForceStop(target: String, done: (String) -> Unit) {\n'
    '        if (forceStopping) { done("busy"); return }\n'
    '        forceStopping = true\n'
    '        val began = android.os.SystemClock.elapsedRealtime()\n'
    '        // 0 looking for Force stop, 1 pressed and looking for the dialog\'s button, 2 confirmed and waiting for the phone to say stopped.\n'
    '        var phase = 0\n'
    '        var phaseAt = began\n'
    '        var sawWindow = false\n'
    '        var sawSettings = false\n'
    '        var buttonSeenAt = 0L\n'
    '        fun stoppedNow(): Boolean = try {\n'
    '            packageManager.getApplicationInfo(target, 0).flags and 0x200000 != 0\n'
    '        } catch (gone: Exception) { false }\n'
    '        fun finish(result: String) {\n'
    '            forceStopping = false\n'
    '            performGlobalAction(GLOBAL_ACTION_BACK)\n'
    '            // If Back did not land on this app (a dialog was still up), Home does.\n'
    '            forceStopHandler.postDelayed({\n'
    '                val shown = try { rootInActiveWindow?.packageName?.toString() } catch (unreadable: Exception) { null }\n'
    '                if (shown != null && shown != packageName) performGlobalAction(GLOBAL_ACTION_HOME)\n'
    '            }, 700)\n'
    '            done(result)\n'
    '        }\n'
    '        try {\n'
    '            startActivity(\n'
    '                android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.fromParts("package", target, null))\n'
    '                    .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)\n'
    '            )\n'
    '        } catch (refused: Exception) {\n'
    '            forceStopping = false\n'
    '            done("openFailed")\n'
    '            return\n'
    '        }\n'
    '        fun step() {\n'
    '            val now = android.os.SystemClock.elapsedRealtime()\n'
    '            val root = try { rootInActiveWindow } catch (unreadable: Exception) { null }\n'
    '            val from = root?.packageName?.toString()\n'
    '            if (root != null) sawWindow = true\n'
    '            if (from != null && from != packageName && from != "com.android.systemui") sawSettings = true\n'
    '            if (phase == 0 && root != null && from != packageName) {\n'
    '                val button = findForceStop(root)\n'
    '                if (button != null) {\n'
    '                    if (buttonSeenAt == 0L) buttonSeenAt = now\n'
    '                    if (button.isEnabled) {\n'
    '                        button.performAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_CLICK)\n'
    '                        phase = 1\n'
    '                        phaseAt = now\n'
    '                    } else if (now - buttonSeenAt > 1500) {\n'
    '                        // The page asks the system whether the app is running before it enables\n'
    '                        // the button; still off after that means it is not running.\n'
    '                        finish("wasNotRunning")\n'
    '                        return\n'
    '                    }\n'
    '                }\n'
    '            } else if (phase == 1 && root != null) {\n'
    '                val confirm = findConfirm(root)\n'
    '                if (confirm != null) {\n'
    '                    confirm.performAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_CLICK)\n'
    '                    phase = 2\n'
    '                    phaseAt = now\n'
    '                } else if (now - phaseAt > 2500 && stoppedNow()) {\n'
    '                    finish("stopped")\n'
    '                    return\n'
    '                }\n'
    '            } else if (phase == 2) {\n'
    '                if (stoppedNow()) {\n'
    '                    finish("stopped")\n'
    '                    return\n'
    '                }\n'
    '                if (now - phaseAt > 3500) {\n'
    '                    finish("notConfirmed")\n'
    '                    return\n'
    '                }\n'
    '            }\n'
    '            if (now - began > 14000) {\n'
    '                finish(if (phase >= 1) "notConfirmed" else if (!sawWindow) "noWindowAccess" else if (!sawSettings) "settingsNotShown" else "buttonNotFound")\n'
    '                return\n'
    '            }\n'
    '            forceStopHandler.postDelayed({ step() }, 250)\n'
    '        }\n'
    '        forceStopHandler.postDelayed({ step() }, 400)\n'
    '    }\n'
    '\n'
    '    override fun onInterrupt() {}\n'
    '}\n';

/// [_activity3478], for the test that an activity it wrote is updated.
const String dvAndroidHomeLauncherActivity3478ForTest = _activity3478;

// What every standard launcher needs from its own process, added to the
// activity 3.47.8 wrote: an app's shortcuts (LauncherApps answers the home app
// only), installs and uninstalls as they happen, the notification shade, the
// screen lock (through the opt-in accessibility service) and notification
// counts (from the badge service).

const String _companionAdditions = '        @JvmStatic var dartvelHomeFromServiceUntil = 0L\n'
    '        // The opt-in accessibility service\'s performGlobalAction while it is on\n'
    '        // (the screen lock); null while it is off.\n'
    '        @JvmStatic var dartvelGlobalAction: ((Int) -> Boolean)? = null\n'
    '        // What the badge service counts, by package, as JSON.\n'
    '        @JvmStatic var dartvelNotificationCounts = "{}"\n';

const String _packageReceiver = '    // Installs, uninstalls, updates and changes, told to the app as they happen\n'
    '    // (DV.Platform.apps.packageChanges). An update arrives as a removal and an\n'
    '    // install marked EXTRA_REPLACING, then REPLACED: told once, as "replaced".\n'
    '    private val dartvelPackages = object : android.content.BroadcastReceiver() {\n'
    '        override fun onReceive(context: android.content.Context, broadcast: android.content.Intent) {\n'
    '            val changed = broadcast.data?.schemeSpecificPart ?: return\n'
    '            val replacing = broadcast.getBooleanExtra(android.content.Intent.EXTRA_REPLACING, false)\n'
    '            val kind = when (broadcast.action) {\n'
    '                android.content.Intent.ACTION_PACKAGE_ADDED -> if (replacing) null else "added"\n'
    '                android.content.Intent.ACTION_PACKAGE_REMOVED -> if (replacing) null else "removed"\n'
    '                android.content.Intent.ACTION_PACKAGE_REPLACED -> "replaced"\n'
    '                android.content.Intent.ACTION_PACKAGE_CHANGED -> "changed"\n'
    '                else -> null\n'
    '            } ?: return\n'
    '            dartvelSystemKey("package", detail = "\$kind:\$changed")\n'
    '        }\n'
    '    }\n'
    '\n'
    '    // An app\'s own shortcuts as JSON [{id, label, icon}]: those in its manifest,\n'
    '    // then the ones it publishes, in its order, at most five, as launchers show\n'
    '    // them. LauncherApps answers only the phone\'s home app ("denied" otherwise).\n'
    '    private fun dartvelShortcuts(target: String): String {\n'
    '        if (android.os.Build.VERSION.SDK_INT < 25) return "[]"\n'
    '        val apps = getSystemService(android.content.pm.LauncherApps::class.java) ?: return "[]"\n'
    '        if (!apps.hasShortcutHostPermission()) return "denied"\n'
    '        val query = android.content.pm.LauncherApps.ShortcutQuery().setPackage(target)\n'
    '            .setQueryFlags(android.content.pm.LauncherApps.ShortcutQuery.FLAG_MATCH_MANIFEST or android.content.pm.LauncherApps.ShortcutQuery.FLAG_MATCH_DYNAMIC)\n'
    '        val found = try { apps.getShortcuts(query, android.os.Process.myUserHandle()) } catch (refused: Exception) { null } ?: return "[]"\n'
    '        val out = org.json.JSONArray()\n'
    '        for (info in found.filter { it.isEnabled }.sortedWith(compareBy({ if (it.isDeclaredInManifest) 0 else 1 }, { it.rank })).take(5)) {\n'
    '            val item = org.json.JSONObject().put("id", info.id).put("label", (info.shortLabel ?: info.longLabel ?: "").toString())\n'
    '            val icon = try { apps.getShortcutIconDrawable(info, resources.displayMetrics.densityDpi) } catch (noIcon: Exception) { null }\n'
    '            if (icon != null) dartvelPng(icon)?.let { item.put("icon", it) }\n'
    '            out.put(item)\n'
    '        }\n'
    '        return out.toString()\n'
    '    }\n'
    '\n'
    '    private fun dartvelOpenShortcut(target: String, id: String): Boolean {\n'
    '        if (android.os.Build.VERSION.SDK_INT < 25) return false\n'
    '        return try {\n'
    '            getSystemService(android.content.pm.LauncherApps::class.java)?.startShortcut(target, id, null, null, android.os.Process.myUserHandle()) != null\n'
    '        } catch (refused: Exception) { false }\n'
    '    }\n'
    '\n'
    '    // A drawable as base64 PNG, the size an app icon is drawn at.\n'
    '    private fun dartvelPng(drawable: android.graphics.drawable.Drawable): String? = try {\n'
    '        val bitmap = android.graphics.Bitmap.createBitmap(144, 144, android.graphics.Bitmap.Config.ARGB_8888)\n'
    '        drawable.setBounds(0, 0, 144, 144)\n'
    '        drawable.draw(android.graphics.Canvas(bitmap))\n'
    '        val bytes = java.io.ByteArrayOutputStream()\n'
    '        bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, bytes)\n'
    '        bitmap.recycle()\n'
    '        android.util.Base64.encodeToString(bytes.toByteArray(), android.util.Base64.NO_WRAP)\n'
    '    } catch (notDrawn: Exception) { null }\n'
    '\n'
    '    // Pulls the notification shade down, as a swipe down on a launcher does.\n'
    '    // StatusBarManager.expandNotificationsPanel has no public signature; the\n'
    '    // EXPAND_STATUS_BAR permission in the manifest lets a launcher call it.\n'
    '    @android.annotation.SuppressLint("WrongConstant")\n'
    '    private fun dartvelExpandNotifications(): Boolean = try {\n'
    '        val bar = getSystemService("statusbar")\n'
    '        Class.forName("android.app.StatusBarManager").getMethod("expandNotificationsPanel").invoke(bar)\n'
    '        true\n'
    '    } catch (refused: Exception) { false }\n'
    '\n';

const String _packageRegistration = '        val packages = android.content.IntentFilter().apply {\n'
    '            addAction(android.content.Intent.ACTION_PACKAGE_ADDED)\n'
    '            addAction(android.content.Intent.ACTION_PACKAGE_REMOVED)\n'
    '            addAction(android.content.Intent.ACTION_PACKAGE_REPLACED)\n'
    '            addAction(android.content.Intent.ACTION_PACKAGE_CHANGED)\n'
    '            addDataScheme("package")\n'
    '        }\n'
    '        // Sent only by the system (protected broadcasts).\n'
    '        if (android.os.Build.VERSION.SDK_INT >= 33) {\n'
    '            registerReceiver(dartvelPackages, packages, android.content.Context.RECEIVER_EXPORTED)\n'
    '        } else {\n'
    '            registerReceiver(dartvelPackages, packages)\n'
    '        }\n';

const String _newQuestions = '                when {\n'
    '                    question != null && question.startsWith("shortcuts.list:") -> reply.reply(dartvelShortcuts(question.removePrefix("shortcuts.list:")))\n'
    '                    question != null && question.startsWith("shortcuts.open:") -> {\n'
    '                        val rest = question.removePrefix("shortcuts.open:")\n'
    '                        val colon = rest.indexOf(\':\')\n'
    '                        reply.reply(if (colon > 0 && dartvelOpenShortcut(rest.substring(0, colon), rest.substring(colon + 1))) "true" else "false")\n'
    '                    }\n'
    '                    question == "notifications.expand" -> reply.reply(if (dartvelExpandNotifications()) "true" else "false")\n'
    '                    // AccessibilityService.GLOBAL_ACTION_LOCK_SCREEN (8), Android 9 and later.\n'
    '                    question == "screen.lock" -> reply.reply(if (android.os.Build.VERSION.SDK_INT >= 28 && dartvelGlobalAction?.invoke(8) == true) "true" else "false")\n'
    '                    question == "badges.current" -> reply.reply(dartvelNotificationCounts)\n'
    '                    question == "badges.isOn" -> {\n'
    '                        val on = android.provider.Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: ""\n'
    '                        reply.reply(if (on.split(\':\').any { it.startsWith("\$packageName/") && it.endsWith("DartvelBadgeService") }) "true" else "false")\n'
    '                    }\n'
    '                    question == "badges.settings" -> {\n'
    '                        val declared = try {\n'
    '                            packageManager.getServiceInfo(android.content.ComponentName(packageName, "\$packageName.DartvelBadgeService"), 0); true\n'
    '                        } catch (notBuilt: android.content.pm.PackageManager.NameNotFoundException) { false }\n'
    '                        if (declared) startActivity(android.content.Intent(android.provider.Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))\n'
    '                        reply.reply(if (declared) "true" else "false")\n'
    '                    }\n';

// Force stop. The service presses Force stop on the app's App info page and
// answers over the same channel as the other questions, once it is done (the
// answer can take several seconds). The badge service tells which apps show a
// foreground-service notification, for the close diagnostics.
const String _forceStopCompanion = '        @JvmStatic var dartvelGlobalAction: ((Int) -> Boolean)? = null\n'
    '        // The service\'s Force stop (DV.Platform.apps.forceStop) while it is on; null while it is off.\n'
    '        @JvmStatic var dartvelForceStop: ((String, (String) -> Unit) -> Unit)? = null\n'
    '        // Apps showing a foreground-service notification, as a JSON list, from the badge\n'
    '        // service; null while it is off, when the phone cannot say.\n'
    '        @JvmStatic var dartvelForegroundPackages: String? = null\n';

const String _forceStopQuestions = '                    question != null && question.startsWith("forceStop:") -> {\n'
    '                        val forceStopper = dartvelForceStop\n'
    '                        if (forceStopper == null) reply.reply("serviceOff") else forceStopper(question.removePrefix("forceStop:")) { answer -> reply.reply(answer) }\n'
    '                    }\n'
    '                    question == "foreground.current" -> reply.reply(dartvelForegroundPackages ?: "off")\n';

/// What `dartvel.android.launcher: true` wrote as the MainActivity before Force
/// stop: recognised as Dartvel's own, so a build updates it.
final String _transparentActivityBeforeForceStop = _activity3478
    .replaceFirst('        @JvmStatic var dartvelHomeFromServiceUntil = 0L\n', _companionAdditions)
    .replaceFirst('    override fun onCreate(savedInstanceState: android.os.Bundle?) {\n', '$_packageReceiver    override fun onCreate(savedInstanceState: android.os.Bundle?) {\n')
    .replaceFirst('            registerReceiver(dartvelSystemKeys, filter)\n        }\n', '            registerReceiver(dartvelSystemKeys, filter)\n        }\n$_packageRegistration')
    .replaceFirst('        try { unregisterReceiver(dartvelSystemKeys) } catch (alreadyGone: IllegalArgumentException) {}\n        if (dartvelCurrent', '        try { unregisterReceiver(dartvelSystemKeys) } catch (alreadyGone: IllegalArgumentException) {}\n        try { unregisterReceiver(dartvelPackages) } catch (alreadyGone: IllegalArgumentException) {}\n        if (dartvelCurrent')
    .replaceFirst('                when (question) {\n', _newQuestions)
    .replaceFirst('                    "recentsService.isOn" ->', '                    question == "recentsService.isOn" ->')
    .replaceFirst('                    "recentsService.settings" ->', '                    question == "recentsService.settings" ->');

/// What `dartvel.android.launcher: true` writes as the MainActivity now: the
/// one before Force stop, with its two questions (forceStop and foreground.current)
/// and the two things they ask of the service and the badge service.
final String _transparentActivity = _transparentActivityBeforeForceStop
    .replaceFirst('        @JvmStatic var dartvelGlobalAction: ((Int) -> Boolean)? = null\n', _forceStopCompanion)
    .replaceFirst('                    question == "notifications.expand" -> ', '$_forceStopQuestions                    question == "notifications.expand" -> ');

/// [_transparentActivityBeforeForceStop], for the test that it is updated.
final String dvAndroidHomeLauncherActivityBeforeForceStopForTest = _transparentActivityBeforeForceStop;

/// What the build writes as the MainActivity now, for tests.
final String dvAndroidHomeLauncherActivityForTest = _transparentActivity;

// Notification badges. A launcher shows a dot (or a count) on an app with
// unread notifications. Android keeps the shade's notifications for itself
// and the apps' NotificationListenerService: the person grants this app
// notification access once, and the service counts what each app shows.

const String _badgeStart = '        <!-- dartvel.android.notificationBadges: begin -->';
const String _badgeEnd = '        <!-- dartvel.android.notificationBadges: end -->';

/// Whether `dartvel.android.notificationBadges` is true in [dartvel], on an
/// app that is also a home app (`dartvel.android.launcher: true`).
bool dvAndroidBadgeServiceEnabled(Map<Object?, Object?> dartvel) {
  final Object? android = dartvel['android'];
  return android is Map && android['launcher'] == true && android['notificationBadges'] == true;
}

/// [manifest] with the badge service declared in `<application>`, or without
/// it when [enabled] is false.
String dvAndroidBadgeServiceManifest(String manifest, {required bool enabled}) {
  final String out = _strip(manifest, _badgeStart, _badgeEnd);
  if (!enabled) return out;
  final int close = out.indexOf('</application>');
  if (close < 0) return out;
  final int closeLine = out.lastIndexOf('\n', close) + 1;
  const String service = '$_badgeStart\n'
      '        <service\n'
      '            android:name=".DartvelBadgeService"\n'
      '            android:exported="true"\n'
      '            android:label="@string/dartvel_badge_service_label"\n'
      '            android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE">\n'
      '            <intent-filter>\n'
      '                <action android:name="android.service.notification.NotificationListenerService"/>\n'
      '            </intent-filter>\n'
      '        </service>\n'
      '$_badgeEnd\n';
  return '${out.substring(0, closeLine)}$service${out.substring(closeLine)}';
}

/// res/values/dartvel_badge_service.xml: the name Settings shows under
/// notification access. [appName] is the app's own name.
String dvAndroidBadgeServiceStrings(String appName) {
  final String name = appName.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll("'", r"\'").replaceAll('"', r'\"');
  return '<?xml version="1.0" encoding="utf-8"?>\n'
      '<!-- Written by dartvel build (dartvel.android.notificationBadges). -->\n'
      '<resources>\n'
      '    <string name="dartvel_badge_service_label">$name badges</string>\n'
      '</resources>\n';
}

/// DartvelBadgeService.kt, in the app's [package], beside its MainActivity.
String dvAndroidBadgeServiceSource(String package) => 'package $package\n'
    '\n'
    '// Written by dartvel build (dartvel.android.notificationBadges). Edits are replaced.\n'
    '//\n'
    '// Counts the notifications each app is showing, for badges on its icon\n'
    '// (DV.Platform.apps.notificationCounts), once the person has given this app\n'
    '// notification access. Only counts leave this service: never a title, a text\n'
    '// or who sent it.\n'
    'class DartvelBadgeService : android.service.notification.NotificationListenerService() {\n'
    '    private fun publish() {\n'
    '        val counts = HashMap<String, Int>()\n'
    '        val foreground = HashSet<String>()\n'
    '        val active = try { activeNotifications } catch (notReady: Exception) { null } ?: emptyArray()\n'
    '        val ranking = android.service.notification.NotificationListenerService.Ranking()\n'
    '        for (shown in active) {\n'
    '            // A foreground service shows a notification flagged so; the diagnostics read which apps have one.\n'
    '            if (shown.notification.flags and android.app.Notification.FLAG_FOREGROUND_SERVICE != 0) foreground.add(shown.packageName)\n'
    '            // Music, downloads and calls in progress are not unread.\n'
    '            if (shown.isOngoing) continue\n'
    '            val notification = shown.notification\n'
    '            // A group summary stands for messages already counted.\n'
    '            if (notification.flags and android.app.Notification.FLAG_GROUP_SUMMARY != 0) continue\n'
    '            // A channel the person (or the app) set to show no badge shows none.\n'
    '            if (android.os.Build.VERSION.SDK_INT >= 26 && currentRanking?.getRanking(shown.key, ranking) == true && !ranking.canShowBadge()) continue\n'
    '            counts[shown.packageName] = (counts[shown.packageName] ?: 0) + (if (notification.number > 0) notification.number else 1)\n'
    '        }\n'
    '        val json = org.json.JSONObject()\n'
    '        for ((name, count) in counts) json.put(name, count)\n'
    '        MainActivity.dartvelNotificationCounts = json.toString()\n'
    '        val foregroundList = org.json.JSONArray()\n'
    '        for (name in foreground) foregroundList.put(name)\n'
    '        MainActivity.dartvelForegroundPackages = foregroundList.toString()\n'
    '        MainActivity.dartvelCurrent?.dartvelSystemKey("badges", detail = MainActivity.dartvelNotificationCounts)\n'
    '    }\n'
    '\n'
    '    override fun onListenerConnected() = publish()\n'
    '\n'
    '    override fun onListenerDisconnected() {\n'
    '        MainActivity.dartvelNotificationCounts = "{}"\n'
    '        MainActivity.dartvelForegroundPackages = null\n'
    '        MainActivity.dartvelCurrent?.dartvelSystemKey("badges", detail = "{}")\n'
    '    }\n'
    '\n'
    '    override fun onNotificationPosted(shown: android.service.notification.StatusBarNotification) = publish()\n'
    '\n'
    '    override fun onNotificationRemoved(shown: android.service.notification.StatusBarNotification) = publish()\n'
    '}\n';
