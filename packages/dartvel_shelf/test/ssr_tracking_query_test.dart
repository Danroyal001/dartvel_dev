// An ad visitor's URL carries a click id of its own (fbclid, gclid, ...) and
// any made-up parameter is one more; neither changes what a static page's
// server render says. Each used to miss the kept page and wait for a render
// (sigmadev.digital, 5 Dec 2026: 9-11 s for every Facebook ad click).
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:test/test.dart';

final Uri _origin = Uri.parse('http://127.0.0.1:8740');

Directory _site() {
  final Directory root = Directory.systemTemp.createTempSync('dv-ssr-tracking-');
  File('${root.path}/index.html').writeAsStringSync(
      '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>App</title></head><body></body></html>');
  File('${root.path}/dartvel_routes.json').writeAsStringSync(jsonEncode(<String, Object?>{
    'siteUrl': 'https://example.com',
    'routes': <String, Object?>{
      '/': <String, Object?>{'title': 'Home', 'text': <String>['Welcome']},
      '/pricing': <String, Object?>{'title': 'Pricing', 'text': <String>['Plans']},
    },
    'redirects': <String, Object?>{
      '/build': <String, Object?>{'to': '/pricing', 'status': 301},
    },
  }));
  return root;
}

Request _visitor(String pathAndQuery, {Map<String, String> extra = const <String, String>{}}) {
  final Uri asked = Uri.parse(pathAndQuery);
  return Request(
    method: 'GET',
    url: _origin.replace(path: asked.path, query: asked.hasQuery ? asked.query : null),
    headers: Headers(<String, String>{
      'host': 'example.com',
      'user-agent': 'Mozilla/5.0 (Linux; Android 14) [FBAN/EMA;FBLC/en_US;FBAV/400.0]',
      'accept': 'text/html',
      ...extra,
    }),
    bodyStream: const Stream<List<int>>.empty(),
  );
}

void main() {
  late Directory root;
  setUp(() {
    dvPurgeRenderedPages();
    root = _site();
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('a fresh click id is served the kept page, not a new render', () async {
    final Response first = await handleSsrFallback(_visitor('/pricing'), root.path);
    final List<int> kept = await first.body!.bytes();
    final int renders = dvSsrRenderCount;
    for (final String click in <String>[
      '/pricing?fbclid=IwAR1one',
      '/pricing?fbclid=IwAR2two&utm_source=facebook&utm_medium=paid',
      '/pricing?gclid=abc&gbraid=def',
    ]) {
      final Response page = await handleSsrFallback(_visitor(click), root.path);
      expect(page.status, 200, reason: click);
      expect(await page.body!.bytes(), kept, reason: click);
    }
    expect(dvSsrRenderCount, renders, reason: 'every ad click served from the kept page');
  });

  test('a made-up parameter cannot force a render per request', () async {
    await handleSsrFallback(_visitor('/pricing'), root.path);
    final int renders = dvSsrRenderCount;
    for (int i = 0; i < 5; i++) {
      final Response page = await handleSsrFallback(_visitor('/pricing?x=$i'), root.path);
      expect(page.status, 200);
    }
    expect(dvSsrRenderCount, renders);
  });

  test('each phone\'s Accept-Language does not force a render of its own', () async {
    await handleSsrFallback(_visitor('/pricing', extra: <String, String>{'accept-language': 'en-US,en;q=0.9'}), root.path);
    final int renders = dvSsrRenderCount;
    for (final String language in <String>['en-NG,en;q=0.9', 'en-GB,en-US;q=0.9,en;q=0.8', 'en']) {
      await handleSsrFallback(_visitor('/pricing', extra: <String, String>{'accept-language': language}), root.path);
    }
    expect(dvSsrRenderCount, renders);
  });

  test('a redirect still carries the whole query, click ids included', () async {
    final Response moved = await handleSsrFallback(_visitor('/build?fbclid=IwAR9&utm_source=fb'), root.path);
    expect(moved.status, 301);
    expect(moved.headers.get('location'), '/pricing?fbclid=IwAR9&utm_source=fb');
  });
}
