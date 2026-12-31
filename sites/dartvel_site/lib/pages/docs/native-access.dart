import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

/// Native platform access through DV.Platform: every member that exists,
/// what each platform supports, permissions, and where the spec plans more.
@DVPage(
  title: 'Native device access',
  description: 'Reach the device through DV.Platform. Every member listed here '
      'exists in code; planned members are marked as planned.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsNativeAccessPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsnativeaccess,
      lead: <String>[
        'DV.Platform is how an application reaches the device it runs on: '
        'native APIs through FFI and JNI, never platform channels.',
        'Every getter below exists in `packages/dartvel_flutter/lib/dartvel_flutter.dart`. '
        'Members listed as planned have no binding yet.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'what-is-it',
          title: 'What it is',
          children: <Widget>[
            DocsText('DV.Platform holds the native capabilities the framework '
                'registers for the current target. A desktop binds clipboard, '
                'window controls; phones and installed web apps can open declared file types too. '
                'A browser has a different set. Calling a capability the '
                'target lacks throws a typed error that names the missing '
                'binding.'),
            DocsText('Bindings are registered through `dart:ffi` (Linux, '
                'Windows, macOS, embedded) or `jnigen`-generated JNI '
                '(Android), and through `dart:js_interop` with `package:web` '
                '(web). No `MethodChannel`, `EventChannel` or '
                '`BasicMessageChannel` is used anywhere.'),
          ],
        ),
        DocsSection(
          id: 'members',
          title: 'Members',
          children: <Widget>[
            DocsSubheading('Platform identity'),
            DocsShell(<String>[
              'DV.Platform.currentPlatform   // android, ios, macos, windows, linux, web, ...',
              'DV.Platform.breakpoint        // desktop, tablet, mobile',
              'DV.Platform.orientation',
            ]),
            DocsText('Each flag says which build the app is running as.'),
            DocsTable(
              columns: <String>['Flag', 'True on'],
              rows: <List<String>>[
                <String>['isAndroid', 'Android, and the Android apps of Fire OS and Meta Quest'],
                <String>['isIOS', 'iOS, and the iPad app on Apple Vision Pro'],
                <String>['isWeb', 'The browser'],
                <String>['isLinux, isMacOS, isWindows', 'The desktop app of that system'],
                <String>['isTizen, isWebOS, isSonyELinux', 'Samsung Tizen, LG webOS, Sony eLinux'],
                <String>['isFuchsia', 'Fuchsia'],
                <String>['isAmazon, isAndroidTV, isAppleTV', 'Fire OS, Android TV, Apple TV (tvOS)'],
                <String>['isVisionOS, isHorizonOS', 'Apple Vision Pro, Meta Quest'],
                <String>['isHeadset', 'Either headset'],
                <String>['isChromiumExtension, isFirefoxExtension', 'The app running as a browser extension'],
                <String>['isTV', 'Tizen, webOS, Fire OS, Android TV and Apple TV'],
                <String>['isWatch', 'A watch'],
                <String>['isFoldable, isDualFold, isTriFold', 'A device with one fold or hinge, exactly one, or two or more'],
              ],
            ),
            DocsSubheading('Screen and window'),
            DocsShell(<String>[
              'DV.Platform.screen.screenWidth, screenHeight',
              'DV.Platform.screen.safeAreas',
              'DV.Platform.window.setTitle(), .maximize(), .minimize(), .restore(), .setSize()',
            ]),
            DocsSubheading('Device namespaces'),
            DocsText('Every DV.Platform member is lowerCamel, like the rest of '
                '`DV.*`: `DV.Platform.camera`, `DV.Platform.window`, '
                '`DV.Platform.fileStorage`, `DV.Platform.notifications`. The older capitalised names '
                '(`Camera`, `Window`, `Tray`, `FileStorage`, `Notifications` and the rest) '
                'still compile as `@Deprecated` aliases for one release. '
                '`DV.Platform.notifications` unifies the notifications service and device-local notifications under the standard lowerCamel convention.'),
            DocsShell(<String>[
              'DV.Platform.camera, media, location, bluetooth, nfc, clipboard, share, apps',
              'DV.Platform.sensors, biometrics, deepLinks, haptics, contacts',
              'DV.Platform.notifications, permissions, browserExtension, network',
              'DV.Platform.install, display, fileStorage, device, fonts, dragDrop',
            ]),
            DocsShell(<String>['DV.Platform.associations // opened files and picker fallback']),
            DocsSubheading('Screen, battery, review, calendar, compose, secrets'),
            DocsText('State is a signal a page reads; an action is one call '
                'that answers true when it happened and false where the '
                'platform cannot do it, so none of them needs a check first. '
                'None needs a permission on Android.'),
            DocsShell(<String>[
              'await DV.Platform.screen.keepAwake();          // keepAwake(false) lets it sleep',
              'DV.Platform.screen.orientation.watch(context)  // portrait or landscape, rebuilds on a turn',
              'await DV.Platform.screen.orientation.lock(.portrait);  // .unlock() lets it turn',
              'await DV.Platform.screen.setBrightness(1);     // null gives it back to the phone',
              'DV.Platform.battery.watch(context)             // .level 0..1 or null, .state, .isLow',
              'await DV.Platform.review.request();            // the store\'s rating prompt',
              'await DV.Platform.calendar.add(DVCalendarEvent(title: \'Stand-up\', start: start));',
              'await DV.Platform.compose.mail(to: [\'ada@example.com\'], subject: \'Hi\');',
              'await DV.Platform.compose.sms(to: [\'0800 000 0000\'], body: \'On my way\');',
              'await DV.Platform.secureStorage.set(\'token\', token);  // .get, .delete',
            ]),
            DocsText('Secure storage seals each value (and the name it is kept '
                'under) with the app key the platform keyring holds: the '
                'Android Keystore, the Keychain, DPAPI, the Secret Service, a '
                'non-extractable WebCrypto key. Where no keyring answers, '
                '`set` throws, so a secret is never kept in plain text. Mail '
                'and texts are written and sent by the person in their own '
                'app; for mail the app sends itself use '
                '`DV.Notifications.mail`. Background work is `@DVClientCron`, '
                'which runs while the app is open; running it with the app '
                'closed is not built yet.'),
            DocsSubheading('Desktop-only'),
            DocsShell(<String>[
              'DV.Platform.tray, menus, shortcuts, printing, dialogs, dragDrop, launchAtLogin',
            ]),
            DocsSubheading('Surface'),
            DocsShell(<String>[
              'DV.Platform.surface        // DVRenderSurface.gui or .terminal',
              'DV.Platform.terminal',
              'DV.Platform.useRenderSurface(...)',
            ]),
            DocsSubheading('File, storage and notifications proxies'),
            DocsShell(<String>[
              'DV.Platform.fileStorage    // DV.FileStorage on the device disk',
              'DV.Platform.notifications  // proxy to DV.Notifications & local notifications',
            ]),
          ],
        ),
        DocsSection(
          id: 'platform-support',
          title: 'Platform support',
          children: <Widget>[
            DocsText('Availability per member (shipped / partial / planned). '
                'Partial means the getter exists but the underlying native '
                'binding covers only some operations or platforms.'),
            DocsTable(
              columns: <String>['Member', 'Status', 'Platforms with bindings'],
              rows: <List<String>>[
                <String>['surface', 'Shipped', 'all'],
                <String>['terminal', 'Shipped (opt-in)', 'terminal backend linked'],
                <String>['currentPlatform / is*', 'Shipped', 'all'],
                <String>['breakpoint / orientation', 'Shipped', 'all'],
                <String>['screen', 'Shipped', 'all'],
                <String>['window', 'Shipped', 'all (desktop controls partial)'],
                <String>['tray', 'Shipped', 'macOS, Windows, Linux: separators, headers, check and radio marks, submenus, update in place'],
                <String>['window.hide / .show, close-to-hide', 'Shipped', 'macOS, Windows, Linux (exitPolicy explicit)'],
                <String>['launchAtLogin', 'Shipped', 'macOS 13+, Windows, Linux'],
                <String>['menus / shortcuts / printing', 'Partial', 'Linux, Windows, macOS bindings; availability depends on the desktop session'],
                <String>['dialogs', 'Partial', 'Linux, Windows, macOS native bindings'],
                <String>['dragDrop', 'Partial', 'desktop (Linux, Windows, macOS) and the web, onto the window or one widget (.dropTarget), and dragging out of a browser page (.draggable); a dropped file is read with readBytes(). Android and iOS bridges are generated by the build and not yet run on a device'],
                <String>['associations', 'Partial', 'build registration; opened files on Android, iOS, web and desktop arguments; device verification pending'],
                <String>['camera', 'Partial', 'Android, some web; iOS built but not yet run on an iPhone'],
                <String>['media', 'Partial', 'Android, some web; iOS pickers built but not yet run on an iPhone'],
                <String>['fileStorage', 'Shipped', 'all: Android, iOS, macOS, Windows, Linux, embedded Linux, web (OPFS); pickers on Android, desktop and web'],
                <String>['files (deprecated)', 'Shipped', 'Android, web; use fileStorage'],
                <String>['location', 'Partial', 'Android; iOS built but not yet run on an iPhone'],
                <String>['notifications', 'Stub', 'all'],
                <String>['bluetooth', 'Partial', 'Android 31+, some others'],
                <String>['nfc', 'Partial', 'isAvailable on Android and iOS; reading and writing tags planned'],
                <String>['device', 'Shipped (stub)', 'all'],
                <String>['clipboard', 'Partial', 'web, Linux, Windows, macOS (varies)'],
                <String>['share', 'Partial', 'Android, web; iOS built but not yet run on an iPhone'],
                <String>['apps', 'Partial', 'Android (list, icon, open, settings, uninstall, close an app (Android 13 and earlier; later versions let an app stop only itself) or force stop it through the opt-in accessibility service, ask to be the home app, the default app for calls, texts, links and the camera); dartvel.android.launcher makes a home-screen app over the wallpaper, on phones and Android TV, that hears Home and Recents, reads other apps\' shortcuts, hears installs as they happen, pulls the notification shade down, opens the wallpaper picker and Settings pages; dartvel.android.recentsService adds an opt-in service that shows the app\'s own Recents for the Recents button and can lock the screen; dartvel.android.notificationBadges counts notifications per app for badges'],
                <String>['sensors', 'Partial', 'Android, some web; iOS built but not yet run on an iPhone'],
                <String>['biometrics', 'Partial', 'web; Android (the system fingerprint or face prompt, weak biometrics so a Samsung face counts; not yet run on a phone with one enrolled); iOS (Face ID, Touch ID) built but not yet run on an iPhone. A prompt that does not pass throws DVBiometricException saying why: cancelled, none enrolled, unavailable, locked out or unrecognised'],
                <String>['deepLinks', 'Stub', 'all'],
                <String>['haptics', 'Partial', 'Android, iOS, web'],
                <String>['contacts', 'Partial', 'Android; iOS built but not yet run on an iPhone'],
                <String>['permissions', 'Shipped', 'all (policy framework)'],
                <String>['browserExtension', 'Shipped', 'Chromium / Firefox extensions'],
                <String>['network', 'Shipped', 'all (signal: online / metered / offline / unknown)'],
                <String>['screen.keepAwake', 'Partial', 'Android, web (Wake Lock), Linux, Windows; iOS and macOS built but not yet run on the device'],
                <String>['screen.orientation', 'Partial', 'signal: all; lock: Android, web in full screen or installed; iOS built but not yet run on an iPhone'],
                <String>['screen.brightness / setBrightness', 'Partial', 'Android (this app\'s window only); iOS built but not yet run on an iPhone'],
                <String>['battery', 'Partial', 'Android, Chromium browsers, Linux, Windows; iOS built but not yet run on an iPhone'],
                <String>['review', 'Partial', 'Android opens the Play listing (the in-app sheet needs the Play library); iOS App Store sheet built but not yet run on an iPhone'],
                <String>['calendar', 'Partial', 'Android insert screen, web and desktop as an .ics file; iOS built but not yet run on an iPhone'],
                <String>['compose', 'Partial', 'Android, web, desktop (mailto:/sms:); iOS built but not yet run on an iPhone'],
                <String>['secureStorage', 'Partial', 'Android Keystore, web (WebCrypto), Windows DPAPI, Linux Secret Service, macOS Keychain; iOS Keychain not yet run on an iPhone'],
                <String>['install', 'Partial', 'web (PWA)'],
                <String>['display', 'Shipped (stub)', 'all'],
              ],
            ),
          ],
        ),
        DocsSection(
          id: 'file-associations',
          title: 'File associations',
          children: <Widget>[
            DocsText('An application declares the file types it opens once, '
                'in `dartvel.fileAssociations`, and `dartvel build` registers '
                'them the way each target expects: the developer never edits '
                '`android/`, `ios/`, `web/` or a registry by hand. Where a '
                'target only reads a file the developer owns, the build writes '
                'a marked block it replaces on every build and removes when the '
                'declaration goes away, and leaves everything outside it alone.'),
            DocsYaml('yaml-file-associations'),
            DocsText('A project whose `dartvel:` names a Dart config file '
                'declares the same thing as a field of its config class. The '
                'class serialises to exactly the YAML object, with the same '
                'keys, defaults and error messages.'),
            DocsCode('file-associations-config'),
            DocsText('Files arrive on one stream on every target, whether the '
                'app was launched with them, opened with them while running, '
                'or had them shared to it. Where nothing can open the app with '
                'a file, `pick` shows the platform\'s own picker and feeds the '
                'same stream.'),
            DocsCode('file-associations-opened'),
            DocsTable(
              columns: <String>['Target', 'Registered with the system', 'How files arrive'],
              rows: <List<String>>[
                <String>['Android', 'open-with and share-target intent filters', 'copied to the cache, at start and on resume'],
                <String>['iOS', 'document types, declared types, open in place', 'copied out of their security scope, at start and on resume'],
                <String>['macOS', 'document types and declared types', 'launch arguments'],
                <String>['Windows', 'per-user registry script beside the binary', 'launch arguments'],
                <String>['Linux, Sony eLinux', '.desktop MimeType and shared-mime-info', 'launch arguments'],
                <String>['Tizen', 'view app controls', 'picker (delivery not wired yet)'],
                <String>['Web, installed', 'manifest file_handlers', 'launchQueue, with the bytes'],
                <String>['Web tab, webOS, terminal', 'no system registration', 'picker'],
              ],
            ),
            DocsText('A type\'s `icon` is used where the platform takes one '
                'from a file: the installed web app\'s handler, the Linux '
                'MIME-type icon, and Windows when it is an `.ico`. On Apple '
                'platforms and Android a document shows the app\'s own icon.'),
            DocsText('On a desktop a file still also opens the `/open?path=` '
                'route, as before. `dartvel.desktop.fileAssociations` still '
                'works and warns that it has moved to `dartvel.fileAssociations`.'),
            DocsText('Tried so far on Linux, where a file opened from the '
                'desktop reaches the running app, and in Chrome, where a file '
                'handed to the web app arrives with its bytes. Android, iOS, '
                'macOS and Windows are generated and tested in code but not yet '
                'run on a device, and on Tizen files come in through the picker '
                'for now.'),
          ],
        ),
        DocsSection(
          id: 'permissions',
          title: 'Permissions',
          children: <Widget>[
            DocsText('Runtime permissions are requested through '
                '`DV.Platform.permissions`. The framework asks at the point '
                'the capability is first called. Each '
                'permission is mapped to a policy entry in `pubspec.yaml`. '
                'A refusal produces a typed error.'),
            DocsShell(<String>[
              'DV.Platform.permissions.request(\'microphone\')',
            ]),
            DocsNote('Permissions are per-capability',
                'A camera call checks the camera permission; a microphone '
                'call checks the microphone permission. There is no global '
                '"allow all" prompt.'),
            DocsSubheading('What the Android build declares'),
            DocsText('`dartvel build android` reads your code under `lib/` and '
                'puts a permission in the manifest only for what that code '
                'can do. Google Play shows every permission against your app '
                'and asks about the sensitive ones, so nothing is added in '
                'case you need it. Anything under '
                '`dartvel.android.permissions` in `pubspec.yaml` is declared '
                'as well.'),
            DocsTable(
              columns: <String>['Permission', 'Declared when'],
              rows: <List<String>>[
                <String>['CAMERA', 'A camera box or recordVideo(...) in your code'],
                <String>['RECORD_AUDIO', 'Your code can record video: recordVideo(...), or a camera box with the standard controls, which have a record button. A box with controls: .photo or .none does not get it'],
                <String>['USE_BIOMETRIC', 'Your code uses DV.Platform.biometrics (or DV.Biometrics). Without it, canAuthenticate() answers false'],
                <String>['INTERNET', 'A video or audio box, or the release build\'s own setting'],
                <String>['FOREGROUND_SERVICE, FOREGROUND_SERVICE_MEDIA_PLAYBACK, WAKE_LOCK', 'A player asks to keep playing in the background: background: DVBackgroundPlayback.audio, or a DVMediaSession. A short sound in the foreground gets none of them'],
                <String>['VIBRATE', 'Always. Haptics works on every build, and Android grants it without asking'],
                <String>['DUMP, BLUETOOTH_PRIVILEGED', 'Never. Library components guarded by these system-only permissions are removed; media3\'s Bluetooth one stays only for a background player'],
              ],
            ),
          ],
        ),
        DocsSection(
          id: 'beyond-platform',
          title: 'Beyond DV.Platform',
          children: <Widget>[
            DocsText('DV.Platform covers what the framework registers. '
                'Going further requires native modules or direct bindings.'),
            DocsSubheading('Native binding graph'),
            DocsText('The framework binds native APIs through FFI '
                '(C libraries: libX11, GTK, GDBus on Linux; Win32 on Windows; '
                'CoreGraphics on macOS) and through JNI (`jnigen`-generated '
                'bindings on Android). Each platform file in the framework '
                'lists the bindings that are registered and the ones that '
                'are deliberately absent, with the reason stated.'),
            DocsSubheading('Platform channels / FFI'),
            DocsText('No Flutter `MethodChannel` is used for any native '
                'integration. All bindings go through `dart:ffi` or '
                '`package:jni`, per the native integration rule.'),
            DocsSubheading('Platform views'),
            DocsText('Native UI that Flutter cannot render is embedded '
                'through platform views. Their lifecycle and routing '
                'are framework concerns; applications declare what they '
                'need.'),
            DocsSubheading('DVPreferredRenderingMode'),
            DocsText('A planned feature: selecting the render mode '
                '(hardware, software, hybrid) at build time. Selection '
                'is not yet implemented.'),
          ],
        ),
        DocsSection(
          id: 'planned',
          title: 'Planned (not shipped)',
          children: <Widget>[
            DocsText('These members are referenced in the spec but have '
                'no binding registered today. They are listed '
                'as Planned.'),
            Bullets(<String>[
              '`nfc.readTag` needs Android `Activity` dispatch or iOS '
              'CoreNFC entitlement.',
              '`bluetooth.isEnabled` needs runtime-granted permission '
              'since API 31.',
              'Additional media/capture bindings requiring `Activity` '
              'context or specific entitlements.',
              'Native modules via `DV.Modules`: mount a Dartvel module '
              'inside a native app (see /docs/adopting and the native-app '
              'section below).',
            ]),
          ],
        ),
      ],
    );
