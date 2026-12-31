// What a signed-in reader is sent for a guarded route.
//
// The build never captured guarded routes, so a signed-in request got the
// route's title over string literals scraped from its source -- `canCreate`,
// `]}`, `studioUrl` -- with no links and no navigation (Dartvel Cloud, 31 Dec
// 2026). Now:
//
// - a guarded route the build captured with its stand-in session is served as
//   that page, saying this visitor's own values where the capture drew the
//   stand-in's (the session and every capture answer read again as the
//   visitor), and never the stand-in's or another visitor's;
// - one it could not capture is the app's shell: the signed-in pages as
//   links, the declared title and description, nothing scraped;
// - either way the answer is personal, so it is never kept by a cache.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_shelf/src/capture_answers_serving.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _shell = '<!DOCTYPE html>\n<html>\n<head>\n'
    '<!-- dartvel:seo -->\n<title>Cloud</title>\n<!-- /dartvel:seo -->\n'
    '</head>\n<body><div id="dartvel-splash"></div></body>\n</html>\n';

/// The stand-in session the build signed the capture in with.
final Map<String, Object?> _standIn = <String, Object?>{
  'session': <String, Object?>{
    'id': 'dv-capture-session',
    'userId': 'dv-capture-user',
    'createdAt': '2026-01-01T00:00:00.000Z',
    'lastSeenAt': '2026-01-01T00:00:00.000Z',
  },
  'user': <String, Object?>{'id': 'dv-capture-user', 'email': 'sample.person@example.com', 'name': 'Sample Person'},
};

/// A project capture answer the dashboard draws from.
final Map<String, Object?> _plan = <String, Object?>{'plan': 'Starter Plan'};

Map<String, Object?> _person(String name, String email, String plan) => <String, Object?>{
      'session': <String, Object?>{
        'id': 's-$name',
        'userId': 'u-$name',
        'createdAt': '2026-12-01T00:00:00.000Z',
        'lastSeenAt': '2026-12-31T00:00:00.000Z',
      },
      'user': <String, Object?>{'id': 'u-$name', 'email': email, 'name': name},
    };

Directory _site() {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_guarded_signed_in_');
  addTearDown(() => root.deleteSync(recursive: true));
  final Map<String, Object?> sample = <String, Object?>{'GET /api/plan': _plan, 'GET /auth/session': _standIn};
  final String dashboard = dvMarkCaptureData(
    '<header><nav aria-label="Main"><a href="/apps">Apps</a><a href="/settings">Settings</a></nav></header>'
    '<main><h1>Welcome back, Sample Person</h1><p>sample.person@example.com</p><p>Starter Plan</p></main>',
    dvCaptureSampleValues(sample.values),
  );
  File(p.join(root.path, 'index.html')).writeAsStringSync(_shell);
  File(p.join(root.path, 'dartvel_routes.json')).writeAsStringSync(jsonEncode(<String, Object?>{
    'signIn': '/sign-in',
    'captureAnswers': <String, Object?>{'GET /api/plan': _plan},
    'captureSession': <String, Object?>{'GET /auth/session': _standIn},
    'routes': <String, Object?>{
      '/': <String, Object?>{
        'title': 'Home',
        'text': <String>['Dartvel Cloud'],
        // A public page drawn from a capture answer: it is read again per
        // visitor, without the session.
        'page': DVRoutePage(
          route: '/',
          title: 'Home',
          html: dvMarkCaptureData('<main><h1>Dartvel Cloud</h1><p>Starter Plan</p></main>', dvCaptureSampleValues(<Object?>[_plan])),
        ).toJson(),
      },
      '/dashboard': <String, Object?>{
        'title': 'Dashboard',
        'text': const <String>[],
        'guarded': true,
        'signedOut': '/sign-in?from=%2Fdashboard',
        'page': DVRoutePage(route: '/dashboard', title: 'Dashboard', html: dashboard).toJson(),
      },
      // Not captured: what the build had before (Cloud's manifest).
      '/apps': <String, Object?>{
        'title': 'Apps',
        'text': <String>['canCreate', 'apps', ']}', 'studioUrl'],
        'guarded': true,
        'signedOut': '/sign-in?from=%2Fapps',
        'page': const DVRoutePage(
          route: '/apps',
          title: 'Apps',
          description: 'Your apps: open one in Studio, or create a new one.',
          text: <String>['canCreate', 'apps', ']}', 'studioUrl'],
        ).toJson(),
      },
      '/apps/:slug': <String, Object?>{'title': 'App', 'text': <String>['slug', ']}'], 'guarded': true},
      '/settings': <String, Object?>{'title': 'Settings', 'text': <String>['NGN'], 'guarded': true},
      // A guard that keeps a signed-out visitor in place: the captured page
      // is the sign-in form they were shown.
      '/account': <String, Object?>{
        'title': 'Account',
        'text': <String>['Your orders', 'canEdit'],
        'guarded': true,
        'signedOut': '/account',
        'page': const DVRoutePage(
          route: '/account',
          title: 'Account',
          html: '<main><h1>Sign in to your account</h1></main>',
        ).toJson(),
      },
      '/sign-in': <String, Object?>{
        'title': 'Sign in',
        'text': <String>['Sign in'],
        'page': const DVRoutePage(route: '/sign-in', title: 'Sign in', html: '<main><h1>Sign in</h1></main>').toJson(),
      },
    },
  }));
  return root;
}

Future<String> _body(Response response) async => utf8.decode(await response.body?.bytes() ?? <int>[]);

void main() {
  late Map<String, Map<String, Object?>> sessions;
  late Map<String, String> plans;
  late List<String> calls;
  late bool sessionFails;

  setUp(() {
    DVSessionAuthentication.install();
    dvPurgeRenderedPages();
    dvForgetCaptureAnswers();
    sessions = <String, Map<String, Object?>>{};
    plans = <String, String>{};
    calls = <String>[];
    sessionFails = false;
  });
  tearDown(DVSessionAuthentication.uninstall);

  Future<String> signIn(String name, String email, String plan) async {
    final String token = (await DVSessionAuthentication.sessions.create('u-$name')).token;
    sessions[token] = _person(name, email, plan);
    plans[token] = plan;
    return token;
  }

  // The application, answering as whoever the request's bearer token is.
  Future<Response> app(Request request) async {
    calls.add(request.url.path);
    final String token = (request.headers.get('authorization') ?? '').replaceFirst('Bearer ', '');
    Response json(Object? body) => Response(200,
        headers: Headers()
          ..set('content-type', 'application/json')
          ..set('cache-control', 'private, max-age=60'),
        body: Stream<List<int>>.value(utf8.encode(jsonEncode(body))));
    if (request.url.path == '/auth/session') {
      final Map<String, Object?>? person = sessions[token];
      if (sessionFails || person == null) return Response(401, headers: Headers(), body: const Stream<List<int>>.empty());
      return json(person);
    }
    if (request.url.path == '/api/plan') {
      final String? plan = plans[token];
      if (plan == null) return Response(401, headers: Headers(), body: const Stream<List<int>>.empty());
      return json(<String, Object?>{'plan': plan});
    }
    return Response(404, headers: Headers(), body: const Stream<List<int>>.empty());
  }

  Future<Response> get(Directory root, String path, {String? token}) => dvServingApp(
        app,
        () => handleSsrFallback(
          Request(
            method: 'GET',
            url: Uri.parse('http://example.com$path'),
            headers: Headers(<String, String>{
              'accept': 'text/html',
              if (token != null) 'authorization': 'Bearer $token',
            }),
            bodyStream: const Stream<List<int>>.empty(),
          ),
          root.path,
        ),
      );

  group('a guarded route the build could not capture', () {
    test('is the app shell: the signed-in pages as real links', () async {
      final Directory root = _site();
      final String html = await _body(await get(root, '/apps', token: await signIn('Ada Obi', 'ada@example.org', 'Pro')));
      expect(html, contains('<nav aria-label="Pages">'));
      expect(html, contains('href="/settings"'));
      expect(html, contains('href="/dashboard"'));
      expect(html, isNot(contains('href="/apps/:slug"')), reason: 'a pattern is not an address');
    });

    test('says its declared title and description, and nothing scraped from source', () async {
      final Directory root = _site();
      final Response response = await get(root, '/apps', token: await signIn('Ada Obi', 'ada@example.org', 'Pro'));
      expect(response.status, 200);
      final String html = await _body(response);
      expect(html, contains('<h1>Apps</h1>'));
      expect(html, contains('Your apps: open one in Studio, or create a new one.'));
      for (final String junk in <String>['canCreate', ']}', 'studioUrl']) {
        expect(html, isNot(contains(junk)), reason: 'source literal "$junk"');
      }
    });

    test('a route with no page entry at all is the shell too, never its text', () async {
      final Directory root = _site();
      final String html = await _body(await get(root, '/settings', token: await signIn('Ada Obi', 'ada@example.org', 'Pro')));
      expect(html, contains('<h1>Settings</h1>'));
      expect(html, contains('href="/apps"'));
      expect(html, isNot(contains('NGN')));
    });

    test('a guard that keeps signed-out visitors in place: a signed-in reader gets the shell, not their form or the source text', () async {
      final Directory root = _site();
      final String html = await _body(await get(root, '/account', token: await signIn('Ada Obi', 'ada@example.org', 'Pro')));
      expect(html, isNot(contains('Sign in to your account')));
      expect(html, isNot(contains('canEdit')));
      expect(html, contains('<h1>Account</h1>'));
      expect(html, contains('href="/dashboard"'));
    });
  });

  group('a guarded route captured with the stand-in session', () {
    test("is the real page, with its links, saying this visitor's own values", () async {
      final Directory root = _site();
      final String html = await _body(await get(root, '/dashboard', token: await signIn('Ada Obi', 'ada@example.org', 'Pro Plan')));
      expect(html, contains('href="/apps"'));
      expect(html, contains('Welcome back, Ada Obi'));
      expect(html, contains('ada@example.org'));
      expect(html, contains('Pro Plan'));
      expect(html, isNot(contains('Sample Person')));
      expect(html, isNot(contains('sample.person@example.com')));
      expect(html, isNot(contains('Starter Plan')));
    });

    test("never says one visitor's values to the next", () async {
      final Directory root = _site();
      final String ada = await signIn('Ada Obi', 'ada@example.org', 'Pro Plan');
      final String bassey = await signIn('Bassey Eko', 'bassey@example.org', 'Team Plan');
      expect(await _body(await get(root, '/dashboard', token: ada)), contains('Ada Obi'));
      final String second = await _body(await get(root, '/dashboard', token: bassey));
      expect(second, contains('Welcome back, Bassey Eko'));
      expect(second, contains('Team Plan'));
      expect(second, isNot(contains('Ada')));
      expect(second, isNot(contains('ada@example.org')));
      expect(second, isNot(contains('Pro Plan')));
    });

    test("when the visitor's session cannot be read, no sample and no name: the page without its values", () async {
      final Directory root = _site();
      final String token = await signIn('Ada Obi', 'ada@example.org', 'Pro Plan');
      sessionFails = true;
      final String html = await _body(await get(root, '/dashboard', token: token));
      expect(html, contains('href="/apps"'));
      expect(html, isNot(contains('Sample Person')));
      expect(html, isNot(contains('sample.person@example.com')));
      expect(html, isNot(contains('Starter Plan')));
    });

    test('signed out, it is still a redirect to sign in', () async {
      final Response response = await get(_site(), '/dashboard');
      expect(response.status, 302);
      expect(response.headers.get('location'), '/sign-in?from=%2Fdashboard');
    });
  });

  test('every signed-in answer for a guarded route is private and never stored', () async {
    final Directory root = _site();
    final String token = await signIn('Ada Obi', 'ada@example.org', 'Pro Plan');
    for (final String path in <String>['/dashboard', '/apps', '/account']) {
      final String? cacheControl = (await get(root, path, token: token)).headers.get('cache-control');
      expect(cacheControl, contains('private'), reason: path);
      expect(cacheControl, contains('no-store'), reason: path);
    }
  });

  test("a public page's alignment never reads the visitor's session", () async {
    final Directory root = _site();
    final String html = await _body(await get(root, '/', token: await signIn('Ada Obi', 'ada@example.org', 'Pro Plan')));
    expect(calls, contains('/api/plan'));
    expect(calls, isNot(contains('/auth/session')));
    expect(html, contains('Pro Plan'));
  });
}
