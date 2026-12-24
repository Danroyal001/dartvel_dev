import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kLongPressTimeout;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A draggable and a drop target in the same web application.
///
/// A browser registers `dragDrop.setPending` (it starts its own drags) and
/// `dragDrop.accept`, so `canDragOut` is true there. A drag from one widget to
/// another inside the page must still be Flutter's own drag: the browser has
/// no element of its own under the pointer to start a drag from, so leaving
/// it to the browser means nothing is ever dropped.
void main() {
  late List<Object?> pending;

  setUp(() {
    DVDragDrop.reset();
    for (final String name in <String>[
      'dragDrop.accept',
      'dragDrop.stop',
      'dragDrop.startDrag',
      'dragDrop.setPending',
    ]) {
      DVNativeBridge.unregister(name);
    }
    // What the browser binding registers.
    pending = <Object?>[];
    DVNativeBridge.register('dragDrop.accept', (Object? _) => true);
    DVNativeBridge.register('dragDrop.stop', (Object? _) => true);
    DVNativeBridge.register('dragDrop.setPending', (Object? arguments) {
      pending.add(arguments);
      return true;
    });
  });

  tearDown(() {
    for (final String name in <String>[
      'dragDrop.accept',
      'dragDrop.stop',
      'dragDrop.setPending',
    ]) {
      DVNativeBridge.unregister(name);
    }
    DVDragDrop.reset();
  });

  Future<List<DVDropEvent>> pumpBoard(WidgetTester tester) async {
    final List<DVDropEvent> dropped = <DVDropEvent>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: <Widget>[
              const DVBox(
                SizedBox(width: 120, height: 80, child: Text('deal card')),
              ).modifier(
                const DVModifier()
                    .tooltip('Drag to another column')
                    .draggable(const DVDragPayload(text: 'deal:42')),
              ),
              const SizedBox(width: 100),
              const DVBox(
                SizedBox(
                  width: 200,
                  height: 300,
                  child: Text('won column'),
                ),
              ).modifier(
                const DVModifier()
                    .tooltip('Drop a deal here')
                    .dropTarget(
                      types: const <DVDropType>{DVDropType.text},
                      onDrop: dropped.add,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    return dropped;
  }

  testWidgets(
    'a mouse drags a card onto a column at once, and the column takes it',
    (WidgetTester tester) async {
      final List<DVDropEvent> dropped = await pumpBoard(tester);
      expect(
        const DVDragDrop().canDragOut,
        isTrue,
        reason: 'the web behaviour is forced',
      );

      final Offset from = tester.getCenter(find.text('deal card'));
      final Offset to = tester.getCenter(find.text('won column'));
      final TestGesture mouse = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      for (int step = 1; step <= 10; step++) {
        await mouse.moveTo(Offset.lerp(from, to, step / 10)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await mouse.up();
      await tester.pumpAndSettle();

      expect(dropped, hasLength(1));
      expect(dropped.single.text, 'deal:42');
    },
  );

  testWidgets('a finger holds the card first, then drags it onto the column', (
    WidgetTester tester,
  ) async {
    final List<DVDropEvent> dropped = await pumpBoard(tester);
    final Offset from = tester.getCenter(find.text('deal card'));
    final Offset to = tester.getCenter(find.text('won column'));
    final TestGesture finger = await tester.startGesture(from);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    for (int step = 1; step <= 10; step++) {
      await finger.moveTo(Offset.lerp(from, to, step / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await tester.pumpAndSettle();

    expect(dropped.single.text, 'deal:42');
  });

  testWidgets('a quick swipe of a finger is not a drag (it stays a scroll)', (
    WidgetTester tester,
  ) async {
    final List<DVDropEvent> dropped = await pumpBoard(tester);
    final Offset from = tester.getCenter(find.text('deal card'));
    final Offset to = tester.getCenter(find.text('won column'));
    final TestGesture finger = await tester.startGesture(from);
    for (int step = 1; step <= 10; step++) {
      await finger.moveTo(Offset.lerp(from, to, step / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await tester.pumpAndSettle();

    expect(dropped, isEmpty);
  });

  testWidgets(
    'the page is not made browser-draggable when a widget in it takes the payload',
    (WidgetTester tester) async {
      await pumpBoard(tester);
      // Marking the page draggable would let the browser take the press and
      // cancel Flutter's drag before it reached the column.
      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('deal card')));
      await tester.pump();
      await mouse.down(tester.getCenter(find.text('deal card')));
      await tester.pump();
      expect(DVDragDrop.pendingPayload, isNull);
      expect(pending.where((Object? payload) => payload != null), isEmpty);
      await mouse.up();
    },
  );
}
