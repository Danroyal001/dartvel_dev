// A control smaller than its tap target sits in the middle of it. The words
// of a text control with `.minimumTapTarget(width: 48, height: 44)` were
// stretched to the whole target and painted in its top-left corner: the
// comments module's "Reply" and "Link" rode high and to the left of the box
// a click, the focus ring and the server-rendered button take.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Where the words are painted: the paragraph's own box, at its natural size.
Rect painted(WidgetTester tester, String text) {
  final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  final Size natural = paragraph.getMaxIntrinsicWidth(double.infinity) == 0
      ? Size.zero
      : Size(paragraph.getMaxIntrinsicWidth(double.infinity), paragraph.getMinIntrinsicHeight(double.infinity));
  final Offset topLeft = paragraph.localToGlobal(Offset.zero);
  // A paragraph stretched past its words paints them from its top-left.
  return topLeft & natural;
}

Rect target(WidgetTester tester, String label) => tester.getRect(find.bySemanticsLabel(label));

Future<void> pumpRow(WidgetTester tester, List<Widget> children) => tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DVBox.list(<Widget>[
          DVBox.wrap(children, spacing: 16, crossAlign: .center),
        ], spacing: 4),
      ),
    ));

void main() {
  testWidgets('a text control is painted in the middle of its tap target', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pumpRow(tester, <Widget>[
      // As the comments module writes its Reply action.
      DVText('Li').modifier(const DVModifier()
          .fontSize(14)
          .fontWeight(.w600)
          .minimumTapTarget(width: 48, height: 44)
          .semanticButton()
          .semanticLabel('Reply to Ada')
          .tooltip('Reply to Ada')
          .onTap(() {})),
    ]);
    final Rect words = painted(tester, 'Li');
    final Rect box = target(tester, 'Reply to Ada');
    expect(box.size, const Size(48, 44));
    expect(words.width, lessThan(48));
    expect((words.center.dx - box.center.dx).abs(), lessThan(0.5));
    expect((words.center.dy - box.center.dy).abs(), lessThan(0.5));
    semantics.dispose();
  });

  testWidgets('a box keeps its fill to the edges of its tap target, its content in the middle', (WidgetTester tester) async {
    await pumpRow(tester, <Widget>[
      DVBox(const SizedBox(width: 10, height: 10), const DVModifier().backgroundColor(Colors.red).minimumTapTarget(width: 48, height: 48)),
    ]);
    final Rect content = tester.getRect(find.byWidgetPredicate((Widget w) => w is SizedBox && w.width == 10));
    final Rect fill = tester.getRect(find.byType(DVBox).at(2));
    expect(fill.size, const Size(48, 48));
    expect(content.center, fill.center);
    final DecoratedBox decorated = tester.widget<DecoratedBox>(
      find.descendant(of: find.byType(DVBox).at(2), matching: find.byType(DecoratedBox)).first,
    );
    expect(tester.getSize(find.byWidget(decorated)), const Size(48, 48));
  });

  testWidgets('a control larger than its target is laid out as before', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pumpRow(tester, <Widget>[
      DVText('A much longer label').modifier(const DVModifier().minimumTapTarget(width: 48, height: 10).onTap(() {})),
    ]);
    final Rect words = painted(tester, 'A much longer label');
    final Rect box = target(tester, 'A much longer label');
    expect(words.topLeft, box.topLeft);
    expect(words.size, box.size);
    semantics.dispose();
  });
}
