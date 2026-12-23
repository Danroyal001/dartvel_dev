// A second visit asks the server for none of the page's boot files, and a
// new release still reaches the visitor at once.
//
// In a real Chrome, against a site served by dvAssetResponse, with the
// browser's HTTP cache alone: the fixture registers no service worker, so
// what is measured is what Cache-Control buys a visitor whose worker is not
// installed yet (the second page view of an ad visitor) and what a CDN may
// keep. Every request the server receives is counted.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show Headers, Request, Response;
import 'package:dartvel_core/framework.dart' show DVDirectoryAssets;
import 'package:dartvel_shelf/src/asset_response.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const List<String> bootFiles = <String>[
  '/flutter_bootstrap.js',
  '/main.dart.js',
  '/main.dart.mjs',
  '/main.dart.wasm',
];

/// The site a build of [build] writes: a page asking for its boot files at
/// ?v=<build>, and a worker naming the same build.
void writeBuild(Directory root, String build) {
  final String v = Uri.encodeQueryComponent(build);
  void write(String name, String body) => File(p.join(root.path, name)).writeAsStringSync(body);
  write('index.html', '<!doctype html><html><head><title>loading</title>'
      '<script src="flutter_bootstrap.js?v=$v"></script></head><body>page</body></html>');
  write('flutter_bootstrap.js', '''
(async function () {
  await import('./main.dart.mjs?v=$v');
  const wasm = await fetch('main.dart.wasm?v=$v').then((r) => r.text());
  const s = document.createElement('script');
  s.src = 'main.dart.js?v=$v';
  s.onload = function () { document.title = 'ran ' + window.dvBuild + ' ' + window.dvModule + ' ' + wasm; };
  document.head.appendChild(s);
})();
''');
  write('main.dart.js', 'window.dvBuild = ${jsonEncode(build)};');
  write('main.dart.mjs', 'window.dvModule = ${jsonEncode(build)};');
  write('main.dart.wasm', 'wasm-$build');
  write('flutter_service_worker.js', '// GENERATED\nconst BUILD = ${jsonEncode(build)};\n');
}

String? chromeExecutable() {
  final String? declared = Platform.environment['CHROME_EXECUTABLE'];
  if (declared != null && File(declared).existsSync()) return declared;
  for (final String path in <String>[
    '/usr/bin/google-chrome',
    '/usr/bin/google-chrome-stable',
    '/usr/bin/chromium',
    '/usr/bin/chromium-browser',
  ]) {
    if (File(path).existsSync()) return path;
  }
  return null;
}

void main() {
  final String? chrome = chromeExecutable();

  late Directory work;
  late Directory site;
  late HttpServer server;
  late _Chrome browser;
  final List<String> received = <String>[];

  setUp(() async {
    work = Directory.systemTemp.createTempSync('dv_boot_cache_');
    site = Directory(p.join(work.path, 'web'))..createSync();
    received.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest http) async {
      received.add(http.uri.toString());
      final String path = http.uri.path == '/' ? '/index.html' : http.uri.path;
      final Map<String, List<String>> headers = <String, List<String>>{};
      http.headers.forEach((String name, List<String> values) => headers[name] = values);
      final Response? answer = await dvAssetResponse(
        Request(
          method: http.method,
          url: http.uri.replace(scheme: 'http', host: '127.0.0.1', path: path),
          headers: Headers(headers),
          bodyStream: const Stream<List<int>>.empty(),
        ),
        DVDirectoryAssets(site.path),
        transportCompresses: false,
      );
      if (answer == null) {
        http.response.statusCode = 404;
      } else {
        http.response.statusCode = answer.status;
        answer.headers.multiValueMap.forEach((String name, List<String> values) {
          for (final String value in values) {
            http.response.headers.add(name, value);
          }
        });
        if (answer.body != null) await http.response.addStream(answer.body!.stream);
      }
      await http.response.close();
    });
    browser = await _Chrome.launch(chrome!, work);
  });

  tearDown(() async {
    await browser.close();
    await server.close(force: true);
    work.deleteSync(recursive: true);
  });

  Iterable<String> bootRequests() => received.where(
      (String uri) => bootFiles.any((String file) => uri.startsWith('$file?') || uri == file));

  test('the second visit asks the server for no boot file, and a new release is fetched at once', () async {
    final String home = 'http://127.0.0.1:${server.port}/';
    writeBuild(site, '2026-11-15T09:14:56.003760Z');

    await browser.visit(home);
    expect(await browser.titleWhen((String t) => t.startsWith('ran ')),
        'ran 2026-11-15T09:14:56.003760Z 2026-11-15T09:14:56.003760Z wasm-2026-11-15T09:14:56.003760Z');
    expect(bootRequests(), hasLength(bootFiles.length), reason: 'the first visit downloads each once: $received');

    // A second visit: a new navigation, as following a link or an ad again
    // is, not a reload.
    received.clear();
    await browser.visit('about:blank');
    await browser.visit(home);
    expect(await browser.titleWhen((String t) => t.startsWith('ran ')),
        startsWith('ran 2026-11-15T09:14:56.003760Z'));
    expect(bootRequests(), isEmpty, reason: 'every boot file comes from the browser cache: $received');
    expect(received.where((String uri) => uri == '/'), hasLength(1),
        reason: 'the page itself is always revalidated, which is how a release is seen');

    // A release. The page names the new build; its boot files are new URLs.
    writeBuild(site, '2026-11-16T10:00:00.000Z');
    received.clear();
    await browser.visit('about:blank');
    await browser.visit(home);
    expect(await browser.titleWhen((String t) => t.startsWith('ran ')),
        'ran 2026-11-16T10:00:00.000Z 2026-11-16T10:00:00.000Z wasm-2026-11-16T10:00:00.000Z',
        reason: 'the visitor runs the new release on the first visit after it');
    expect(bootRequests(), hasLength(bootFiles.length), reason: '$received');
    expect(bootRequests().every((String uri) => uri.contains('v=2026-11-16T10')), isTrue, reason: '$received');
  }, skip: chrome == null ? 'no Chrome' : false, timeout: const Timeout(Duration(minutes: 2)));
}

/// Chrome, headless, driven over the DevTools protocol.
final class _Chrome {
  _Chrome._(this._process, this._socket) {
    _socket.listen((Object? message) {
      final Map<String, Object?> decoded = jsonDecode(message! as String) as Map<String, Object?>;
      final Object? id = decoded['id'];
      if (id is int) _pending.remove(id)?.complete(decoded);
    });
  }

  final Process _process;
  final WebSocket _socket;
  final Map<int, Completer<Map<String, Object?>>> _pending = <int, Completer<Map<String, Object?>>>{};
  int _next = 0;

  static Future<_Chrome> launch(String executable, Directory work) async {
    final Directory profile = Directory(p.join(work.path, 'profile'))..createSync();
    final Process process = await Process.start(executable, <String>[
      '--headless=new',
      '--no-sandbox',
      '--disable-gpu',
      '--disable-dev-shm-usage',
      '--no-first-run',
      '--disable-background-networking',
      '--remote-debugging-port=0',
      '--user-data-dir=${profile.path}',
      'about:blank',
    ]);
    unawaited(process.stderr.drain<void>());
    unawaited(process.stdout.drain<void>());
    final File active = File(p.join(profile.path, 'DevToolsActivePort'));
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!active.existsSync() || active.readAsLinesSync().length < 2) {
      if (DateTime.now().isAfter(deadline)) {
        process.kill();
        throw StateError('Chrome did not start ($executable)');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final int port = int.parse(active.readAsLinesSync().first.trim());
    final HttpClient client = HttpClient();
    final HttpClientResponse listing =
        await (await client.getUrl(Uri.parse('http://127.0.0.1:$port/json/list'))).close();
    final List<Object?> targets = jsonDecode(await listing.transform(utf8.decoder).join()) as List<Object?>;
    client.close();
    final Map<String, Object?> page =
        targets.cast<Map<String, Object?>>().firstWhere((Map<String, Object?> t) => t['type'] == 'page');
    final WebSocket socket = await WebSocket.connect(page['webSocketDebuggerUrl']! as String);
    final _Chrome chrome = _Chrome._(process, socket);
    await chrome._send('Page.enable');
    return chrome;
  }

  Future<Map<String, Object?>> _send(String method, [Map<String, Object?> params = const <String, Object?>{}]) {
    final int id = ++_next;
    final Completer<Map<String, Object?>> done = Completer<Map<String, Object?>>();
    _pending[id] = done;
    _socket.add(jsonEncode(<String, Object?>{'id': id, 'method': method, 'params': params}));
    return done.future.timeout(const Duration(seconds: 30));
  }

  Future<void> visit(String url) async {
    await _send('Page.navigate', <String, Object?>{'url': url});
    if (url == 'about:blank') {
      await titleWhen((String t) => t != 'loading' && !t.startsWith('ran '), allowEmpty: true);
    }
  }

  Future<String> titleWhen(bool Function(String title) done, {bool allowEmpty = false}) async {
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 30));
    while (true) {
      final Map<String, Object?> reply = await _send('Runtime.evaluate', <String, Object?>{
        'expression': 'location.href + "\\n" + document.title',
        'returnByValue': true,
      });
      final Object? result = (reply['result'] as Map<String, Object?>?)?['result'];
      final String value = result is Map ? '${result['value'] ?? ''}' : '';
      final List<String> lines = value.split('\n');
      final String href = lines.first;
      final String title = lines.length > 1 ? lines.sublist(1).join('\n') : '';
      final bool blank = href == 'about:blank';
      if (allowEmpty ? blank : (!blank && done(title))) return title;
      if (DateTime.now().isAfter(deadline)) throw StateError('timed out at $href with title "$title"');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  Future<void> close() async {
    await _socket.close();
    _process.kill();
    await _process.exitCode.timeout(const Duration(seconds: 10), onTimeout: () => -1);
  }
}
