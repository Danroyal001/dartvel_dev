// DV.Platform.alarms: a kitchen timer, a reminder, anything that has to ring
// at a time whether or not the application is in front.
//
// What these pin down is the part that is the same on every target: the
// alarm is an end time that is kept, not a counter that ticks, so it survives
// the process going away; it rings once, at that time, in the app that is
// open; and when the platform said it will ring the alarm itself (Android's
// AlarmManager, with the app closed) the app does not ring it a second time
// on top.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime base = DateTime.utc(2026, 11, 25, 12);

/// Every call the platform side received, in order.
final List<String> calls = <String>[];

void bindPlatform({required bool ringsWhenClosed, List<Object?>? list}) {
  DVNativeBridge.register('alarms.schedule', (Object? arguments) {
    final Map<Object?, Object?> map = arguments! as Map<Object?, Object?>;
    calls.add('schedule ${map['id']} ${map['at']}');
    return ringsWhenClosed ? 'platform' : 'app';
  });
  DVNativeBridge.register('alarms.cancel', (Object? arguments) {
    calls.add('cancel ${(arguments! as Map<Object?, Object?>)['id']}');
    return true;
  });
  DVNativeBridge.register('alarms.ring', (Object? arguments) {
    calls.add('ring ${(arguments! as Map<Object?, Object?>)['id']}');
    return true;
  });
  DVNativeBridge.register('alarms.silence', (Object? arguments) {
    calls.add('silence ${(arguments! as Map<Object?, Object?>)['id']}');
    return true;
  });
  if (list != null) {
    DVNativeBridge.register('alarms.list', (Object? _) => list);
  }
}

void unbindPlatform() {
  for (final String name in <String>[
    'alarms.schedule',
    'alarms.cancel',
    'alarms.ring',
    'alarms.silence',
    'alarms.list',
  ]) {
    DVNativeBridge.unregister(name);
  }
}

void main() {
  late DVMemoryFileStorageAdapter disk;
  DateTime clock = base;
  const DVAlarms alarms = DVAlarms();

  setUp(() {
    calls.clear();
    clock = base;
    disk = DVMemoryFileStorageAdapter();
    DVDeviceStorage.useAdapters(disk);
    DVAlarms.now = () => clock;
    DVAlarms.resetForTest();
  });

  tearDown(() {
    unbindPlatform();
    DVDeviceStorage.reset();
    DVAlarms.now = DateTime.now;
    DVAlarms.resetForTest();
  });

  testWidgets('a scheduled alarm is listed with its end time and kept on disk',
      (WidgetTester tester) async {
    await alarms.schedule('burner-1',
        at: base.add(const Duration(minutes: 15)), title: 'Burner 1: eggs');

    expect(alarms.all.single.id, 'burner-1');
    expect(alarms.all.single.at, base.add(const Duration(minutes: 15)));
    expect(alarms.all.single.ringing, isFalse);
    expect(await disk.exists(DVAlarms.storageKey), isTrue);

    // A new process: nothing in memory, only what was written.
    DVAlarms.resetForTest();
    await alarms.ready;
    expect(alarms.all.single.title, 'Burner 1: eggs');
    expect(alarms.all.single.remaining(),
        const Duration(minutes: 15));
  });

  testWidgets('it rings once at the end time, in the app, with sound',
      (WidgetTester tester) async {
    bindPlatform(ringsWhenClosed: false);
    await alarms.schedule('rice',
        at: base.add(const Duration(minutes: 1)), title: 'Rice');

    await tester.pump(const Duration(seconds: 59));
    expect(alarms.ringing, isEmpty);
    expect(calls, isNot(contains('ring rice')));

    await tester.pump(const Duration(seconds: 2));
    expect(alarms.ringing.single.id, 'rice');
    expect(calls.where((String call) => call == 'ring rice'), hasLength(1));

    await tester.pump(const Duration(minutes: 5));
    expect(calls.where((String call) => call == 'ring rice'), hasLength(1));
  });

  testWidgets('a platform that rings it itself is not rung again by the app',
      (WidgetTester tester) async {
    bindPlatform(ringsWhenClosed: true);
    await alarms.schedule('yam',
        at: base.add(const Duration(minutes: 1)), title: 'Yam');
    expect(alarms.reach, DVAlarmReach.appClosed);

    await tester.pump(const Duration(minutes: 2));
    expect(alarms.ringing.single.id, 'yam');
    expect(calls, isNot(contains('ring yam')));
  });

  testWidgets('with no platform binding it still rings in the open app',
      (WidgetTester tester) async {
    await alarms.schedule('beans',
        at: base.add(const Duration(seconds: 30)), title: 'Beans');
    expect(alarms.reach, DVAlarmReach.appOpen);

    await tester.pump(const Duration(seconds: 31));
    expect(alarms.ringing.single.id, 'beans');
  });

  testWidgets('an alarm whose time passed while the app was closed is ringing '
      'when it opens', (WidgetTester tester) async {
    await alarms.schedule('stew',
        at: base.add(const Duration(minutes: 10)), title: 'Stew');

    DVAlarms.resetForTest();
    clock = base.add(const Duration(minutes: 12));
    await alarms.ready;
    expect(alarms.ringing.single.id, 'stew');
  });

  testWidgets('snooze moves the end time on from now and stops the ringing',
      (WidgetTester tester) async {
    bindPlatform(ringsWhenClosed: false);
    await alarms.schedule('plantain',
        at: base.add(const Duration(minutes: 1)), title: 'Plantain');
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    expect(alarms.ringing, hasLength(1));

    clock = base.add(const Duration(minutes: 2));
    await alarms.snooze('plantain', const Duration(minutes: 5));
    expect(alarms.ringing, isEmpty);
    expect(alarms.all.single.at, base.add(const Duration(minutes: 7)));
    expect(calls, contains('silence plantain'));

    await tester.pump(const Duration(minutes: 5, seconds: 1));
    expect(alarms.ringing.single.id, 'plantain');
  });

  testWidgets('stop silences a ringing alarm and forgets it, on disk too',
      (WidgetTester tester) async {
    bindPlatform(ringsWhenClosed: true);
    await alarms.schedule('eggs',
        at: base.add(const Duration(minutes: 1)), title: 'Eggs');
    await tester.pump(const Duration(minutes: 2));

    await alarms.stop('eggs');
    expect(alarms.all, isEmpty);
    expect(calls, containsAll(<String>['silence eggs', 'cancel eggs']));

    DVAlarms.resetForTest();
    await alarms.ready;
    expect(alarms.all, isEmpty);
  });

  testWidgets('stopping a timer that has not rung cancels it',
      (WidgetTester tester) async {
    bindPlatform(ringsWhenClosed: false);
    await alarms.schedule('garri',
        at: base.add(const Duration(minutes: 3)), title: 'Garri');
    await alarms.stop('garri');

    await tester.pump(const Duration(minutes: 4));
    expect(alarms.ringing, isEmpty);
    expect(calls, isNot(contains('ring garri')));
  });

  testWidgets('scheduling the same id again replaces it, it does not add one',
      (WidgetTester tester) async {
    bindPlatform(ringsWhenClosed: false);
    await alarms.schedule('burner-2',
        at: base.add(const Duration(minutes: 1)), title: 'Burner 2');
    await alarms.schedule('burner-2',
        at: base.add(const Duration(minutes: 3)), title: 'Burner 2');
    expect(alarms.all, hasLength(1));

    await tester.pump(const Duration(minutes: 2));
    expect(alarms.ringing, isEmpty);
    await tester.pump(const Duration(minutes: 2));
    expect(alarms.ringing, hasLength(1));
    expect(calls.where((String call) => call == 'ring burner-2'), hasLength(1));
  });

  testWidgets('several run at once, each on its own time',
      (WidgetTester tester) async {
    await alarms.schedule('one',
        at: base.add(const Duration(minutes: 2)), title: 'Burner 1: eggs');
    await alarms.schedule('two',
        at: base.add(const Duration(minutes: 1)), title: 'Burner 2: rice');

    expect(alarms.all.map((DVAlarm alarm) => alarm.id), <String>['two', 'one']);
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    expect(alarms.ringing.map((DVAlarm alarm) => alarm.id), <String>['two']);
    await tester.pump(const Duration(minutes: 1));
    expect(alarms.ringing.map((DVAlarm alarm) => alarm.id),
        <String>['two', 'one']);
  });

  testWidgets('what the platform did while the app was away wins: a snooze '
      'or a stop from the notification', (WidgetTester tester) async {
    final List<Object?> native = <Object?>[];
    bindPlatform(ringsWhenClosed: true, list: native);
    await alarms.schedule('a',
        at: base.add(const Duration(minutes: 1)), title: 'A');
    await alarms.schedule('b',
        at: base.add(const Duration(minutes: 1)), title: 'B');

    // Snoozed 'a' from the notification; stopped 'b' from it.
    native.add(<String, Object?>{
      'id': 'a',
      'at': base.add(const Duration(minutes: 6)).millisecondsSinceEpoch,
      'title': 'A',
      'body': '',
      'sound': true,
      'ringing': false,
    });
    await alarms.refresh();

    expect(alarms.all.single.id, 'a');
    expect(alarms.all.single.at, base.add(const Duration(minutes: 6)));
  });

  testWidgets('a widget watching the alarms rebuilds when one rings',
      (WidgetTester tester) async {
    int builds = 0;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Builder(builder: (BuildContext context) {
        builds++;
        final List<DVAlarm> ringing = alarms.watchRinging(context);
        return Text('${ringing.length}');
      }),
    ));
    await alarms.schedule('x',
        at: base.add(const Duration(seconds: 10)), title: 'X');
    final int before = builds;
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(builds, greaterThan(before));
    expect(find.text('1'), findsOneWidget);
  });

  test('an alarm round-trips through the shape the platforms exchange', () {
    final DVAlarm alarm = DVAlarm(
      id: 'eggs',
      at: base,
      title: 'Burner 1: eggs',
      body: 'Hard boiled',
    );
    final DVAlarm back = DVAlarm.fromJson(alarm.toJson());
    expect(back.id, alarm.id);
    expect(back.at, alarm.at);
    expect(back.title, alarm.title);
    expect(back.body, alarm.body);
    expect(back.sound, isTrue);
  });

  test('it is reachable as DV.Platform.alarms', () {
    expect(DV.Platform.alarms, isA<DVAlarms>());
  });
}
