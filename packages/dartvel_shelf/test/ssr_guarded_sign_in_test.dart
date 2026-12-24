// A guarded route asked for by somebody signed out.
//
// The web-server build captures every route's page and the server renders it
// on request. For a guarded route that capture is the screen the guard
// protects, and the gate that sends a signed-out reader to sign in runs in
// the client -- after the server had already sent the page. So the server
// asks first: no session, and the answer is the sign-in page.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVSessionAuthentication, dvGuardProbePath;
import 'package:dartvel_core/http.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String shell = '<!DOCTYPE html>\n<html>\n<head>\n'
    '<!-- dartvel:seo -->\n<title>Shell</title>\n<!-- /dartvel:seo -->\n'
    '</head>\n<body><div id="dartvel-splash"></div></body>\n</html>\n';

Directory site({String? signIn}) {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_guarded_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'index.html')).writeAsStringSync(shell);
  File(p.join(root.path, 'dartvel_routes.json')).writeAsStringSync(jsonEncode(
    <String, Object?>{
      if (signIn != null) 'signIn': signIn,
      'redirects': <String, Object?>{
        '/downloads': <String, Object?>{'to': '/downloads/', 'status': 301},
        '/old': <String, Object?>{'to': 'https://example.org/new', 'status': 308},
      },
      'routes': <String, Object?>{
        '/': <String, Object?>{
          'title': 'Today',
          'text': <String>['1450 kcal eaten today'],
          'guarded': true,
        },
        '/about': <String, Object?>{
          'title': 'About',
          'text': <String>['Who we are'],
        },
        '/login': <String, Object?>{'title': 'Sign in', 'text': <String>['Sign in']},
      },
    },
  ));
  return root;
}

Future<Response> get(Directory root, String path) => handleSsrFallback(
      Request(
        method: 'GET',
        url: Uri.parse('http://example.com$path'),
        headers: Headers(),
        bodyStream: const Stream<List<int>>.empty(),
      ),
      root.path,
    );

Future<String> body(Response response) async =>
    utf8.decode(await response.body!.stream.expand((List<int> c) => c).toList());

void main() {
  ownSignInPage();
  signedInReader();

  test('signed out, a guarded route sends the reader to sign in, with where they were going',
      () async {
    final Response response = await get(site(signIn: '/login'), '/?tab=meals');
    expect(response.status, 302);
    expect(response.headers.get('location'), '/login?from=%2F%3Ftab%3Dmeals');
  });

  test('with no sign-in page the guarded route is the bare shell and a 401, never its text',
      () async {
    final Response response = await get(site(), '/');
    expect(response.status, 401);
    expect(await body(response), isNot(contains('1450 kcal')));
  });

  test('an unguarded route and the sign-in page itself are served as before', () async {
    final Directory root = site(signIn: '/login');
    final Response about = await get(root, '/about');
    expect(about.status, 200);
    expect(await body(about), contains('Who we are'));
    expect((await get(root, '/login')).status, 200);
  });

  test('a declared redirect is answered before the guard and the not-found page', () async {
    final Directory root = site(signIn: '/login');
    final Response downloads = await get(root, '/downloads');
    expect(downloads.status, 301);
    expect(downloads.headers.get('location'), '/downloads/');
    final Response old = await get(root, '/old?x=1');
    expect(old.status, 308);
    expect(old.headers.get('location'), 'https://example.org/new?x=1');
  });

  test('the target of a redirect is not redirected again', () async {
    final Response target = await get(site(signIn: '/login'), '/downloads/');
    expect(target.status, isNot(301));
  });
}

// An application that serves its own sign-in page (`dartvel.auth.pages: false`,
// ChopDesk's /desk/_guard.dart) declares no sign-in route, so the server had
// nowhere to send anybody and answered 401 with the splash and "Loading...".
// The build opens each guarded route with no session and records where the
// application's own guard sent it; the server sends a signed-out request to
// the same place.
Directory guardedSite({String? signIn}) {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_guarded_own_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'index.html')).writeAsStringSync(shell);
  File(p.join(root.path, 'dartvel_routes.json')).writeAsStringSync(jsonEncode(
    <String, Object?>{
      'signIn': ?signIn,
      'routes': <String, Object?>{
        '/desk': <String, Object?>{
          'title': 'Desk',
          'text': <String>['Takings today 48,500'],
          'guarded': true,
          'signedOut': '/sign-in',
        },
        '/desk/order/:id': <String, Object?>{
          'title': 'Order',
          'text': <String>['Order total'],
          'guarded': true,
          'signedOut': Uri(path: '/sign-in', queryParameters: <String, String>{
            'from': dvGuardProbePath('/desk/order/:id')!,
          }).toString(),
        },
        // A guard that lets a signed-out visitor stay: the page shows them a
        // sign-in form in place (sigmadev.digital's /my-account). The build
        // captured what a browser with no session drew there.
        '/my-account': <String, Object?>{
          'title': 'My account',
          'text': <String>['Your orders'],
          'guarded': true,
          'signedOut': '/my-account',
          'page': <String, Object?>{
            'route': '/my-account',
            'title': 'My account',
            'html': '<main><h1>Sign in to your account</h1><p>Use your email address.</p></main>',
          },
        },
        '/sign-in': <String, Object?>{
          'title': 'Sign in',
          'text': <String>['Sign in'],
          'page': <String, Object?>{
            'route': '/sign-in',
            'title': 'Sign in',
            'html': '<main><h1>Sign in</h1></main>',
          },
        },
      },
    },
  ));
  return root;
}

void ownSignInPage() {
  test('signed out, a guarded route goes where the app\'s own guard sent the build\'s browser',
      () async {
    final Response response = await get(guardedSite(), '/desk');
    expect(response.status, 302, reason: 'not a 401 with the splash and "Loading..."');
    expect(response.headers.get('location'), '/sign-in');
    expect(response.headers.get('cache-control'), 'no-store');
  });

  test("a route with a parameter carries the request's value where the guard put it", () async {
    final Response response = await get(guardedSite(), '/desk/order/42');
    expect(response.status, 302);
    expect(Uri.parse(response.headers.get('location')!).queryParameters['from'], '/desk/order/42');
  });

  test("the app's guard wins over the declared sign-in page: it is what the client runs", () async {
    final Response response = await get(guardedSite(signIn: '/login'), '/desk');
    expect(response.headers.get('location'), '/sign-in');
  });

  test('a guard that keeps a signed-out visitor in place: the sign-in screen it drew, never the shell',
      () async {
    final Response response = await get(guardedSite(), '/my-account');
    expect(response.status, 200);
    final String html = await body(response);
    expect(html, contains('Sign in to your account'));
    expect(html, isNot(contains('Your orders')), reason: 'the signed-in page\'s text');
    expect(response.headers.get('cache-control'), 'no-store',
        reason: 'a signed-in reader is answered differently at the same address');
    expect(response.headers.get('x-robots-tag'), contains('noindex'));
  });
}

void signedInReader() {
  test('signed in, a guard that keeps signed-out visitors in place is not answered with their sign-in screen',
      () async {
    DVSessionAuthentication.install();
    addTearDown(DVSessionAuthentication.uninstall);
    final String token = (await DVSessionAuthentication.sessions.create('reader-1')).token;
    final Response response = await handleSsrFallback(
      Request(
        method: 'GET',
        url: Uri.parse('http://example.com/my-account'),
        headers: Headers(<String, String>{'authorization': 'Bearer $token'}),
        bodyStream: const Stream<List<int>>.empty(),
      ),
      guardedSite().path,
    );
    expect(response.status, 200);
    expect(await body(response), isNot(contains('Sign in to your account')),
        reason: 'the screen a signed-out browser drew, shown to a reader who is signed in');
  });
}
