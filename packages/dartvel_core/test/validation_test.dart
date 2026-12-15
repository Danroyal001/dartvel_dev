// The request validation layer: rules, the per-field error bag, the 422 body
// and the typed error a client hears it as. The rules are the same ones a
// model field and a backend function parameter carry, and they run on the
// server for every call whether or not the client checked first.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';
import 'package:test/test.dart';

Future<DVValidationResult> run(
  Map<String, Object?> data,
  Map<String, List<DVRule>> rules, {
  Map<String, String> messages = const <String, String>{},
  Map<String, String> attributes = const <String, String>{},
  String? locale,
}) =>
    DV.Validation.validate(
      data,
      rules,
      messages: messages,
      attributes: attributes,
      locale: locale,
    );

void main() {
  tearDown(DVValidationMessages.reset);

  group('presence', () {
    test('required refuses a missing, null, empty and blank value', () async {
      for (final Map<String, Object?> data in <Map<String, Object?>>[
        <String, Object?>{},
        <String, Object?>{'name': null},
        <String, Object?>{'name': ''},
        <String, Object?>{'name': '   '},
        <String, Object?>{'name': <Object?>[]},
      ]) {
        final DVValidationResult result =
            await run(data, <String, List<DVRule>>{'name': <DVRule>[DVRule.required]});
        expect(result.fails, isTrue, reason: '$data');
        expect(result.errors.first('name'), 'name is required.');
      }
    });

    test('required accepts zero and false', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'count': 0, 'flag': false},
        <String, List<DVRule>>{
          'count': <DVRule>[DVRule.required],
          'flag': <DVRule>[DVRule.required],
        },
      );
      expect(result.passes, isTrue);
    });

    test('an empty optional field skips the rules after it', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'email': ''},
        <String, List<DVRule>>{'email': <DVRule>[DVRule.email, DVRule.min(3)]},
      );
      expect(result.passes, isTrue);
    });

    test('sometimes skips every rule when the key is absent, not when it is empty',
        () async {
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'nick': <DVRule>[DVRule.sometimes, DVRule.required],
      };
      expect((await run(<String, Object?>{}, rules)).passes, isTrue);
      expect((await run(<String, Object?>{'nick': ''}, rules)).fails, isTrue);
    });

    test('present needs the key but allows it empty; filled forbids empty', () async {
      final Map<String, List<DVRule>> present = <String, List<DVRule>>{
        'a': <DVRule>[DVRule.present],
      };
      expect((await run(<String, Object?>{}, present)).fails, isTrue);
      expect((await run(<String, Object?>{'a': ''}, present)).passes, isTrue);
      final Map<String, List<DVRule>> filled = <String, List<DVRule>>{
        'a': <DVRule>[DVRule.filled],
      };
      expect((await run(<String, Object?>{'a': ''}, filled)).fails, isTrue);
      expect((await run(<String, Object?>{}, filled)).passes, isTrue);
    });

    test('requiredIf, requiredUnless, requiredWith, requiredWithout', () async {
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'vat': <DVRule>[DVRule.requiredIf('type', 'business')],
        'phone': <DVRule>[DVRule.requiredUnless('type', 'business')],
        'tax': <DVRule>[DVRule.requiredWith(<String>['vat'])],
        'email': <DVRule>[DVRule.requiredWithout(<String>['phone'])],
      };
      final DVValidationResult result = await run(
        <String, Object?>{'type': 'business', 'vat': 'x'},
        rules,
      );
      expect(result.errors.has('vat'), isFalse);
      expect(result.errors.has('phone'), isFalse);
      expect(result.errors.has('tax'), isTrue);
      expect(result.errors.has('email'), isTrue);

      final DVValidationResult personal = await run(
        <String, Object?>{'type': 'personal'},
        rules,
      );
      expect(personal.errors.has('vat'), isFalse);
      expect(personal.errors.has('phone'), isTrue);
    });

    test('accepted and declined', () async {
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'terms': <DVRule>[DVRule.accepted],
        'ads': <DVRule>[DVRule.declined],
      };
      expect(
        (await run(<String, Object?>{'terms': 'yes', 'ads': 'off'}, rules)).passes,
        isTrue,
      );
      final DVValidationResult result =
          await run(<String, Object?>{'terms': false, 'ads': true}, rules);
      expect(result.errors.has('terms'), isTrue);
      expect(result.errors.has('ads'), isTrue);
    });
  });

  group('types', () {
    test('string, integer, numeric, boolean and list', () async {
      final DVValidationResult result = await run(
        <String, Object?>{
          'a': 5,
          'b': '5.5',
          'c': 'abc',
          'd': 'maybe',
          'e': 'text',
          'ok1': '12',
          'ok2': '1.5',
          'ok3': 'true',
          'ok4': <Object?>[1],
          'ok5': 'hi',
        },
        <String, List<DVRule>>{
          'a': <DVRule>[DVRule.string],
          'b': <DVRule>[DVRule.integer],
          'c': <DVRule>[DVRule.numeric],
          'd': <DVRule>[DVRule.boolean],
          'e': <DVRule>[DVRule.list],
          'ok1': <DVRule>[DVRule.integer],
          'ok2': <DVRule>[DVRule.numeric],
          'ok3': <DVRule>[DVRule.boolean],
          'ok4': <DVRule>[DVRule.list],
          'ok5': <DVRule>[DVRule.string],
        },
      );
      expect(result.errors.fields, <String>['a', 'b', 'c', 'd', 'e']);
    });

    test('dates parse, and compare to a literal or another field', () async {
      final DVValidationResult result = await run(
        <String, Object?>{
          'start': '2026-01-10',
          'end': '2026-01-05',
          'bad': 'nope',
        },
        <String, List<DVRule>>{
          'start': <DVRule>[DVRule.date, DVRule.after('2026-01-01')],
          'end': <DVRule>[DVRule.date, DVRule.after('start')],
          'bad': <DVRule>[DVRule.date],
        },
      );
      expect(result.errors.fields, <String>['end', 'bad']);
      expect(result.errors.first('end'), 'end has to be a date after start.');
    });
  });

  group('size', () {
    test('min and max read a number as a number and text as its length', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'age': 17, 'name': 'ab', 'tags': <Object?>[1, 2, 3]},
        <String, List<DVRule>>{
          'age': <DVRule>[DVRule.min(18)],
          'name': <DVRule>[DVRule.min(3)],
          'tags': <DVRule>[DVRule.max(2)],
        },
      );
      expect(result.errors.first('age'), 'age has to be at least 18.');
      expect(result.errors.first('name'), 'name has to be at least 3 characters.');
      expect(result.errors.first('tags'), 'tags has to be at most 2 items.');
    });

    test('a numeric string is a number when the field also says numeric', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'qty': '7'},
        <String, List<DVRule>>{
          'qty': <DVRule>[DVRule.integer, DVRule.max(5)],
        },
      );
      expect(result.errors.first('qty'), 'qty has to be at most 5.');
    });

    test('between, size, digits, multipleOf', () async {
      final DVValidationResult result = await run(
        <String, Object?>{
          'a': 11,
          'b': 'abcd',
          'c': '12345',
          'd': 7,
        },
        <String, List<DVRule>>{
          'a': <DVRule>[DVRule.between(1, 10)],
          'b': <DVRule>[DVRule.size(3)],
          'c': <DVRule>[DVRule.digits(4)],
          'd': <DVRule>[DVRule.multipleOf(5)],
        },
      );
      expect(result.errors.fields, <String>['a', 'b', 'c', 'd']);
      expect(result.errors.first('a'), 'a has to be between 1 and 10.');
    });
  });

  group('text', () {
    test('email, url, uuid, ip, json', () async {
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'email': <DVRule>[DVRule.email],
        'url': <DVRule>[DVRule.url],
        'id': <DVRule>[DVRule.uuid],
        'ip': <DVRule>[DVRule.ip],
        'v4': <DVRule>[DVRule.ipv4],
        'v6': <DVRule>[DVRule.ipv6],
        'doc': <DVRule>[DVRule.json],
      };
      final DVValidationResult good = await run(<String, Object?>{
        'email': 'ada@example.com',
        'url': 'https://dartvel.dev/docs?a=1',
        'id': '123e4567-e89b-12d3-a456-426614174000',
        'ip': '2001:db8::1',
        'v4': '192.168.0.1',
        'v6': '::1',
        'doc': '{"a":1}',
      }, rules);
      expect(good.passes, isTrue, reason: '${good.errors.toJson()}');
      final DVValidationResult bad = await run(<String, Object?>{
        'email': 'ada@',
        'url': 'dartvel.dev',
        'id': '123',
        'ip': '999.1.1.1',
        'v4': '::1',
        'v6': '1.2.3.4',
        'doc': '{a',
      }, rules);
      expect(bad.errors.fields, <String>['email', 'url', 'id', 'ip', 'v4', 'v6', 'doc']);
      expect(bad.errors.first('email'), 'email has to be a valid email address.');
    });

    test('regex has to match the whole text, as @DVModel.validate pattern does', () async {
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'slug': <DVRule>[DVRule.regex('[a-z0-9-]+')],
      };
      expect((await run(<String, Object?>{'slug': 'my-post-2'}, rules)).passes, isTrue);
      expect((await run(<String, Object?>{'slug': 'My Post'}, rules)).fails, isTrue);
    });

    test('alpha, alphaNum, alphaDash, lowercase, uppercase, startsWith, endsWith', () async {
      final DVValidationResult result = await run(
        <String, Object?>{
          'a': 'abc1',
          'b': 'abc-1!',
          'c': 'Abc',
          'd': 'abc',
          'e': 'xyz',
          'f': 'xyz',
        },
        <String, List<DVRule>>{
          'a': <DVRule>[DVRule.alpha],
          'b': <DVRule>[DVRule.alphaDash],
          'c': <DVRule>[DVRule.lowercase],
          'd': <DVRule>[DVRule.uppercase],
          'e': <DVRule>[DVRule.startsWith(<String>['a', 'b'])],
          'f': <DVRule>[DVRule.endsWith(<String>['z'])],
        },
      );
      expect(result.errors.fields, <String>['a', 'b', 'c', 'd', 'e']);
    });
  });

  group('sets and fields', () {
    test('oneOf, noneOf, distinct', () async {
      final DVValidationResult result = await run(
        <String, Object?>{
          'role': 'root',
          'name': 'admin',
          'ids': <Object?>[1, 2, 2],
        },
        <String, List<DVRule>>{
          'role': <DVRule>[DVRule.oneOf(<Object>['admin', 'member'])],
          'name': <DVRule>[DVRule.noneOf(<Object>['admin', 'root'])],
          'ids': <DVRule>[DVRule.distinct],
        },
      );
      expect(result.errors.fields, <String>['role', 'name', 'ids']);
      expect(result.errors.first('role'), 'role has to be one of admin, member.');
    });

    test('confirmed reads field_confirmation and fieldConfirmation', () async {
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'password': <DVRule>[DVRule.confirmed],
      };
      expect(
        (await run(<String, Object?>{'password': 'a', 'password_confirmation': 'a'}, rules)).passes,
        isTrue,
      );
      expect(
        (await run(<String, Object?>{'password': 'a', 'passwordConfirmation': 'a'}, rules)).passes,
        isTrue,
      );
      final DVValidationResult result =
          await run(<String, Object?>{'password': 'a', 'password_confirmation': 'b'}, rules);
      expect(result.errors.first('password'), 'password confirmation does not match.');
    });

    test('same and different compare to another field', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'a': 1, 'b': 2, 'c': 3, 'd': 3},
        <String, List<DVRule>>{
          'a': <DVRule>[DVRule.same('b')],
          'c': <DVRule>[DVRule.different('d')],
        },
      );
      expect(result.errors.fields, <String>['a', 'c']);
    });
  });

  group('nested and array', () {
    test('a wildcard path checks every element and names the one that failed', () async {
      final DVValidationResult result = await run(
        <String, Object?>{
          'items': <Object?>[
            <String, Object?>{'sku': 'A1', 'qty': 2},
            <String, Object?>{'sku': '', 'qty': 0},
          ],
        },
        <String, List<DVRule>>{
          'items': <DVRule>[DVRule.required, DVRule.list],
          'items.*.sku': <DVRule>[DVRule.required],
          'items.*.qty': <DVRule>[DVRule.min(1)],
        },
      );
      expect(result.errors.fields, <String>['items.1.sku', 'items.1.qty']);
    });

    test('each applies rules to every element of a list', () async {
      final DVValidationResult result = await run(
        <String, Object?>{
          'tags': <Object?>['ok', 'a-very-long-tag'],
        },
        <String, List<DVRule>>{
          'tags': <DVRule>[DVRule.each(<DVRule>[DVRule.max(5)])],
        },
      );
      expect(result.errors.fields, <String>['tags.1']);
    });

    test('dotted paths reach into a map', () async {
      final DVValidationResult result = await run(
        <String, Object?>{
          'address': <String, Object?>{'zip': ''},
        },
        <String, List<DVRule>>{
          'address.zip': <DVRule>[DVRule.required],
        },
      );
      expect(result.errors.fields, <String>['address.zip']);
    });

    test('validated holds only what had a rule, in the shape it came in', () async {
      final DVValidationResult result = await run(
        <String, Object?>{
          'name': 'Ada',
          'isAdmin': true,
          'address': <String, Object?>{'zip': '1', 'secret': 'x'},
          'items': <Object?>[
            <String, Object?>{'sku': 'A', 'note': 'drop'},
          ],
        },
        <String, List<DVRule>>{
          'name': <DVRule>[DVRule.required],
          'address.zip': <DVRule>[DVRule.required],
          'items.*.sku': <DVRule>[DVRule.required],
        },
      );
      expect(result.validated, <String, Object?>{
        'name': 'Ada',
        'address': <String, Object?>{'zip': '1'},
        'items': <Object?>[
          <String, Object?>{'sku': 'A'},
        ],
      });
    });
  });

  group('flow', () {
    test('every rule runs and a field collects every message', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'name': 'a'},
        <String, List<DVRule>>{
          'name': <DVRule>[DVRule.min(3), DVRule.regex('[0-9]+')],
        },
      );
      expect(result.errors.get('name'), hasLength(2));
    });

    test('bail stops a field at its first failure', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'name': 'a'},
        <String, List<DVRule>>{
          'name': <DVRule>[DVRule.bail, DVRule.min(3), DVRule.regex('[0-9]+')],
        },
      );
      expect(result.errors.get('name'), hasLength(1));
    });

    test('when and unless add rules by a condition', () async {
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'code': <DVRule>[
          DVRule.when((DVRuleContext c) => c.other('kind') == 'promo', <DVRule>[DVRule.required]),
        ],
      };
      expect((await run(<String, Object?>{'kind': 'promo'}, rules)).fails, isTrue);
      expect((await run(<String, Object?>{'kind': 'plain'}, rules)).passes, isTrue);
    });

    test('a custom closure rule names its own message', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'n': 3},
        <String, List<DVRule>>{
          'n': <DVRule>[
            DVRule.custom((Object? value, DVRuleContext context) =>
                (value as int).isEven ? null : '{attribute} has to be even.'),
          ],
        },
      );
      expect(result.errors.first('n'), 'n has to be even.');
    });

    test('a custom rule class can be async', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'handle': 'taken'},
        <String, List<DVRule>>{
          'handle': <DVRule>[const _FreeHandle()],
        },
      );
      expect(result.errors.first('handle'), 'handle is taken.');
    });

    test('a registered rule is reached by name from an annotation', () async {
      DV.Validation.extend(
        'phone',
        DVRule.custom((Object? value, DVRuleContext _) =>
            RegExp(r'^\+\d{8,15}$').hasMatch('$value') ? null : '{attribute} is not a phone number.'),
      );
      addTearDown(() => DV.Validation.forget('phone'));
      final DVValidationResult result = await run(
        <String, Object?>{'tel': '12'},
        <String, List<DVRule>>{
          'tel': <DVRule>[DVRule.named('phone')],
        },
      );
      expect(result.errors.first('tel'), 'tel is not a phone number.');
    });

    test('a rule name nobody registered is a StateError, not a silent pass', () async {
      expect(
        run(<String, Object?>{'tel': '1'}, <String, List<DVRule>>{
          'tel': <DVRule>[DVRule.named('nothing-registered')],
        }),
        throwsStateError,
      );
    });
  });

  group('messages', () {
    test('a custom message by field.rule beats one by rule', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'email': ''},
        <String, List<DVRule>>{'email': <DVRule>[DVRule.required]},
        messages: <String, String>{
          'required': 'Fill {attribute} in.',
          'email.required': 'We need your email.',
        },
      );
      expect(result.errors.first('email'), 'We need your email.');
    });

    test('attribute names replace the field name in the message', () async {
      final DVValidationResult result = await run(
        <String, Object?>{'dob': ''},
        <String, List<DVRule>>{'dob': <DVRule>[DVRule.required]},
        attributes: <String, String>{'dob': 'date of birth'},
      );
      expect(result.errors.first('dob'), 'date of birth is required.');
    });

    test('a locale catalogue translates, falling back from fr-CA to fr to English', () async {
      DVValidationMessages.add('fr', <String, String>{
        'required': '{attribute} est obligatoire.',
      });
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'nom': <DVRule>[DVRule.required, DVRule.min(3)],
      };
      final DVValidationResult french = await run(<String, Object?>{'nom': ''}, rules, locale: 'fr-CA');
      expect(french.errors.first('nom'), 'nom est obligatoire.');
      final DVValidationResult other = await run(<String, Object?>{'nom': 'a'}, rules, locale: 'fr');
      expect(other.errors.first('nom'), 'nom has to be at least 3 characters.');
    });

    test('the locale is negotiated from Accept-Language among the catalogues', () {
      DVValidationMessages.add('de', <String, String>{'required': '{attribute} fehlt.'});
      expect(DVValidationMessages.negotiate('fr;q=0.9, de-AT;q=0.8, en;q=0.5'), 'de');
      expect(DVValidationMessages.negotiate('ja'), isNull);
      expect(DVValidationMessages.negotiate(null), isNull);
    });
  });

  group('the failure on the wire', () {
    test('check throws a refusal with status 422 and the bag in its body', () async {
      Object? caught;
      try {
        await DV.Validation.check(
          <String, Object?>{'email': 'x', 'age': 2},
          <String, List<DVRule>>{
            'email': <DVRule>[DVRule.email],
            'age': <DVRule>[DVRule.min(18)],
          },
        );
      } on Object catch (error) {
        caught = error;
      }
      expect(caught, isA<DVValidationFailed>());
      expect(caught, isA<DVRefusal>(), reason: 'the generated routes already answer a refusal');
      final DVValidationFailed failed = caught! as DVValidationFailed;
      expect(failed.responseStatus, 422);
      final Map<String, Object?> body =
          jsonDecode(failed.responseBody) as Map<String, Object?>;
      expect(body['error'], 'email has to be a valid email address. (and 1 more error)');
      expect(body['errors'], <String, Object?>{
        'email': <Object?>['email has to be a valid email address.'],
        'age': <Object?>['age has to be at least 18.'],
      });
    });

    test('check returns only the validated data when it passes', () async {
      final Map<String, Object?> data = await DV.Validation.check(
        <String, Object?>{'name': 'Ada', 'extra': 1},
        <String, List<DVRule>>{'name': <DVRule>[DVRule.required]},
      );
      expect(data, <String, Object?>{'name': 'Ada'});
    });

    test('a client hears a 422 with errors as a typed exception with the bag', () {
      final DVHttpResponse response = DVHttpResponse(
        statusCode: 422,
        body: jsonEncode(<String, Object?>{
          'error': 'email is required.',
          'errors': <String, Object?>{
            'email': <Object?>['email is required.'],
          },
        }),
      );
      expect(
        () => DVBackendFunctionException.throwUnlessSuccess(response),
        throwsA(
          isA<DVValidationException>()
              .having((DVValidationException e) => e.statusCode, 'statusCode', 422)
              .having((DVValidationException e) => e.errors.first('email'), 'email', 'email is required.')
              .having((DVValidationException e) => e.isRefusal, 'isRefusal', isTrue),
        ),
      );
    });

    test('a 422 without a bag stays a plain refusal', () {
      final DVHttpResponse response = DVHttpResponse(
        statusCode: 422,
        body: jsonEncode(<String, Object?>{'error': 'nope'}),
      );
      expect(
        () => DVBackendFunctionException.throwUnlessSuccess(response),
        throwsA(isNot(isA<DVValidationException>())),
      );
    });

    test('the bag round-trips through JSON', () {
      final DVErrorBag bag = DVErrorBag(<String, List<String>>{
        'a': <String>['one', 'two'],
      });
      expect(DVErrorBag.fromJson(bag.toJson()).get('a'), <String>['one', 'two']);
      expect(bag.count, 2);
      expect(bag.all, <String>['one', 'two']);
    });
  });

  group('the database rules', () {
    test('unique asks the model for the value and ignores the record being edited', () async {
      final List<String> asked = <String>[];
      dvRegisterModelProbe<_Account>(
        DVModelProbe(
          key: 'id',
          has: (String field, Object? value, {Object? exceptKey}) async {
            asked.add('$field=$value except $exceptKey');
            return value == 'taken@x.io' && exceptKey != 'me';
          },
        ),
      );
      addTearDown(() => dvForgetModelProbe<_Account>());
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'email': <DVRule>[DVRule.unique(_Account, ignoreField: 'id')],
      };
      final DVValidationResult taken = await run(
        <String, Object?>{'email': 'taken@x.io', 'id': 'other'},
        rules,
      );
      expect(taken.errors.first('email'), 'email has already been taken.');
      final DVValidationResult mine = await run(
        <String, Object?>{'email': 'taken@x.io', 'id': 'me'},
        rules,
      );
      expect(mine.passes, isTrue);
      expect(asked.first, 'email=taken@x.io except other');
    });

    test('exists is the reverse, on a named column', () async {
      dvRegisterModelProbe<_Account>(
        DVModelProbe(
          key: 'id',
          has: (String field, Object? value, {Object? exceptKey}) async =>
              field == 'slug' && value == 'real',
        ),
      );
      addTearDown(() => dvForgetModelProbe<_Account>());
      final Map<String, List<DVRule>> rules = <String, List<DVRule>>{
        'team': <DVRule>[DVRule.exists(_Account, field: 'slug')],
      };
      expect((await run(<String, Object?>{'team': 'real'}, rules)).passes, isTrue);
      final DVValidationResult result = await run(<String, Object?>{'team': 'fake'}, rules);
      expect(result.errors.first('team'), 'the selected team does not exist.');
    });

    test('a model with no probe is a StateError naming it', () async {
      expect(
        run(<String, Object?>{'email': 'a@b.io'}, <String, List<DVRule>>{
          'email': <DVRule>[DVRule.unique(_Account)],
        }),
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message', contains('_Account'))),
      );
    });
  });

  group('a request', () {
    test('the type a parameter was declared with is checked before its own rules', () async {
      Object? caught;
      try {
        await dvValidateRequest(
          <String, Object?>{'page': 'abc', 'size': '0'},
          <String, List<DVRule>>{
            'size': <DVRule>[DVRule.min(1)],
          },
          typeRules: <String, List<DVRule>>{
            'page': <DVRule>[DVRule.integer],
            'size': <DVRule>[DVRule.integer],
          },
        );
      } on DVValidationFailed catch (error) {
        caught = error;
      }
      final DVValidationFailed failed = caught! as DVValidationFailed;
      expect(failed.errors.first('page'), 'page has to be a whole number.');
      expect(failed.errors.first('size'), 'size has to be at least 1.',
          reason: 'a numeric string is read as a number once the type says so');
    });

    test('a model parameter and the function\'s rules are reported together, under the path they were sent', () async {
      dvRegisterModelRules<_Account>(
        DVModelRules(
          model: '_Account',
          fields: <String, DVFieldRules>{
            'email': DVFieldRules(<DVRule>[DVRule.required, DVRule.email]),
          },
        ),
      );
      addTearDown(() => dvForgetModelRules<_Account>());
      Object? caught;
      try {
        await dvValidateRequest(
          <String, Object?>{'code': ''},
          <String, List<DVRule>>{
            'code': <DVRule>[DVRule.required],
          },
          models: <DVModelInput>[
            DVModelInput(_Account, <String, Object?>{'email': 'nope'}, prefix: 'account'),
          ],
          acceptLanguage: 'en',
        );
      } on DVValidationFailed catch (error) {
        caught = error;
      }
      final DVValidationFailed failed = caught! as DVValidationFailed;
      expect(failed.errors.fields, <String>['code', 'account.email']);
    });

    test('a clean request passes without a sound', () async {
      await dvValidateRequest(
        <String, Object?>{'page': '3'},
        const <String, List<DVRule>>{},
        typeRules: <String, List<DVRule>>{
          'page': <DVRule>[DVRule.integer],
        },
      );
    });
  });

  group('model rules', () {
    test('a model registered with rules is checked on a request body, all fields at once', () async {
      dvRegisterModelRules<_Account>(
        const DVModelRules(
          model: '_Account',
          fields: <String, DVFieldRules>{
            'email': DVFieldRules(<DVRule>[DVRule.required, DVRule.email]),
            'name': DVFieldRules(<DVRule>[DVRule.required, DVRule.min(3)], label: 'full name'),
          },
        ),
      );
      addTearDown(() => dvForgetModelRules<_Account>());
      await expectLater(
        dvValidateModelInput(_Account, <String, Object?>{'email': 'nope', 'name': 'a'}),
        throwsA(
          isA<DVValidationFailed>()
              .having((DVValidationFailed e) => e.errors.fields, 'fields', <String>['email', 'name'])
              .having((DVValidationFailed e) => e.errors.first('name'),
                  'name', 'full name has to be at least 3 characters.'),
        ),
      );
      await dvValidateModelInput(_Account, <String, Object?>{'email': 'a@b.io', 'name': 'Ada'});
    });

    test('a model rule error is a validation failure, so a form and a route hear one thing', () {
      final DVModelRuleError error = DVModelRuleError('Article', 'title', 'title has to be at least 3 characters.');
      expect(error, isA<DVValidationFailed>());
      expect(error.errors.get('title'), <String>['title has to be at least 3 characters.']);
      expect(error.field, 'title');
    });
  });
}

class _Account {}

class _FreeHandle extends DVRule {
  const _FreeHandle() : super('free_handle');

  @override
  Future<DVRuleFailure?> check(DVRuleContext context) async =>
      context.value == 'taken' ? const DVRuleFailure('taken', message: '{attribute} is taken.') : null;
}
