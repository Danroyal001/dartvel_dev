// A page that declares no title is named after its route and the site.
//
// Two places build that name, the page's own <title> and its social card,
// and they used to disagree: one joined the parts with " | ", the other
// with an em dash. The site's copy rules ban the em dash in anything a
// visitor reads, and a browser tab is read. One function now builds it.
import 'package:dartvel_cli/src/commands/build_command.dart';
import 'package:test/test.dart';

void main() {
  test('a route with no title is named "<Label> | <site>"', () {
    expect(dvRouteFallbackTitle('/pricing-plans', 'Acme'), 'Pricing plans | Acme');
    expect(dvRouteFallbackTitle('/docs/getting_started', 'Acme'), 'Getting started | Acme');
    expect(dvRouteFallbackTitle('/', 'Acme'), 'Home | Acme');
  });

  test('the fallback title has no em dash or en dash', () {
    final String title = dvRouteFallbackTitle('/about', 'Acme');
    expect(title, isNot(contains('—')));
    expect(title, isNot(contains('–')));
  });
}
