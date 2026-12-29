// The site's own public address at run time: what a feed, a mail or any
// absolute link is written on, rather than the Host a request names.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  tearDown(() => DVSiteAddress.configure(null));

  test('is the configured address without a trailing slash, and null before one is configured', () {
    expect(DVSiteAddress.current, isNull);
    DVSiteAddress.configure('https://example.com/');
    expect(DVSiteAddress.current, 'https://example.com');
  });

  test('refuses an address that is not an http(s) origin', () {
    DVSiteAddress.configure('javascript:alert(1)');
    expect(DVSiteAddress.current, isNull);
    DVSiteAddress.configure('  ');
    expect(DVSiteAddress.current, isNull);
  });
}
