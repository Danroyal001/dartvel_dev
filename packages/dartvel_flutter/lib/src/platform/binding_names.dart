/// Every native binding name Dartvel calls, in one place.
///
/// A binding name is a bare string on both sides of the bridge, and
/// `DVNativeBridge.invoke` returns null when nothing is registered under the
/// name it was given. That is right -- an unbound capability degrades rather
/// than throws, which is the whole capability model -- and it means a typo is
/// indistinguishable from an unsupported platform. `window.setTitel` compiles,
/// registers nothing, invokes nothing, and returns null on every target for
/// ever.
///
/// So the names are declared here and a test checks the source against this
/// list, in both directions: a name used but not declared is more often a typo
/// than a new binding, and a name declared but never used reads as support
/// that exists.
///
/// Being in this list does not mean a platform implements it. Most of these
/// are bound on some targets and not others, which is what
/// `DVNativeBridge.isRegistered` is for.
library dartvel.platform.binding_names;

/// The canonical binding names.
const Set<String> dvNativeBindingNames = <String>{
  // Device and sensors.
  'biometrics.authenticate',
  'biometrics.canAuthenticate',
  'bluetooth.isEnabled',
  'bluetooth.scanDevices',
  'camera.takePhoto',
  'contacts.getContacts',
  'device.health',
  'location.current',
  'nfc.isAvailable',
  'nfc.readTag',
  // Writing one, which is the half a kiosk needs to hand somebody a card.
  'nfc.writeTag',
  'sensors.accelerometer',
  'sensors.gyroscope',

  // The device's installed apps that can be launched (DVApps). Android only.
  'apps.list',
  'apps.open',
  'apps.openSettings',
  'apps.uninstall',
  'apps.closeApp',
  'apps.closeReport',
  'apps.state',
  'apps.icon',
  'apps.isDefaultLauncher',
  'apps.requestDefaultLauncher',
  'apps.defaultFor',
  'apps.homePressedAt',
  'apps.recentsPressedAt',
  'apps.pickWallpaper',
  'apps.openSystemSettings',

  // Feedback and system integration.
  'clipboard.copy',
  'clipboard.paste',
  // The PRIMARY selection, which is not the clipboard: on X11 the text a user
  // highlights lands here and is pasted with the middle mouse button. Only
  // Linux registers these, because only X11 and Wayland have the concept.
  'clipboard.readSelection',
  'clipboard.writeSelection',
  'deepLinks.initial',
  'haptics.impact',
  'haptics.lightVibrate',
  'haptics.vibrate',
  // The browser's own install dialog. Web only, and the reason it exists is
  // that the answer has to come back: prompt() opens the dialog and the
  // choice arrives afterwards, so an application that did not wait reported
  // an acceptance whatever the person at the screen chose.
  'install.prompt',
  // An address handed to the platform to open (ACTION_VIEW on Android): the
  // browser, the dialer for tel:, the mail app for mailto:.
  'links.open',
  'media.pick',
  'notifications.sendLocal',
  // Push: the registration the push service gave this device (an FCM token on
  // Android, a Web Push subscription in a browser), the messages it received
  // since the last drain, and topic membership where the service has topics.
  // Read by DVDevicePushProvider; the permission prompt is permissions.request.
  'push.drainMessages',
  'push.subscribeToTopic',
  'push.token',
  'push.unsubscribe',
  'push.unsubscribeFromTopic',
  'permissions.isGranted',
  'permissions.request',
  'share.text',
  'tray.hide',
  'tray.show',

  // Starting at login: XDG autostart, the per-user Run key, SMAppService.
  'launchAtLogin.isEnabled',
  'launchAtLogin.setEnabled',

  // The one thing that can cross to a home-screen widget. The surface is
  // composed in the launcher's process on Android and by the system on iOS
  // and macOS, and neither can host a Flutter engine, so the tree and the
  // state are shared at /widgets/<id> and this carries the data.
  'homeWidgets.publish',
  // App Tracking Transparency: the system prompt a consent category declared
  // tracking: true is granted through on iOS.
  'tracking.requestAuthorization',

  // Files. Bound on every target with a filesystem.
  'files.delete',
  'files.readBytes',
  'files.writeBytes',

  // Screen.
  'screen.geometry',

  // Fullscreen and kiosk display control. The Platform section of the
  // specification pins these four spellings, and until they were listed here
  // they slipped past both directions of the check: the call went through a
  // private helper, so the literal never sat beside `require(` and the scan
  // never saw it.
  'display.enterFullscreen',
  'display.exitFullscreen',
  'display.enableKiosk',
  'display.disableKiosk',

  // Over-the-air updates.
  'updates.apply',
  'updates.check',
  'updates.rollback',

  // Fleet and embedded device management. Three segments rather than two,
  // because the namespace is the subsystem and these are its own surface.
  'device.capabilityManifest',
  'device.diagnostics.collect',
  'device.fleet.provision',
  'device.watchdog.arm',
  'device.watchdog.heartbeat',
  // The serial port: the one bus an embedded device is most likely to have,
  // and the one a Flutter application has had no way to reach.
  'device.serial.ports',
  'device.serial.open',
  'device.serial.write',
  'device.serial.read',
  'device.serial.close',
  // What is plugged in, which sysfs already answers.
  'device.usb.devices',
  // Talking to a device, as opposed to listing one.
  'device.usb.open',
  'device.usb.claim',
  'device.usb.write',
  'device.usb.read',
  'device.usb.close',
  // Bluetooth, which BlueZ already knows about.
  'bluetooth.adapters',
  'bluetooth.devices',
  // Doing something to a device rather than reading about one.
  'bluetooth.pair',
  'bluetooth.connect',
  'bluetooth.disconnect',
  'bluetooth.forget',

  // Desktop shell integration, beyond the window itself.
  'menus.setApplicationMenu',
  'shortcuts.register',
  'shortcuts.unregister',
  'printing.toFile',
  'printing.print',
  'dialogs.openFile',
  'dialogs.saveFile',
  'dialogs.chooseDirectory',
  'dialogs.message',

  // Drag and drop: the window takes drops of the kinds it says it takes,
  // and each one arrives as what was dropped and where.
  'dragDrop.accept',
  'dragDrop.stop',
  'dragDrop.startDrag',
  'dragDrop.setPending',

  // File associations: what this application opens, registered with the
  // desktop for the user running it rather than by an installer.
  'associations.register',
  'associations.unregister',
  'associations.handlerFor',
  // The files a phone handed over since the last time it was asked.
  'associations.opened',

  // Kiosk enforcement: hold the policy on the device, and let go.
  'kiosk.enforce',
  'kiosk.release',

  // Desktop windowing. Registered by the dartvel_windowing package rather than
  // by a platform binding file here: depending on that package is what opts an
  // application into real OS windows, and what flips
  // DVWindowingCapability.multiWindow true.
  'window.close',
  'window.displays',
  // Hiding and showing the main window, from a tray. Registered by the
  // desktop platform bindings themselves, since a single-window application
  // needs them without dartvel_windowing.
  'window.hide',
  'window.show',
  'window.maximize',
  'window.minimize',
  'window.open',
  'window.restore',
  'window.setFullscreen',
  // Moves a window onto a display and where a window is (physical pixels,
  // and whether it is full screen): what pinning a window to a display uses.
  'window.moveTo',
  'window.bounds',
  // A window that never takes keyboard focus (DVWindowOptions.takesFocus),
  // registered by dartvel_windowing with the other desktop windowing names.
  'window.setTakesFocus',
  'window.setSize',
  'window.setTitle',

  // The screen beyond its size: kept on, held one way up, made brighter for
  // a code to scan. Each only while this app is in front.
  'screen.keepAwake',
  'screen.lockOrientation',
  'screen.brightness',
  'screen.setBrightness',
  // The battery's level and state, read every half minute while watched.
  'battery.read',
  // The store's rating prompt: the App Store sheet, the Play listing.
  'review.request',
  // The calendar's own "new event" screen, filled in.
  'calendar.add',

  // The installed fonts (DV.Platform.fonts): every face the system lists,
  // and one face's bytes for FontLoader.
  'fonts.faces',
  'fonts.read',
};
