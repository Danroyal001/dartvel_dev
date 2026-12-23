// A text field that lost its focus to a blink of the browser's.
//
// On the web, clicking a multi-line text field right after a button kept the
// focus: the field took focus, and a moment later the web engine re-created
// the field's accessibility element and blurred the old one. The browser
// reported the Flutter view as unfocused and, a few milliseconds later,
// focused again. Flutter parks focus on the root scope while a view is
// unfocused; DVKeyboardScroll took that as "focus landed nowhere" and took
// it; and when the view came back the field was no longer the one focused.
// Typing went nowhere. Found on Tori's Add a book page (Paste text, then the
// text box), 3 out of 3 times at 1366 wide with a mouse.
//
// Flutter already puts focus back where it was when a view returns. The page
// must simply not take focus while the view is away.
import 'dart:ui';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FocusNode field;
  late FocusNode button;

  setUp(() {
    field = FocusNode(debugLabel: 'field');
    button = FocusNode(debugLabel: 'button');
  });
  tearDown(() {
    field.dispose();
    button.dispose();
  });

  Widget page() => MaterialApp(
        home: DVPageShell(
          spec: const DVPageScaffoldSpec(title: 'Add a book'),
          child: Column(children: <Widget>[
            // A real page has controls above its form -- Tori's starts with
            // its Home link -- and a view that comes back focuses the first.
            TextButton(onPressed: () {}, child: const Text('Home')),
            TextButton(focusNode: button, onPressed: () {}, child: const Text('Paste text')),
            TextField(focusNode: field, minLines: 4, maxLines: 8),
          ]),
        ),
      );

  void viewFocus(WidgetTester tester, ViewFocusState state) {
    tester.binding.handleViewFocusChanged(ViewFocusEvent(
      viewId: tester.view.viewId,
      state: state,
      direction: state == ViewFocusState.focused ? ViewFocusDirection.forward : ViewFocusDirection.undefined,
    ));
  }

  testWidgets('a field the browser blinked away from gets its focus back',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    button.requestFocus();
    await tester.pump();
    field.requestFocus();
    await tester.pump();
    expect(field.hasPrimaryFocus, isTrue);

    viewFocus(tester, ViewFocusState.unfocused);
    await tester.pump();
    viewFocus(tester, ViewFocusState.focused);
    await tester.pumpAndSettle();

    expect(field.hasPrimaryFocus, isTrue,
        reason: 'the view was unfocused for a few milliseconds; the reader '
            'never left the field, and typing must still reach it');
  });

  testWidgets('the page does not take the keys while the view is away',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    field.requestFocus();
    await tester.pump();

    viewFocus(tester, ViewFocusState.unfocused);
    await tester.pump();

    expect(FocusManager.instance.primaryFocus, same(FocusManager.instance.rootScope),
        reason: 'Flutter parks focus on the root scope while the view is '
            'unfocused; taking it from there is what lost the field');
  });

  testWidgets('a reader who left for a while comes back to the field they were in',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    field.requestFocus();
    await tester.pump();

    viewFocus(tester, ViewFocusState.unfocused);
    await tester.pump(const Duration(seconds: 3));
    viewFocus(tester, ViewFocusState.focused);
    await tester.pumpAndSettle();

    expect(field.hasPrimaryFocus, isTrue,
        reason: 'Flutter puts focus back where it was when a view returns, '
            'after any absence; the page must not have taken it meanwhile');
  });

  testWidgets('a button the browser blinked away from keeps its focus too',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    button.requestFocus();
    await tester.pump();

    viewFocus(tester, ViewFocusState.unfocused);
    await tester.pump();
    viewFocus(tester, ViewFocusState.focused);
    await tester.pumpAndSettle();

    expect(button.hasPrimaryFocus, isTrue,
        reason: 'the page took nothing while the view was away, so Flutter '
            'returns focus to the control that had it');
  });
}
