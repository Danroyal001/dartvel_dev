// dartvel.dev does not repeat SigmaDev Digital's registration details. Privacy
// and Terms say who makes the site and link to where the registration is
// kept; a registration number typed here would drift from that page.
import 'dart:io';

import 'package:dartvel_site/components/site.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const List<String> pages = <String>[
    'lib/pages/privacy.dart',
    'lib/pages/terms.dart',
  ];

  test('the registration link is the one SigmaDev Digital keeps', () {
    expect(kRegistrationUrl, 'https://sigmadev.digital/cac');
  });

  for (final String path in pages) {
    test('$path links to the registration details and types no number', () {
      final String source = File(path).readAsStringSync();
      expect(source, contains('kRegistrationUrl'));
      expect(source, contains('made by SigmaDev Digital'));
      expect(source, contains('info@sigmadev.digital'));
      expect(
        source,
        isNot(matches(RegExp(r'\b(BN|RC)\s*\d{5,}|Corporate Affairs'))),
      );
    });
  }
}
