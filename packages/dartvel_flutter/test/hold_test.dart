// .onHold(): a control that does something for as long as it is held -- a PTZ
// camera pad that pans while the finger is down, a push-to-talk button, a
// scrub-while-pressed arrow. It starts when the press starts and ends when it
// ends, however it ends: lifted, dragged off and cancelled, the key released,
// the control losing focus or leaving the screen with the press still down.
// A screen reader cannot hold, so its activation is a short pulse.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget pad(List<String> log, {String tooltip = 'Pan left'}) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: DVBox(
            const SizedBox(width: 60, height: 60),
            DVModifier()
                .tooltip(tooltip)
                .onHold(onStart: () => log.add('start'), onEnd: () => log.add('end')),
          ),
        ),
      ),
    );

void main() {
  testWidgets('a pointer press starts it and lifting ends it', (WidgetTester tester) async {
    final List<String> log = <String>[];
    await tester.pumpWidget(pad(log));
    final TestGesture gesture = await tester.startGesture(tester.getCenter(find.byType(SizedBox).first));
    await tester.pump(const Duration(milliseconds: 700));
    expect(log, <String>['start'], reason: 'held, not yet ended; nothing fires twice while held');
    await gesture.up();
    await tester.pump();
    expect(log, <String>['start', 'end']);
  });

  testWidgets('a press cancelled by the system still ends', (WidgetTester tester) async {
    final List<String> log = <String>[];
    await tester.pumpWidget(pad(log));
    final TestGesture gesture = await tester.startGesture(tester.getCenter(find.byType(SizedBox).first));
    await gesture.cancel();
    await tester.pump();
    expect(log, <String>['start', 'end']);
  });

  testWidgets('dragging off the control and lifting there still ends', (WidgetTester tester) async {
    final List<String> log = <String>[];
    await tester.pumpWidget(pad(log));
    final TestGesture gesture = await tester.startGesture(tester.getCenter(find.byType(SizedBox).first));
    await gesture.moveBy(const Offset(300, 300));
    await gesture.up();
    await tester.pump();
    expect(log, <String>['start', 'end']);
  });

  testWidgets('Space held on the focused control starts it, released ends it', (WidgetTester tester) async {
    final List<String> log = <String>[];
    await tester.pumpWidget(pad(log));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    expect(log, <String>['start'], reason: 'key repeat is not another press');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(log, <String>['start', 'end']);
  });

  testWidgets('Enter works the same way', (WidgetTester tester) async {
    final List<String> log = <String>[];
    await tester.pumpWidget(pad(log));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(log, <String>['start', 'end']);
  });

  testWidgets('focus leaving while held ends it', (WidgetTester tester) async {
    final List<String> log = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: <Widget>[
          DVBox(const SizedBox(width: 60, height: 60),
              DVModifier().tooltip('Pan left').onHold(onStart: () => log.add('start'), onEnd: () => log.add('end'))),
          DVBox(const SizedBox(width: 60, height: 60), DVModifier().tooltip('Other').onTap(() {})),
        ]),
      ),
    ));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(log, <String>['start', 'end'], reason: 'a pad must not keep panning because focus moved on');
  });

  testWidgets('leaving the screen while held ends it', (WidgetTester tester) async {
    final List<String> log = <String>[];
    await tester.pumpWidget(pad(log));
    await tester.startGesture(tester.getCenter(find.byType(SizedBox).first));
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    expect(log, <String>['start', 'end']);
  });

  testWidgets('a screen reader pulses it: start, then end a moment later', (WidgetTester tester) async {
    final List<String> log = <String>[];
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(pad(log));
    final SemanticsNode node = tester.getSemantics(find.bySemanticsLabel('Pan left'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(node.getSemanticsData().flagsCollection.isButton, isTrue);
    tester.binding.pipelineOwner.semanticsOwner!.performAction(node.id, SemanticsAction.tap);
    await tester.pump();
    expect(log, <String>['start']);
    await tester.pump(const Duration(milliseconds: 500));
    expect(log, <String>['start', 'end']);
    semantics.dispose();
  });

  testWidgets('it is named and reachable like any control', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(pad(<String>[]));
    expect(find.bySemanticsLabel('Pan left'), findsOneWidget);
    expect(find.byType(Tooltip), findsWidgets, reason: 'hover shows what it is');
    semantics.dispose();
  });

  testWidgets('a hold that was never named is refused, as a nameless tap is', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DVBox(const Icon(Icons.arrow_back), DVModifier().onHold(onStart: () {}, onEnd: () {})),
      ),
    ));
    expect(tester.takeException(), isNotNull);
  });
}
