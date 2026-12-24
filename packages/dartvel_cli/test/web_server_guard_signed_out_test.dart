// Where the application's own guard sends somebody signed out, carried from
// the build to the server, and acted on by `dartvel dev --release` as the
// deployed server acts on it (dartvel_shelf's ssr_guarded_sign_in_test).
//
// An application with its own sign-in page (`dartvel.auth.pages: false`)
// declares no sign-in route, so a signed-out request for a page under a
// `_guard.dart` was answered 401 with the splash and "Loading..." (ChopDesk's
// /desk on Dartvel 3.50.8). The build opens each guarded route with no session
// and records where the guard sent the browser; the server sends a signed-out
// request there, or, where the guard let the browser stay, sends the screen
// the build captured there.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/web_server.dart';
import 'package:dartvel_core/dartvel.dart' show DVRoutePage, dvGuardProbePath;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

const List<String> _routes = <String>['/', '/desk', '/desk/order/:id', '/my-account', '/sign-in'];
const Set<String> _guarded = <String>{'/desk', '/desk/order/:id', '/my-account'};
final Map<String, String> _signedOut = <String, String>{
  '/desk': '/sign-in',
  '/desk/order/:id': Uri(path: '/sign-in', queryParameters: <String, String>{
    'from': dvGuardProbePath('/desk/order/:id')!,
  }).toString(),
  '/my-account': '/my-account',
  // Not guarded: whatever the build saw, the server has no gate to act on.
  '/': '/sign-in',
};

String _manifest({String? signIn}) => dvWebServerManifest(
      routes: _routes,
      titles: const <String, String>{'/desk': 'Desk', '/my-account': 'My account'},
      text: const <String, List<String>>{
        '/desk': <String>['Takings today 48,500'],
        '/my-account': <String>['Your orders'],
      },
      siteUrl: 'https://example.com',
      guarded: _guarded,
      signedOut: _signedOut,
      signIn: signIn,
      pages: const <String, DVRoutePage>{
        '/my-account': DVRoutePage(
          route: '/my-account',
          title: 'My account',
          html: '<main><h1>Sign in to your account</h1></main>',
        ),
        '/sign-in': DVRoutePage(route: '/sign-in', title: 'Sign in', html: '<main><h1>Sign in</h1></main>'),
      },
    );

void main() {
  test('the manifest carries where the guard sent a signed-out browser, for guarded routes only', () {
    final Map<String, Object?> routes =
        (jsonDecode(_manifest()) as Map<String, Object?>)['routes']! as Map<String, Object?>;
    expect((routes['/desk']! as Map<String, Object?>)['signedOut'], '/sign-in');
    expect((routes['/my-account']! as Map<String, Object?>)['signedOut'], '/my-account');
    expect((routes['/']! as Map<String, Object?>).containsKey('signedOut'), isFalse);
  });

  group('dartvel dev --release', () {
    late Directory root;
    late HttpServer server;
    late Uri base;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('dartvel_guard_signed_out_');
      File(p.join(root.path, 'index.html')).writeAsStringSync(
        '<!DOCTYPE html>\n<html><head><!-- dartvel:seo -->\n<title>Desk</title>\n'
        '<!-- /dartvel:seo -->\n</head><body><div id="dartvel-splash">Loading…</div></body></html>\n',
      );
      File(p.join(root.path, 'dartvel_routes.json')).writeAsStringSync(_manifest(signIn: '/login'));
      server = await shelf_io.serve(dvWebServerHandler(webRoot: root.path), InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://127.0.0.1:${server.port}');
    });

    tearDown(() async {
      await server.close(force: true);
      await root.delete(recursive: true);
    });

    Future<http.Response> get(String path) async => http.Response.fromStream(
          await http.Client().send(http.Request('GET', base.replace(path: path))..followRedirects = false),
        );

    test("a guarded route goes where the app's own guard sent the build's browser", () async {
      final http.Response r = await get('/desk');
      expect(r.statusCode, 302, reason: 'not a 401 with the splash and "Loading..."');
      expect(r.headers['location'], '/sign-in');
      expect(r.headers['cache-control'], 'no-store');
    });

    test("a route with a parameter carries the request's value", () async {
      final http.Response r = await get('/desk/order/42');
      expect(r.statusCode, 302);
      expect(Uri.parse(r.headers['location']!).queryParameters['from'], '/desk/order/42');
    });

    test('a guard that keeps signed-out visitors in place: the screen it drew there', () async {
      final http.Response r = await get('/my-account');
      expect(r.statusCode, 200);
      expect(r.body, contains('Sign in to your account'));
      expect(r.body, isNot(contains('Your orders')));
      expect(r.headers['x-robots-tag'], contains('noindex'));
    });
  });
}
