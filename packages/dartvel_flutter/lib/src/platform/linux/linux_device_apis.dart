/// The battery and keep awake on Linux.
///
/// The battery is sysfs (`/sys/class/power_supply/*` whose `type` is
/// `Battery`), which needs no desktop: a panel on DRM has one too. Keep awake
/// is the freedesktop screensaver's `Inhibit`, on the session bus, which
/// GNOME, KDE, Xfce and the rest answer; with no session bus it answers false.
library dartvel_flutter.platform.linux.device_apis;

import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';

/// The first battery under [sysRoot] (`/sys` normally), as `{level, state}`.
Map<String, Object?> dvLinuxBatteryReading([String sysRoot = '/sys']) {
  final Directory supplies = Directory('$sysRoot/class/power_supply');
  if (!supplies.existsSync())
    return const <String, Object?>{'state': 'unknown'};
  String? read(Directory dir, String name) {
    final File file = File('${dir.path}/$name');
    try {
      return file.existsSync() ? file.readAsStringSync().trim() : null;
    } on FileSystemException {
      return null;
    }
  }

  final List<Directory> batteries =
      supplies
          .listSync()
          .whereType<Directory>()
          .where((Directory dir) => read(dir, 'type') == 'Battery')
          .toList()
        ..sort((Directory a, Directory b) => a.path.compareTo(b.path));
  if (batteries.isEmpty) return const <String, Object?>{'state': 'unknown'};
  final Directory battery = batteries.first;
  final int? capacity = int.tryParse(read(battery, 'capacity') ?? '');
  return <String, Object?>{
    if (capacity != null && capacity >= 0 && capacity <= 100)
      'level': capacity / 100,
    'state': switch (read(battery, 'status')) {
      'Charging' => 'charging',
      'Discharging' => 'discharging',
      'Not charging' => 'notCharging',
      'Full' => 'full',
      _ => 'unknown',
    },
  };
}

/// `org.freedesktop.ScreenSaver.Inhibit`, held while the app wants it.
class DVLinuxKeepAwake {
  DVLinuxKeepAwake._();

  static DBusClient? _client;
  static int? _cookie;

  static Future<bool> set(bool on) async {
    try {
      final DBusClient client = _client ??= DBusClient.session();
      final DBusRemoteObject screensaver = DBusRemoteObject(
        client,
        name: 'org.freedesktop.ScreenSaver',
        path: DBusObjectPath('/org/freedesktop/ScreenSaver'),
      );
      if (on) {
        if (_cookie != null) return true;
        final DBusMethodSuccessResponse reply = await screensaver.callMethod(
          'org.freedesktop.ScreenSaver',
          'Inhibit',
          <DBusValue>[
            const DBusString('dartvel'),
            const DBusString('The app asked to keep the screen on'),
          ],
          replySignature: DBusSignature('u'),
        );
        _cookie = reply.returnValues.first.asUint32();
        return true;
      }
      final int? cookie = _cookie;
      _cookie = null;
      if (cookie == null) return true;
      await screensaver.callMethod(
        'org.freedesktop.ScreenSaver',
        'UnInhibit',
        <DBusValue>[DBusUint32(cookie)],
        replySignature: DBusSignature(''),
      );
      return true;
    } on Object {
      // No session bus, or nothing on it answering for the screensaver.
      return false;
    }
  }

  static void register(
    void Function(String, FutureOr<Object?> Function(Object?)) register,
  ) {
    register(
      'screen.keepAwake',
      (Object? arguments) =>
          set(!(arguments is Map && arguments['on'] == false)),
    );
  }
}
