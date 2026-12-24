// dartvel_routes.json is the server's own: every route's server-rendered
// document and the data it renders pages from, 16.5 MB on dartvel.dev. No
// page fetches it, and dartvel.dev sent all of it to anybody who asked. A
// request for it is answered as for any path the site does not have, while
// the pages it holds are still rendered from it.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_shelf/src/asset_response.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:test/test.dart';

Request _get(String path) => Request(
      method: 'GET',
      url: Uri.parse('http://localhost$path'),
      headers: Headers(const <String, String>{}),
      bodyStream: const Stream<List<int>>.empty(),
    );

void main() {
  late Directory root;
  setUp(() {
    dvPurgeRenderedPages();
    root = Directory.systemTemp.createTempSync('dv-manifest-not-served-');
    File('${root.path}/index.html').writeAsStringSync(
        '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>App</title></head><body></body></html>');
    File('${root.path}/dartvel_routes.json').writeAsStringSync(jsonEncode(<String, Object?>{
      'routes': <String, Object?>{
        '/': <String, Object?>{'title': 'Home', 'text': <String>['Welcome', 'Only in the manifest']},
      },
    }));
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('a request for the manifest is not answered with it', () async {
    expect(await dvAssetResponse(_get('/dartvel_routes.json'), DVAssetSources.at(root.path)), isNull);
    final Response fallback = await handleSsrFallback(_get('/dartvel_routes.json'), root.path);
    expect(fallback.status, 404);
    expect(utf8.decode(await fallback.body!.bytes()), isNot(contains('"routes"')));
  });

  test('the pages it holds are still rendered from it', () async {
    final Response home = await handleSsrFallback(_get('/'), root.path);
    expect(home.status, 200);
    expect(utf8.decode(await home.body!.bytes()), contains('Only in the manifest'));
  });
}
