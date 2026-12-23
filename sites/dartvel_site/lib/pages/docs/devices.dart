import 'package:flutter/material.dart';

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
              'Linux binds the most today and iOS the fewest. A test checks '
                  'that every binding a target claims has a handler behind '
                  'it, and on Android an emulator job checks it again.',
            ]),
            DocsCode('devices-platform'),
            DocsStatus('Platform', missing: <String>[
              'On Android, biometrics and NFC tags are not bound yet.',
              'iOS binds only a handful of features so far.',
            ]),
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
              'DV.Platform.window.open opens a page in its own window on Linux, '
                  'once: opening it again focuses the one that is open. A second '
                  'launch of the app hands its arguments to the first.',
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
              'Android foldables report their folds today. The iPhone Duo is '
                  'next: its fold comes from iOS 27.1, which needs a binding '
                  'built against that SDK.',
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
              'A window can accept dropped files or text, and gets what was '
                  'dropped and where.',
              'Native file dialogs are bound on Linux first.',
            ]),
            DocsCode('devices-desktop'),
            DocsNote('Platform access',
                'Every native feature on this page reaches the device through '
                '`DV.Platform`. See the platform page for the full member list, '
                'binding status per platform, and planned capabilities.'),
            DocsStatus('Desktop, Embedded, and Qt-Critical Capabilities'),
          ],
        ),
        DocsSection(
          id: 'menus-printing',
          title: 'Menus and printing on every device',
          children: <Widget>[
            DocsText(
              'DVContextMenu gives a piece of a page one menu that opens the '
              'way each device opens one: a right-click or two-finger click, '
              'a long-press on a touch screen, the menu key or Shift+F10 on a '
              'keyboard. A screen reader gets each item as one of the '
              'element\'s actions.',
            ),
            DocsCode('context-menu'),
            DocsText(
              'DV.Platform.printing.print opens the system print dialog with a '
              'preview: Android\'s print service (with any cloud or network '
              'printer the device has, and Save as PDF), AirPrint on iPhone and '
              'iPad, the browser\'s dialog on the web, and the desktop dialogs '
              'on Linux and Windows. printing.toFile writes a PDF without a '
              'dialog on Android and the desktops.',
            ),
            DocsCode('printing'),
            Bullets(<String>[
              'A browser does not say whether the job was printed or '
                  'cancelled, so result.outcomeKnown is false on the web.',
              'macOS writes PDFs; its print dialog is not bound yet.',
              'The iOS dialog has not been run on a device yet.',
            ]),
          ],
        ),
      ],
    );
