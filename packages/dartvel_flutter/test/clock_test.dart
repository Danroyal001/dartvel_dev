import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/routing/first_frame_gate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// DVClock: content that depends on the time of day is the same in the
/// build's capture and in the app's first frame, so the server-rendered
/// document and the app agree at the handover; it reads the real clock once
/// the app has taken over.
void main() {
  final DateTime realNow = DateTime.utc(2026, 12, 28, 20, 40); // 21:40 in Lagos: night.

  setUp(() {
    DVClock.resetForTest();
    DVClock.source = () => realNow;
    dvDebugResetFirstFrameShown();
  });
  tearDown(() {
    DVClock.resetForTest();
    dvDebugWebFirstFrame = null;
    dvDebugResetFirstFrameShown();
  });

  Widget clockText() => MaterialApp(
        home: DVClockBuilder(
          builder: (BuildContext context, DateTime now) => Text('${now.toUtc().hour}:${now.toUtc().minute}'),
        ),
      );

  test('the render instant is fixed, so every build captures the same page', () {
    expect(DVClock.renderInstant, DateTime.utc(2026, 1, 1, 8, 41));
    expect(DVClock.renderInstant.isUtc, isTrue);
  });

  testWidgets('off the web there is no document to match: the clock is live from the first frame', (WidgetTester tester) async {
    expect(DVClock.live, isTrue);
    expect(DVClock.now(), realNow);
    await tester.pumpWidget(clockText());
    expect(find.text('20:40'), findsOneWidget);
  });

  testWidgets('on the web the first frame shows the render instant, then the real time once the app has taken over',
      (WidgetTester tester) async {
    dvDebugWebFirstFrame = true;
    expect(DVClock.live, isFalse);
    expect(DVClock.now(), DVClock.renderInstant);
    await tester.pumpWidget(clockText());
    expect(find.text('8:41'), findsOneWidget, reason: 'the frame the document hands over to matches the capture');

    dvDebugMarkFirstFrameShown();
    await tester.pump();
    expect(DVClock.live, isTrue);
    expect(find.text('20:40'), findsOneWidget);
  });

  testWidgets('the build capture never goes live: the document is the same whenever it is built', (WidgetTester tester) async {
    dvDebugWebFirstFrame = true;
    DVClock.capturing = true;
    await tester.pumpWidget(clockText());
    dvDebugMarkFirstFrameShown();
    await tester.pump();
    expect(DVClock.live, isFalse);
    expect(find.text('8:41'), findsOneWidget);
  });

  testWidgets('a live clock rebuilds on each tick, on the boundary', (WidgetTester tester) async {
    DateTime current = DateTime.utc(2026, 12, 28, 20, 40, 30);
    DVClock.source = () => current;
    await tester.pumpWidget(MaterialApp(
      home: DVClockBuilder(
        tick: const Duration(minutes: 1),
        builder: (BuildContext context, DateTime now) => Text('${now.hour}:${now.minute}'),
      ),
    ));
    expect(find.text('20:40'), findsOneWidget);
    current = DateTime.utc(2026, 12, 28, 20, 41);
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('20:41'), findsOneWidget);
    await tester.pumpWidget(const SizedBox()); // disposing cancels the tick
  });
}
