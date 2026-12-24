// Each tenant's own address, in the links the framework makes.
//
// A subdomain-per-tenant application had one site URL (`dartvel.seo.siteUrl`,
// the bare address), and every absolute link the framework made used it: the
// password-reset mail a hotel's staff received linked to the bare address,
// not to their hotel's (hotel-dv, H23), and a tenant page's canonical link
// and sitemap named it too. `dartvel.tenancy.siteUrl` is the tenants'
// address, with `{tenant}` where the tenant goes.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  tearDown(() {
    DVTenants.reset();
    DVSignedRoutes.uninstall();
  });

  const DVTenants tenants = DVTenants();

  group('the tenant site URL', () {
    test("is the template with the current tenant's id", () {
      tenants.configure(siteUrl: 'https://{tenant}.hotels.example.com');

      expect(tenants.withTenant('grand', () => tenants.siteUrl),
          'https://grand.hotels.example.com');
      expect(tenants.siteUrlFor('palm'), 'https://palm.hotels.example.com');
    });

    test('is null for the default tenant and when none is configured', () {
      expect(tenants.withTenant('grand', () => tenants.siteUrl), isNull);

      tenants.configure(siteUrl: 'https://{tenant}.hotels.example.com');
      expect(tenants.siteUrl, isNull,
          reason: 'the default tenant is the site, at its own address');
    });

    test('a tenant id that is not a host label makes no address', () {
      // From a header or a query parameter a tenant id is whatever a client
      // sent; written into a host it would point the link anywhere.
      tenants.configure(siteUrl: 'https://{tenant}.hotels.example.com');

      for (final String id in <String>['evil.com/x', 'a b', 'a@b', '-a']) {
        expect(tenants.siteUrlFor(id), isNull, reason: id);
      }
    });

    test('a template that is not an origin naming {tenant} is refused', () {
      for (final String bad in <String>[
        'https://hotels.example.com',
        'https://{tenant}.example.com/path',
        'ftp://{tenant}.example.com',
        'https://{tenant}.{tenant}.example.com',
      ]) {
        expect(() => tenants.configure(siteUrl: bad), throwsArgumentError,
            reason: bad);
      }
    });
  });

  test("a signed link (a password-reset mail's) goes to the tenant's address",
      () {
    tenants.configure(siteUrl: 'https://{tenant}.hotels.example.com');
    DVSignedRoutes.install(DVSignedRoutes(
      keys: DVSigningKeys(
          current: DVSigningKey(
              id: 'k1', secret: 'a-secret-that-is-long-enough-for-hmac-signing')),
      origin: Uri.parse('https://hotels.example.com'),
    ));

    final String forGrand = tenants.withTenant('grand',
        () => DVSignedRoutes.current.sign('/reset', expires: const Duration(hours: 1)));
    final String forSite =
        DVSignedRoutes.current.sign('/reset', expires: const Duration(hours: 1));

    expect(forGrand, startsWith('https://grand.hotels.example.com/reset?'));
    expect(forSite, startsWith('https://hotels.example.com/reset?'));
  });
}
