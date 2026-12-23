import 'package:flutter/material.dart';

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
                'window controls and file associations; a phone does not. '
                'A browser has a different set. Calling a capability the '
                'target lacks throws a typed error that names the missing '
                'binding rather than returning a plausible default.'),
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
              'DV.Platform.isAndroid, isIOS, isWeb, isLinux, isMacOS, isWindows',
              'DV.Platform.isTV, isWatch, isFoldable',
              'DV.Platform.breakpoint        // desktop, tablet, mobile',
              'DV.Platform.orientation',
            ]),
            DocsSubheading('Screen and window'),
            DocsShell(<String>[
              'DV.Platform.screen.screenWidth, screenHeight',
              'DV.Platform.screen.safeAreas',
              'DV.Platform.window.setTitle(), .maximize(), .minimize(), .restore(), .setSize()',
            ]),
            DocsSubheading('Device namespaces'),
            DocsText('Every DV.Platform member is lowerCamel, like the rest of '
                '`DV.*`: `DV.Platform.camera`, `DV.Platform.window`, '
                '`DV.Platform.fileStorage`. The older capitalised names '
                '(`Camera`, `Window`, `Tray`, `FileStorage` and the rest) '
                'still compile as `@Deprecated` aliases for one release. '
                'One pair is not a renaming: `DV.Platform.Notifications` is the '
                'notifications service, and `DV.Platform.notifications` is '
                'device-local notifications.'),
            DocsShell(<String>[
              'DV.Platform.camera, media, location, bluetooth, nfc, clipboard, share',
              'DV.Platform.sensors, biometrics, deepLinks, haptics, contacts',
              'DV.Platform.notifications, permissions, browserExtension, network',
              'DV.Platform.install, display, files, device',
            ]),
            DocsSubheading('Desktop-only'),
            DocsShell(<String>[
              'DV.Platform.associations  // file associations',
              'DV.Platform.dragDrop',
              'DV.Platform.tray, Menus, Shortcuts, Printing',
            ]),
            DocsSubheading('Surface'),
            DocsShell(<String>[
              'DV.Platform.surface        // DVRenderSurface.gui or .terminal',
              'DV.Platform.terminal',
              'DV.Platform.useRenderSurface(...)',
            ]),
            DocsSubheading('File, storage and notifications proxies'),
            DocsShell(<String>[
              'DV.Platform.fileStorage    // proxy to DV.FileStorage',
              'DV.Platform.notifications  // proxy to DV.Notifications',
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
                <String>['Window', 'Shipped', 'all (desktop controls partial)'],
                <String>['tray', 'Shipped', 'Linux, Windows, macOS (a phone or a browser has no tray)'],
                <String>['menus (application menu bar)', 'Shipped', 'Linux, Windows, macOS; on phones, tablets and the web the menu is a widget (DVContextMenu, MenuBar)'],
                <String>['DVContextMenu (right-click, long-press, menu key)', 'Shipped', 'all'],
                <String>['shortcuts (system-wide hotkeys)', 'Shipped', 'Linux, Windows, macOS (Android, iOS and browsers do not let an app take keys while in the background)'],
                <String>['DVShortcutScope (in-app shortcuts)', 'Shipped', 'all, with any hardware keyboard: desktop, Android, iPad, keyboard phones'],
                <String>['dartvel.appShortcuts (app icon quick actions)', 'Shipped', 'Android, iOS, web (PWA), Linux; iOS not yet run on a device'],
                <String>['printing.print (system dialog)', 'Shipped', 'Android, iOS (AirPrint), web, Linux, Windows; macOS writes PDFs only'],
                <String>['printing.toFile (PDF)', 'Shipped', 'Android, Linux, Windows, macOS (a browser never hands a page a path)'],
                <String>['Dialogs', 'Shipped (stub)', 'all (empty)'],
                <String>['DragDrop', 'Shipped', 'desktop (Linux, Windows, macOS)'],
                <String>['associations', 'Shipped', 'desktop'],
                <String>['camera', 'Partial', 'Android, iOS, some web'],
                <String>['media', 'Partial', 'Android, iOS, some web'],
                <String>['files', 'Partial', 'Android, iOS, desktop, web (partial)'],
                <String>['location', 'Partial', 'Android, iOS'],
                <String>['notifications', 'Stub', 'all'],
                <String>['bluetooth', 'Partial', 'Android 31+, some others'],
                <String>['nfc', 'Planned', 'needs Activity / entitlement'],
                <String>['device', 'Shipped (stub)', 'all'],
                <String>['clipboard', 'Partial', 'web, Linux, Windows, macOS (varies)'],
                <String>['share', 'Partial', 'Android, web'],
                <String>['sensors', 'Partial', 'Android, iOS, some web'],
                <String>['biometrics', 'Planned', 'needs Activity / iOS entitlement'],
                <String>['deepLinks', 'Stub', 'all'],
                <String>['haptics', 'Partial', 'Android, iOS, web'],
                <String>['contacts', 'Planned', 'needs Activity / entitlement'],
                <String>['permissions', 'Shipped', 'all (policy framework)'],
                <String>['browserExtension', 'Shipped', 'Chromium / Firefox extensions'],
                <String>['network', 'Shipped', 'all (signal: online / metered / offline / unknown)'],
                <String>['install', 'Partial', 'web (PWA)'],
                <String>['display', 'Shipped (stub)', 'all'],
              ],
            ),
          ],
        ),
        DocsSection(
          id: 'permissions',
          title: 'Permissions',
          children: <Widget>[
            DocsText('Runtime permissions are requested through '
                '`DV.Platform.permissions`. The framework asks at the point '
                'the capability is first called, not at startup. Each '
                'permission is mapped to a policy entry in `pubspec.yaml`. '
                'A refusal produces a typed error rather than a null.'),
            DocsShell(<String>[
              'DV.Platform.permissions.request(context, DVPermission.microphone)',
            ]),
            DocsNote('Permissions are per-capability',
                'A camera call checks the camera permission; a microphone '
                'call checks the microphone permission. There is no global '
                '"allow all" prompt.'),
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
                'need, not how it is embedded.'),
            DocsSubheading('DVPreferredRenderingMode'),
            DocsText('A planned feature: selecting the render mode '
                '(hardware, software, hybrid) at build time rather than '
                'at runtime. Not implemented yet.'),
          ],
        ),
        DocsSection(
          id: 'planned',
          title: 'Planned (not shipped)',
          children: <Widget>[
            DocsText('These members are referenced in the spec but have '
                'no binding registered today. They are listed honestly '
                'as planned — never as shipped.'),
            Bullets(<String>[
              '`nfc.readTag` — needs Android `Activity` dispatch or iOS '
              'CoreNFC entitlement.',
              '`biometrics.authenticate` / `.canAuthenticate` — needs '
              'Activity (Android) or `LAContext` (iOS).',
              '`tray.show` / `.hide` — system tray needs desktop-specific '
              'bindings per platform.',
              '`bluetooth.isEnabled` — needs runtime-granted permission '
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
