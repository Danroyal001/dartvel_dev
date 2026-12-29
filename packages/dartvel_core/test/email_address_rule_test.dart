// One answer to "is this an e-mail address".
//
// DVRule.email (forms, models, backend function parameters) used a strict
// ASCII pattern; the sign-up and address-change endpoints and the
// `dartvel.infra` ACME address each used `x@y.z` with anything for x, y and z.
// So a form refused `élise@bücher.de` that the sign-up endpoint accepted, and
// the endpoint accepted `ada@x..com` that every form refused. They all ask
// dvIsEmailAddress now, which takes international addresses and refuses
// malformed domains.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';
import 'package:test/test.dart';

const List<String> _addresses = <String>[
  'ada@example.com',
  "o'brien+news@mail.example.co.uk",
  'élise@bücher.de',
  'ADA.L@EXAMPLE.ORG',
];

const List<String> _notAddresses = <String>[
  'ada@localhost',
  'ada@x..com',
  'ada@-x.com',
  'ada@x-.com',
  'ada@x.com.',
  '@x.com',
  'a b@x.com',
  'ada',
  'ada@@x.com',
];

Map<Object?, Object?> _infra(String email) => <Object?, Object?>{
      'production': <Object?, Object?>{
        'adapter': 'ssh',
        'hosts': <Object?>['app-1.example.com'],
        'tls': <Object?, Object?>{
          'domains': <Object?>['api.example.com'],
          'acme': <Object?, Object?>{'email': email},
        },
        'proxy': <Object?, Object?>{'adapter': 'caddy'},
      },
    };

void main() {
  Future<bool> byRule(String address) async => (await DV.Validation.validate(
        <String, Object?>{'email': address},
        <String, List<DVRule>>{'email': <DVRule>[DVRule.email]},
      ))
          .passes;

  bool byInfra(String address) {
    try {
      DVInfraManifest.fromConfig(_infra(address));
      return true;
    } on FormatException catch (error) {
      if ('$error'.contains('acme.email')) return false;
      rethrow;
    }
  }

  for (final String address in _addresses) {
    test('$address is an address everywhere', () async {
      expect(dvIsEmailAddress(address), isTrue);
      expect(await byRule(address), isTrue, reason: 'DVRule.email');
      expect(byInfra(address), isTrue, reason: 'dartvel.infra');
    });
  }

  for (final String address in _notAddresses) {
    test('$address is not an address anywhere', () async {
      expect(dvIsEmailAddress(address), isFalse);
      expect(await byRule(address), isFalse, reason: 'DVRule.email');
      expect(byInfra(address), isFalse, reason: 'dartvel.infra');
    });
  }

  test('an address longer than 254 characters, or a local part over 64, is refused', () {
    expect(dvIsEmailAddress('${'a' * 65}@example.com'), isFalse);
    // 2 + 4 * 63 + 3 dots + '.com' = 261 characters, each label at the 63 limit.
    expect(dvIsEmailAddress('a@${'b' * 63}.${'c' * 63}.${'d' * 63}.${'e' * 63}.com'), isFalse);
  });
}
