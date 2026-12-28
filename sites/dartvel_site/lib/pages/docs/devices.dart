import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

// What an app does on the device it runs on: native APIs through DV.Platform,
// home screen widgets, kiosks, windows and tabs, and desktop features such as
// trays, menus and drag and drop. Status boxes follow docs/spec-status.json.
@DVPage(
  title: 'Dartvel on devices: windows, widgets, kiosks and desktop',
  description: 'Reach native features through DV.Platform on every target: '
      'home screen widgets, kiosks, windows, tabs, foldables and '
      'desktop trays, declared in Dart.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsDevicesPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsdevices,
      lead: <String>[
        'Native features come through DV.Platform on every target, and a '
            'target that lacks one says so instead of failing quietly.',
        'Home screen widgets, kiosks, windows, tabs and desktop trays are '
            'declared in Dart like the rest of your app.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'platform',
          title: 'Call native features through DV.Platform',
          children: <Widget>[
            Bullets(<String>[
              'Each target binds the native features it actually has, through '
                  'FFI or JNI, never platform channels. A tray exists on a '
                  'desktop and not in a browser.',
              'Before you rely on a feature, check capability. Calling one '
                  'the target lacks is an error that names it.',
              'Linux binds the most today. Android and iOS bind about the '
                  'same set; on iOS most of it is Swift that `dartvel build ios` '
                  'compiles into the app. A test checks '
                  'that every binding a target claims has a handler behind '
                  'it, and on Android an emulator job checks it again.',
            ]),
            DocsCode('devices-platform'),
            DocsStatus('Platform', missing: <String>[
              'On Android, biometrics and NFC tags are not bound yet.',
              'The splash below is checked in widget tests; it has not yet '
                  'been watched on a phone.',
              'On iOS, share, location, contacts, pickers, permissions, '
                  'sensors, Bluetooth, notifications and Face ID are built and '
                  'unit-tested but not yet run on an iPhone or simulator.',
              'On iOS, declare what you ask for under dartvel.ios.permissions '
                  'in pubspec.yaml. iOS closes an app that asks without it.',
            ]),
          ],
        ),
        DocsSection(
          id: 'splash',
          title: 'Show the splash and its loading bar while the app starts',
          children: <Widget>[
            DocsText(
              'Every target shows your splash before the first screen: '
              'dartvel.splash in pubspec.yaml sets its colours and picture. '
              'On a phone, tablet or desktop the loading bar runs along the '
              'top while your @DVBoot steps finish, as it does on the web, '
              'and the app replaces it. Screen readers hear how far it is.',
            ),
            Bullets(<String>[
              "splash.progressColor sets the bar's colour.",
              "splash.progress: false keeps the platform's launch screen "
                  'until the first screen, with no bar.',
            ]),
          ],
        ),
        DocsSection(
          id: 'app-icon',
          title: 'Give every platform its app icon from one config',
          children: <Widget>[
            DocsText(
              'dartvel.icon in pubspec.yaml names your app icon (image) and, '
              'if you want them, separate layers: a background (a colour in '
              'quotes, such as "#0b7a75", or an image drawn full bleed), a '
              'foreground (the art inside the middle 66dp of a 108dp layer), '
              'a monochrome layer and an SVG. Every build draws what its '
              'platform expects from it, and dartvel.<platform>.icon '
              'overrides any key for one platform. Until you set an icon, '
              'every platform gets the Dartvel logo, never Flutter\'s.',
            ),
            Bullets(<String>[
              'Android: an adaptive icon that fills the launcher\'s circle '
                  'or squircle, a themed icon on Android 13, and the plain '
                  'icon for older phones.',
              'iOS: every size, with no transparency, as the App Store '
                  'requires.',
              'macOS: Apple\'s rounded square with its margin and shadow.',
              'Windows: app_icon.ico from 16 to 256.',
              'Linux: every size from 16 to 512 and your SVG, in every '
                  'package format.',
              'Web: favicon.ico, the manifest icons, maskable icons and the '
                  'iOS home-screen icon.',
            ]),
            DocsText(
              'Android TV: a home app gets a banner drawn from the icon. '
              'tvOS gets its layered icon and top shelf images, webOS its two '
              'icons, Tizen its launcher icon (512x423 on a TV). '
              'Not built yet: Windows tile images (Dartvel builds no MSIX) '
              'and a preview of the icon on each platform in Studio.',
            ),
          ],
        ),
        DocsSection(
          id: 'home-widgets',
          title: 'Put a widget on the home screen',
          children: <Widget>[
            Bullets(<String>[
              'Annotate a widget with @DVHomeWidget and the build adds it to '
                  'the home screen, with a route that opens the app at it.',
              'Android, iOS and macOS widgets are packaged by `dartvel build`. '
                  'A target with nowhere to put one leaves it out and tells '
                  'you.',
            ]),
            DocsCode('devices-home-widget'),
            DocsStatus('Home Widgets'),
          ],
        ),
        DocsSection(
          id: 'android-home-app',
          title: 'Make your app the phone\'s home screen on Android',
          children: <Widget>[
            DocsShell(<String>[
              '# pubspec.yaml',
              'dartvel:',
              '  android:',
              '    launcher: true         # the app can be the home screen',
              '    recentsService: true   # opt-in Recents for some phones',
            ]),
            Bullets(<String>[
              'With launcher: true your app can be the phone\'s home screen. '
                  '`DV.Platform.apps.list()` gives the installed apps with '
                  'their icons, `open(package)` starts one, and '
                  '`homeAppSignals` carries Home and Recents as they happen.',
              '`apps.shortcuts(package)` lists an app\'s own shortcuts and '
                  '`openShortcut` starts one. `apps.packageChanges` reports '
                  'each install, removal and update as Android broadcasts it.',
              'recentsService: true adds an accessibility service for phones '
                  'whose Recents button never reaches a third-party home app. '
                  'The person turns it on in Accessibility settings, and '
                  '`apps.isRecentsServiceOn` says whether they did.',
            ]),
            DocsText(
              '`apps.closeApp(package)` stops an app\'s background processes. '
              'Android limits it: from Android 14 an app can stop only its '
              'own processes, so there closeApp answers false and changes '
              'nothing. `apps.canClose` says whether the platform has the '
              'call, and elsewhere closeApp throws UnsupportedError.',
            ),
            DocsText('These calls exist on Android only.'),
          ],
        ),
        DocsSection(
          id: 'android-tv',
          title: 'List your app on Android TV',
          children: <Widget>[
            DocsShell(<String>[
              '# pubspec.yaml',
              'dartvel:',
              '  android:',
              '    tv: true   # on the TV home row, beside the phone launcher',
            ]),
            Bullets(<String>[
              'The build adds the TV launcher filter, keeps the phone one, and '
                  'declares leanback and the touchscreen optional, so the store '
                  'offers the app to TVs.',
              'The TV row shows a 320 by 180 banner. The build draws it from '
                  'your app icon (dartvel.pwa.icon) on its background colour, or '
                  'uses the icon itself when there is none. A banner you name '
                  'in the manifest is kept.',
              'tv: true does not make the app the home screen; launcher: true '
                  'does that, and lists it on a TV as well. With both on, '
                  'nothing is declared twice.',
            ]),
          ],
        ),
        DocsSection(
          id: 'calls',
          title: 'Make an audio call',
          children: <Widget>[
            DocsText(
              'DV.Calls makes a one-to-one audio call over WebRTC. There is no '
              'signalling server to run: the caller makes an offer, your app '
              'carries it to the other side through its own backend functions, '
              'and the answer comes back the same way. Each side waits for its '
              'network routes first, at most three seconds, so each message '
              'is one string.',
            ),
            DocsCode('devices-calls'),
            Bullets(<String>[
              'call.watch(context) rebuilds the widget on every state: idle, '
                  'preparing, waiting, connecting, live, ended, failed and '
                  'unavailable. call.problem says why a call is unavailable or '
                  'failed, in words you can show.',
              'Browsers need a secure page (https). The microphone opens with '
                  'echo cancellation and noise suppression, and the other side '
                  'plays as soon as it connects, so start a call from a tap.',
              'On Android, add calls: true under dartvel: in pubspec.yaml. The '
                  'build adds WebRTC and the microphone permission (optional, '
                  'so a TV without one can still install the app), asks for the '
                  'microphone when the call starts, and plays through the '
                  'speaker. Remove the line and all of it goes again.',
              'The default servers are two public STUN servers. A network that '
                  'blocks direct routes needs a TURN server: pass it as a '
                  'DVIceServer to DV.Calls.audio(iceServers: ...).',
              'Hanging up on one side ends the call on the other at once.',
            ]),
            DocsText(
              'Calls work in browsers and on Android today. iOS, macOS, Windows '
              'and Linux are not built yet: there available() is false and a '
              'call is unavailable, with call.problem saying so. That is a gap '
              'we are closing, not a limit of those platforms.',
            ),
          ],
        ),
        DocsSection(
          id: 'kiosk',
          title: 'Lock a screen to your app',
          children: <Widget>[
            Bullets(<String>[
              'A kiosk policy sets the exit PIN, the idle timeout and what is '
                  'cleared between visitors. `dartvel doctor` refuses a policy '
                  'the target cannot honour.',
              'After the idle warning the session resets: what the policy names '
                  'is cleared, and the app goes home.',
              'System key combinations that leave the app are blocked on '
                  'Linux, Windows and macOS, as far as each OS lets an app, '
                  'and by lock task mode on Android. Accessibility keys still '
                  'work.',
            ]),
            DocsStatus('Kiosk Mode'),
          ],
        ),
        DocsSection(
          id: 'windows',
          title: 'Open more windows and tabs',
          children: <Widget>[
            Bullets(<String>[
              'DV.Platform.window.open opens a page in its own window on Linux '
                  'and Windows, once: opening it again focuses the one that is open. A second '
                  'launch of the app hands its arguments to the first.',
              'A window opens on the display you ask for, such as '
                  'DVDisplayHint.secondary for a projector, and '
                  'window.setFullscreen(true, on: ...) fills that display. '
                  'If that display is not connected, the call is refused and '
                  'the current screen stays as it is.',
              'A projector or stage display opened with '
                  'DVWindowOptions(takesFocus: false) never takes the keyboard '
                  'from the window you are working in, even when it is clicked. '
                  'That is built on Linux and Windows; on macOS and the web the '
                  'window still opens and reports DV-WINDOW-016.',
              'window.pinToDisplay(DVDisplayHint.secondary) keeps a projector '
                  'window full screen on its display: it goes there when the '
                  'display is plugged in, steps back to the main display when '
                  'the cable is pulled, and goes back when it is plugged in '
                  'again. window.nativeBounds() reads back where the system '
                  'really put it.',
              'Tab workspaces keep tabs in order, let you drag one out into a '
                  'window where the target allows it, and restore them per '
                  'user and tenant.',
              'On a TV the tabs become tiles the remote moves between.',
            ]),
            DocsCode('devices-window'),
            DocsStatus('Multi-Window'),
            DocsStatus('Tab Workspaces'),
          ],
        ),
        DocsSection(
          id: 'foldables',
          title: 'Lay out around the fold on a foldable',
          children: <Widget>[
            Bullets(<String>[
              'On a foldable the first pane sits on one side of the fold and '
                  'the second on the other, with nothing in the hinge. With no '
                  'fold they sit side by side on a tablet and stack on a phone.',
              'DVBox.threePane gives a tri-fold one pane per panel. With no '
                  'fold it is three columns on a desktop, two on a tablet and '
                  'a stack on a phone.',
              'context.screen.folds lists each fold with where it is and '
                  'whether it hides pixels. posture is book, tabletop or flat.',
              'Android foldables report their folds today. Fold reporting '
                  'on iOS is planned and requires a native binding.',
            ]),
            DocsCode('devices-foldable'),
          ],
        ),
        DocsSection(
          id: 'desktop',
          title: 'Trays, menus, shortcuts and drag and drop',
          children: <Widget>[
            Bullets(<String>[
              'Add a tray icon with a menu, app menus and global shortcuts on '
                  'Linux, Windows and macOS.',
              'Drag and drop: a window, or one widget with .dropTarget(), takes files, '
                  'links and text dropped from another app, and a dropped file is read '
                  'with readBytes() whether or not it has a path. .draggable() carries '
                  'text, links or files to a drop target in the app, and out of a browser '
                  'page to other apps. Built on Linux, Windows and macOS, and checked in '
                  'headless Chrome; on Android and iOS the build writes the bridges, which '
                  'have not yet been run on a device.',
              'Native print and file dialogs have Linux, Windows and macOS bindings.',
              'DV.Platform.fonts lists the fonts installed on the machine and '
                  'loads the one you pick, so a font picker shows real fonts and '
                  'text renders in them. Built on Linux and in Chromium browsers '
                  '(checked in Chrome); '
                  'written for Windows, macOS and Android and still to be run there. '
                  'Where a list is empty, it says why.',
            ]),
            DocsCode('devices-desktop'),
            DocsCode('devices-drag-drop'),
            DocsNote('Platform access',
                'Every native feature on this page reaches the device through '
                '`DV.Platform`. See the platform page for the full member list, '
                'binding status per platform, and planned capabilities.'),
            DocsStatus('Desktop, Embedded, and Qt-Critical Capabilities'),
          ],
        ),
      ],
    );
