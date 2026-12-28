// A password field's eye under the page's Content-Security-Policy.
//
// A Dartvel page lists its inline scripts by hash ('inline-scripts') and
// never writes 'unsafe-inline', so an inline event handler -- which no hash
// allows -- is dead on every Dartvel page. The eye was one (Dartvel
// Authenticator's sign-in, 3.50.12 rollout): it did nothing until Flutter
// took over. It works through a script element now, and that element must be
// one the policy lists. Pressing it is checked in Chrome in dartvel_cli
// (semantic_html_reveal_csp_browser_test.dart).
import 'package:dartvel_core/dartvel.dart'
    show dvInlineScriptHashes, dvPageContentSecurityPolicy;
import 'package:dartvel_core/framework.dart' show dvDocumentField;
import 'package:test/test.dart';

final RegExp _inlineHandler = RegExp(r'<[^>]*\son[a-z]+\s*=', caseSensitive: false);

void main() {
  final String two = dvDocumentField(type: 'password', label: 'Password', id: 'a') +
      dvDocumentField(
          type: 'password', label: 'New password', id: 'b', autocomplete: 'new-password');

  test('no field writes an inline event handler', () {
    for (final String type in <String>['password', 'text', 'email', 'textarea']) {
      final String field = dvDocumentField(type: type, label: 'L', id: 'x');
      expect(_inlineHandler.hasMatch(field), isFalse, reason: field);
    }
  });

  test('the eye works through a script element the page policy lists', () {
    final List<String> hashes = dvInlineScriptHashes(two);
    expect(hashes, hasLength(1),
        reason: 'every eye carries the same script, so one hash allows them all');
    final String policy =
        dvPageContentSecurityPolicy("script-src 'self' 'inline-scripts'", two);
    expect(policy, contains(hashes.single));
    expect(policy, isNot(contains('unsafe-inline')));
  });

  test('the script finds the eye by its data attribute, not a handler', () {
    expect(RegExp(r'<button[^>]*\sdata-dv-reveal[\s>]').allMatches(two), hasLength(2));
    final RegExpMatch script =
        RegExp(r'<script>([\s\S]*?)</script>').firstMatch(two)!;
    expect(script.group(1), contains('[data-dv-reveal]'));
    expect(script.group(1), contains('aria-controls'));
    expect(script.group(1), contains('aria-pressed'));
  });

  test('a field with no eye carries no script', () {
    expect(dvDocumentField(type: 'email', label: 'Email', id: 'e'),
        isNot(contains('<script')));
  });
}
