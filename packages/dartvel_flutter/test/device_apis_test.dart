// The device APIs Expo has and Dartvel lacked: keep awake, orientation lock
// and the orientation signal, the battery signal, screen brightness, in-app
// review, adding a calendar event, writing a mail or a text, and a secure
// key-value store.
//
// What is tested here is the Dart half: what each call asks the platform
// binding, what it makes of the answer, and what it does where no binding is
// registered. The bindings are faked through DVNativeBridge the way a platform
// registers them. Whether a phone really keeps its screen on is a device
// question; the demo APK in the PR answers it.
import 'dart:async';
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/platform/device_apis.dart'
    show DVBatterySource, DVScreenState, dvCalendarIcs, dvMailtoUri, dvSmsUri;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Registers [name] answering [answer], and records every call.
List<Object?> fake(
  String name,
  FutureOr<Object?> Function(Object? arguments) answer,
) {
  final List<Object?> calls = <Object?>[];
  DVNativeBridge.register(name, (Object? arguments) {
    calls.add(arguments);
    return answer(arguments);
  });
  return calls;
}

const List<String> names = <String>[
  'screen.keepAwake',
  'screen.lockOrientation',
  'screen.brightness',
  'screen.setBrightness',
  'battery.read',
  'review.request',
  'calendar.add',
  'links.open',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    for (final String name in names) {
      DVNativeBridge.unregister(name);
    }
    DVBatterySource.reset();
    DVScreenState.reset();
    DVPreferenceStore.instance = DVMemoryPreferenceStore();
    // One keyring for the test, as a device has one: a fresh store per call
    // would be a new key on every read.
    final DVMemoryAppKeyStore keyring = DVMemoryAppKeyStore();
    DVSecureStorage.keys = () async => keyring;
  });
  tearDown(() {
    for (final String name in names) {
      DVNativeBridge.unregister(name);
    }
    DVPreferenceStore.reset();
    DVSecureStorage.keys = null;
  });

  group('keep awake', () {
    test('asks the platform and remembers what it was asked', () async {
      final List<Object?> calls = fake('screen.keepAwake', (_) => true);
      expect(DV.Platform.screen.keptAwake, isFalse);
      expect(await DV.Platform.screen.keepAwake(), isTrue);
      expect(calls.single, <String, Object?>{'on': true});
      expect(DV.Platform.screen.keptAwake, isTrue);
      expect(await DV.Platform.screen.keepAwake(false), isTrue);
      expect(calls.last, <String, Object?>{'on': false});
      expect(DV.Platform.screen.keptAwake, isFalse);
    });

    test(
      'answers false where nothing is bound, and does not claim it is on',
      () async {
        expect(await DV.Platform.screen.keepAwake(), isFalse);
        expect(DV.Platform.screen.keptAwake, isFalse);
      },
    );

    test('a binding that fails answers false rather than throwing into a tap handler', () async {
      fake('screen.keepAwake', (_) => throw StateError('no activity'));
      expect(await DV.Platform.screen.keepAwake(), isFalse);
      expect(DV.Platform.screen.keptAwake, isFalse);
    });
  });

  group('orientation', () {
    test('lock sends the name the platform maps, and unlock is any', () async {
      final List<Object?> calls = fake('screen.lockOrientation', (_) => true);
      expect(await DV.Platform.screen.orientation.lock(.portrait), isTrue);
      expect(DV.Platform.screen.orientation.locked, DVOrientationLock.portrait);
      expect(await DV.Platform.screen.orientation.lock(.landscape), isTrue);
      expect(await DV.Platform.screen.orientation.unlock(), isTrue);
      expect(calls, <Object?>[
        <String, Object?>{'orientation': 'portrait'},
        <String, Object?>{'orientation': 'landscape'},
        <String, Object?>{'orientation': 'any'},
      ]);
      expect(DV.Platform.screen.orientation.locked, DVOrientationLock.any);
    });

    test(
      'an unbound lock answers false and leaves the lock where it was',
      () async {
        expect(await DV.Platform.screen.orientation.lock(.landscape), isFalse);
        expect(DV.Platform.screen.orientation.locked, DVOrientationLock.any);
      },
    );

    testWidgets(
      'the orientation is a signal: a widget watching it rebuilds when the view turns',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final List<Orientation> seen = <Orientation>[];
        await tester.pumpWidget(
          Builder(
            builder: (BuildContext context) {
              seen.add(DV.Platform.screen.orientation.watch(context));
              return const SizedBox();
            },
          ),
        );
        expect(seen, <Orientation>[Orientation.portrait]);

        tester.view.physicalSize = const Size(800, 400);
        await tester.pump();
        expect(seen.last, Orientation.landscape);
        expect(DV.Platform.screen.orientation.value, Orientation.landscape);
      },
    );
  });

  group('brightness', () {
    test('reads the level the platform reports, clamped to 0..1', () async {
      fake('screen.brightness', (_) => 0.4);
      expect(await DV.Platform.screen.brightness(), 0.4);
      DVNativeBridge.register('screen.brightness', (_) => 3);
      expect(await DV.Platform.screen.brightness(), 1.0);
    });

    test('null where nothing reports a level: unknown is not dark', () async {
      expect(await DV.Platform.screen.brightness(), isNull);
    });

    test(
      'setBrightness clamps, and null hands brightness back to the system',
      () async {
        final List<Object?> calls = fake('screen.setBrightness', (_) => true);
        expect(await DV.Platform.screen.setBrightness(1.7), isTrue);
        expect(await DV.Platform.screen.setBrightness(-1), isTrue);
        expect(await DV.Platform.screen.setBrightness(null), isTrue);
        expect(calls, <Object?>[
          <String, Object?>{'level': 1.0},
          <String, Object?>{'level': 0.0},
          <String, Object?>{'level': null},
        ]);
      },
    );

    test('an unbound setBrightness answers false', () async {
      expect(await DV.Platform.screen.setBrightness(0.5), isFalse);
    });
  });

  group('battery', () {
    test('read asks the platform and decodes level and state', () async {
      fake(
        'battery.read',
        (_) => <String, Object?>{'level': 0.42, 'state': 'charging'},
      );
      final DVBatteryReading reading = await DV.Platform.battery.read();
      expect(reading.level, 0.42);
      expect(reading.state, DVBatteryState.charging);
      expect(DV.Platform.battery.level, 0.42);
      expect(DV.Platform.battery.state, DVBatteryState.charging);
    });

    test(
      'unknown where nothing is bound: no level, not an empty battery',
      () async {
        final DVBatteryReading reading = await DV.Platform.battery.read();
        expect(reading.level, isNull);
        expect(reading.state, DVBatteryState.unknown);
        expect(reading.isLow, isFalse);
      },
    );

    test(
      'a level outside 0..1 or a state nobody knows is not passed on as data',
      () {
        expect(
          DVBatteryReading.fromMap(<String, Object?>{
            'level': 1.5,
            'state': 'exploding',
          }).level,
          isNull,
        );
        expect(
          DVBatteryReading.fromMap(<String, Object?>{
            'level': 1.5,
            'state': 'exploding',
          }).state,
          DVBatteryState.unknown,
        );
      },
    );

    test('low means under a fifth and not on the charger', () {
      expect(
        const DVBatteryReading(
          level: 0.1,
          state: DVBatteryState.discharging,
        ).isLow,
        isTrue,
      );
      expect(
        const DVBatteryReading(
          level: 0.1,
          state: DVBatteryState.charging,
        ).isLow,
        isFalse,
      );
      expect(
        const DVBatteryReading(
          level: 0.5,
          state: DVBatteryState.discharging,
        ).isLow,
        isFalse,
      );
    });

    test('changes carries a change once, not every identical report', () async {
      final List<DVBatteryReading> changes = <DVBatteryReading>[];
      final StreamSubscription<DVBatteryReading> subscription = DVBatterySource
          .changes
          .listen(changes.add);
      DVBatterySource.report(
        const DVBatteryReading(level: 0.5, state: DVBatteryState.discharging),
      );
      DVBatterySource.report(
        const DVBatteryReading(level: 0.5, state: DVBatteryState.discharging),
      );
      DVBatterySource.report(
        const DVBatteryReading(level: 0.49, state: DVBatteryState.discharging),
      );
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();
      expect(changes.map((DVBatteryReading r) => r.level), <double?>[
        0.5,
        0.49,
      ]);
    });

    testWidgets('watching it reads the platform and rebuilds on a change', (
      WidgetTester tester,
    ) async {
      double level = 0.8;
      fake(
        'battery.read',
        (_) => <String, Object?>{'level': level, 'state': 'discharging'},
      );
      final List<double?> seen = <double?>[];
      await tester.pumpWidget(
        Builder(
          builder: (BuildContext context) {
            seen.add(DV.Platform.battery.watch(context).level);
            return const SizedBox();
          },
        ),
      );
      await tester.pump();
      expect(seen.last, 0.8);
      level = 0.7;
      await tester.pump(DVBatterySource.pollEvery);
      await tester.pump();
      expect(seen.last, 0.7);
      await tester.pumpWidget(const SizedBox());
      DVBatterySource.reset();
    });
  });

  group('in-app review', () {
    test('asks the platform, and answers whether anything was shown', () async {
      final List<Object?> calls = fake('review.request', (_) => true);
      expect(await DV.Platform.review.request(), isTrue);
      expect(calls, hasLength(1));
    });

    test('false where the platform has no review prompt', () async {
      expect(await DV.Platform.review.request(), isFalse);
    });
  });

  group('calendar', () {
    final DVCalendarEvent event = DVCalendarEvent(
      title: 'Stand-up, room 2',
      start: DateTime.utc(2027, 1, 5, 9, 30),
      end: DateTime.utc(2027, 1, 5, 10),
      location: 'Uyo; office',
      notes: 'Bring the\nnumbers',
    );

    test('hands the event to the platform as plain values', () async {
      final List<Object?> calls = fake('calendar.add', (_) => true);
      expect(await DV.Platform.calendar.add(event), isTrue);
      expect(calls.single, <String, Object?>{
        'title': 'Stand-up, room 2',
        'start': DateTime.utc(2027, 1, 5, 9, 30).millisecondsSinceEpoch,
        'end': DateTime.utc(2027, 1, 5, 10).millisecondsSinceEpoch,
        'allDay': false,
        'location': 'Uyo; office',
        'notes': 'Bring the\nnumbers',
      });
    });

    test('an event with no end lasts an hour, and an all-day one a day', () {
      final DVCalendarEvent open = DVCalendarEvent(
        title: 'x',
        start: DateTime.utc(2027, 1, 5, 9),
      );
      expect(
        open.toMap()['end'],
        DateTime.utc(2027, 1, 5, 10).millisecondsSinceEpoch,
      );
      final DVCalendarEvent day = DVCalendarEvent(
        title: 'x',
        start: DateTime.utc(2027, 1, 5),
        allDay: true,
      );
      expect(
        day.toMap()['end'],
        DateTime.utc(2027, 1, 6).millisecondsSinceEpoch,
      );
    });

    test('the .ics file escapes what iCalendar reserves and folds nothing it should not', () {
      final String ics = dvCalendarIcs(
        event,
        uid: 'fixed',
        stamp: DateTime.utc(2026, 12, 24),
      );
      expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
      expect(ics, contains('SUMMARY:Stand-up\\, room 2\r\n'));
      expect(ics, contains('LOCATION:Uyo\\; office\r\n'));
      expect(ics, contains('DESCRIPTION:Bring the\\nnumbers\r\n'));
      expect(ics, contains('DTSTART:20270105T093000Z\r\n'));
      expect(ics, contains('DTEND:20270105T100000Z\r\n'));
      expect(ics, contains('UID:fixed\r\n'));
      expect(ics, endsWith('END:VCALENDAR\r\n'));
    });

    test('an all-day event is written as dates, not midnight times', () {
      final String ics = dvCalendarIcs(
        DVCalendarEvent(
          title: 'Holiday',
          start: DateTime(2027, 1, 5),
          allDay: true,
        ),
        uid: 'u',
        stamp: DateTime.utc(2026),
      );
      expect(ics, contains('DTSTART;VALUE=DATE:20270105\r\n'));
      expect(ics, contains('DTEND;VALUE=DATE:20270106\r\n'));
    });
  });

  group('compose', () {
    test(
      'a mail address carries recipients, subject and body, spaces as %20',
      () {
        final Uri uri = dvMailtoUri(
          to: <String>['ada@example.com', 'bo@example.com'],
          cc: <String>['c@example.com'],
          subject: 'Order 12 & more',
          body: 'Hello there\nThanks',
        );
        expect(
          uri.toString(),
          'mailto:ada@example.com,bo@example.com?cc=c%40example.com&subject=Order%2012%20%26%20more&body=Hello%20there%0AThanks',
        );
      },
    );

    test('a text message: Android reads ?body=, iOS reads &body=', () {
      expect(
        dvSmsUri(to: <String>['+2348000000001'], body: 'On my way').toString(),
        'sms:+2348000000001?body=On%20my%20way',
      );
      expect(
        dvSmsUri(
          to: <String>['+2348000000001', '0999'],
          body: 'Hi',
          ios: true,
        ).toString(),
        'sms:+2348000000001,0999&body=Hi',
      );
      expect(dvSmsUri(to: const <String>[]).toString(), 'sms:');
    });

    test('mail opens the address through the platform link binding', () async {
      final List<Object?> calls = fake('links.open', (_) => true);
      expect(
        await DV.Platform.compose.mail(
          to: <String>['ada@example.com'],
          subject: 'Hi',
        ),
        isTrue,
      );
      expect(calls.single, <String, Object?>{
        'url': 'mailto:ada@example.com?subject=Hi',
      });
    });

    test('sms opens the address through the platform link binding', () async {
      final List<Object?> calls = fake('links.open', (_) => true);
      expect(
        await DV.Platform.compose.sms(to: <String>['0999'], body: 'Hi'),
        isTrue,
      );
      expect(
        (calls.single! as Map<Object?, Object?>)['url'],
        startsWith('sms:0999'),
      );
    });
  });

  group('secure storage', () {
    test('a value set reads back, and delete forgets it', () async {
      await DV.Platform.secureStorage.set('token', 's3cret-value');
      expect(await DV.Platform.secureStorage.get('token'), 's3cret-value');
      await DV.Platform.secureStorage.delete('token');
      expect(await DV.Platform.secureStorage.get('token'), isNull);
    });

    test('what is kept on disk is sealed: neither the value nor its key name is in it', () async {
      final DVMemoryPreferenceStore disk = DVMemoryPreferenceStore();
      DVPreferenceStore.instance = disk;
      await DV.Platform.secureStorage.set('api token', 's3cret-value');
      final String kept = disk.debugValues.values.join('|');
      expect(kept, isNotEmpty);
      expect(kept, isNot(contains('s3cret-value')));
      expect(disk.debugValues.keys.join('|'), isNot(contains('api token')));
      // Any key is allowed, not only the plain names the preference store takes.
      expect(await DV.Platform.secureStorage.get('api token'), 's3cret-value');
    });

    test(
      'a value sealed under another key reads as missing, not as garbage',
      () async {
        await DV.Platform.secureStorage.set('token', 'a');
        DVSecureStorage.keys = () async => DVMemoryAppKeyStore();
        expect(await DV.Platform.secureStorage.get('token'), isNull);
      },
    );

    test(
      'with no key store it refuses rather than writing the value in the clear',
      () async {
        final DVMemoryPreferenceStore disk = DVMemoryPreferenceStore();
        DVPreferenceStore.instance = disk;
        DVSecureStorage.keys = () async => null;
        await expectLater(
          DV.Platform.secureStorage.set('token', 'a'),
          throwsA(isA<DVAppKeyStoreUnavailable>()),
        );
        expect(disk.debugValues, isEmpty);
      },
    );

    test(
      'values are kept as given, including unicode and empty strings',
      () async {
        await DV.Platform.secureStorage.set('k', '');
        expect(await DV.Platform.secureStorage.get('k'), '');
        await DV.Platform.secureStorage.set('k', 'ẹ̀ ₦ 🙂');
        expect(await DV.Platform.secureStorage.get('k'), 'ẹ̀ ₦ 🙂');
        expect(jsonEncode('ẹ̀ ₦ 🙂'), isNotEmpty);
      },
    );
  });
}
