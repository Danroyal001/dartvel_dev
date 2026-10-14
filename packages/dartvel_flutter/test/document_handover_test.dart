// Flutter taking over from the server-rendered document, in place: the same
// paragraph at the same height, the same control focused, the words typed
// into the document in the application's fields, and a button pressed while
// the application was loading pressed now. The browser half -- when, and the
// fade -- is in dartvel_cli's visible_document_browser_test.dart and the
// real-browser checks against built apps.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/document/document_handover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget page({VoidCallback? onSend}) => MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Contact'),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: .start,
            children: <Widget>[
              const Text('Get in touch'),
              for (int i = 0; i < 40; i++)
                Padding(
                  padding: const .all(8),
                  child: Text('Paragraph $i about getting in touch.'),
                ),
              const TextField(
                decoration: InputDecoration(labelText: 'Email address'),
              ),
              const TextField(
                decoration: InputDecoration(labelText: 'Message'),
              ),
              FilledButton(
                onPressed: onSend ?? () {},
                child: const Text('Send message'),
              ),
              TextButton(onPressed: () {}, child: const Text('Privacy')),
            ],
          ),
        ),
      ),
    );

TextEditingController controllerOf(WidgetTester tester, String label) {
  final Finder field = find.ancestor(
    of: find.text(label),
    matching: find.byType(TextField),
  );
  return tester.widget<TextField>(field).controller ??
      tester
          .widget<EditableText>(
              find.descendant(of: field, matching: find.byType(EditableText)))
          .controller;
}

void main() {
  test('reads what the document hands over', () {
    final DVHandoverState state = DVHandoverState.fromJson(
      '{"anchor":{"text":"Paragraph 20","offset":120,"view":800},'
      '"focus":{"tag":"input","label":"Email address","start":2,"end":5},'
      '"fields":[{"label":"Email address","value":"ada@example.com"}],'
      '"pending":"Send message"}',
    );
    expect(state.anchorText, 'Paragraph 20');
    expect(state.anchorOffset, 120);
    expect(state.focusField, 'Email address');
    expect(state.focusLabel, isNull);
    expect(state.selectionStart, 2);
    expect(state.fields, <String, String>{'Email address': 'ada@example.com'});
    expect(state.pending, 'Send message');
  });

  test('a broken handover is no handover, not a crash', () {
    final DVHandoverState state = DVHandoverState.fromJson('{not json');
    expect(state.anchorText, isNull);
    expect(state.fields, isEmpty);
  });

  group('coverage', () {
    test('the page drawn is the page in the document', () {
      expect(
        dvHandoverCoverage(
          <String>['Get in touch', 'Tell us what you are building.'],
          <String>['Get in touch', 'Tell us what you are building.', 'More'],
        ),
        1,
      );
    });

    test('a loading state is not the page', () {
      expect(
        dvHandoverCoverage(
          <String>['Get in touch', 'Tell us what you are building.'],
          <String>['Loading'],
        ),
        0,
      );
    });

    test('a document that says nothing waits for nothing', () {
      expect(dvHandoverCoverage(const <String>[], <String>['x']), 1);
    });
  });

  testWidgets('what was typed into the document is in the fields',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    dvRestoreHandover(const DVHandoverState(fields: <String, String>{
      'Email address': 'ada@example.com',
      'Message': 'Hello there',
    }));
    await tester.pump();
    expect(controllerOf(tester, 'Email address').text, 'ada@example.com');
    expect(controllerOf(tester, 'Message').text, 'Hello there');
  });

  testWidgets('a field the application filled itself keeps its words',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    controllerOf(tester, 'Message').text = 'Drafted by the app';
    dvRestoreHandover(const DVHandoverState(
        fields: <String, String>{'Message': 'Something else'}));
    await tester.pump();
    expect(controllerOf(tester, 'Message').text, 'Drafted by the app');
  });

  testWidgets('a field that took the start of the words gets the rest',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    // Taken over when it was built; the reader kept typing in the document.
    controllerOf(tester, 'Email address').text = 'ada@';
    dvRestoreHandover(const DVHandoverState(
        fields: <String, String>{'Email address': 'ada@example.com'}));
    await tester.pump();
    expect(controllerOf(tester, 'Email address').text, 'ada@example.com');
  });

  testWidgets('the focused field has the focus and the caret where it was',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    dvRestoreHandover(const DVHandoverState(
      fields: <String, String>{'Email address': 'ada@example.com'},
      focusField: 'Email address',
      selectionStart: 3,
      selectionEnd: 3,
    ));
    await tester.pump();
    final Finder field = find.ancestor(
        of: find.text('Email address'), matching: find.byType(TextField));
    final EditableText editable = tester.widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)));
    expect(editable.focusNode.hasFocus, isTrue);
    expect(editable.controller.selection, const TextSelection.collapsed(offset: 3));
  });

  testWidgets('a focused button is focused in the application',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(page());
    dvRestoreHandover(const DVHandoverState(focusLabel: 'Privacy'));
    await tester.pump();
    // The button's own focus node, the one its Focus widget owns, has it.
    expect(Focus.of(tester.element(find.text('Privacy'))).hasPrimaryFocus,
        isTrue);
    semantics.dispose();
  });

  testWidgets('a press made while the application loaded is made now',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    int sent = 0;
    await tester.pumpWidget(page(onSend: () => sent++));
    dvRestoreHandover(const DVHandoverState(pending: 'Send message'));
    await tester.pump();
    expect(sent, 1);
    semantics.dispose();
  });

  testWidgets('the paragraph at the top of the screen stays at its height',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    expect(tester.getRect(find.text('Paragraph 20 about getting in touch.')).top,
        greaterThan(600));
    dvRestoreHandover(const DVHandoverState(
      anchorText: 'Paragraph 20 about getting in touch.',
      anchorOffset: 120,
      anchorView: 600,
    ));
    await tester.pumpAndSettle();
    expect(
        tester.getRect(find.text('Paragraph 20 about getting in touch.')).top,
        moreOrLessEquals(120, epsilon: 2));
  });
}
