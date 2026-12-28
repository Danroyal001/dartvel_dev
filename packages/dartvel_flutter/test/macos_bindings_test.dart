// macOS platform bindings.
//
// The implementation reaches the Objective-C runtime and CoreGraphics through
// dart:ffi — no platform channels, per the native integration rule. This suite
// runs anywhere and asserts the capability list and the refusal to register
// elsewhere; the bindings themselves are exercised by the `apple-bindings` CI
// job on a macOS runner, which is the only place they can be.
import 'dart:io' show Platform;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('capability list', () {
    test('it claims exactly what is bound', () {
      expect(
        DVMacosBindings.implemented,
        <String>{
          // An IOKit power assertion.
          'screen.keepAwake',
          'clipboard.copy',
          'clipboard.paste',
          'screen.geometry',
          // NSApplication presentation options, for a kiosk.
          'kiosk.enforce',
          'kiosk.release',
          // Carbon RegisterEventHotKey, delivered by id from the run loop.
          'shortcuts.register',
          'shortcuts.unregister',
          // The shared device runtime, reading through this platform's probes.
          'device.capabilityManifest',
          'device.health',
          'device.watchdog.arm',
          'device.watchdog.heartbeat',
          'device.fleet.provision',
          'device.diagnostics.collect',
          // The serial port, through POSIX in macOS's own shape.
          'device.serial.ports',
          'device.serial.open',
          'device.serial.write',
          'device.serial.read',
          'device.serial.close',
          // NSMenu as the application's main menu, activated by id.
          'menus.setApplicationMenu',
          // NSStatusBar's status item with its menu, chosen by id.
          'tray.show',
          'tray.hide',
          // The main window from the status item, and windowShouldClose:.
          'window.hide',
          'window.show',
          // SMAppService's main-app login item.
          'launchAtLogin.isEnabled',
          'launchAtLogin.setEnabled',
          // CoreText's available font URLs, read from the files.
          'fonts.faces',
          'fonts.read',
          // What a desktop grants without asking, and the deep link the app was
          // launched with.
          'permissions.isGranted',
          'permissions.request',
          'deepLinks.initial',
          // NSOpenPanel, NSSavePanel and NSAlert, answered from the modal loop
          // under automation.
          'dialogs.openFile',
          'dialogs.saveFile',
          'dialogs.chooseDirectory',
          'dialogs.message',
          'media.pick',
          // The content view as a dragging destination.
          'dragDrop.accept',
          'dragDrop.stop',
          // Pictures onto pages, to a PDF.
          'printing.toFile',
          // LaunchServices: the bundle registered and the types it declares
          // claimed, which is the half an installer normally does.
          'associations.register',
          'associations.unregister',
          'associations.handlerFor',
          // What a home-screen widget shows, into the App Group container
          // the WidgetKit extension reads. Never the widget's view: that is
          // composed in a process that cannot host a Flutter engine.
          'homeWidgets.publish',
        },
      );
    });

    test('notifications are deliberately absent', () {
      // UNUserNotificationCenter needs a bundled, signed application with the
      // right entitlement, and NSUserNotification is removed. A binding that
      // worked in a signed bundle and silently did nothing elsewhere would
      // look like it worked in development, which is the worst outcome.
      expect(DVMacosBindings.implemented,
          isNot(contains('notifications.sendLocal')));
    });

    test('window controls are absent, and that is a thread-safety decision',
        () {
      // They need NSApp.keyWindow, and reading it through the Objective-C
      // runtime from Dart's isolate is not reliably on the main thread.
      // Getting that wrong crashes rather than misbehaves.
      for (final name in <String>[
        'window.setTitle',
        'window.maximize',
        'window.minimize',
        'window.restore',
      ]) {
        expect(DVMacosBindings.implemented, isNot(contains(name)));
      }
    });
  });

  group('registration', () {
    test('off macOS it declines rather than throwing', () {
      // An application calls register() unconditionally at startup.
      if (Platform.isMacOS) {
        expect(DVMacosBindings.register(), isTrue);
        DVMacosBindings.unregister();
        return;
      }
      expect(DVMacosBindings.register(), isFalse);
      expect(DVMacosBindings.isRegistered, isFalse);
    });
  });
}
