// The build captures guarded routes signed in, with a stand-in session.
//
// `dvRoutesToCapture` skipped every guarded route, so a signed-in reader was
// served the route's title over literals scraped from its source. Now the
// build opens each guarded route a second time with a stand-in session -- the
// project's own `GET /auth/session` capture answer, or the framework's -- and
// the server says each visitor's values in it. The public pass never sees the
// session (a public page is what somebody signed out sees), a guard that
// still refuses the stand-in leaves the route uncaptured, and a page drawn
// while its data calls went unanswered is not kept (it would say "could not
// be loaded" to a signed-in reader).
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/capture_answers.dart';
import 'package:dartvel_cli/src/build/guarded_capture.dart';
import 'package:dartvel_cli/src/build/web_server.dart';
import 'package:dartvel_core/dartvel.dart' show DVRoutePage;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart' as shelf;
import 'package:test/test.dart';

Directory _project(Map<String, Object?>? answers) {
  final Directory root = Directory.systemTemp.createTempSync('dv-guarded-capture-');
  addTearDown(() => root.deleteSync(recursive: true));
  if (answers != null) {
    Directory(p.join(root.path, 'capture')).createSync();
    File(p.join(root.path, 'capture', 'answers.json')).writeAsStringSync(jsonEncode(answers));
  }
  return root;
}

Future<Map<String, Object?>> _sessionAnswer(DVCaptureAnswers answers) async {
  final shelf.Response? response =
      answers.respond(shelf.Request('GET', Uri.parse('http://127.0.0.1/auth/session')));
  expect(response, isNotNull);
  expect(response!.statusCode, 200);
  return jsonDecode(await response.readAsString()) as Map<String, Object?>;
}

void main() {
  group('the stand-in session', () {
    test('signed in, a project with no answers is answered with the framework stand-in', () async {
      final DVCaptureAnswers answers = dvSignedInCaptureAnswers(_project(null).path);
      final Map<String, Object?> body = await _sessionAnswer(answers);
      final Map<String, Object?> session = body['session']! as Map<String, Object?>;
      // What the session client needs to restore a session from it.
      for (final String field in <String>['id', 'userId', 'createdAt', 'lastSeenAt']) {
        expect(session[field], isA<String>(), reason: field);
      }
      expect(body, dvStandInSession);
      expect((body['user']! as Map<String, Object?>)['name'], isA<String>());
    });

    test("a project's own GET /auth/session answer is its fixture user, and wins", () async {
      final Map<String, Object?> fixture = <String, Object?>{
        'session': <String, Object?>{'id': 's1', 'userId': 'u1', 'createdAt': '2026-01-01T00:00:00Z', 'lastSeenAt': '2026-01-01T00:00:00Z'},
        'user': <String, Object?>{'id': 'u1', 'name': 'Chef Ime', 'email': 'chef@example.org'},
      };
      final DVCaptureAnswers answers = dvSignedInCaptureAnswers(
          _project(<String, Object?>{'GET /auth/session': <String, Object?>{'body': fixture}}).path);
      expect(((await _sessionAnswer(answers))['user']! as Map<String, Object?>)['name'], 'Chef Ime');
    });

    test("the stand-in's words are sample data: marked, so never served as they are", () {
      final DVCaptureAnswers answers = dvSignedInCaptureAnswers(_project(null).path);
      final Map<Object?, Object?> user = dvStandInSession['user']! as Map<Object?, Object?>;
      expect(answers.values, containsAll(<String>['${user['name']}', '${user['email']}']));
    });

    test('the public pass is never signed in, even when the project answers the session', () {
      final DVCaptureAnswers answers = dvPublicCaptureAnswers(_project(<String, Object?>{
        'GET /auth/session': <String, Object?>{'body': dvStandInSession},
        'GET /api/menu': <String, Object?>{'body': <String, Object?>{'dish': 'Afang soup'}},
      }).path)!;
      expect(answers.respond(shelf.Request('GET', Uri.parse('http://127.0.0.1/auth/session'))), isNull);
      expect(answers.respond(shelf.Request('GET', Uri.parse('http://127.0.0.1/api/menu'))), isNotNull);
      expect(answers.readable.keys, <String>['GET /api/menu'], reason: 'public pages are aligned without the session');
    });

    test('the session the server reads again for a signed-in visitor is the one the capture used', () {
      final Map<String, Object?> session = dvSignedInCaptureAnswers(_project(null).path).session;
      expect(session.keys, <String>['GET /auth/session']);
      expect(session['GET /auth/session'], dvStandInSession);
    });
  });

  group('which signed-in captures are kept', () {
    test('a page that stayed on its route with every call answered', () {
      expect(dvKeepSignedInCapture(route: '/apps', landedAt: '/apps', unanswered: const <String>[]), isTrue);
    });

    test('a guard that sent the stand-in elsewhere: the page there is not this route', () {
      expect(dvKeepSignedInCapture(route: '/admin', landedAt: '/unauthorized', unanswered: const <String>[]), isFalse);
      expect(dvKeepSignedInCapture(route: '/apps', landedAt: '/sign-in', unanswered: const <String>[]), isFalse);
    });

    test('a trailing slash or a query on the landing address is still the route', () {
      expect(dvKeepSignedInCapture(route: '/apps', landedAt: '/apps/?tab=all', unanswered: const <String>[]), isTrue);
    });

    test('a page drawn while its data went unanswered says loading or failure, and is not kept', () {
      expect(dvKeepSignedInCapture(route: '/builds', landedAt: '/builds', unanswered: const <String>['GET /api/builds']), isFalse);
    });

    test("the framework's own calls every page makes are not the page's data", () {
      // What Dartvel Cloud's public captures recorded unanswered on every page.
      expect(
        dvKeepSignedInCapture(route: '/apps', landedAt: '/apps', unanswered: const <String>[
          'GET /apps',
          'GET /_dartvel/pages',
          'GET /api/_dv/module-state',
          'GET /api/auth/session',
        ]),
        isTrue,
      );
    });
  });

  group("the session is answered where the project's backend is served", () {
    test('under the generated client\'s API path', () async {
      final Directory root = _project(null);
      Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
      File(p.join(root.path, 'lib', 'dartvel_client', 'dartvel_config.g.dart'))
          .writeAsStringSync("const String dvApiBasePath      = '/api';\n");
      final DVCaptureAnswers answers = dvSignedInCaptureAnswers(root.path);
      expect(answers.respond(shelf.Request('GET', Uri.parse('http://127.0.0.1/api/auth/session'))), isNotNull);
      expect(answers.session.keys, <String>['GET /api/auth/session']);
    });
  });

  group('the manifest', () {
    String manifest({Map<String, DVRoutePage> pages = const <String, DVRoutePage>{}}) => dvWebServerManifest(
          routes: const <String>['/', '/apps'],
          titles: const <String, String>{'/': 'Home', '/apps': 'Apps'},
          text: const <String, List<String>>{
            '/': <String>['Welcome'],
            '/apps': <String>['canCreate', ']}', 'studioUrl'],
          },
          siteUrl: null,
          guarded: const <String>{'/apps'},
          captureSession: const <String, Object?>{'GET /auth/session': <String, Object?>{'user': <String, Object?>{'name': 'Sample Person'}}},
          pages: pages,
        );

    test('carries no source literals for a guarded route', () {
      final Map<String, Object?> routes = (jsonDecode(manifest()) as Map<String, Object?>)['routes']! as Map<String, Object?>;
      expect((routes['/apps']! as Map<String, Object?>)['text'], isEmpty);
      expect((routes['/']! as Map<String, Object?>)['text'], <String>['Welcome'], reason: 'public routes keep their text');
    });

    test("carries the stand-in session apart from the public capture answers", () {
      final Map<String, Object?> json = jsonDecode(manifest()) as Map<String, Object?>;
      expect(json['captureSession'], isA<Map<String, Object?>>());
      expect(json.containsKey('captureAnswers'), isFalse);
    });
  });

  group("a guarded route's page with nothing captured", () {
    test('is the app shell document: links, declared title and description, no source text', () {
      final DVRoutePage page = dvGuardedRoutePage(
        const DVRoutePage(
          route: '/apps',
          title: 'Apps',
          description: 'Your apps.',
          text: <String>['canCreate', ']}'],
        ),
        navigation: const <String, String>{'/apps': 'Apps', '/builds': 'Builds'},
      );
      expect(page.text, isEmpty);
      expect(page.html, contains('<a href="/builds">Builds</a>'));
      expect(page.html, contains('<h1>Apps</h1>'));
      expect(page.html, contains('Your apps.'));
      expect(page.html, isNot(contains('canCreate')));
    });

    test('a captured page is left as it is', () {
      const DVRoutePage captured = DVRoutePage(route: '/apps', title: 'Apps', html: '<main><h1>Your apps</h1></main>');
      expect(dvGuardedRoutePage(captured, navigation: const <String, String>{}).html, captured.html);
    });
  });
}
