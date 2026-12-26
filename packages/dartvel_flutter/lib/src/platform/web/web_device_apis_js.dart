/// Keep awake, orientation lock and the battery in a browser.
///
/// - Keep awake is the Screen Wake Lock API (`navigator.wakeLock`), in every
///   current engine. The browser drops the lock whenever the tab is hidden,
///   so it is asked for again when the tab comes back, for as long as the app
///   wants it.
/// - Orientation lock is `screen.orientation.lock`, which phones' browsers
///   allow only in full screen or an installed app; elsewhere it rejects, and
///   the call answers false.
/// - The battery is `navigator.getBattery()`, Chromium only: Firefox and
///   Safari removed it, so there the name stays unregistered and the level
///   stays unknown.
///
/// Each is probed: a browser without the API leaves the name unregistered,
/// so `DVNativeBridge.isRegistered` tells the truth.
library dartvel_flutter.platform.web.device_apis;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'web_interop.dart';

class DVWebDeviceApis {
  DVWebDeviceApis._();

  static JSObject? _sentinel;
  static bool _wanted = false;
  static bool _watchingVisibility = false;

  static void register(
    void Function(String, FutureOr<Object?> Function(Object?)) register,
  ) {
    final JSObject? navigator = dvNavigator;
    final JSObject? wakeLock = navigator == null
        ? null
        : dvJsObject(navigator, 'wakeLock');
    if (wakeLock != null && dvJsMethod(wakeLock, 'request') != null) {
      register('screen.keepAwake', (Object? arguments) async {
        final bool on = !(arguments is Map && arguments['on'] == false);
        _wanted = on;
        if (!on) {
          await _release();
          return true;
        }
        _watchVisibility();
        return _acquire();
      });
    }

    final JSObject? orientation = dvJsObject(
      web.window.screen as JSObject,
      'orientation',
    );
    if (orientation != null && dvJsMethod(orientation, 'lock') != null) {
      register('screen.lockOrientation', (Object? arguments) async {
        final String name = arguments is Map
            ? '${arguments['orientation'] ?? ''}'
            : '';
        try {
          if (name == 'any') {
            if (dvJsMethod(orientation, 'unlock') != null) {
              orientation.callMethod<JSAny?>('unlock'.toJS);
            }
            return true;
          }
          if (name != 'portrait' && name != 'landscape') return false;
          await dvJsCall(orientation, 'lock', <JSAny?>[name.toJS]);
          return true;
        } on Object {
          // NotSupportedError outside full screen, SecurityError in a frame.
          return false;
        }
      });
    }

    if (navigator != null && dvJsMethod(navigator, 'getBattery') != null) {
      register('battery.read', (Object? _) async {
        try {
          final JSAny? result = await dvJsCall(navigator, 'getBattery');
          if (result == null || !result.isA<JSObject>())
            return const <String, Object?>{'state': 'unknown'};
          final JSObject battery = result as JSObject;
          final num? level = dvJsNum(battery, 'level');
          final Object? charging = dvJsValue(battery, 'charging').dartify();
          return <String, Object?>{
            if (level != null) 'level': level.toDouble(),
            'state': charging == true
                ? (level != null && level >= 1 ? 'full' : 'charging')
                : charging == false
                ? 'discharging'
                : 'unknown',
          };
        } on Object {
          return const <String, Object?>{'state': 'unknown'};
        }
      });
    }
  }

  static Future<bool> _acquire() async {
    if (_sentinel != null) return true;
    final JSObject? wakeLock = dvNavigator == null
        ? null
        : dvJsObject(dvNavigator!, 'wakeLock');
    if (wakeLock == null) return false;
    try {
      final JSAny? sentinel = await dvJsCall(wakeLock, 'request', <JSAny?>[
        'screen'.toJS,
      ]);
      if (sentinel == null || !sentinel.isA<JSObject>()) return false;
      _sentinel = sentinel as JSObject;
      // The browser releases it on its own when the tab is hidden.
      _sentinel!.callMethod<JSAny?>(
        'addEventListener'.toJS,
        'release'.toJS,
        ((web.Event _) => _sentinel = null).toJS,
      );
      return true;
    } on Object {
      // NotAllowedError: a hidden tab, a battery saver, a policy.
      return false;
    }
  }

  static Future<void> _release() async {
    final JSObject? sentinel = _sentinel;
    _sentinel = null;
    if (sentinel == null) return;
    try {
      await dvJsCall(sentinel, 'release');
    } on Object {
      // Already released.
    }
  }

  static void _watchVisibility() {
    if (_watchingVisibility) return;
    _watchingVisibility = true;
    web.document.addEventListener(
      'visibilitychange',
      ((web.Event _) {
        if (_wanted && web.document.visibilityState == 'visible')
          unawaited(_acquire());
      }).toJS,
    );
  }
}
