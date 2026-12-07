// A browser extension's pages are chrome-extension:// (moz-extension://) addresses.
// Dart's Uri.origin throws for anything but http and https, so comparing origins
// without looking at the scheme crashed the popup of an extension built on
// 3.50 (found 7 Dec 2026 on Dartvel Authenticator).
import 'package:dartvel_flutter/src/routing/link_interception.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Uri popup = Uri.parse('chrome-extension://abcdefgh/index.html');

  test('addresses without a web origin are never the same web origin, and never throw', () {
    expect(dvSameWebOrigin(Uri.parse('chrome-extension://abcdefgh/extension'), popup), isFalse);
    expect(dvSameWebOrigin(Uri.parse('https://example.com/a'), popup), isFalse);
    expect(dvSameWebOrigin(popup, Uri.parse('https://example.com/a')), isFalse);
    expect(dvSameWebOrigin(Uri.parse('moz-extension://abcdefgh/x'), Uri.parse('moz-extension://abcdefgh/')), isFalse);
    expect(dvSameWebOrigin(Uri.parse('/relative'), popup), isFalse);
  });

  test('web addresses compare by scheme, host and port as before', () {
    expect(dvSameWebOrigin(Uri.parse('https://example.com/a'), Uri.parse('https://example.com/b?c=1')), isTrue);
    expect(dvSameWebOrigin(Uri.parse('https://example.com'), Uri.parse('http://example.com')), isFalse);
    expect(dvSameWebOrigin(Uri.parse('https://example.com'), Uri.parse('https://example.com:8443')), isFalse);
    expect(dvSameWebOrigin(Uri.parse('https://a.example.com'), Uri.parse('https://example.com')), isFalse);
  });

  test('a kiosk judges a web link clicked in an extension page instead of crashing', () {
    expect(
      () => dvKioskRefusesLink(DVLinkActivation(href: 'https://pub.dev/packages/x', currentUrl: popup.toString())),
      returnsNormally,
    );
  });
}
