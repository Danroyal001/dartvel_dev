/// Framework-only rendered documents. No application cache API is added.
library;

import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../data/record_preview.dart' show DVRecordPreview;
import '../tenancy/tenants.dart' show DVTenantSource, DVTenants;

int _generation = 0;

/// Shared by OTA and Studio. Lazy generation invalidation avoids retaining
/// handler instances and discards fills started before the content changed.
void dvPurgeRenderedPages() => _generation++;

int get dvRenderedPagesGeneration => _generation;

final class DVRenderedPage {
  DVRenderedPage(List<int> bytes, Map<String, String> headers)
    : bytes = Uint8List.fromList(bytes).asUnmodifiableView(),
      headers = Map.unmodifiable(headers);

  final Uint8List bytes;
  final Map<String, String> headers;
}

final class DVRenderedPageCache {
  DVRenderedPageCache({
    this.maxBytes = 32 * 1024 * 1024,
    this.maxEntries = 256,
  });

  final int maxBytes;
  final int maxEntries;
  final LinkedHashMap<String, DVRenderedPage> _pages = .new();
  int _bytes = 0;
  int _seen = _generation;

  void _refresh() {
    if (_seen == _generation) return;
    _pages.clear();
    _bytes = 0;
    _seen = _generation;
  }

  DVRenderedPage? get(String key) {
    _refresh();
    final page = _pages.remove(key);
    if (page != null) _pages[key] = page;
    return page;
  }

  void put(
    String key,
    List<int> bytes,
    Map<String, String> headers, {
    required int status,
    int? generation,
  }) {
    _refresh();
    if (generation != null && generation != _generation) return;
    if (status != 200 ||
        headers.keys.any((k) => k.toLowerCase() == 'set-cookie') ||
        bytes.length > maxBytes ||
        maxEntries <= 0) {
      return;
    }
    final previous = _pages.remove(key);
    if (previous != null) _bytes -= previous.bytes.length;
    while (_pages.isNotEmpty &&
        (_bytes + bytes.length > maxBytes || _pages.length >= maxEntries)) {
      _bytes -= _pages.remove(_pages.keys.first)!.bytes.length;
    }
    _pages[key] = DVRenderedPage(bytes, headers);
    _bytes += bytes.length;
  }
}

/// Only compiled manifest content may be shared; callers additionally prove
/// that no data resolver runs. Even an anonymous request carrying a cookie is
/// bypassed, including when a previously cached document exists.
bool dvMayCacheRenderedPage(
  String method,
  Map<String, String> headers,
  Map? route, {
  required bool staticContent,
}) =>
    method == 'GET' &&
    // A record preview is never kept: it is one person's draft.
    !DVRecordPreview.active &&
    staticContent &&
    route != null &&
    route['guarded'] != true &&
    route['cache'] != false &&
    route['location'] == null &&
    !headers.keys.any(
      (k) => const {
        'cookie',
        'authorization',
        'proxy-authorization',
      }.contains(k.toLowerCase()),
    );

/// The request headers a kept document can depend on: the host it was asked
/// on (and the one a proxy forwards), and what its Vary names besides the
/// credentials (which are never cached) and Accept-Encoding (the kept bytes
/// are the identity; the transport encodes). Every other header -- the
/// User-Agent, Accept, the forwarded client address -- differs per visitor
/// and changes nothing a cached page says, and keying on it meant a page
/// rendered for one visitor was never served to the next.
const Set<String> dvRenderedPageVaryingHeaders = <String>{
  'host',
  'x-forwarded-host',
  'accept-language',
  'x-dartvel-theme',
  'x-dartvel-locale',
  'sec-gpc',
};

/// Whether [header] can change a kept document: one of
/// [dvRenderedPageVaryingHeaders], the header a tenant is read from, or any
/// header at all when an application resolver picks the tenant -- not
/// validators, which never do.
bool _varies(String header) {
  if (header == 'if-none-match' || header == 'if-modified-since') return false;
  if (dvRenderedPageVaryingHeaders.contains(header)) return true;
  const DVTenants tenants = DVTenants();
  if (tenants.hasResolver) return true;
  return tenants.source == DVTenantSource.header && header == tenants.headerName;
}

/// Query parameters an ad network, a mail tool or an analytics library adds
/// to a link, for the page's client code to read: never for its server
/// render. A click id (`fbclid`, `gclid`, ...) is unique per click, so a kept
/// page keyed on it was never served twice, and every ad visitor waited for
/// a render of a document that came out byte for byte the same
/// (sigmadev.digital, 5 Dec 2026: 9-11 s per Facebook ad click). `utm_*` is
/// matched by prefix; names compare without case.
const Set<String> dvTrackingQueryParameters = <String>{
  // Google Ads, Display & Video, Analytics' cross-domain linker.
  'gclid', 'gclsrc', 'gbraid', 'wbraid', 'dclid', '_ga', '_gl',
  // Meta (Facebook, Instagram, WhatsApp ads), Microsoft, TikTok, X, LinkedIn.
  'fbclid', 'igshid', 'msclkid', 'ttclid', 'twclid', 'li_fat_id',
  // Yandex, Pinterest, Reddit, Snapchat, Impact, Adobe.
  'yclid', 'epik', 'rdt_cid', 'sccid', 'irclid', 's_kwcid',
  // Mailchimp, HubSpot, Marketo, Vero.
  'mc_cid', 'mc_eid', '_hsenc', '_hsmi', 'mkt_tok', 'vero_id',
};

/// Whether [name] is one of [dvTrackingQueryParameters] or a `utm_` one.
bool dvIsTrackingQueryParameter(String name) {
  final String lower = name.toLowerCase();
  return lower.startsWith('utm_') || dvTrackingQueryParameters.contains(lower);
}

/// [query] without its tracking parameters: what a server render may read.
Map<String, String> dvWithoutTrackingQuery(Map<String, String> query) =>
    query.keys.any(dvIsTrackingQueryParameter)
        ? <String, String>{
            for (final MapEntry<String, String> e in query.entries)
              if (!dvIsTrackingQueryParameter(e.key)) e.key: e.value,
          }
        : query;

/// The language an Accept-Language header asks for first, as its primary
/// subtag (`en-NG,en;q=0.9` is `en`), or empty for none or `*`. Every phone
/// sends a string of its own, and keyed on the whole string each one was an
/// entry -- a render -- of its own.
String _language(String header) {
  for (final String part in header.split(',')) {
    final String tag = part.split(';').first.trim();
    if (tag.isEmpty || tag == '*') continue;
    return tag.split(RegExp('[-_]')).first.toLowerCase();
  }
  return '';
}

/// The URL and every header in [dvRenderedPageVaryingHeaders]. Conditional
/// validators don't change the document and must not create a separate entry.
///
/// The query counts without its tracking parameters and in name order. With
/// [pageReadsQuery] false -- a page whose server render reads no query, which
/// is every page [dvMayCacheRenderedPage] lets the cache keep, since no data
/// resolver runs for it -- the query does not count at all: a made-up
/// parameter is the same document, not a render per request on demand.
/// Accept-Language counts as the language it asks for first.
String dvRenderedPageKey(String site, Uri uri, Map<String, String> headers, {bool pageReadsQuery = true}) {
  final variants = <String, String>{
    for (final e in headers.entries)
      if (_varies(e.key.toLowerCase()))
        e.key.toLowerCase(): e.key.toLowerCase() == 'accept-language' ? _language(e.value) : e.value,
  };
  final keys = variants.keys.toList()..sort();
  final List<MapEntry<String, List<String>>> query = !pageReadsQuery
      ? const <MapEntry<String, List<String>>>[]
      : (uri.queryParametersAll.entries.where((e) => !dvIsTrackingQueryParameter(e.key)).toList()
          ..sort((a, b) => a.key.compareTo(b.key)));
  final Uri bare = Uri(scheme: uri.scheme, userInfo: uri.userInfo, host: uri.host, port: uri.hasPort ? uri.port : null, path: uri.path);
  return jsonEncode([
    site,
    bare.toString(),
    [for (final e in query) [e.key, e.value]],
    for (final k in keys) [k, variants[k]],
  ]);
}

Map<String, String> dvRenderedPageHeaders(List<int> bytes) => {
  'content-type': 'text/html; charset=utf-8',
  'etag': 'W/"${sha256.convert(bytes)}"',
  // Revalidate so an internal purge takes effect in browsers and CDNs too.
  'cache-control': 'public, no-cache, must-revalidate',
  'vary': 'Cookie, Authorization, Proxy-Authorization, Accept-Encoding, Accept-Language, X-Dartvel-Theme, X-Dartvel-Locale, Sec-GPC',
};

bool dvRenderedPageNotModified(String? condition, String etag) =>
    condition != null &&
    condition.split(',').any((value) {
      final tag = value.trim();
      String opaque(String value) =>
          value.startsWith('W/') ? value.substring(2) : value;
      return tag == '*' || opaque(tag) == opaque(etag);
    });
