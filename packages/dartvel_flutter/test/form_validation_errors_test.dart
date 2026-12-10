// What a form does when its save is refused for several fields at once.
//
// A refusal that names one field has always been shown under it. The
// validation layer refuses with a bag: every field that is wrong, whether the
// model's own rules said so on save ([DVModelRuleError], a
// [DVValidationFailed]) or the server did and the generated client function
// threw a [DVValidationException]. The form shows each message under the input
// it is about, announces the summary, and puts the focus on the first.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class Signup {
  final String email;
  final String name;
  const Signup({required this.email, required this.name});

  Map<String, Object?> toJson() => <String, Object?>{'email': email, 'name': name};
  static Signup fromJson(Map<String, Object?> json) =>
      Signup(email: '${json['email']}', name: '${json['name']}');
}

void main() {
  void clear() {
    dvModelFactories.clear();
    dvModelSerializers.clear();
    dvModelDeserializers.clear();
    dvModelReadCarriers.clear();
    dvModelFormFields.clear();
    dvModelWriteOnlyFields.clear();
  }

  setUp(() {
    clear();
    registerDVModelFactory<Signup>(() => const Signup(email: '', name: ''));
    registerDVModelSerializer<Signup>((Signup model) => model.toJson());
    registerDVModelDeserializer<Signup>(Signup.fromJson);
  });
  tearDown(clear);

  Future<void> pump(WidgetTester tester, Future<void> Function(Signup) onSubmit) async {
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: DVForm<Signup>(const Signup(email: 'x', name: ''), onSubmit),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a model refusing two fields shows each under its own input', (WidgetTester tester) async {
    await pump(tester, (Signup _) async {
      throw DVModelRuleError.fromBag(
        'Signup',
        DVErrorBag(<String, List<String>>{
          'email': <String>['email has to be a valid email address.'],
          'name': <String>['name is required.'],
        }),
      );
    });
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('email has to be a valid email address.'), findsOneWidget);
    expect(find.text('name is required.'), findsOneWidget);
  });

  testWidgets('the server refusing, heard as a DVValidationException, lights the same fields', (WidgetTester tester) async {
    await pump(tester, (Signup _) async {
      throw DVValidationException(
        'name is required.',
        DVErrorBag(<String, List<String>>{
          'name': <String>['name is required.'],
        }),
      );
    });
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final Finder error = find.text('name is required.');
    expect(error, findsWidgets);
    // Under the input, not only in the summary: the field's decoration has it.
    expect(
      find.descendant(of: find.byType(InputDecorator), matching: error),
      findsOneWidget,
    );
  });

  testWidgets('the first refused input takes the focus', (WidgetTester tester) async {
    await pump(tester, (Signup _) async {
      throw DVValidationFailed(DVErrorBag(<String, List<String>>{
        'name': <String>['name is required.'],
      }));
    });
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final EditableText nameField = tester.widget<EditableText>(find.byType(EditableText).at(1));
    expect(nameField.focusNode.hasFocus, isTrue);
  });

  testWidgets('an accepted save takes every message with it', (WidgetTester tester) async {
    int calls = 0;
    await pump(tester, (Signup _) async {
      calls++;
      if (calls == 1) {
        throw DVValidationFailed(DVErrorBag(<String, List<String>>{
          'name': <String>['name is required.'],
        }));
      }
    });
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('name is required.'), findsWidgets);

    await tester.enterText(find.byType(EditableText).at(1), 'Ada');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('name is required.'), findsNothing);
  });

  testWidgets('a message for a path inside a field is shown on that field', (WidgetTester tester) async {
    await pump(tester, (Signup _) async {
      throw DVValidationFailed(DVErrorBag(<String, List<String>>{
        'email.domain': <String>['that domain is not allowed.'],
      }));
    });
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('that domain is not allowed.'), findsWidgets);
  });
}
