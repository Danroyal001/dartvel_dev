// Enter walks a form's fields in the order they are drawn, also after a
// field is put above the others. The form kept its fields in the order they
// registered, so a field added later was "last" wherever it was drawn: Enter
// in it submitted from the top of the form, and Enter in the field drawn last
// jumped back up to it instead of submitting.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget field(String label) => DVText('').modifier(DVModifier().input(label: label, onChanged: (_) {}));

Finder editable(String label) =>
    find.descendant(of: find.widgetWithText(TextField, label), matching: find.byType(EditableText));

FocusNode focusOf(WidgetTester tester, String label) => tester.widget<EditableText>(editable(label)).focusNode;

TextInputAction actionOf(WidgetTester tester, String label) =>
    tester.widget<EditableText>(editable(label)).textInputAction!;

void main() {
  testWidgets('Enter follows the drawn order after a field is put above the others', (WidgetTester tester) async {
    int submitted = 0;
    Widget build(bool withCompany) => MaterialApp(
          home: Scaffold(
            body: DVFormScope(
              onSubmit: () => submitted++,
              child: DVBox.list(<Widget>[
                if (withCompany) field('Company'),
                field('Your name'),
                field('Your email'),
                field('Message'),
              ]),
            ),
          ),
        );

    await tester.pumpWidget(build(false));
    await tester.pump();
    await tester.pumpWidget(build(true));
    await tester.pump();
    await tester.pump();

    expect(actionOf(tester, 'Company'), TextInputAction.next, reason: 'Company is drawn first, not last');
    expect(actionOf(tester, 'Message'), TextInputAction.done, reason: 'Message is drawn last');

    await tester.tap(find.widgetWithText(TextField, 'Company'));
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(focusOf(tester, 'Your name').hasFocus, isTrue, reason: 'Enter in Company goes on to the field drawn under it');
    expect(submitted, 0);

    await tester.tap(find.widgetWithText(TextField, 'Message'));
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(submitted, 1, reason: 'Enter in the field drawn last submits');
    expect(focusOf(tester, 'Company').hasFocus, isFalse);
  });
}
