import 'package:dartvel_core/framework.dart' show dvDocumentField, dvDocumentTrap, dvTrapLabel;
import 'package:dartvel_core/dartvel.dart' show dvFallbackCss, dvFallbackNoscriptCss;
import 'package:test/test.dart';

void main() {
  test('the honeypot is hidden from sight, screen readers, Tab and autofill, and says to leave it empty', () {
    final String trap = dvDocumentTrap();
    expect(trap, contains('aria-hidden="true"'));
    expect(trap, contains('tabindex="-1"'));
    expect(trap, contains('autocomplete="off"'));
    expect(trap, contains('class="dv-trap"'));
    expect(trap, contains('>$dvTrapLabel</label>'));
    expect(dvTrapLabel, 'Leave this field empty');
    // Carried into the app like any other field, so a bot that typed into the
    // document is still caught once the app takes over.
    expect(trap, contains('data-dv-field="$dvTrapLabel"'));
    expect(trap, isNot(contains('display:none')));
  });

  test('the document keeps the honeypot off the screen, with or without script', () {
    for (final String css in <String>[dvFallbackCss, dvFallbackNoscriptCss]) {
      expect(css, contains('.dv-fallback .dv-trap{position:absolute;left:-10000px'));
    }
  });

  test('an ordinary field is unchanged', () {
    expect(dvDocumentField(type: 'email', label: 'Email', id: 'f1'),
        isNot(contains('dv-trap')));
  });
}
