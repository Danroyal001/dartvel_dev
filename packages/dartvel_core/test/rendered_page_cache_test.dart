import 'dart:convert';

import 'package:dartvel_core/src/tenancy/tenants.dart';
import 'package:dartvel_core/src/updates/ota_updates.dart';
import 'package:dartvel_core/src/web/rendered_page_cache.dart';
import 'package:test/test.dart';

void main() {
  test('GET validators use weak comparison across compression variants', () {
    expect(dvRenderedPageNotModified('"other", W/"same"', '"same"'), isTrue);
    expect(dvRenderedPageNotModified('"same"', 'W/"same"'), isTrue);
    expect(dvRenderedPageNotModified('*', 'W/"same"'), isTrue);
    expect(dvRenderedPageNotModified('"other"', 'W/"same"'), isFalse);
  });

  test(
    'query, host, locale and theme partition entries; validators do not',
    () {
      String key(String uri, Map<String, String> headers) =>
          dvRenderedPageKey('site', Uri.parse(uri), headers);
      final original = key('http://a/login?q=one', {
        'accept-language': 'en',
        'x-dartvel-theme': 'light',
      });
      expect(
        key('http://a/login?q=two', {
          'accept-language': 'en',
          'x-dartvel-theme': 'light',
        }),
        isNot(original),
      );
      expect(
        key('http://b/login?q=one', {
          'accept-language': 'en',
          'x-dartvel-theme': 'light',
        }),
        isNot(original),
      );
      expect(
        key('http://a/login?q=one', {
          'accept-language': 'fr',
          'x-dartvel-theme': 'light',
        }),
        isNot(original),
      );
      expect(
        key('http://a/login?q=one', {
          'accept-language': 'en',
          'x-dartvel-theme': 'dark',
        }),
        isNot(original),
      );
      expect(
        key('http://a/login?q=one', {
          'x-dartvel-theme': 'light',
          'accept-language': 'en',
          'if-none-match': 'old',
        }),
        original,
      );
    },
  );
  test('a fill started before purge cannot repopulate the cache', () {
    final cache = DVRenderedPageCache();
    final before = dvRenderedPagesGeneration;
    dvPurgeRenderedPages();
    cache.put('old', [1], {}, status: 200, generation: before);
    expect(cache.get('old'), isNull);
  });

  test(
    'successful OTA installer purges; failed installer retains documents',
    () async {
      final cache = DVRenderedPageCache();
      cache.put('page', [1], {}, status: 200);
      await OtaUpdateManager(updateInstaller: () async {}).update();
      expect(cache.get('page'), isNull);
      cache.put('page', [2], {}, status: 200);
      await expectLater(
        OtaUpdateManager(
          updateInstaller: () async {
            throw StateError('failed');
          },
        ).update(),
        throwsStateError,
      );
      expect(cache.get('page')!.bytes, [2]);
    },
  );

  test('keeps identical bytes and headers, then purges every instance', () {
    final a = DVRenderedPageCache();
    final b = DVRenderedPageCache();
    final bytes = utf8.encode('héllo');
    a.put('a', bytes, {'content-type': 'text/html'}, status: 200);
    b.put('b', bytes, {}, status: 200);
    expect(a.get('a')!.bytes, bytes);
    expect(a.get('a')!.headers['content-type'], 'text/html');
    dvPurgeRenderedPages();
    expect(a.get('a'), isNull);
    expect(b.get('b'), isNull);
  });
  test('Set-Cookie and non-200 cannot enter the cache', () {
    final cache = DVRenderedPageCache();
    cache.put('cookie', [1], {'Set-Cookie': 'session=private'}, status: 200);
    cache.put('error', [2], {}, status: 404);
    expect(cache.get('cookie'), isNull);
    expect(cache.get('error'), isNull);
  });
  test('bounded LRU evicts old entries', () {
    final cache = DVRenderedPageCache(maxBytes: 3, maxEntries: 2);
    cache.put('a', [1], {}, status: 200);
    cache.put('b', [2], {}, status: 200);
    cache.get('a');
    cache.put('c', [3], {}, status: 200);
    expect(cache.get('b'), isNull);
    expect(cache.get('a'), isNotNull);
    cache.put('large', [1, 2, 3, 4], {}, status: 200);
    expect(cache.get('large'), isNull);
  });

  // Behind a proxy every visitor sent a different X-Forwarded-For and
  // User-Agent, so no page rendered for one visitor was ever served to the
  // next, and a cache filled at start (cache-warm) could never be hit.
  test('headers that cannot change a document do not partition entries', () {
    String key(Map<String, String> headers) =>
        dvRenderedPageKey('site', Uri.parse('http://127.0.0.1:8740/pricing'), headers);
    final String warmed = key(<String, String>{'host': 'example.com'});
    expect(
      key(<String, String>{
        'Host': 'example.com',
        'user-agent': 'Mozilla/5.0 (Phone)',
        'accept': 'text/html',
        'accept-encoding': 'gzip, br, zstd',
        'x-forwarded-for': '203.0.113.7',
        'x-real-ip': '203.0.113.7',
        'sec-ch-ua': '"Chromium";v="142"',
        'connection': 'keep-alive',
        'referer': 'https://search.example/',
      }),
      warmed,
    );
    for (final MapEntry<String, String> partition in <String, String>{
      'host': 'www.example.com',
      'x-forwarded-host': 'other.example',
      'accept-language': 'fr',
      'x-dartvel-theme': 'dark',
      'x-dartvel-locale': 'fr',
      'sec-gpc': '1',
    }.entries) {
      expect(key(<String, String>{'host': 'example.com', partition.key: partition.value}), isNot(warmed),
          reason: partition.key);
    }
  });

  test('a tenant read from a header, or by a resolver of its own, partitions entries', () {
    addTearDown(DVTenants.reset);
    String key(Map<String, String> headers) =>
        dvRenderedPageKey('site', Uri.parse('http://a/pricing'), headers);
    const DVTenants().configure(source: DVTenantSource.header, headerName: 'X-Shop');
    expect(key(<String, String>{'x-shop': 'one'}), isNot(key(<String, String>{'x-shop': 'two'})));
    DVTenants.reset();
    const DVTenants().configure(resolver: (Uri uri, Map<String, String> headers) => headers['x-anything']);
    expect(key(<String, String>{'x-anything': 'one'}), isNot(key(<String, String>{'x-anything': 'two'})));
  });

  // Every click on an ad carries a click id of its own (fbclid, gclid, ...),
  // so keyed on the whole URL each ad visitor missed the kept page and
  // waited for a render of a page that came out byte for byte the same
  // (sigmadev.digital, 5 Dec 2026: 9-11 s in the Facebook in-app browser).
  test('tracking parameters never partition entries', () {
    String key(String uri) => dvRenderedPageKey('site', Uri.parse(uri), const <String, String>{});
    final String plain = key('http://a/pricing');
    for (final String tracked in <String>[
      'http://a/pricing?fbclid=IwAR0abc',
      'http://a/pricing?gclid=one&gbraid=two&wbraid=three',
      'http://a/pricing?msclkid=1&ttclid=2&twclid=3&li_fat_id=4&igshid=5',
      'http://a/pricing?mc_cid=1&mc_eid=2&_ga=3&_gl=4&dclid=5&yclid=6',
      'http://a/pricing?utm_source=facebook&utm_medium=paid&utm_campaign=dec&UTM_Content=x',
    ]) {
      expect(key(tracked), plain, reason: tracked);
    }
    expect(key('http://a/search?q=one&fbclid=x'), key('http://a/search?q=one'));
    expect(key('http://a/search?q=one&fbclid=x'), isNot(key('http://a/search?q=two&fbclid=x')));
  });

  test('the order of query parameters does not partition entries', () {
    String key(String uri) => dvRenderedPageKey('site', Uri.parse(uri), const <String, String>{});
    expect(key('http://a/search?q=one&page=2'), key('http://a/search?page=2&q=one'));
  });

  // A page whose server render reads no query (every page the cache may
  // keep: no data resolver runs for it) is one document whatever the query
  // says, so a made-up parameter cannot be used to force a render per request.
  test('a page that reads no query is kept once for every query', () {
    String key(String uri) =>
        dvRenderedPageKey('site', Uri.parse(uri), const <String, String>{}, pageReadsQuery: false);
    expect(key('http://a/pricing?x=1'), key('http://a/pricing'));
    expect(key('http://a/pricing?x=2&y=3'), key('http://a/pricing'));
    expect(key('http://a/pricing?x=1'), isNot(key('http://a/about?x=1')));
  });

  // Every phone sends its own Accept-Language string ('en-NG,en;q=0.9',
  // 'en-GB,en-US;q=0.9,en;q=0.8', ...), and each string was an entry of its
  // own: a render per visitor again. The language a page can be served in
  // is what partitions.
  test('Accept-Language partitions by the language asked for, not by the whole header', () {
    String key(String language) =>
        dvRenderedPageKey('site', Uri.parse('http://a/pricing'), <String, String>{'accept-language': language});
    expect(key('en-NG,en;q=0.9'), key('en-US'));
    expect(key('en-GB,en-US;q=0.9,en;q=0.8'), key('EN'));
    expect(key('fr-FR,fr;q=0.9,en;q=0.8'), isNot(key('en-US')));
    expect(key('*'), key(''));
  });

  test('tracking parameters are named in one place, utm_ by prefix', () {
    for (final String name in <String>['fbclid', 'gclid', 'gbraid', 'wbraid', 'msclkid', 'ttclid', 'twclid',
        'li_fat_id', 'igshid', 'mc_cid', 'mc_eid', '_ga', 'utm_source', 'utm_whatever', 'FBCLID']) {
      expect(dvIsTrackingQueryParameter(name), isTrue, reason: name);
    }
    for (final String name in <String>['q', 'page', 'ref', 'id', 'utm', 'source', 'locale']) {
      expect(dvIsTrackingQueryParameter(name), isFalse, reason: name);
    }
    expect(dvWithoutTrackingQuery(<String, String>{'q': 'a', 'fbclid': 'b', 'utm_source': 'c'}), <String, String>{'q': 'a'});
  });
}
