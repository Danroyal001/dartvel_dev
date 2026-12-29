import 'package:dartvel_contact/dartvel_client/dartvel_client.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the contact page draws its form', (WidgetTester tester) async {
    await tester.pumpWidget(createDartvelApp());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Get in touch'), findsOneWidget);
    expect(find.text('Send message'), findsOneWidget);
  });

  testWidgets('sending it empty puts each problem next to its field', (WidgetTester tester) async {
    await tester.pumpWidget(createDartvelApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send message'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Enter an email address like name@example.com.'), findsOneWidget);
    expect(find.text('Write your message.'), findsOneWidget);
  });

  testWidgets('what was typed stays in its own field when the problems appear above the form', (WidgetTester tester) async {
    await tester.pumpWidget(createDartvelApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText).at(0), 'Ada');
    await tester.enterText(find.byType(EditableText).at(3), 'Hello');
    await tester.pump();
    await tester.tap(find.text('Send message'));
    await tester.pumpAndSettle();

    final List<String> typed = <String>[
      for (final Element field in find.byType(EditableText).evaluate()) (field.widget as EditableText).controller.text,
    ];
    expect(typed, <String>['Ada', '', '', 'Hello']);
  });

  testWidgets('each field keeps its own name for a screen reader when the problems appear', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(createDartvelApp());
    await tester.pumpAndSettle();
    final List<SemanticsNode> before = <SemanticsNode>[
      for (final Element field in find.byType(EditableText).evaluate()) tester.getSemantics(find.byWidget(field.widget)),
    ];

    await tester.tap(find.text('Send message'));
    await tester.pumpAndSettle();

    final List<SemanticsNode> after = <SemanticsNode>[
      for (final Element field in find.byType(EditableText).evaluate()) tester.getSemantics(find.byWidget(field.widget)),
    ];
    expect(after.map((SemanticsNode node) => node.id), before.map((SemanticsNode node) => node.id),
        reason: 'a field whose node changes is announced as a different control');
    semantics.dispose();
  });

  for (final double width in <double>[390, 1366]) {
    testWidgets('the heading starts near the top at ${width.toInt()} wide', (WidgetTester tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(createDartvelApp());
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.text('Get in touch')).dy, lessThan(120));
    });
  }
}
