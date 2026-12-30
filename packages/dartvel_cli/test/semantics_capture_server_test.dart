// The little server the semantics capture drives a browser against.
//
// It serves `build/web`, which after `flutter build web` holds one
// index.html at the root and nothing else -- the per-route index.html files
// are written later, from the very capture this server exists to enable. So a
// plain static handler answers 404 for every route but `/`, the Flutter app
// never boots on those pages, no semantics tree is ever built, and the capture
// reports 1 of 4.
//
// That is what "Captured 1 of 4 routes" was: not a slow page or a missing
// browser, but three requests that never reached the application at all.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/capture_answers.dart';
import 'package:dartvel_cli/src/build/semantics_capture.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:dartvel_cli/src/build/web_server.dart' show dvWebServerManifest;
import 'package:test/test.dart';

void main() {
  late Directory web;
  late HttpServer server;
  late String base;

  setUp(() async {
    web = Directory.systemTemp.createTempSync('dv_capture_');
    File('${web.path}/index.html').writeAsStringSync('<html>app shell</html>');
    File('${web.path}/main.dart.js').writeAsStringSync('console.log(1);');

    server = await shelf_io.serve(
      dvCaptureHandler(web.path),
      InternetAddress.loopbackIPv4,
      0,
    );
    base = 'http://${server.address.host}:${server.port}';
  });

  tearDown(() async {
    await server.close(force: true);
    web.deleteSync(recursive: true);
  });

  test('the root serves the shell', () async {
    final http.Response response = await http.get(Uri.parse('$base/'));
    expect(response.statusCode, 200);
    expect(response.body, contains('app shell'));
  });

  test('a route with no file on disk still serves the shell', () async {
    // The whole fix. Without it this is a 404, the application never boots,
    // and the route captures nothing.
    final http.Response response = await http.get(Uri.parse('$base/docs'));

    expect(response.statusCode, 200);
    expect(response.body, contains('app shell'));
  });

  test('a nested route serves the shell too', () async {
    final http.Response response =
        await http.get(Uri.parse('$base/docs/getting-started'));
    expect(response.statusCode, 200);
    expect(response.body, contains('app shell'));
  });

  test('a real file is still served as itself', () async {
    // The fallback must not swallow the application's own assets: answering
    // main.dart.js with HTML would stop the app booting on every route.
    final http.Response response =
        await http.get(Uri.parse('$base/main.dart.js'));

    expect(response.statusCode, 200);
    expect(response.body, contains('console.log'));
  });

  test('a missing asset is a 404, not the shell', () async {
    // An asset request answered with HTML fails in a way that looks like a
    // corrupt file rather than a missing one, and Flutter's loader hangs on
    // it instead of reporting.
    for (final String path in <String>[
      '/missing.js',
      '/assets/nope.png',
      '/canvaskit/canvaskit.wasm',
      '/style.css',
    ]) {
      final http.Response response = await http.get(Uri.parse('$base$path'));
      expect(response.statusCode, 404, reason: path);
    }
  });

  test('a route that looks like a file but is not gets the shell', () async {
    // Routes have no extension; assets do. `/pricing` is a route,
    // `/pricing.js` is a missing asset.
    expect((await http.get(Uri.parse('$base/pricing'))).statusCode, 200);
    expect((await http.get(Uri.parse('$base/pricing.js'))).statusCode, 404);
  });

  test('the last build\'s prefetch manifest is not served to the capture',
      () async {
    // The capture records the images a page asks for, and the manifest is
    // written from what it records. A manifest left in build/web by the
    // last build made each page prefetch what its links needed, so the
    // capture recorded /studio's screenshots as /cloud's own because /cloud
    // links to /studio -- and every rebuild in the same tree wrote a bigger
    // manifest and preloaded more on every page.
    File('${web.path}/dartvel_prefetch.json')
        .writeAsStringSync('{"routes": {"/studio": {"images": []}}}');

    final http.Response response =
        await http.get(Uri.parse('$base/dartvel_prefetch.json'));
    expect(response.statusCode, 404);
  });

  // No backend runs behind this server, so a backend call the page makes
  // gets an answer that is not the backend's. The response says so, and the
  // capture records the call against the route: a finding on a page drawn
  // with no data has to say that it was.
  group('answers that are not the backend\'s are marked', () {
    test('a backend call', () async {
      final http.Response response =
          await http.post(Uri.parse('$base/api/site'), body: '{}');
      expect(response.headers[dvCaptureUnansweredHeader], '1');
    });

    test('a GET that fell back to the shell', () async {
      final http.Response response =
          await http.get(Uri.parse('$base/api/rooms'));
      expect(response.headers[dvCaptureUnansweredHeader], '1');
    });

    test('a real file is not', () async {
      final http.Response response =
          await http.get(Uri.parse('$base/main.dart.js'));
      expect(response.headers[dvCaptureUnansweredHeader], isNull);
    });
  });

  // A project can give the capture representative answers for the calls its
  // pages make (capture/answers.json): a page that draws from its data is
  // then captured as a reader sees it, with its rows, instead of in its
  // loading state (gap H12). Each answer is the project's, so it is not
  // marked as unanswered.
  group("the project's capture answers", () {
    late Directory project;
    late HttpServer answering;
    late String answeringBase;

    setUp(() async {
      project = Directory.systemTemp.createTempSync('dv_capture_answers_');
      Directory('${project.path}/capture').createSync();
      File('${project.path}/capture/room.jpg').writeAsBytesSync(<int>[0xff, 0xd8, 0xff, 0xd9]);
      File('${project.path}/capture/answers.json').writeAsStringSync(jsonEncode(<String, Object?>{
        'GET /api/core/site': <String, Object?>{'body': <String, Object?>{'name': 'Sample Hotel', 'rules': <String>['No smoking'], 'policies': 'Bring an ID.\nVisitors leave by 10 pm.', 'look': 'system', 'id': 'type-standard', 'rate': 3500000}},
        'GET /api/rooms/types?all': <String, Object?>{'body': <Object?>[<String, Object?>{'name': 'Deluxe', 'price': 45000}]},
        'GET /api/rooms/photo': <String, Object?>{'file': 'room.jpg'},
        'POST /api/core/stats': <String, Object?>{'status': 201, 'body': <String, Object?>{'ok': true}},
      }));
      answering = await shelf_io.serve(
        dvCaptureHandler(web.path, answers: DVCaptureAnswers.load(project.path)),
        InternetAddress.loopbackIPv4,
        0,
      );
      answeringBase = 'http://${answering.address.host}:${answering.port}';
    });

    tearDown(() async {
      await answering.close(force: true);
      project.deleteSync(recursive: true);
    });

    test('a GET is answered with its JSON, not marked', () async {
      final http.Response response = await http.get(Uri.parse('$answeringBase/api/core/site'));
      expect(response.statusCode, 200);
      expect(response.headers['content-type'], startsWith('application/json'));
      expect((jsonDecode(response.body) as Map)['name'], 'Sample Hotel');
      expect((jsonDecode(response.body) as Map)['rules'], <String>['No smoking']);
      expect(response.headers[dvCaptureUnansweredHeader], isNull);
    });

    test('a key with a query answers only that query; one without answers any', () async {
      expect((await http.get(Uri.parse('$answeringBase/api/rooms/types?all'))).body, contains('Deluxe'));
      expect((await http.get(Uri.parse('$answeringBase/api/rooms/types?cheap'))).headers[dvCaptureUnansweredHeader], '1');
      final http.Response photo = await http.get(Uri.parse('$answeringBase/api/rooms/photo?id=abc'));
      expect(photo.statusCode, 200);
      expect(photo.headers['content-type'], 'image/jpeg');
      expect(photo.bodyBytes, <int>[0xff, 0xd8, 0xff, 0xd9]);
    });

    test('another method is answered with its own status', () async {
      final http.Response response = await http.post(Uri.parse('$answeringBase/api/core/stats'), body: '{}');
      expect(response.statusCode, 201);
      expect(response.headers[dvCaptureUnansweredHeader], isNull);
    });

    test('a call it has no answer for is still marked', () async {
      expect((await http.get(Uri.parse('$answeringBase/api/core/me'))).headers[dvCaptureUnansweredHeader], '1');
    });

    test('its values are what the capture marks as data', () {
      final DVCaptureAnswers answers = DVCaptureAnswers.load(project.path)!;
      expect(answers.values, containsAll(<String>['Sample Hotel', 'No smoking', 'Deluxe', '45000']));
      expect(answers.values, isNot(contains('room.jpg')));
      // Each line of a text of several lines; an amount in kobo as naira.
      expect(answers.values, containsAll(<String>['Bring an ID.', 'Visitors leave by 10 pm.', '3500000', '35000']));
      // Ids and settings are not words a page shows.
      expect(answers.values, isNot(contains('system')));
      expect(answers.values, isNot(contains('type-standard')));
    });

    test('its ids are what a picture of the sample carries in its address', () {
      expect(DVCaptureAnswers.load(project.path)!.ids, contains('type-standard'));
      expect(DVCaptureAnswers.load(project.path)!.ids, isNot(contains('Sample Hotel')));
    });

    test("what the server reads again for each request: the GET answers with a body, and nothing else", () {
      final DVCaptureAnswers answers = DVCaptureAnswers.load(project.path)!;
      expect(answers.readable.keys, <String>['GET /api/core/site', 'GET /api/rooms/types?all']);
      expect((answers.readable['GET /api/core/site']! as Map)['name'], 'Sample Hotel');
      final Map<String, Object?> manifest = jsonDecode(dvWebServerManifest(
        routes: const <String>['/'],
        titles: const <String, String>{},
        text: const <String, List<String>>{},
        siteUrl: null,
        captureAnswers: answers.readable,
      )) as Map<String, Object?>;
      expect((manifest['captureAnswers']! as Map).keys, <String>['GET /api/core/site', 'GET /api/rooms/types?all']);
    });

    test('a project with none has none', () {
      expect(DVCaptureAnswers.load(web.path), isNull);
    });
  });
}
