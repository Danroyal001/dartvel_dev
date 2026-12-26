/// The device APIs a phone app expects and Dartvel lacked, each the Dartvel
/// way: state is a signal an application reads (the battery, the screen's
/// orientation), and an action is one call that answers whether it happened.
///
/// - `DV.Platform.screen.keepAwake()` / `.keepAwake(false)`
/// - `DV.Platform.screen.orientation` (a signal) and `.orientation.lock(...)`
/// - `DV.Platform.screen.brightness()` / `.setBrightness(level)`
/// - `DV.Platform.battery` (a signal)
/// - `DV.Platform.review.request()`
/// - `DV.Platform.calendar.add(DVCalendarEvent(...))`
/// - `DV.Platform.compose.mail(...)` / `.sms(...)`
/// - `DV.Platform.secureStorage.set/get/delete`
///
/// Every action answers false rather than throwing where the platform has no
/// way to do it: these run in tap handlers, and a red screen is not an answer.
/// Secure storage is the exception and says why below.
///
/// Each call goes to a binding name through [DVNativeBridge]: JNI on Android,
/// the Swift shim over FFI on iOS, browser APIs on the web, FFI or D-Bus on a
/// desktop. No platform channel anywhere.
library dartvel_flutter.platform.device_apis;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart' show Hmac, sha256;
import 'package:dartvel_core/dartvel.dart'
    show DVAppKey, DVAppKeyCipher, DVAppKeyStore, DVAppKeyStoreUnavailable;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';

import '../../dartvel_flutter.dart' show DVNativeBridge;
import '../windowing/shared_store.dart' show DVWindowSharedStore;
import 'device_apis_open.dart' as opener;
import 'storage/preference_store.dart';

/// Calls [name] and answers whether the platform said it was done.
///
/// False for an unregistered name, for a binding that answered anything but
/// true, and for one that threw.
Future<bool> _act(String name, [Object? arguments]) async {
  if (!DVNativeBridge.isRegistered(name)) return false;
  try {
    return await DVNativeBridge.invoke<Object?>(name, arguments) == true;
  } on Object {
    return false;
  }
}

// ---------------------------------------------------------------------------
// Screen: keep awake, orientation, brightness.

/// Which way the screen may turn.
enum DVOrientationLock {
  /// However the person holds it: the lock is off.
  any,

  /// Upright, either way up.
  portrait,

  /// On its side, either side.
  landscape,
}

/// What the screen was last asked to do. Not in the barrel an application
/// imports; tests reset it.
class DVScreenState {
  DVScreenState._();

  static bool keptAwake = false;
  static DVOrientationLock locked = DVOrientationLock.any;

  static void reset() {
    keptAwake = false;
    locked = DVOrientationLock.any;
  }
}

/// Keeps the screen on while [on], through `screen.keepAwake`.
Future<bool> dvKeepAwake(bool on) async {
  final bool done = await _act('screen.keepAwake', <String, Object?>{'on': on});
  if (done) DVScreenState.keptAwake = on;
  return done;
}

/// The screen's brightness, 0 to 1, or null where nothing reports one.
Future<double?> dvBrightness() async {
  if (!DVNativeBridge.isRegistered('screen.brightness')) return null;
  try {
    final Object? level = await DVNativeBridge.invoke<Object?>(
      'screen.brightness',
    );
    return level is num ? level.toDouble().clamp(0.0, 1.0) : null;
  } on Object {
    return null;
  }
}

/// Sets this app's screen brightness, 0 to 1; null gives it back to the
/// system. Only while the app is showing: it is never the phone's setting.
Future<bool> dvSetBrightness(double? level) => _act(
  'screen.setBrightness',
  <String, Object?>{'level': level?.clamp(0.0, 1.0).toDouble()},
);

/// `DV.Platform.screen.orientation`: which way the screen is, as a signal,
/// and the lock.
class DVScreenOrientation {
  const DVScreenOrientation();

  /// Portrait or landscape, from the app's own view: what it is drawn at,
  /// which in split screen is not the phone's.
  Orientation get value {
    // The binding's dispatcher rather than PlatformDispatcher.instance, so a
    // test's view is the one measured.
    final List<ui.FlutterView> views = WidgetsBinding
        .instance
        .platformDispatcher
        .views
        .toList();
    if (views.isEmpty) return Orientation.portrait;
    final ui.Size size = views.first.physicalSize;
    return size.width > size.height
        ? Orientation.landscape
        : Orientation.portrait;
  }

  /// Each turn. An unchanged report is not one.
  Stream<Orientation> get changes => _DVOrientationWatcher.instance.changes;

  /// The orientation, rebuilding the widget [context] belongs to when it
  /// turns.
  Orientation watch(BuildContext context) {
    _DVOrientationWatcher.instance.watch(context as Element);
    return value;
  }

  /// What the last successful [lock] asked for.
  DVOrientationLock get locked => DVScreenState.locked;

  /// Holds the screen [to] one way; [DVOrientationLock.any] lets it turn.
  /// False where the platform cannot lock (a desktop window, a browser
  /// outside full screen).
  Future<bool> lock(DVOrientationLock to) async {
    final bool done = await _act('screen.lockOrientation', <String, Object?>{
      'orientation': to.name,
    });
    if (done) DVScreenState.locked = to;
    return done;
  }

  /// Lets the screen turn again.
  Future<bool> unlock() => lock(DVOrientationLock.any);
}

class _DVOrientationWatcher with WidgetsBindingObserver {
  _DVOrientationWatcher._();

  static final _DVOrientationWatcher instance = _DVOrientationWatcher._();

  final StreamController<Orientation> _changes =
      StreamController<Orientation>.broadcast();
  final Expando<bool> _watching = Expando<bool>(
    'DV.Platform.screen.orientation',
  );
  final Set<Element> _elements = <Element>{};
  bool _observing = false;
  Orientation? _last;

  Stream<Orientation> get changes {
    _observe();
    return _changes.stream;
  }

  void watch(Element element) {
    _observe();
    if (_watching[element] == true) return;
    _watching[element] = true;
    _elements.add(element);
  }

  void _observe() {
    if (_observing) return;
    _observing = true;
    _last = const DVScreenOrientation().value;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    final Orientation now = const DVScreenOrientation().value;
    if (now == _last) return;
    _last = now;
    _changes.add(now);
    for (final Element element in _elements.toList()) {
      if (element.mounted) {
        element.markNeedsBuild();
      } else {
        _elements.remove(element);
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Battery.

/// Whether the battery is filling, emptying or full.
enum DVBatteryState {
  /// Nothing has reported, or the platform does not know.
  unknown,
  charging,
  discharging,

  /// Plugged in and not charging: a charge limit, a cold battery, a weak
  /// charger.
  notCharging,
  full,
}

/// One reading of the battery.
@immutable
class DVBatteryReading {
  const DVBatteryReading({this.level, this.state = DVBatteryState.unknown});

  /// 0 to 1, or null where nothing reports one. Null is not empty: a desktop
  /// with no battery and a phone about to die must not look the same.
  final double? level;

  final DVBatteryState state;

  /// Under a fifth and not being charged.
  bool get isLow {
    final double? at = level;
    return at != null &&
        at <= 0.2 &&
        state != DVBatteryState.charging &&
        state != DVBatteryState.full;
  }

  /// A binding's answer, `{level, state}`. A level outside 0..1 and a state
  /// with no name here are dropped rather than passed on as data.
  factory DVBatteryReading.fromMap(Map<Object?, Object?> map) {
    final Object? level = map['level'];
    final double? at = level is num && level >= 0 && level <= 1
        ? level.toDouble()
        : null;
    final String state = '${map['state'] ?? ''}';
    return DVBatteryReading(
      level: at,
      state:
          DVBatteryState.values
              .where((DVBatteryState s) => s.name == state)
              .firstOrNull ??
          DVBatteryState.unknown,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DVBatteryReading && other.level == level && other.state == state;

  @override
  int get hashCode => Object.hash(level, state);

  @override
  String toString() => 'DVBatteryReading(level: $level, state: ${state.name})';
}

/// Where `DV.Platform.battery` gets its answer. Not in the barrel an
/// application imports.
///
/// The battery is read through `battery.read`, every [pollEvery] while
/// anything watches it and never otherwise. A minute is plenty for a level
/// that moves a per cent at a time, and costs nothing while nobody looks.
class DVBatterySource {
  DVBatterySource._();

  static const Duration pollEvery = Duration(seconds: 30);

  static DVBatteryReading _reading = const DVBatteryReading();
  static Timer? _timer;
  static final StreamController<DVBatteryReading> _changes =
      StreamController<DVBatteryReading>.broadcast(
        onListen: _start,
        onCancel: _stop,
      );

  static DVBatteryReading get reading => _reading;
  static Stream<DVBatteryReading> get changes => _changes.stream;

  /// What the platform now reports. An unchanged reading is not a change.
  static void report(DVBatteryReading reading) {
    if (reading == _reading) return;
    _reading = reading;
    if (_changes.hasListener) _changes.add(reading);
  }

  /// Asks the platform now.
  static Future<DVBatteryReading> read() async {
    if (!DVNativeBridge.isRegistered('battery.read')) return _reading;
    try {
      final Object? answer = await DVNativeBridge.invoke<Object?>(
        'battery.read',
      );
      if (answer is Map) report(DVBatteryReading.fromMap(answer));
    } on Object {
      // A failed read leaves the last one standing.
    }
    return _reading;
  }

  static void _start() {
    unawaited(read());
    _timer ??= Timer.periodic(pollEvery, (_) => unawaited(read()));
  }

  static void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Back to having heard nothing. For tests.
  static void reset() {
    _stop();
    _reading = const DVBatteryReading();
  }
}

/// `DV.Platform.battery`: the level and whether it is charging, as a signal.
class DVBattery {
  const DVBattery();

  /// 0 to 1, or null where nothing has reported.
  double? get level => DVBatterySource.reading.level;

  DVBatteryState get state => DVBatterySource.reading.state;

  /// The last reading, without asking the platform.
  DVBatteryReading get reading => DVBatterySource.reading;

  /// Each change. Listening is what starts the reading.
  Stream<DVBatteryReading> get changes => DVBatterySource.changes;

  /// Asks the platform now.
  Future<DVBatteryReading> read() => DVBatterySource.read();

  /// The reading, rebuilding the widget [context] belongs to when it
  /// changes. One subscription per element, however often it rebuilds.
  DVBatteryReading watch(BuildContext context) {
    final Element element = context as Element;
    if (_watchers[element] == null) {
      late final StreamSubscription<DVBatteryReading> subscription;
      subscription = changes.listen((DVBatteryReading _) {
        if (element.mounted) {
          element.markNeedsBuild();
          return;
        }
        _watchers[element] = null;
        unawaited(subscription.cancel());
      });
      _watchers[element] = subscription;
    }
    return reading;
  }

  static final Expando<StreamSubscription<DVBatteryReading>> _watchers =
      Expando<StreamSubscription<DVBatteryReading>>('DV.Platform.battery');
}

// ---------------------------------------------------------------------------
// Review.

/// `DV.Platform.review`: asks the person to rate the app.
class DVReview {
  const DVReview();

  /// Shows the platform's rating prompt: the App Store's sheet on iOS, the
  /// app's Play listing on Android. True when something was shown. The
  /// platform decides how often a prompt really appears, so call it after a
  /// good moment, never from a button that promises one.
  Future<bool> request() => _act('review.request');
}

// ---------------------------------------------------------------------------
// Calendar.

/// An event for the person's calendar.
@immutable
class DVCalendarEvent {
  const DVCalendarEvent({
    required this.title,
    required this.start,
    this.end,
    this.allDay = false,
    this.location,
    this.notes,
  });

  final String title;
  final DateTime start;

  /// An hour after [start] when not given, or a day for an all-day event.
  final DateTime? end;
  final bool allDay;
  final String? location;
  final String? notes;

  DateTime get endOrDefault =>
      end ??
      start.add(allDay ? const Duration(days: 1) : const Duration(hours: 1));

  /// What the binding receives: times in milliseconds since the epoch.
  Map<String, Object?> toMap() => <String, Object?>{
    'title': title,
    'start': start.millisecondsSinceEpoch,
    'end': endOrDefault.millisecondsSinceEpoch,
    'allDay': allDay,
    'location': location,
    'notes': notes,
  };
}

/// `DV.Platform.calendar`.
class DVCalendar {
  const DVCalendar();

  /// Opens the calendar's own "new event" screen filled in with [event]; the
  /// person saves it. Needs no calendar permission: the calendar app does
  /// the writing. Where no calendar app is bound (the web, a desktop) the
  /// event is handed over as an `.ics` file, which every calendar opens.
  Future<bool> add(DVCalendarEvent event) async {
    if (DVNativeBridge.isRegistered('calendar.add')) {
      return _act('calendar.add', event.toMap());
    }
    try {
      return await opener.dvOpenCalendarFile(
        dvCalendarIcs(event),
        _icsName(event.title),
      );
    } on Object {
      return false;
    }
  }

  static String _icsName(String title) {
    final String plain = title
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return '${plain.isEmpty ? 'event' : plain.toLowerCase()}.ics';
  }
}

String _icsText(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\r\n', r'\n')
    .replaceAll('\n', r'\n');

String _two(int n) => n.toString().padLeft(2, '0');

String _icsDate(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}${_two(t.month)}${_two(t.day)}';

String _icsTime(DateTime t) {
  final DateTime u = t.toUtc();
  return '${_icsDate(u)}T${_two(u.hour)}${_two(u.minute)}${_two(u.second)}Z';
}

/// [event] as an iCalendar file (RFC 5545): one VEVENT, times in UTC, an
/// all-day event as dates.
String dvCalendarIcs(DVCalendarEvent event, {String? uid, DateTime? stamp}) {
  final String id =
      uid ??
      '${DateTime.now().microsecondsSinceEpoch}-${_dvIcsRandomPart()}@dartvel';
  final List<String> lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Dartvel//DV.Platform.calendar//EN',
    'BEGIN:VEVENT',
    'UID:$id',
    'DTSTAMP:${_icsTime(stamp ?? DateTime.now())}',
    if (event.allDay) ...<String>[
      'DTSTART;VALUE=DATE:${_icsDate(event.start)}',
      'DTEND;VALUE=DATE:${_icsDate(event.endOrDefault)}',
    ] else ...<String>[
      'DTSTART:${_icsTime(event.start)}',
      'DTEND:${_icsTime(event.endOrDefault)}',
    ],
    'SUMMARY:${_icsText(event.title)}',
    if (event.location != null && event.location!.isNotEmpty)
      'LOCATION:${_icsText(event.location!)}',
    if (event.notes != null && event.notes!.isNotEmpty)
      'DESCRIPTION:${_icsText(event.notes!)}',
    'END:VEVENT',
    'END:VCALENDAR',
  ];
  return '${lines.join('\r\n')}\r\n';
}

// ---------------------------------------------------------------------------
// Compose.

String _query(Map<String, String?> fields) => <String>[
  for (final MapEntry<String, String?> entry in fields.entries)
    if (entry.value != null && entry.value!.isNotEmpty)
      '${entry.key}=${Uri.encodeComponent(entry.value!)}',
].join('&');

/// A `mailto:` address (RFC 6068).
Uri dvMailtoUri({
  List<String> to = const <String>[],
  List<String> cc = const <String>[],
  List<String> bcc = const <String>[],
  String? subject,
  String? body,
}) {
  final String query = _query(<String, String?>{
    'cc': cc.isEmpty ? null : cc.join(','),
    'bcc': bcc.isEmpty ? null : bcc.join(','),
    'subject': subject,
    'body': body,
  });
  return Uri.parse('mailto:${to.join(',')}${query.isEmpty ? '' : '?$query'}');
}

/// An `sms:` address. iOS's Messages reads the body after `&`, Android's
/// after `?`, so the separator follows the platform.
Uri dvSmsUri({
  List<String> to = const <String>[],
  String? body,
  bool ios = false,
}) {
  final String query = _query(<String, String?>{'body': body});
  return Uri.parse(
    'sms:${to.join(',')}${query.isEmpty ? '' : '${ios ? '&' : '?'}$query'}',
  );
}

/// `DV.Platform.compose`: a mail or a text message, written by the person in
/// their own app.
class DVCompose {
  const DVCompose();

  /// Opens the mail app with a new message filled in. The person sends it.
  /// For mail the app sends itself, use `DV.Notifications.mail`.
  Future<bool> mail({
    List<String> to = const <String>[],
    List<String> cc = const <String>[],
    List<String> bcc = const <String>[],
    String? subject,
    String? body,
  }) => _open(
    dvMailtoUri(to: to, cc: cc, bcc: bcc, subject: subject, body: body),
  );

  /// Opens the messaging app with a text filled in. The person sends it.
  Future<bool> sms({List<String> to = const <String>[], String? body}) => _open(
    dvSmsUri(
      to: to,
      body: body,
      ios: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS,
    ),
  );

  static Future<bool> _open(Uri uri) async {
    if (DVNativeBridge.isRegistered('links.open')) {
      return _act('links.open', <String, Object?>{'url': uri.toString()});
    }
    try {
      return await opener.dvOpenExternalUri(uri);
    } on Object {
      return false;
    }
  }
}

// ---------------------------------------------------------------------------
// Secure storage.

/// `DV.Platform.secureStorage`: small secrets (a token, a PIN's hash, an API
/// key the person typed) kept on this device, encrypted under the app key the
/// platform's keyring holds: the Android Keystore, the iOS or macOS Keychain,
/// DPAPI on Windows, the Secret Service on Linux, and a non-extractable
/// WebCrypto key in a browser.
///
/// The value and the name it is kept under are both sealed: what is on disk
/// is a keyed hash and AES-GCM ciphertext. Where no keyring answers, [set]
/// throws [DVAppKeyStoreUnavailable] rather than writing the value in the
/// clear: the one case where an action throws, because a secret quietly kept
/// in plain text is worse than an error.
class DVSecureStorage {
  const DVSecureStorage();

  /// Where the app key comes from. Null means the generated runtime's
  /// (`dvAppKeyStoreFor('<app>')`). Tests set their own.
  static Future<DVAppKeyStore?> Function()? keys;

  static const String _prefix = 'dv.secure.';

  static Future<Uint8List> _key() async {
    final DVAppKeyStore? store =
        await (keys ?? DVWindowSharedStore.defaultAppKeys)();
    if (store == null) {
      throw const DVAppKeyStoreUnavailable(
        'the platform key store',
        'no app key store is set up in this process; a generated Dartvel app sets one at start',
      );
    }
    return DVAppKey.ensure(store);
  }

  static String _slot(Uint8List key, String name) =>
      '$_prefix${Hmac(sha256, key).convert(utf8.encode(name)).toString().substring(0, 40)}';

  /// Keeps [value] under [name], replacing what was there.
  Future<void> set(String name, String value) async {
    final Uint8List key = await _key();
    DVPreferenceStore.instance.write(
      _slot(key, name),
      DVAppKeyCipher(key).encrypt(value),
    );
  }

  /// The value kept under [name], or null. A value that no longer opens (the
  /// keyring was reset, the app reinstalled) reads as null and is dropped.
  Future<String?> get(String name) async {
    final Uint8List key = await _key();
    final String slot = _slot(key, name);
    final String? sealed = DVPreferenceStore.instance.read(slot);
    if (sealed == null) return null;
    final String? value = DVAppKeyCipher(key).decrypt(sealed);
    if (value == null) DVPreferenceStore.instance.remove(slot);
    return value;
  }

  /// Forgets [name].
  Future<void> delete(String name) async {
    final Uint8List key = await _key();
    DVPreferenceStore.instance.remove(_slot(key, name));
  }
}

/// 32 random bits as hex, drawn as two 16-bit halves: on the web shifts are
/// 32-bit, so `1 << 32` is 0 and `Random.nextInt(0)` throws.
String _dvIcsRandomPart() {
  final math.Random random = math.Random.secure();
  String half() => random.nextInt(0x10000).toRadixString(16).padLeft(4, '0');
  return '${half()}${half()}';
}
