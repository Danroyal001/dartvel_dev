// A "Shipped" label has to survive being read against the text under it.
//
// tool/spec_status_check.dart used to prove one thing about a Shipped
// section: that the evidence files it names exist. A promised sub-feature
// that was never built could not change that, so Models, Authentication and
// Backend all read Shipped while the specification promised queries,
// password reset and automatic validation messages nobody had written. These
// tests hold the three checks that close that gap.
import 'package:test/test.dart';

import '../../tool/ci/spec_coverage.dart';

void main() {
  group('a subsection that is less than its section', () {
    const String spec = '''
# Forms

Stability: `Contract` · Status: `Shipped`

Text.

## A half-filled form survives

Stability: `Draft` · Status: `Designed`

None of this is built.

## A form is driven from the keyboard

Stability: `Contract` · Status: `Shipped`

Built.

# Search

Stability: `Contract` · Status: `Partial`

## Embeddings

Stability: `Draft` · Status: `Designed`
''';

    test('every labelled subsection is read with its section and line', () {
      final List<DVSpecSubLabel> labels = dvSpecSubsectionLabels(spec);

      expect(labels.map((DVSpecSubLabel l) => (l.section, l.heading, l.status)), <(String, String, String)>[
        ('Forms', 'A half-filled form survives', 'Designed'),
        ('Forms', 'A form is driven from the keyboard', 'Shipped'),
        ('Search', 'Embeddings', 'Designed'),
      ]);
      expect(labels.first.line, 9);
    });

    test('a Designed subsection inside a Shipped section is a problem', () {
      final List<String> problems = dvSubsectionContradictions(
        statusBySection: <String, String>{'Forms': 'Shipped', 'Search': 'Partial'},
        subsections: dvSpecSubsectionLabels(spec),
      );

      expect(problems, hasLength(1));
      expect(problems.single, contains('Forms'));
      expect(problems.single, contains('A half-filled form survives'));
      expect(problems.single, contains('Designed'));
    });

    test('a Partial section may hold a Designed subsection', () {
      expect(
        dvSubsectionContradictions(
          statusBySection: <String, String>{'Forms': 'Partial', 'Search': 'Partial'},
          subsections: dvSpecSubsectionLabels(spec),
        ),
        isEmpty,
      );
    });

    test('a label in a fenced sample is not a subsection label', () {
      const String sample = '''
# Models

Stability: `Contract` · Status: `Shipped`

## Example

```text
Stability: `Draft` · Status: `Designed`
```
''';
      expect(dvSpecSubsectionLabels(sample), isEmpty);
    });
  });

  group('an absence a Shipped section still admits', () {
    test('plain absence wording is caught', () {
      expect(dvAbsentContradictsShipped('Built: all of it. Absent: the stream form.'), isTrue);
      expect(dvAbsentContradictsShipped('Not built: a mount for any other router.'), isTrue);
      expect(dvAbsentContradictsShipped('Also absent: the dashboard during dartvel dev.'), isTrue);
      expect(dvAbsentContradictsShipped('A WebSocket transport is designed and not built.'), isTrue);
      expect(dvAbsentContradictsShipped('Still absent from Studio: queues.'), isTrue);
    });

    test('history that names a fixed gap is not an absence', () {
      expect(
        dvAbsentContradictsShipped('The sitemap was built by scraping every path; it is wired now.'),
        isFalse,
      );
    });

    test('a sentence that says nothing is unbuilt is not an absence', () {
      expect(dvAbsentContradictsShipped('Nothing this section lists is unbuilt.'), isFalse);
      expect(dvAbsentContradictsShipped('Nothing this section asks for is unbuilt; Pro is separate.'), isFalse);
    });

    test('empty text is no absence', () {
      expect(dvAbsentContradictsShipped(''), isFalse);
    });
  });

  group('an API symbol named as evidence', () {
    test('only the symbol: prefix marks one', () {
      expect(dvEvidenceSymbol('symbol:DV.FileStorage.signedRoute'), 'DV.FileStorage.signedRoute');
      expect(dvEvidenceSymbol('packages/dartvel_core/lib/src/dv.dart'), isNull);
      expect(dvEvidenceSymbol('tool/spec_status_check.dart'), isNull);
    });

    test('a member must appear beside its owner', () {
      final List<String> sources = <String>[
        'class DVStorage { Future<void> put() async {} }\nstatic DVStorage get FileStorage => 1;',
        'class Other { void signedRoute() {} }',
      ];

      // signedRoute exists, but not in a source that mentions FileStorage:
      // a name that only exists somewhere unrelated is not the promise.
      expect(dvSymbolExists('DV.FileStorage.put', sources), isTrue);
      expect(dvSymbolExists('DV.FileStorage.signedRoute', sources), isFalse);
    });

    test('a class member is found in a source that declares the class', () {
      final List<String> sources = <String>[
        'class DVBackendFunction { final bool durable; const DVBackendFunction({this.durable = false}); }',
      ];
      expect(dvSymbolExists('DVBackendFunction.durable', sources), isTrue);
      expect(dvSymbolExists('DVBackendFunction.retries', sources), isFalse);
    });

    test('a lone name needs a whole word, not a part of one', () {
      final List<String> sources = <String>['class DVBackendFunctionExtra {}'];
      expect(dvSymbolExists('DVBackendFunction', sources), isFalse);
      expect(dvSymbolExists('DVBackendFunctionExtra', sources), isTrue);
    });

    test('a namespace member matches its generated class', () {
      // DV.Auth is the getter; the class behind it is DVAuth.
      final List<String> sources = <String>['class DVAuth { Future<void> signUp() async {} }'];
      expect(dvSymbolExists('DV.Auth.signUp', sources), isTrue);
      expect(dvSymbolExists('DV.Auth.resetPassword', sources), isFalse);
    });
  });
}
