// A route's capture is reused when nothing it could have read has changed.
//
// It used to be reused only when the whole web output was the same, and an
// edit to one line of one page (sigmadev.digital's about page) changed
// main.dart.js, six of its parts and one wasm module out of 370 -- not
// main.dart.wasm -- yet every one of 225 routes was read again: eleven
// minutes. The app's code files are now tracked per route: a route depends
// on every other file of the web output, and on the code files its browser
// tab actually fetched, from the tab's boot to the end of the route's read
// (so including what earlier routes in the same tab ran).
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/capture_completeness.dart' show DVCaptureRun;
import 'package:dartvel_cli/src/build/capture_deps.dart';
import 'package:dartvel_cli/src/build/semantics_capture.dart';
import 'package:dartvel_cli/src/build/seo_cards.dart' show DVSeoCardInputs;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test("names the app's code files, and nothing else", () {
    for (final String code in <String>[
      'main.dart.js', 'main.dart.js_12.part.js', 'main.dart.wasm', 'main.dart.mjs', 'main.dart_module23.wasm',
    ]) {
      expect(dvIsAppCodeFile(code), isTrue, reason: code);
    }
    for (final String other in <String>[
      'flutter_bootstrap.js', 'index.html', 'canvaskit/skwasm.wasm', 'canvaskit/skwasm.js', 'main.dart.support.js',
      'assets/AssetManifest.bin', 'assets/main.dart.wasm', 'dartvel/main.dart.js', 'main.dart.js.map',
    ]) {
      expect(dvIsAppCodeFile(other), isFalse, reason: other);
    }
    expect(dvAppCodePathOf('http://127.0.0.1:4100/main.dart_module7.wasm?v=3', 'http://127.0.0.1:4100'), 'main.dart_module7.wasm');
    expect(dvAppCodePathOf('http://127.0.0.1:4100/about', 'http://127.0.0.1:4100'), isNull);
    expect(dvAppCodePathOf('https://cdn.example/main.dart.js', 'http://127.0.0.1:4100'), isNull);
  });

  // The card is drawn in the route's own tab, after its read, so the code it
  // ran is among the code files recorded for the route. A hash of every code
  // file of the app in the key shared by all routes read all 81 of
  // dartvel.dev's routes again after a one-sentence edit to one page.
  test("a route's capture is keyed by what its card is drawn from, but not by all of the app's code", () {
    DVSeoCardInputs inputs({String app = 'code before', String siteName = 'Site'}) =>
        DVSeoCardInputs(heads: const <String, ({String title, String? description})>{}, siteName: siteName, appCode: app);
    expect(inputs(app: 'code after').captureIdentity, inputs().captureIdentity);
    expect(inputs(siteName: 'Another site').captureIdentity, isNot(inputs().captureIdentity));
    expect(inputs(app: 'code after').identity, isNot(inputs().identity),
        reason: 'a card kept between builds is still keyed by the code that drew it');
  });

  group('against a web output', () {
    late Directory web;
    setUp(() {
      web = Directory.systemTemp.createTempSync('capture_deps');
      for (final (String name, String body) in <(String, String)>[
        ('index.html', 'shell'), ('main.dart.wasm', 'main'), ('main.dart.mjs', 'mjs'),
        ('main.dart_module1.wasm', 'one'), ('main.dart_module2.wasm', 'two'), ('main.dart.js', 'js'),
        ('assets/FontManifest.json', '[]'),
      ]) {
        File(p.join(web.path, name))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(body);
      }
    });
    tearDown(() => web.deleteSync(recursive: true));

    // A one-sentence edit to dartvel.dev's features page changed one wasm
    // module, the features page's own, and every one of 81 routes was read
    // again: Flutter's bootstrap names each file of the build with the hash
    // of its content, so the app's code reached every route's key through
    // it, past the per-route tracking of the code files.
    test("the bootstrap's hashes of the app's code files key only the routes that fetched them", () {
      String bootstrap({required String module, required String engine}) =>
          '(()=>{var files={"canvaskit/canvaskit.wasm":"$engine","main.dart.wasm":"${'a' * 64}",'
          '"main.dart_module1.wasm":"$module","main.dart.js":"${'c' * 64}"};_flutter.loader.load()})();';
      final File file = File(p.join(web.path, 'flutter_bootstrap.js'))
        ..writeAsStringSync(bootstrap(module: '1' * 64, engine: 'e' * 64));
      final String before = dvCaptureStaticHash(web);
      File(p.join(web.path, 'main.dart_module1.wasm')).writeAsStringSync('one, edited');
      file.writeAsStringSync(bootstrap(module: '2' * 64, engine: 'e' * 64));
      expect(dvCaptureStaticHash(web), before, reason: 'module 1 is tracked per route, by the routes that fetched it');
      file.writeAsStringSync(bootstrap(module: '2' * 64, engine: 'f' * 64));
      expect(dvCaptureStaticHash(web), isNot(before), reason: 'the engine is not tracked per route');
    });

    // The link-preview cards, the routes manifest and the service worker's
    // file list are written after the read, from it, and no page loads them;
    // a build finds the last build's still in its output.
    test('what the build writes after the read does not key it', () {
      final String before = dvCaptureStaticHash(web);
      for (final String written in <String>['og/features.3f2a9c1b.jpg', 'dartvel_routes.json', 'dartvel_sw_assets.json']) {
        File(p.join(web.path, written))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('from the last build: $written');
      }
      expect(dvCaptureStaticHash(web), before);
      File(p.join(web.path, 'assets', 'logo.svg'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('<svg/>');
      expect(dvCaptureStaticHash(web), isNot(before), reason: 'a file the page may load still keys every route');
    });

    test('the rest of the output keys every route; a code file only the routes that fetched it', () {
      final String before = dvCaptureStaticHash(web);
      File(p.join(web.path, 'main.dart_module2.wasm')).writeAsStringSync('two, edited');
      File(p.join(web.path, 'main.dart.js')).writeAsStringSync('js, edited');
      expect(dvCaptureStaticHash(web), before, reason: 'code files are tracked per route');
      File(p.join(web.path, 'assets/FontManifest.json')).writeAsStringSync('[{}]');
      expect(dvCaptureStaticHash(web), isNot(before), reason: 'anything else can change any page');
    });

    test('a route holds while every code file it fetched is as it was', () {
      final Map<String, String> recorded = dvAppCodeHashes(web, <String>['main.dart.wasm', 'main.dart.mjs', 'main.dart_module1.wasm']);
      expect(dvCaptureDepsHold(recorded, web), isTrue);
      File(p.join(web.path, 'main.dart_module2.wasm')).writeAsStringSync('two, edited');
      expect(dvCaptureDepsHold(recorded, web), isTrue, reason: 'it never fetched module 2');
      File(p.join(web.path, 'main.dart_module1.wasm')).writeAsStringSync('one, edited');
      expect(dvCaptureDepsHold(recorded, web), isFalse);
    });

    // A warm rebuild of dartvel.dev checked 81 routes and hashed 3780 code
    // files, 328 MB, to find the same 8.7 MB of code unchanged: 10 of the
    // read's 26 seconds. One build looks at one web output, so each file is
    // read and hashed once, however many routes fetched it.
    test("one build reads each code file once, however many routes fetched it", () {
      final List<Map<String, String>> routes = <Map<String, String>>[
        for (int route = 0; route < 50; route++)
          dvAppCodeHashes(web, <String>['main.dart.wasm', 'main.dart.mjs', if (route.isEven) 'main.dart_module1.wasm']),
      ];
      final DVAppCodeHashes hashes = DVAppCodeHashes(web);
      for (final Map<String, String> recorded in routes) {
        expect(dvCaptureDepsHold(recorded, web, hashes: hashes), isTrue);
      }
      expect(hashes.filesRead, 3);
    });

    test("a build's answers are the ones each route's own look gives", () {
      final Map<String, String> fetchedOne = dvAppCodeHashes(web, <String>['main.dart.wasm', 'main.dart_module1.wasm']);
      final Map<String, String> fetchedTwo = dvAppCodeHashes(web, <String>['main.dart.wasm', 'main.dart_module2.wasm']);
      final Map<String, String> fetchedGone = dvAppCodeHashes(web, <String>['main.dart.mjs']);
      File(p.join(web.path, 'main.dart_module2.wasm')).writeAsStringSync('two, edited');
      File(p.join(web.path, 'main.dart.mjs')).deleteSync();
      final DVAppCodeHashes hashes = DVAppCodeHashes(web);
      for (final Map<String, String> recorded in <Map<String, String>>[fetchedOne, fetchedTwo, fetchedGone, const <String, String>{}]) {
        expect(dvCaptureDepsHold(recorded, web, hashes: hashes), dvCaptureDepsHold(recorded, web), reason: '$recorded');
      }
      expect(dvCaptureDepsHold(fetchedOne, web, hashes: hashes), isTrue);
      expect(dvCaptureDepsHold(fetchedTwo, web, hashes: hashes), isFalse);
      expect(dvCaptureDepsHold(fetchedGone, web, hashes: hashes), isFalse);
    });

    test('a code file it fetched that is gone, or a record that names nothing, does not hold', () {
      final Map<String, String> recorded = dvAppCodeHashes(web, <String>['main.dart.wasm', 'main.dart_module1.wasm']);
      File(p.join(web.path, 'main.dart_module1.wasm')).deleteSync();
      expect(dvCaptureDepsHold(recorded, web), isFalse);
      // A read that saw no code at all was not a read of the app: never reused.
      expect(dvCaptureDepsHold(const <String, String>{}, web), isFalse);
      expect(dvCaptureDepsHold(jsonDecode('{"../index.html": "x"}').cast<String, String>(), web), isFalse);
    });
  });

  test('the read records, per route, the code files its tab fetched since the tab booted', () async {
    final Directory root = Directory.systemTemp.createTempSync('capture_deps_read');
    addTearDown(() => root.deleteSync(recursive: true));
    final Directory web = Directory(p.join(root.path, 'build', 'web'))..createSync(recursive: true);
    File(p.join(web.path, 'main.dart.wasm')).writeAsStringSync('main');
    File(p.join(web.path, 'main.dart_module1.wasm')).writeAsStringSync('a');
    File(p.join(web.path, 'main.dart_module2.wasm')).writeAsStringSync('b');
    // Each route fetches the main module and its own; /b also its neighbour's.
    File(p.join(web.path, 'index.html')).writeAsStringSync('''<!DOCTYPE html><html><head><title>app</title></head><body><script>
const own = {'/a': ['main.dart_module1.wasm'], '/b': ['main.dart_module2.wasm', 'main.dart_module1.wasm']}[location.pathname] || [];
Promise.all(['main.dart.wasm', ...own].map((f) => fetch('/' + f).then((r) => r.text()))).then(() => requestAnimationFrame(() => {
  const host = document.createElement('flt-semantics-host');
  const heading = document.createElement('h1');
  heading.textContent = 'Page ' + location.pathname;
  host.append(heading);
  document.body.append(host);
}));
</script></body></html>''');
    final DVCaptureRun run = await dvCaptureSemantics(
        projectRoot: root.path, webRoot: web.path, routes: const <String>['/a', '/b'], concurrency: 2, inApp: false);
    expect(run.browserAvailable, isTrue, reason: 'this test needs Chrome');
    expect(run.captured, 2);
    expect(run.appCode['/a'], <String>{'main.dart.wasm', 'main.dart_module1.wasm'});
    expect(run.appCode['/b'], <String>{'main.dart.wasm', 'main.dart_module1.wasm', 'main.dart_module2.wasm'});
  });
}
