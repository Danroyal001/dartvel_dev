// `dartvel.android.launcher: true` makes the app eligible as the phone's home
// screen. Android offers an app in "Home app" only when its launcher activity
// also answers MAIN/HOME/DEFAULT, and from Android 11 an app sees other
// installed apps only after declaring which ones it queries. Neither could be
// said in pubspec.yaml, and the native folders are build output, so a launcher
// could not be built with Dartvel at all.
import 'package:dartvel_cli/src/build/android_home_launcher.dart';
import 'package:test/test.dart';

const String _manifest = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:label="dev_launcher">
        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
    </application>
</manifest>
''';

void main() {
  test('a launcher app answers HOME and DEFAULT on its launcher activity', () {
    final String out = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
    final int activity = out.indexOf('<activity');
    final int close = out.indexOf('</activity>');
    final String inside = out.substring(activity, close);
    expect(inside, contains('android.intent.category.HOME'));
    expect(inside, contains('android.intent.category.DEFAULT'));
    // The original LAUNCHER filter stays, so the app is still in the drawer.
    expect(inside, contains('android.intent.category.LAUNCHER'));
  });

  test('a launcher app declares that it queries other launchable apps', () {
    final String out = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
    final int queries = out.indexOf('<queries>');
    expect(queries, greaterThan(0));
    expect(queries, lessThan(out.indexOf('<application')), reason: '<queries> belongs to <manifest>, before <application>');
    expect(out.substring(queries, out.indexOf('</queries>')), contains('android.intent.category.LAUNCHER'));
  });

  test('running it twice changes nothing, and turning it off removes it', () {
    final String once = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
    expect(dvAndroidHomeLauncherManifest(once, enabled: true), once);
    expect(dvAndroidHomeLauncherManifest(once, enabled: false), _manifest);
  });

  test('an ordinary app is untouched', () {
    expect(dvAndroidHomeLauncherManifest(_manifest, enabled: false), _manifest);
  });

  test('the setting is read from dartvel.android.launcher', () {
    expect(dvAndroidHomeLauncherEnabled(<Object?, Object?>{'android': <Object?, Object?>{'launcher': true}}), isTrue);
    expect(dvAndroidHomeLauncherEnabled(<Object?, Object?>{'android': <Object?, Object?>{}}), isFalse);
    expect(dvAndroidHomeLauncherEnabled(<Object?, Object?>{}), isFalse);
  });

  test('a TV lists it too: the TV launcher category, no touchscreen required, a banner', () {
    final String out = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
    expect(out, contains('android.intent.category.LEANBACK_LAUNCHER'));
    expect(out, contains('<uses-feature android:name="android.software.leanback" android:required="false"/>'));
    expect(out, contains('<uses-feature android:name="android.hardware.touchscreen" android:required="false"/>'));
    expect(out, contains('android:banner="@mipmap/ic_launcher"'));
    expect(dvAndroidHomeLauncherManifest(out, enabled: true), out);
    final String off = dvAndroidHomeLauncherManifest(out, enabled: false);
    expect(off, isNot(contains('LEANBACK')));
    expect(off, isNot(contains('uses-feature')));
    expect(off, isNot(contains('android:banner')));
  });

  test('a generated TV banner is named, and turning the setting off removes it', () {
    final String out =
        dvAndroidHomeLauncherManifest(_manifest, enabled: true, banner: '@drawable/dv_tv_banner');
    expect(out, contains('android:banner="@drawable/dv_tv_banner"'));
    expect(out, isNot(contains('android:banner="@mipmap/ic_launcher"')));
    expect(dvAndroidHomeLauncherManifest(out, enabled: true, banner: '@drawable/dv_tv_banner'), out);
    expect(dvAndroidHomeLauncherManifest(out, enabled: false), isNot(contains('android:banner')));
    // Switching from the icon to a generated banner replaces it, not adds a second.
    final String before = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
    final String after =
        dvAndroidHomeLauncherManifest(before, enabled: true, banner: '@drawable/dv_tv_banner');
    expect('android:banner='.allMatches(after).length, 1);
  });

  test('it may see the apps behind each dock role and the screens that choose the home app', () {
    final String out = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
    for (final String wanted in const [
      'android.intent.action.DIAL',
      'android.intent.action.SENDTO',
      'android:scheme="smsto"',
      'android:scheme="https"',
      'android.media.action.STILL_IMAGE_CAMERA',
      'android:scheme="mailto"',
      'android:scheme="geo"',
      'android.settings.HOME_SETTINGS',
      'android.app.role.action.REQUEST_ROLE',
    ]) {
      expect(out, contains(wanted), reason: wanted);
    }
    expect(dvAndroidHomeLauncherManifest(out, enabled: true), out);
  });

  test('it can see the other home apps, or it cannot tell whether it is the home app', () {
    // isDefaultLauncher asks which app answers MAIN/HOME. With the others
    // hidden (Android 11+), the only home app it could see was itself, so it
    // always said yes and the 'make it my home app' offer never showed.
    final String out = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
    final String queries = out.substring(out.indexOf('<queries>'), out.indexOf('</queries>'));
    expect(queries, contains('android.intent.category.HOME'));
  });

  group('the wallpaper behind a home app', () {
    const String styles = '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
    </style>
    <style name="NormalTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:windowBackground">?android:colorBackground</item>
    </style>
</resources>
''';
    const String activity = '''package com.example.home

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity()
''';

    test('both window themes show the wallpaper and draw no background of their own', () {
      final String out = dvAndroidHomeLauncherStyles(styles, enabled: true);
      expect('android:windowShowWallpaper">true'.allMatches(out).length, 2);
      expect(out, isNot(contains('@drawable/launch_background')), reason: 'a black splash between the press of home and the first frame is the blank screen');
      expect(out, isNot(contains('?android:colorBackground')));
      expect('@android:color/transparent'.allMatches(out).length, 2, reason: 'one windowBackground per style; a second would be a duplicate resource');
    });

    test('writing twice is writing once, and turning it off restores Flutter\'s backgrounds', () {
      final String once = dvAndroidHomeLauncherStyles(styles, enabled: true);
      expect(dvAndroidHomeLauncherStyles(once, enabled: true), once);
      final String off = dvAndroidHomeLauncherStyles(once, enabled: false);
      expect(off, contains('@drawable/launch_background'));
      expect(off, contains('?android:colorBackground'));
      expect(off, isNot(contains('windowShowWallpaper')));
    });

    test('Android 12 and later: the launch theme in values-v31 shows the wallpaper too', () {
      // From API 31 the launch theme lives in values-v31/styles.xml; leaving
      // it out kept a full splash on Android 12 phones.
      const String v31 = '''<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:windowSplashScreenBackground">@color/dartvel_splash_background</item>
    </style>
</resources>
''';
      final String out = dvAndroidHomeLauncherStyles(v31, enabled: true);
      expect(out, contains('android:windowShowWallpaper">true'));
      expect(out, isNot(contains('@drawable/launch_background')));
      expect(out, contains('windowSplashScreenBackground'), reason: 'the splash colour stays for the system splash');
      expect(dvAndroidHomeLauncherStylesFolders, containsAll(<String>['values', 'values-night', 'values-v31', 'values-night-v31']));
    });

    test('the Flutter surface is transparent, so the wallpaper is not painted over', () {
      final String? out = dvAndroidHomeLauncherActivity(activity, enabled: true);
      expect(out, contains('override fun getBackgroundMode()'));
      expect(out, contains('BackgroundMode.transparent'));
      // Back on the home page must not close the home app: the next press of
      // home would start it cold.
      expect(out, contains('override fun popSystemNavigator(): Boolean = true'));
      expect(dvAndroidHomeLauncherActivity(out!, enabled: true), out);
      expect(dvAndroidHomeLauncherActivity(out, enabled: false), activity);
    });


    test('Home pressed while the home app is in front reaches the app: the new intent is stamped', () {
      // Android hands that press to the home app as a new intent and nothing
      // else; without the stamp the app cannot tell it from any resume, and a
      // launcher's drawer stays open when Home is pressed.
      final String out = dvAndroidHomeLauncherActivity(activity, enabled: true)!;
      expect(out, contains('override fun onNewIntent(intent: android.content.Intent)'));
      expect(out, contains('intent.hasCategory(android.content.Intent.CATEGORY_HOME)'));
      expect(out, contains('"dev.dartvel.homePressedAt"'), reason: 'the extra DVApps.homePresses reads');
      expect(out, contains('setIntent(intent)'), reason: 'getIntent() is what the binding reads');
    });


    test('the Recents button is heard while the home app is in front: the system\'s "recentapps" broadcast is stamped', () {
      // Phones whose own launcher hosts Recents (HiOS among them) can show
      // nothing when another app is the home app; the press still arrives as
      // ACTION_CLOSE_SYSTEM_DIALOGS with reason "recentapps".
      final String out = dvAndroidHomeLauncherActivity(activity, enabled: true)!;
      expect(out, contains('android.content.Intent.ACTION_CLOSE_SYSTEM_DIALOGS'));
      expect(out, contains('"recentapps"'));
      expect(out, contains('"dev.dartvel.recentsPressedAt"'));
      expect(out, contains('override fun onCreate('), reason: 'heard for as long as the app runs, in front or not');
      expect(out, contains('unregisterReceiver('), reason: 'and unregistered, or the activity leaks');
      expect(out, contains('RECEIVER_NOT_EXPORTED'), reason: 'Android 13+ wants the flag; a system broadcast still arrives');
    });
    test('Home and Recents are told to the app as they happen, not left for a resume that never comes', () {
      // Android 10+ gives a home app already in front the new intent and no
      // pause or resume (seen on an Android 12 emulator with the app as the
      // default home), so a stamp read on resume never closed the drawer.
      final String out = dvAndroidHomeLauncherActivity(activity, enabled: true)!;
      expect(out, contains('"dev.dartvel/system_keys"'), reason: 'the channel DVApps listens on');
      expect(out, contains('io.flutter.plugin.common.StringCodec.INSTANCE'));
      expect(out, contains('dartvelSystemKey("home", pressedAt)'));
      expect(out, contains('dartvelSystemKey("recents", pressedAt)'));
    });
    test('an activity written by Dartvel 0.13.51 is brought up to date', () {
      final String? out = dvAndroidHomeLauncherActivity('package com.example.home\n\nimport io.flutter.embedding.android.FlutterActivity\n\n${dvAndroidHomeLauncherActivity01351ForTest}\n', enabled: true);
      expect(out, isNotNull);
      expect(out, contains('"dev.dartvel/system_keys"'));
    });
    test('an activity written by an earlier Dartvel is brought up to date, not reported as edited', () {
      const String earlier = '''package com.example.home

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // dartvel.android.launcher: the phone's wallpaper shows through the app.
    override fun getBackgroundMode(): io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode =
        io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode.transparent

    // The home app is never closed by Back: Back on its first page does nothing,
    // as on every launcher, and the next press of home is not a cold start.
    override fun popSystemNavigator(): Boolean = true
}
''';
      final String? out = dvAndroidHomeLauncherActivity(earlier, enabled: true);
      expect(out, isNotNull);
      expect(out, contains('override fun onNewIntent('));
      expect(dvAndroidHomeLauncherActivity(out!, enabled: false), activity, reason: 'turning it off still restores Flutter\'s line');
    });
    test('a MainActivity someone changed is left alone and reported, not rewritten', () {
      const String edited = '''package com.example.home

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onResume() { super.onResume() }
}
''';
      expect(dvAndroidHomeLauncherActivity(edited, enabled: true), isNull);
      expect(dvAndroidHomeLauncherActivity(edited, enabled: false), edited, reason: 'off, there is nothing of ours to remove');
    });
  });

  group('the opt-in Recents service (dartvel.android.recentsService: true)', () {
    // A home app can never be the phone's Recents. An accessibility service
    // the person turns on once can see the system's Recents open (or the
    // Recents key) and bring the home app's own Recents instead.
    test('read from dartvel.android.recentsService, and only with the launcher on', () {
      expect(dvAndroidRecentsServiceEnabled(<Object?, Object?>{'android': <Object?, Object?>{'launcher': true, 'recentsService': true}}), isTrue);
      expect(dvAndroidRecentsServiceEnabled(<Object?, Object?>{'android': <Object?, Object?>{'recentsService': true}}), isFalse);
      expect(dvAndroidRecentsServiceEnabled(<Object?, Object?>{'android': <Object?, Object?>{'launcher': true}}), isFalse);
    });

    test('the manifest declares the service, bound only by the system, and turning it off removes it', () {
      final String launcher = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
      final String out = dvAndroidRecentsServiceManifest(launcher, enabled: true);
      expect(out, contains('android:name=".DartvelRecentsService"'));
      expect(out, contains('android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE"'));
      expect(out, contains('android.accessibilityservice.AccessibilityService'));
      expect(out, contains('@xml/dartvel_recents_service'));
      expect(out.indexOf('DartvelRecentsService'), lessThan(out.indexOf('</application>')));
      expect(dvAndroidRecentsServiceManifest(out, enabled: true), out);
      expect(dvAndroidRecentsServiceManifest(out, enabled: false), launcher);
    });

    test('the service watches window changes, clicks and keys, and says what it is for', () {
      expect(dvAndroidRecentsServiceConfig, contains('typeWindowStateChanged'));
      expect(dvAndroidRecentsServiceConfig, contains('typeViewClicked'));
      expect(dvAndroidRecentsServiceConfig, contains('android:canRequestFilterKeyEvents="true"'));
      expect(dvAndroidRecentsServiceConfig, contains('@string/dartvel_recents_service_description'));
    });

    test('force stop needs the service to read the window it presses in, and the settings say so before it is turned on', () {
      expect(dvAndroidRecentsServiceConfig, contains('android:canRetrieveWindowContent="true"'));
      expect(dvAndroidRecentsServiceConfig, contains('flagReportViewIds'), reason: 'buttons are found by resource id first');
      expect(dvAndroidRecentsServiceConfig, contains('flagRequestFilterKeyEvents'), reason: 'the Recents key still reaches the service');
      final String strings = dvAndroidRecentsServiceStrings('Dev Launcher');
      expect(strings, contains('Force stop'));
      expect(strings, contains('read what is on the screen'));
      expect(strings, isNot(contains('does not read what is on your screen')), reason: 'the old promise would now be untrue');
    });

    test('force stop opens the app info page, presses Force stop and the dialog\'s button, then goes back', () {
      final String source = dvAndroidRecentsServiceSource('com.example.home');
      expect(source, contains('fun dartvelForceStop('));
      expect(source, contains('ACTION_APPLICATION_DETAILS_SETTINGS'));
      expect(source, contains('Uri.fromParts("package", target, null)'));
      // Resource ids first, then labels.
      expect(source, contains('force_stop'));
      expect(source, contains('android:id/button1'), reason: 'an AlertDialog\'s positive button on AOSP and the skins built on it');
      expect(source, contains('"forcestop"'), reason: 'Force stop, FORCE STOP and Force-stop are one label once squashed');
      expect(source, contains('viewIdResourceName'));
      expect(source, contains('ACTION_CLICK'));
      // A disabled button is read as "not running" only after the page has had time to ask.
      expect(source, contains('isEnabled'));
      expect(source, contains('buttonSeenAt'));
      // The result is checked on the phone, not assumed from a tap.
      expect(source, contains('0x200000'), reason: 'ApplicationInfo.FLAG_STOPPED');
      expect(source, contains('GLOBAL_ACTION_BACK'));
      for (final String result in <String>['stopped', 'wasNotRunning', 'noWindowAccess', 'settingsNotShown', 'buttonNotFound', 'notConfirmed', 'openFailed', 'busy']) {
        expect(source, contains('"$result"'), reason: result);
      }
      expect(source, contains('MainActivity.dartvelForceStop = '));
      expect(source, contains('MainActivity.dartvelForceStop = null'), reason: 'a service turned off presses nothing');
      expect(source, contains('forceStopping'), reason: 'the screen is read only while a close is under way');
    });

    test('an activity written by the release before force stop is brought up to date, not reported as an edit', () {
      final String? updated = dvAndroidHomeLauncherActivity('package com.example.home\n\nimport io.flutter.embedding.android.FlutterActivity\n\n${dvAndroidHomeLauncherActivityBeforeForceStopForTest}\n', enabled: true);
      expect(updated, isNotNull);
      expect(updated, contains('question.startsWith("forceStop:")'));
      expect(updated, isNot(contains(dvAndroidHomeLauncherActivityBeforeForceStopForTest)));
    });

    test('the MainActivity hands force stop and the foreground-service list to the service and the badge service', () {
      final String out = dvAndroidHomeLauncherActivityForTest;
      expect(out, contains('question.startsWith("forceStop:")'));
      expect(out, contains('dartvelForceStop'));
      expect(out, contains('"serviceOff"'));
      expect(out, contains('question == "foreground.current"'));
      expect(out, contains('dartvelForegroundPackages'));
    });

    test('the badge service also notes which apps show a foreground-service notification', () {
      final String source = dvAndroidBadgeServiceSource('com.example.home');
      expect(source, contains('FLAG_FOREGROUND_SERVICE'));
      expect(source, contains('MainActivity.dartvelForegroundPackages ='));
      expect(source, contains('MainActivity.dartvelForegroundPackages = null'), reason: 'a listener that is off cannot say');
    });

    test('the service source is in the app\'s package and reports to the MainActivity', () {
      final String source = dvAndroidRecentsServiceSource('com.example.home');
      expect(source, startsWith('package com.example.home\n'));
      expect(source, contains('class DartvelRecentsService : android.accessibilityservice.AccessibilityService()'));
      expect(source, contains('MainActivity.dartvelCurrent'));
      expect(source, contains('KEYCODE_APP_SWITCH'));
      expect(source, contains('config_recentsComponentName'), reason: 'the phone names its own Recents; nothing is guessed per brand');
      expect(source, contains('"dev.dartvel.recentsFrom"'));
      // The system's Recents stays drawn over a home app that is brought
      // forward under it (Android 12 emulator: the home app got the intent
      // and the Recents cards stayed on screen). Home closes it first.
      expect(source, contains('performGlobalAction(GLOBAL_ACTION_HOME)'));
      expect(source.indexOf('performGlobalAction(GLOBAL_ACTION_HOME)'), lessThan(source.indexOf('startActivity(')), reason: 'Home first, then the app\'s Recents');
      // That Home is the service's, not the person's: the app must not hear
      // it as a Home press (it would close the Recents it is about to show;
      // on a slow phone the two arrive in either order).
      expect(source, contains('MainActivity.dartvelHomeFromServiceUntil ='));
      final String activityOut = dvAndroidHomeLauncherActivity('package com.example.home\n\nimport io.flutter.embedding.android.FlutterActivity\n\nclass MainActivity : FlutterActivity()\n', enabled: true)!;
      expect(activityOut, contains('var dartvelHomeFromServiceUntil'));
      expect(activityOut, contains('dartvelSystemKey("homeByService", pressedAt)'));
      // On a slow phone the service's Home arrived 17 s after the press on the
      // Android 12 emulator: the window is generous, and it ends at the first
      // Home or at the service's own request, whichever comes first.
      expect(source, contains('MainActivity.dartvelHomeFromServiceUntil = now + 30000'));
      expect(activityOut, contains('            dartvelHomeFromServiceUntil = 0L\n            dartvelSystemKey("recentsReplaced"'));
    });

    test('the MainActivity hears the service and the other Recents signals', () {
      final String out = dvAndroidHomeLauncherActivity('package com.example.home\n\nimport io.flutter.embedding.android.FlutterActivity\n\nclass MainActivity : FlutterActivity()\n', enabled: true)!;
      expect(out, contains('var dartvelCurrent: MainActivity?'));
      expect(out, contains('"dev.dartvel.recentsFrom"'));
      for (final String signal in <String>['"back"', '"pause"', '"stop"', '"userLeaveHint"', '"focus"', '"closeSystemDialogs"']) {
        expect(out, contains(signal), reason: signal);
      }
    });
  });
  group('what a standard launcher needs from its activity', () {
    // Every standard Android launcher (Pixel, Lawnchair, Nova, Niagara) shows
    // an app's own shortcuts on a long press, follows installs and
    // uninstalls at once, pulls the notification shade down on a swipe and
    // can lock the screen on a double tap. Android gives each of these to
    // the home app's own process, so the build writes them into the
    // MainActivity and the app asks over dev.dartvel/home_app.
    final String out = dvAndroidHomeLauncherActivity('package com.example.home\n\nimport io.flutter.embedding.android.FlutterActivity\n\nclass MainActivity : FlutterActivity()\n', enabled: true)!;

    test('an app\'s shortcuts come from LauncherApps, and only the home app may read them', () {
      expect(out, contains('"shortcuts.list:"'));
      expect(out, contains('android.content.pm.LauncherApps'));
      expect(out, contains('hasShortcutHostPermission()'));
      expect(out, contains('"denied"'), reason: 'DVApps.shortcuts tells the app it must be the home app first');
      expect(out, contains('FLAG_MATCH_MANIFEST'));
      expect(out, contains('FLAG_MATCH_DYNAMIC'));
      expect(out, contains('getShortcutIconDrawable('));
      expect(out, contains('"shortcuts.open:"'));
      expect(out, contains('startShortcut('));
      expect(out, contains('Build.VERSION.SDK_INT < 25'), reason: 'LauncherApps shortcuts arrived in Android 7.1');
    });

    test('installs, uninstalls and updates are told to the app as they happen', () {
      for (final String action in <String>['ACTION_PACKAGE_ADDED', 'ACTION_PACKAGE_REMOVED', 'ACTION_PACKAGE_CHANGED', 'ACTION_PACKAGE_REPLACED']) {
        expect(out, contains('android.content.Intent.$action'), reason: action);
      }
      expect(out, contains('addDataScheme("package")'));
      expect(out, contains('EXTRA_REPLACING'), reason: 'an update is one "replaced", not a removal and an install');
      expect(out, contains('dartvelSystemKey("package"'));
      expect(out, contains('unregisterReceiver(dartvelPackages)'));
    });

    test('the shade is pulled down by StatusBarManager, and the manifest asks for it', () {
      expect(out, contains('"notifications.expand"'));
      expect(out, contains('expandNotificationsPanel'));
      expect(dvAndroidHomeLauncherManifest(_manifest, enabled: true), contains('android.permission.EXPAND_STATUS_BAR'));
      expect(dvAndroidHomeLauncherManifest(dvAndroidHomeLauncherManifest(_manifest, enabled: true), enabled: false), _manifest, reason: 'turning it off removes the permission too');
    });

    test('closing another app needs the normal KILL_BACKGROUND_PROCESSES permission, and turning the launcher off removes it', () {
      final String on = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
      expect(on, contains('<uses-permission android:name="android.permission.KILL_BACKGROUND_PROCESSES"/>'));
      expect(RegExp('KILL_BACKGROUND_PROCESSES').allMatches(dvAndroidHomeLauncherManifest(on, enabled: true)).length, 1, reason: 'a second build does not declare it twice');
      expect(dvAndroidHomeLauncherManifest(on, enabled: false), _manifest);
    });

    test('the screen is locked through the opt-in accessibility service, when it is on', () {
      expect(out, contains('"screen.lock"'));
      expect(out, contains('var dartvelGlobalAction'));
      final String service = dvAndroidRecentsServiceSource('com.example.home');
      expect(service, contains('MainActivity.dartvelGlobalAction = { action -> performGlobalAction(action) }'));
      expect(service, contains('override fun onServiceConnected()'));
      expect(service, contains('MainActivity.dartvelGlobalAction = null'), reason: 'a service turned off locks nothing');
      expect(dvAndroidRecentsServiceStrings('Dev Launcher'), contains('lock'), reason: 'Settings says what the service can do before it is turned on');
    });

    test('notification counts are read from the badge service and its settings opened', () {
      expect(out, contains('"badges.current"'));
      expect(out, contains('"badges.isOn"'));
      expect(out, contains('"badges.settings"'));
      expect(out, contains('enabled_notification_listeners'));
      expect(out, contains('ACTION_NOTIFICATION_LISTENER_SETTINGS'));
      expect(out, contains('var dartvelNotificationCounts'));
    });

    test('every addition lands in the activity, and the question switch stays one kind', () {
      // The activity is the 3.47.8 one with additions spliced in; a splice that
      // missed would leave Kotlin that does not compile or never runs.
      expect(out, contains('                when {\n'), reason: 'the switch takes conditions now');
      expect(out, isNot(contains('when (question)')));
      expect(out, isNot(contains(RegExp(r'^\s+"[\w.]+" ->', multiLine: true))), reason: 'a bare string in a condition switch does not compile');
      expect(out, contains('question == "recentsService.isOn" ->'));
      expect(out, contains('question == "recentsService.settings" ->'));
      // Android lets only system apps open one service's own switch, so the list
      // opens scrolled to the Recents service and highlighted where Settings
      // supports it (ignored where it does not).
      expect(out, contains('putExtra(":settings:fragment_args_key", service.flattenToString())'));
      expect(out, contains('putExtra(":settings:show_fragment_args", android.os.Bundle().apply { putString(":settings:fragment_args_key", service.flattenToString()) })'));
      expect(out, contains('registerReceiver(dartvelPackages, packages'));
      expect(out, contains('private val dartvelPackages'));
      expect(out, contains('@JvmStatic var dartvelHomeFromServiceUntil = 0L'));
      expect(out.indexOf('private val dartvelPackages'), lessThan(out.indexOf('override fun onCreate(')));
    });

    test('an activity written by Dartvel 3.47.8 is brought up to date', () {
      final String? updated = dvAndroidHomeLauncherActivity('package com.example.home\n\nimport io.flutter.embedding.android.FlutterActivity\n\n${dvAndroidHomeLauncherActivity3478ForTest}\n', enabled: true);
      expect(updated, isNotNull);
      expect(updated, contains('"shortcuts.list:"'));
      expect(dvAndroidHomeLauncherActivity(updated!, enabled: false), contains('class MainActivity : FlutterActivity()\n'));
    });
  });

  group('notification badges (dartvel.android.notificationBadges: true)', () {
    test('read from dartvel.android.notificationBadges, and only with the launcher on', () {
      expect(dvAndroidBadgeServiceEnabled(<Object?, Object?>{'android': <Object?, Object?>{'launcher': true, 'notificationBadges': true}}), isTrue);
      expect(dvAndroidBadgeServiceEnabled(<Object?, Object?>{'android': <Object?, Object?>{'notificationBadges': true}}), isFalse);
      expect(dvAndroidBadgeServiceEnabled(<Object?, Object?>{'android': <Object?, Object?>{'launcher': true}}), isFalse);
    });

    test('the manifest declares the listener, bound only by the system, and turning it off removes it', () {
      final String launcher = dvAndroidHomeLauncherManifest(_manifest, enabled: true);
      final String declared = dvAndroidBadgeServiceManifest(launcher, enabled: true);
      expect(declared, contains('android:name=".DartvelBadgeService"'));
      expect(declared, contains('android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"'));
      expect(declared, contains('android.service.notification.NotificationListenerService'));
      expect(declared.indexOf('DartvelBadgeService'), lessThan(declared.indexOf('</application>')));
      expect(dvAndroidBadgeServiceManifest(declared, enabled: true), declared);
      expect(dvAndroidBadgeServiceManifest(declared, enabled: false), launcher);
    });

    test('the service counts what a badge shows and tells the MainActivity', () {
      final String source = dvAndroidBadgeServiceSource('com.example.home');
      expect(source, startsWith('package com.example.home\n'));
      expect(source, contains('class DartvelBadgeService : android.service.notification.NotificationListenerService()'));
      expect(source, contains('isOngoing'), reason: 'music and downloads are not unread');
      expect(source, contains('FLAG_GROUP_SUMMARY'), reason: 'a group summary is not one more message');
      expect(source, contains('canShowBadge()'), reason: 'a channel with badges off shows none, as on Pixel');
      expect(source, contains('MainActivity.dartvelNotificationCounts ='));
      expect(source, contains('dartvelSystemKey("badges"'));
      expect(source, contains('override fun onNotificationRemoved('));
      expect(dvAndroidBadgeServiceStrings('Dev Launcher'), contains('Dev Launcher'));
    });
  });
}
