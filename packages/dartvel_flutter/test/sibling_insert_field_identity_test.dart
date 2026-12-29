// A line put above a form's fields -- "Check the fields marked below." --
// moved every field down a place in the widget tree. The fields were matched
// to the elements by position, so each field's state, focus and semantics node
// went to the field after it: a screen reader read "Your name" twice, the
// Subject label landed on the Message box, Message dropped out, and Tab
// walked a loop (the contact module's browser check, 29 Dec 2026).
//
// A field's identity is its label, not its place in the list: inserting or
// removing a sibling never hands one field's node to another.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const List<String> labels = <String>['Your name', 'Your email', 'Subject', 'Message'];

Widget field(String label) => DVText('').modifier(DVModifier().input(label: label, onChanged: (_) {}));

Widget note() => const DVText('Check the fields marked below.');

/// Each field's label, its controller, and the id of the one text-field
/// semantics node a screen reader announces by that label.
Map<String, (TextEditingController, int)> identities(WidgetTester tester) => <String, (TextEditingController, int)>{
      for (final Element element in find.byType(TextField).evaluate())
        (element.widget as TextField).decoration!.labelText!: (
          (element.widget as TextField).controller!,
          spokenNode(tester, (element.widget as TextField).decoration!.labelText!),
        ),
    };

/// The id of the one text field a screen reader names [label].
int spokenNode(WidgetTester tester, String label) {
  final List<SemanticsNode> named = find.semantics
      .byLabel(RegExp('^${RegExp.escape(label)}'))
      .evaluate()
      .where((SemanticsNode node) => node.getSemanticsData().flagsCollection.isTextField)
      .toList();
  expect(named, hasLength(1), reason: 'one text field is named "$label": $named');
  return named.single.id;
}

Future<void> show(WidgetTester tester, Widget body) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: body))));

Future<void> expectStable(
  WidgetTester tester, {
  required Widget Function(bool withNote) build,
}) async {
  final SemanticsHandle semantics = tester.ensureSemantics();
  await show(tester, build(false));
  await tester.enterText(find.widgetWithText(TextField, 'Your name'), 'Ada');
  await tester.pump();
  final Map<String, (TextEditingController, int)> before = identities(tester);
  expect(before.keys, containsAll(labels));

  await show(tester, build(true));
  final Map<String, (TextEditingController, int)> after = identities(tester);
  for (final String label in labels) {
    expect(after[label]!.$1, same(before[label]!.$1), reason: '$label kept its own state');
    expect(after[label]!.$2, before[label]!.$2, reason: '$label kept its own semantics node');
  }
  expect(after['Your name']!.$1.text, 'Ada');
  expect(after['Your email']!.$1.text, isEmpty);

  // And back: the line goes once the fields are right.
  await show(tester, build(false));
  final Map<String, (TextEditingController, int)> removed = identities(tester);
  for (final String label in labels) {
    expect(removed[label]!.$2, before[label]!.$2, reason: '$label kept its node when the line went');
  }
  semantics.dispose();
}

void main() {
  testWidgets('a line inserted above the fields of a list', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.list(<Widget>[
          const DVText('Get in touch'),
          if (withNote) note(),
          for (final String label in labels) field(label),
          const DVText('Send message'),
        ], spacing: 24));
  });

  testWidgets('a boxed line inserted above boxed fields', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.list(<Widget>[
          if (withNote) DVBox(note()).modifier(const DVModifier().padding(8)),
          for (final String label in labels) DVBox(field(label)).modifier(const DVModifier().padding(8)),
        ], spacing: 8));
  });

  testWidgets('a field inserted above the others', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.list(<Widget>[
          if (withNote) field('Company'),
          for (final String label in labels) field(label),
        ], spacing: 8));
  });

  testWidgets('a field inserted before the fields of a row', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.row(<Widget>[
          if (withNote) field('Company'),
          for (final String label in labels) field(label),
        ], spacing: 8));
  });

  testWidgets('a line inserted above the fields of a long list', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.list(<Widget>[
          if (withNote) note(),
          for (final String label in labels) field(label),
          for (int index = 0; index < 26; index++) DVText('Row $index'),
        ], spacing: 8));
  });

  testWidgets('a line inserted above the fields of a wrap', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.wrap(<Widget>[
          if (withNote) DVBox(note()).modifier(const DVModifier().width(200)),
          for (final String label in labels) DVBox(field(label)).modifier(const DVModifier().width(200)),
        ], spacing: 8));
  });

  // A grid lays its cells out row by row and a masonry column by column, so
  // a sibling put first moves every field into another row or column: a
  // field is found again by its key wherever it lands.
  testWidgets('a field inserted above the fields of a grid', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.grid(<Widget>[
          if (withNote) field('Company'),
          for (final String label in labels) field(label),
        ], columns: 2, responsive: false));
  });

  testWidgets('a line inserted above the fields of a long grid', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.grid(<Widget>[
          if (withNote) DVBox(note()),
          for (final String label in labels) DVBox(field(label)),
          for (int index = 0; index < 26; index++) DVText('Cell $index'),
        ], columns: 2, responsive: false));
  });

  testWidgets('a field inserted above the fields of a masonry', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.masonry(<Widget>[
          if (withNote) field('Company'),
          for (final String label in labels) field(label),
        ], columns: 2, responsive: false));
  });

  // A group of fields is not one field: a field put first inside it must not
  // rename the group in the list around it, which rebuilt every field of the
  // group from nothing (the grid of a page, at every width).
  testWidgets('a field put first in a grid that sits in a list', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.list(<Widget>[
          const DVText('Grid form'),
          DVBox.grid(<Widget>[
            if (withNote) field('Company'),
            for (final String label in labels) field(label),
          ], columns: 2, spacing: 16),
          const DVText('Add company'),
        ], spacing: 24));
  });

  testWidgets('a field put first in a group of fields that sits in a list', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.list(<Widget>[
          const DVText('Your details'),
          DVBox.list(<Widget>[
            if (withNote) field('Company'),
            for (final String label in labels) field(label),
          ]),
        ]));
  });

  testWidgets('a key the application gave keeps a grid cell when a cell is put before it', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.grid(<Widget>[
          if (withNote) const DVText('First'),
          for (final String label in labels) KeyedSubtree(key: ValueKey<String>(label), child: DVBox(field(label))),
        ], columns: 3, responsive: false));
  });

  testWidgets('a line inserted above the fields of a list that scrolls by itself', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    Widget build(bool withNote) => MaterialApp(
          home: Scaffold(
            body: DVBox.scrollableList(<Widget>[
              if (withNote) note(),
              for (final String label in labels) field(label),
            ], spacing: 8),
          ),
        );
    await tester.pumpWidget(build(false));
    await tester.enterText(find.widgetWithText(TextField, 'Your name'), 'Ada');
    await tester.pump();
    final Map<String, (TextEditingController, int)> before = identities(tester);
    await tester.pumpWidget(build(true));
    await tester.pump();
    final Map<String, (TextEditingController, int)> after = identities(tester);
    for (final String label in labels) {
      expect(after[label]!.$1, same(before[label]!.$1), reason: '$label kept its own state');
      expect(after[label]!.$2, before[label]!.$2, reason: '$label kept its own semantics node');
    }
    semantics.dispose();
  });

  testWidgets('a key the application gave survives the wrappers of a long list', (WidgetTester tester) async {
    await expectStable(tester, build: (bool withNote) => DVBox.list(<Widget>[
          if (withNote) note(),
          for (final String label in labels) KeyedSubtree(key: ValueKey<String>(label), child: DVBox(field(label))),
          for (int index = 0; index < 26; index++) DVText('Row $index'),
        ], spacing: 8));
  });
}
