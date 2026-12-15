// What a backend function's parameter types imply, checked on the server.
//
// A missing `int` used to be 0, a missing `String` "", and a bad `bool` false,
// each answered with a 200 and a wrong result. The generated route now hands
// `dvValidateRequest` the names of the parameters that must be there and the
// rules their types imply, and the answer is a 422 naming the parameter.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';
import 'package:test/test.dart';

Future<DVValidationFailed?> refused(
  Map<String, Object?> input, {
  List<String> required = const <String>[],
  List<String> given = const <String>[],
  Map<String, List<DVRule>> typeRules = const <String, List<DVRule>>{},
  Map<String, List<DVRule>> rules = const <String, List<DVRule>>{},
  Map<String, String> messages = const <String, String>{},
  Map<String, String> attributes = const <String, String>{},
}) async {
  try {
    await dvValidateRequest(
      input,
      rules,
      required: required,
      given: given,
      typeRules: typeRules,
      messages: messages,
      attributes: attributes,
    );
  } on DVValidationFailed catch (error) {
    return error;
  }
  return null;
}

void main() {
  group('a parameter that must be there', () {
    test('a missing, null or blank number is refused, and a zero is not', () async {
      expect((await refused(<String, Object?>{'page': null}, required: <String>['page']))!.errors.first('page'),
          'page is required.');
      expect((await refused(<String, Object?>{'page': ''}, required: <String>['page']))!.errors.first('page'),
          'page is required.');
      expect(await refused(<String, Object?>{'page': 0}, required: <String>['page']), isNull);
      expect(await refused(<String, Object?>{'ok': false}, required: <String>['ok']), isNull,
          reason: 'false is a value');
    });

    test('a text parameter is there when it is the empty string', () async {
      expect(await refused(<String, Object?>{'q': ''}, given: <String>['q']), isNull);
      expect((await refused(<String, Object?>{'q': null}, given: <String>['q']))!.errors.first('q'), 'q is required.');
    });

    test('a presence rule the function declares itself is not asked twice', () async {
      final DVValidationFailed failed = (await refused(
        <String, Object?>{'email': null},
        required: <String>['email'],
        rules: <String, List<DVRule>>{
          'email': <DVRule>[DVRule.required, DVRule.email],
        },
      ))!;
      expect(failed.errors.get('email'), <String>['email is required.']);
    });

    test('a function that makes the parameter nullable in its rules is left alone', () async {
      expect(
        await refused(
          <String, Object?>{'age': null},
          required: <String>['age'],
          rules: <String, List<DVRule>>{
            'age': <DVRule>[DVRule.nullable, DVRule.min(1)],
          },
        ),
        isNull,
      );
    });

    test('the message and the name can be customised like any other rule', () async {
      final DVValidationFailed failed = (await refused(
        <String, Object?>{'page': null},
        required: <String>['page'],
        messages: <String, String>{'page.required': 'Which page?'},
      ))!;
      expect(failed.errors.first('page'), 'Which page?');
      final DVValidationFailed renamed = (await refused(
        <String, Object?>{'page': null},
        required: <String>['page'],
        attributes: <String, String>{'page': 'the page number'},
      ))!;
      expect(renamed.errors.first('page'), 'the page number is required.');
    });

    test('every refused parameter is reported at once', () async {
      final DVValidationFailed failed = (await refused(
        <String, Object?>{'page': null, 'name': null, 'flag': 'maybe'},
        required: <String>['page'],
        given: <String>['name'],
        typeRules: <String, List<DVRule>>{
          'flag': <DVRule>[DVRule.flag],
        },
      ))!;
      expect(failed.errors.fields, containsAll(<String>['page', 'name', 'flag']));
      expect(failed.responseStatus, 422);
    });
  });

  group('DVRule.flag, the rule behind a bool parameter', () {
    Future<bool> accepts(Object? value) async =>
        (await DV.Validation.validate(<String, Object?>{'on': value}, <String, List<DVRule>>{
          'on': <DVRule>[DVRule.flag],
        }))
            .passes;

    test('takes what the server has always read as a bool, and the words for the rest', () async {
      for (final Object value in <Object>[true, false, 'true', 'FALSE', '1', '0', 'yes', 'no', 'on', 'off', 1, 0]) {
        expect(await accepts(value), isTrue, reason: '$value');
      }
    });

    test('refuses anything else instead of reading it as false', () async {
      for (final Object value in <Object>['maybe', '2', 'nope', 3, <Object>[true]]) {
        expect(await accepts(value), isFalse, reason: '$value');
      }
    });

    test('is worded like boolean', () async {
      final DVValidationFailed failed = (await refused(
        <String, Object?>{'on': 'maybe'},
        typeRules: <String, List<DVRule>>{
          'on': <DVRule>[DVRule.flag],
        },
      ))!;
      expect(failed.errors.first('on'), 'on has to be true or false.');
    });
  });

  group('DVRule.text, the rule behind a String parameter', () {
    Future<bool> accepts(Object? value) async =>
        (await DV.Validation.validate(<String, Object?>{'name': value}, <String, List<DVRule>>{
          'name': <DVRule>[DVRule.text],
        }))
            .passes;

    test('takes text and the scalars the server has always turned into text', () async {
      for (final Object value in <Object>['ada', 5, 2.5, true]) {
        expect(await accepts(value), isTrue, reason: '$value');
      }
    });

    test('refuses a list or an object instead of printing it', () async {
      expect(await accepts(<Object>['a']), isFalse);
      expect(await accepts(<String, Object?>{'a': 1}), isFalse);
      final DVValidationFailed failed = (await refused(
        <String, Object?>{'name': <Object>['a']},
        typeRules: <String, List<DVRule>>{
          'name': <DVRule>[DVRule.text],
        },
      ))!;
      expect(failed.errors.first('name'), 'name has to be text.');
    });
  });
}
