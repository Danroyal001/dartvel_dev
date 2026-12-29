/// The site's own public address at run time.
///
/// Canonical links and the sitemap are written on `dartvel.seo.siteUrl`
/// when the server renders a page; code that writes an absolute link itself
/// -- a feed, a share link -- reads the same address here, never the Host a
/// request names. The server configures it from the build's manifest when
/// it starts; a tenant's own address wins while a tenant's request runs.
library;

import '../tenancy/tenants.dart' show DVTenants;

abstract final class DVSiteAddress {
  static String? _configured;

  /// Sets the site's address: an http(s) URL, kept as its origin with any
  /// path less its trailing slash. Anything else, and null, clears it.
  static void configure(String? url) {
    final Uri? parsed = url == null || url.trim().isEmpty ? null : Uri.tryParse(url.trim());
    if (parsed == null || !(parsed.scheme == 'http' || parsed.scheme == 'https') || parsed.host.isEmpty) {
      _configured = null;
      return;
    }
    _configured = '${parsed.origin}${parsed.path}'.replaceAll(RegExp(r'/+$'), '');
  }

  /// The current tenant's address, else the site's, else null.
  static String? get current => const DVTenants().siteUrl ?? _configured;
}
