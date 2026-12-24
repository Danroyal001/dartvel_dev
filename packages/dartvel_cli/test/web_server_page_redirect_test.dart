// The preview and web-server handler answers a page's redirect the way the
// deployed server does (dartvel_shelf's ssr_page_redirect_test).
import 'dart:io';

import 'package:dartvel_cli/src/build/web_server.dart';
import 'package:dartvel_core/dartvel.dart'
    show DVRedirectStatus, DVRouteTarget, dvRoutePageResolver;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('dartvel_ws_redirect_');
    File(p.join(root.path, 'index.html')).writeAsStringSync(
        '<!DOCTYPE html>\n<html><head><title>App</title></head><body></body></html>');
    File(p.join(root.path, 'dartvel_routes.json')).writeAsStringSync(
        '{"siteUrl": "https://example.com", "routes": {"/start": {"title": "Start"}, '
        '"/tv/:token": {"title": "TV"}, "/404": {"title": "Not found"}}}');
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('a page and the not-found route answer with their redirects', () async {
    const DVRouteTarget start = DVRouteTarget('/start');
    final Handler handler = dvWebServerHandler(
      webRoot: root.path,
      pageData: dvRoutePageResolver(<String, DVPageDataResolver>{
        '/tv/:token': (DVPageRequest request) => DVPageData.redirect(start),
        '/404': (DVPageRequest request) =>
            DVPageData.redirect(start, status: DVRedirectStatus.permanent),
      }),
    );

    final Response tv = await handler(Request('GET', Uri.parse('http://localhost/tv/old')));
    expect(tv.statusCode, 302);
    expect(tv.headers['location'], '/start');

    final Response guest = await handler(Request('GET', Uri.parse('http://localhost/guest/x')));
    expect(guest.statusCode, 308);
    expect(guest.headers['location'], '/start');
  });
}
