// A pressed text with a box -- padding, a fill, a border -- is pressed
// anywhere on that box, not only on its words.
//
// Owner's report (24 Dec 2026): "Dartvel buttons are fundamentally broken,
// only clicking directly on the text works, the rest of the button tap area
// doesn't work... this issue doesn't exist in normal flutter." DVText built
// its press around the bare Text and then drew the box round the outside with
// the press cleared, so the padding, the fill and the border were dead, and
// the button's semantics node -- what a screen reader focuses and what the
// web turns into the clickable element -- was the size of the words.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const Key _button = Key('button');

Widget _app(Widget child) => MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: KeyedSubtree(key: _button, child: child),
          ),
        ),
      ),
    );

void main() {
  testWidgets('a padded text button is pressed on its padding', (WidgetTester tester) async {
    int presses = 0;
    await tester.pumpWidget(_app(DVText('Get a free quote').modifier(
          DVModifier()
              .padding(24)
              .backgroundColor(const Color(0xFF0A0A0A))
              .rounded(999)
              .onTap(() => presses++),
        )));
    final Rect box = tester.getRect(find.byKey(_button));
    final Rect words = tester.getRect(find.text('Get a free quote'));
    // The box really is bigger than the words: the corners tapped below are
    // on the padding, not on a glyph.
    expect(box.width, greaterThan(words.width + 40));
    expect(box.height, greaterThan(words.height + 40));

    for (final Offset point in <Offset>[
      box.topLeft + const Offset(6, 6),
      box.centerLeft + const Offset(6, 0),
      box.bottomRight - const Offset(6, 6),
      Offset(box.center.dx, box.top + 4),
    ]) {
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(presses, 4, reason: 'every press on the padding presses the button');

    // And on the words, as before.
    await tester.tap(find.text('Get a free quote'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(presses, 5);
  });

  testWidgets('the button\'s semantics node is the whole box', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(DVText('See plans').modifier(
          DVModifier().paddingSymmetric(horizontal: 30, vertical: 20).onTap(() {}),
        )));
    final Rect box = tester.getRect(find.byKey(_button));
    final SemanticsNode node = tester.getSemantics(find.bySemanticsLabel('See plans'));
    // The node's rect is in its own coordinates; its size is what matters.
    expect(node.rect.width, closeTo(box.width, 0.5));
    expect(node.rect.height, closeTo(box.height, 0.5));
    // Still one button, named by its words.
    expect(find.bySemanticsLabel('See plans'), findsOneWidget);
    semantics.dispose();
  });
}
