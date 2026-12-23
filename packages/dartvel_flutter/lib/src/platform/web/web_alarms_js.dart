/// `alarms.schedule`, `alarms.ring`, `alarms.silence` and `alarms.cancel` in
/// a browser: how `DV.Platform.alarms` rings while the tab is open.
///
/// The countdown itself is the application's Dart timer, which a browser
/// keeps running in a background tab. What this file adds is what a page
/// needs to be *heard* and *seen* when it fires:
///
/// * **Sound.** An alarm tone made with Web Audio, beeping until it is
///   silenced, so no audio file has to ship. Browsers only let a page make
///   sound from an `AudioContext` that was started or resumed during a user
///   gesture, so `alarms.schedule` (called from the tap that starts the
///   timer) creates and resumes it; by the time the alarm fires, minutes
///   later and with no gesture in sight, the context is already allowed to
///   play.
/// * **A notification.** Through the service worker registration when the
///   page has one, because Chrome on Android refuses `new Notification()`
///   outright ("Illegal constructor") and only shows notifications a worker
///   posts; `new Notification()` elsewhere. Only when permission was granted:
///   nothing here prompts.
/// * **Vibration**, where `navigator.vibrate` exists.
///
/// With the tab closed a page runs no code at all, so nothing here can ring;
/// that is the honest edge of the web, and why `DV.Platform.alarms.reach`
/// says [openTab] rather than claiming more.
library dartvel_flutter.platform.web.alarms;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'web_interop.dart';

class DVWebAlarms {
  const DVWebAlarms._();

  static web.AudioContext? _audio;
  static final Map<String, Timer> _beeping = <String, Timer>{};
  static final Map<String, web.Notification> _shown =
      <String, web.Notification>{};

  /// How long an unattended alarm keeps beeping. A pot left on the fire is
  /// worth ten minutes of noise; a phone beeping all night in an empty
  /// kitchen is not.
  static const Duration maximumRing = Duration(minutes: 10);

  static void register(
    void Function(String name, FutureOr<Object?> Function(Object? arguments))
        register,
  ) {
    register('alarms.schedule', (Object? _) {
      _primeAudio();
      // The page rings it, the platform does not: closing the tab ends it.
      return 'app';
    });
    register('alarms.ring', (Object? arguments) async {
      final Map<Object?, Object?> alarm =
          arguments is Map ? arguments : const <Object?, Object?>{};
      final String id = '${alarm['id'] ?? ''}';
      if (alarm['sound'] != false) _beep(id);
      _vibrate();
      await _notify(id, '${alarm['title'] ?? ''}', '${alarm['body'] ?? ''}');
      return true;
    });
    register('alarms.silence', (Object? arguments) async {
      await _silence(_id(arguments));
      return true;
    });
    register('alarms.cancel', (Object? arguments) async {
      await _silence(_id(arguments));
      return true;
    });
  }

  static String _id(Object? arguments) =>
      arguments is Map ? '${arguments['id'] ?? ''}' : '';

  static void _primeAudio() {
    if (dvJsObject(globalContext, 'AudioContext') == null) return;
    try {
      final web.AudioContext audio = _audio ??= web.AudioContext();
      if (audio.state != 'running') unawaited(audio.resume().toDart);
    } on Object {
      // No audio device: the notification and the in-app alarm remain.
    }
  }

  /// Two short high beeps a second, the pattern kitchen timers use, until
  /// silenced or [maximumRing] passes.
  static void _beep(String id) {
    _primeAudio();
    final web.AudioContext? audio = _audio;
    if (audio == null) return;
    _beeping.remove(id)?.cancel();
    final DateTime until = DateTime.now().add(maximumRing);
    void pattern() {
      final double start = audio.currentTime;
      for (final double offset in <double>[0, 0.25]) {
        final web.OscillatorNode tone = audio.createOscillator()
          ..type = 'square';
        tone.frequency.value = 1760;
        final web.GainNode gain = audio.createGain();
        gain.gain.value = 0.18;
        tone.connect(gain);
        gain.connect(audio.destination);
        tone.start(start + offset);
        tone.stop(start + offset + 0.15);
      }
    }

    pattern();
    _beeping[id] = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (DateTime.now().isAfter(until)) {
        timer.cancel();
        _beeping.remove(id);
        return;
      }
      pattern();
    });
  }

  static void _vibrate() {
    final JSObject? navigator = dvNavigator;
    if (navigator == null || dvJsMethod(navigator, 'vibrate') == null) return;
    try {
      web.window.navigator.vibrate(<JSNumber>[
        for (final int ms in <int>[400, 200, 400, 200, 400]) ms.toJS,
      ].toJS);
    } on Object {
      // Vibration is a courtesy.
    }
  }

  static Future<void> _notify(String id, String title, String body) async {
    if (dvJsObject(globalContext, 'Notification') == null) return;
    if (web.Notification.permission != 'granted') return;
    final JSObject options = JSObject()
      ..['body'] = body.toJS
      ..['tag'] = 'dartvel-alarm-$id'.toJS
      ..['renotify'] = true.toJS
      ..['requireInteraction'] = true.toJS;
    final JSObject? navigator = dvNavigator;
    if (navigator != null && dvJsObject(navigator, 'serviceWorker') != null) {
      try {
        final web.ServiceWorkerRegistration? registration = await web
            .window.navigator.serviceWorker
            .getRegistration()
            .toDart
            .timeout(const Duration(seconds: 3));
        if (registration != null) {
          await registration
              .showNotification(title, options as web.NotificationOptions)
              .toDart;
          return;
        }
      } on Object {
        // Fall through to the page's own notification.
      }
    }
    try {
      _shown[id] = web.Notification(title, options as web.NotificationOptions);
    } on Object {
      // A browser that allows only worker notifications and has no worker:
      // the sound and the in-app alarm still ring.
    }
  }

  static Future<void> _silence(String id) async {
    _beeping.remove(id)?.cancel();
    _shown.remove(id)?.close();
    final JSObject? navigator = dvNavigator;
    if (navigator == null || dvJsObject(navigator, 'serviceWorker') == null) {
      return;
    }
    try {
      final web.ServiceWorkerRegistration? registration = await web
          .window.navigator.serviceWorker
          .getRegistration()
          .toDart
          .timeout(const Duration(seconds: 3));
      if (registration == null) return;
      final JSArray<web.Notification> open = await registration
          .getNotifications(
              web.GetNotificationOptions(tag: 'dartvel-alarm-$id'))
          .toDart;
      for (final web.Notification notification in open.toDart) {
        notification.close();
      }
    } on Object {
      // Nothing to close.
    }
  }
}
