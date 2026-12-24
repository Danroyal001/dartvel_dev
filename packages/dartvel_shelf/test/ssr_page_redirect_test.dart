// A page that answers with a redirect.
//
// A Dartvel page could not send the browser elsewhere from the server: a
// dead link (an expired TV pairing, a guest link for a stay that ended) could
// only be a 404, and hotel-dv had nginx turn those 404s into a 302 to /start
// -- host configuration standing in for the framework. The page's data
// function now answers DVPageData.redirect with a typed route target, and the
// server sends that status and Location.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show DVPageData, DVPageDataResolver, DVPageRequest, DVRedirectStatus, DVRouteTarget, dvRoutePageResolver;
import 'package:dartvel_core/http.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _shell =
    '<!DOCTYPE html>\n<html><head><title>Shell</title></head><body></body></html>';

const DVRouteTarget start = DVRouteTarget('/start');

Directory _site() {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_redirect_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'index.html')).writeAsStringSync(_shell);
  File(p.join(root.path, 'dartvel_routes.json')).writeAsStringSync(jsonEncode(<String, Object?>{
    'siteUrl': 'https://example.com',
    'routes': <String, Object?>{
      '/start': <String, Object?>{'title': 'Start'},
      '/tv/:token': <String, Object?>{'title': 'TV'},
      '/404': <String, Object?>{'title': 'Not found'},
    },
  }));
  return root;
}

Future<Response> _get(String path, DVPageDataResolver pageData) => handleSsrFallback(
      Request(
        method: 'GET',
        url: Uri.parse('http://example.com$path'),
        headers: Headers(),
        bodyStream: const Stream<List<int>>.empty(),
      ),
      _site().path,
      pageData: pageData,
    );

void main() {
  final DVPageDataResolver pages = dvRoutePageResolver(<String, DVPageDataResolver>{
    '/tv/:token': (DVPageRequest request) => request.params['token'] == 'live'
        ? const DVPageData(title: 'Lobby TV')
        : DVPageData.redirect(start.withQuery(<String, String>{'from': 'tv'})),
    '/404': (DVPageRequest request) => request.path.startsWith('/guest/')
        ? DVPageData.redirect(start, status: DVRedirectStatus.permanent)
        : null,
  });

  test('a dead link is answered with a redirect to the typed route', () async {
    final Response dead = await _get('/tv/expired', pages);

    expect(dead.status, 302);
    expect(dead.headers.get('location'), '/start?from=tv');
    expect(dead.headers.get('cache-control'), 'no-store',
        reason: 'the same link may be live tomorrow');
  });

  test('a live link is the page', () async {
    final Response live = await _get('/tv/live', pages);

    expect(live.status, 200);
    expect(utf8.decode(<int>[for (final List<int> c in await live.body!.stream.toList()) ...c]),
        contains('Lobby TV'));
  });

  test('a path nothing serves can be redirected by the not-found route', () async {
    final Response old = await _get('/guest/abc', pages);
    expect(old.status, 308);
    expect(old.headers.get('location'), '/start');

    final Response missing = await _get('/nowhere', pages);
    expect(missing.status, 404, reason: 'answering null keeps the not-found page');
  });

  test('the statuses are the redirect ones, and the target is this site', () {
    expect(<int>[for (final DVRedirectStatus s in DVRedirectStatus.values) s.code],
        <int>[301, 302, 303, 307, 308]);
    expect(() => DVPageData.redirect(const DVRouteTarget('https://evil.example/')),
        throwsArgumentError);
    expect(() => DVPageData.redirect(const DVRouteTarget('//evil.example/')),
        throwsArgumentError);
  });
}
