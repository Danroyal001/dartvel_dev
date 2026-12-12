// Tab straight after typing keeps what was typed.
//
// Found with Media-Bits' test rig (tool/sim/scenario-typing.sh) on Linux: 21 characters typed at 40 ms a key with Tab
// right after the last kept 10 in the field, and the rest was lost (it was not in the next field either). The engine
// gives a key to the framework first and turns it into text only when the framework says it did not use it, so the
// text of the keys before Tab can reach the framework after Tab has already moved the focus, and the field it was
// for has closed its connection. The page shell now lets the text that is on its way arrive before the focus moves.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What the engine does after the key: the text the input method committed, for the field that was typing.
Future<void> commitAs(WidgetTester tester, int client, String text) async {
  final ByteData message = const JSONMethodCodec().encodeMethodCall(MethodCall(
    'TextInputClient.updateEditingState',
    <Object?>[
      client,
      <String, Object?>{
        'text': text,
        'selectionBase': text.length,
        'selectionExtent': text.length,
        'selectionAffinity': 'TextAffinity.downstream',
        'selectionIsDirectional': false,
        'composingBase': -1,
        'composingExtent': -1,
      },
    ],
  ));
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage('flutter/textinput', message, (_) {});
}

int clientOf(WidgetTester tester) => tester.testTextInput.log
    .lastWhere((MethodCall call) => call.method == 'TextInput.setClient')
    .arguments[0] as int;

void main() {
  // Runs first: the keyboard watcher is process-wide, and a typed key makes the next Tab wait.
  testWidgets('Tab with nothing typed moves at once', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Sign in'),
        child: Column(children: <Widget>[
          TextField(key: const ValueKey<String>('email')),
          TextField(key: const ValueKey<String>('password')),
        ]),
      ),
    ));
    await tester.showKeyboard(find.byKey(const ValueKey<String>('email')));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    final EditableTextState passwordField = tester.state(find.descendant(
        of: find.byKey(const ValueKey<String>('password')), matching: find.byType(EditableText)));
    expect(passwordField.widget.focusNode.hasPrimaryFocus, isTrue);
  });

  testWidgets('text that arrives just after Tab still lands in the field it was typed into', (WidgetTester tester) async {
    final TextEditingController email = TextEditingController();
    final TextEditingController password = TextEditingController();
    addTearDown(email.dispose);
    addTearDown(password.dispose);
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Sign in'),
        child: Column(children: <Widget>[
          TextField(key: const ValueKey<String>('email'), controller: email),
          TextField(key: const ValueKey<String>('password'), controller: password),
        ]),
      ),
    ));

    await tester.showKeyboard(find.byKey(const ValueKey<String>('email')));
    final int client = clientOf(tester);
    // The operator types 'p' and presses Tab at once.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyP, character: 'p');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    // The text of 'p' reaches the framework a moment after Tab did.
    await tester.pump(const Duration(milliseconds: 15));
    await commitAs(tester, client, 'p');
    await tester.pump(const Duration(milliseconds: 500));

    expect(email.text, 'p', reason: 'the key typed before Tab belongs in the field it was typed into');
    expect(password.text, isEmpty);
    expect(FocusManager.instance.primaryFocus, isNotNull);
    final EditableTextState passwordField = tester.state(find.descendant(
        of: find.byKey(const ValueKey<String>('password')), matching: find.byType(EditableText)));
    expect(passwordField.widget.focusNode.hasPrimaryFocus, isTrue, reason: 'Tab still moves on to the next field');
  });
  testWidgets('every key typed before Tab is waited for, and the text typed after Tab goes to the next field',
      (WidgetTester tester) async {
    final TextEditingController email = TextEditingController();
    final TextEditingController password = TextEditingController();
    addTearDown(email.dispose);
    addTearDown(password.dispose);
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Sign in'),
        child: Column(children: <Widget>[
          TextField(key: const ValueKey<String>('email'), controller: email),
          TextField(key: const ValueKey<String>('password'), controller: password),
        ]),
      ),
    ));
    await tester.showKeyboard(find.byKey(const ValueKey<String>('email')));
    final int emailClient = clientOf(tester);
    for (final String letter in <String>['a', 'b', 'c']) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey(letter.codeUnitAt(0)), character: letter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey(letter.codeUnitAt(0)));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);

    // The text of the three keys arrives one by one, after Tab; the focus must wait for the last of them.
    await commitAs(tester, emailClient, 'a');
    await tester.pump(const Duration(milliseconds: 20));
    expect(email.text, 'a');
    expect(FocusManager.instance.primaryFocus!.context!.findAncestorStateOfType<EditableTextState>()!.widget.controller, email,
        reason: 'two more letters are on their way: the focus has not moved');
    await commitAs(tester, emailClient, 'ab');
    await commitAs(tester, emailClient, 'abc');
    await tester.pump(const Duration(milliseconds: 100));

    expect(email.text, 'abc');
    final EditableTextState passwordField = tester.state(find.descendant(
        of: find.byKey(const ValueKey<String>('password')), matching: find.byType(EditableText)));
    expect(passwordField.widget.focusNode.hasPrimaryFocus, isTrue);
  });

  testWidgets('a key whose text never comes does not hold Tab for ever', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Sign in'),
        child: Column(children: <Widget>[
          TextField(key: const ValueKey<String>('email')),
          TextField(key: const ValueKey<String>('password')),
        ]),
      ),
    ));
    await tester.showKeyboard(find.byKey(const ValueKey<String>('email')));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyQ, character: 'q');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyQ);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);

    await tester.pump(const Duration(milliseconds: 600));

    final EditableTextState passwordField = tester.state(find.descendant(
        of: find.byKey(const ValueKey<String>('password')), matching: find.byType(EditableText)));
    expect(passwordField.widget.focusNode.hasPrimaryFocus, isTrue);
  });
}
