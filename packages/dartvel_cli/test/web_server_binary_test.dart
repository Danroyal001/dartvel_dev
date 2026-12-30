// `dartvel build web-server` is one file: the whole deployment.
//
// What it must be, end to end. A project made by `dartvel create` with a
// model and a backend function is built with the real command. Then only the
// binary is copied into an empty directory and started there, with no
// DATABASE_URL, and it has to:
//
//  * create its SQLite file on the first run, with the model's table in it;
//  * render a page on request, from a shell it carries inside itself;
//  * serve the web app's code, main.dart.js, from inside itself too;
//  * write through a backend function into that SQLite file;
//  * and after a stop and a second start, still have what was written.
//
// Every one of those can look done while being wrong: a binary that runs
// only beside build/web, a database that is in memory, a page answered with
// the bare shell. So each is asked of the running binary, never of the build
// output.
@Timeout(Duration(minutes: 30))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dartvel_cli/src/build/server_binary.dart'
    show dvHostServerLibrary, dvServerBinaryPath;
import 'package:dartvel_core/binary_payload.dart';
import 'package:dartvel_core/dartvel.dart'
    show
        DVDatabaseAdapter,
        DVDatabaseConnection,
        DVDatabaseEngine,
        DVDatabaseSessionStore,
        DVIssuedSession,
        DVSessions,
        DVTenants;
import 'package:dartvel_cli/src/build/chrome_launch.dart';
import 'package:dartvel_cli/src/build/chrome_frame.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

Future<int> _freePort() async {
  final ServerSocket socket =
      await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final int port = socket.port;
  await socket.close();
  return port;
}

/// The least a process can be started with on this host: a search path, and
/// on Windows the variables the system itself needs to load a DLL, open a
/// socket and find a temporary directory. Nothing of this test's own.
Map<String, String> _bareEnvironment() {
  if (!Platform.isWindows) return const <String, String>{'PATH': '/usr/bin:/bin'};
  final Map<String, String> parent = Platform.environment;
  final String root = parent['SystemRoot'] ?? parent['SYSTEMROOT'] ?? r'C:\Windows';
  return <String, String>{
    'SystemRoot': root,
    'PATH': '$root\\System32;$root',
    for (final String name in const <String>['TEMP', 'TMP', 'USERPROFILE'])
      if (parent[name] != null) name: parent[name]!,
  };
}

bool _onPath(String executable) {
  final ProcessResult which = Process.runSync(
      Platform.isWindows ? 'where' : 'which', <String>[executable]);
  return which.exitCode == 0;
}

void main() {
  final Uri cli = Isolate.resolvePackageUriSync(
    Uri.parse('package:dartvel_cli/src/build/server_binary.dart'),
  )!;
  final String packages = p.dirname(
    p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))),
  );
  // Every host dartvel_shelf ships a library for, not only linux-x64: the
  // build embeds the library for the host it runs on, and this runs on each
  // of them in CI.
  final host = dvHostServerLibrary();
  final Object skip = !File(p.join(packages, 'dartvel_shelf', 'lib', 'native',
              host.subdir, host.name))
          .existsSync()
      ? 'dartvel_shelf has no native server library for ${host.subdir}'
          : !_onPath('flutter')
          ? 'a web-server build runs flutter build web'
          : false;

  late Directory work;
  late File binary;
  late String buildOutput;

  // The project, built once. Not in setUpAll: package:test gives setUpAll a
  // fixed 12 minutes, and a web-server build compiles the app twice
  // (dart2js and dart2wasm, each minutes on this host). It
  // runs as the first test, with that test's own timeout, and every later
  // test waits for the same build.
  Future<void> prepare() async {
    if (skip != false) return;
    work = Directory.systemTemp.createTempSync('dv_web_server_binary_');
    final ProcessResult created = await Process.run(
      Platform.resolvedExecutable,
      <String>[
        '--packages=${p.join(packages, 'dartvel_cli', '.dart_tool', 'package_config.json')}',
        p.join(packages, 'dartvel_cli', 'bin', 'dartvel.dart'),
        'create',
        'shop',
        // Since 3.50.10 create refuses to guess an application id.
        '--domain',
        'sigmadev.digital',
      ],
      workingDirectory: work.path,
    );
    final Directory project = Directory(p.join(work.path, 'shop'));
    expect(File(p.join(project.path, 'pubspec.yaml')).existsSync(), isTrue,
        reason: '${created.stdout}\n${created.stderr}');

    void write(String relative, String content) {
      final File file = File(p.join(project.path, relative));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    // The framework from this checkout, where the scaffold names versions.
    write('pubspec_overrides.yaml', <String>[
      'dependency_overrides:',
      for (final String name in <String>[
        'dartvel_cli',
        'dartvel_core',
        'dartvel_flutter',
        'dartvel_shelf',
      ]) ...<String>['  $name:', '    path: ${p.join(packages, name)}'],
    ].join('\n'));
    write('lib/models/note.dart', '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Note {
  final String id;
  final String text;

  const _Note({required this.id, required this.text});
}
''');
    write('lib/backend/functions/add_note.dart', '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<int> _addNote(String text) async {
  await const DVDatabase().execute(
    'INSERT INTO notes (id, text) VALUES (?, ?)',
    <Object?>[DateTime.now().microsecondsSinceEpoch.toString(), text],
  );
  final List<Map<String, Object?>> rows =
      await const DVDatabase().query('SELECT id FROM notes');
  return rows.length;
}
''');
    write('lib/backend/functions/notes.get.dart', '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<List<String>> _notes() async => <String>[
      for (final Map<String, Object?> row
          in await const DVDatabase().query('SELECT text FROM notes'))
        '\${row['text']}',
    ];
''');
    // A page that calls a backend function through the generated client and
    // shows the answer: the browser-to-store path the conformance test drives.
    write('lib/pages/notes.dart', '''
import 'package:flutter/widgets.dart';
import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'Notes', showAppBar: true)
Widget _notesPage(BuildContext context) {
  final saved = context.signal('Nothing saved yet');
  return DVBox.list([
    DVText(saved.value),
    DVText('Save a note').modifier(
      DVModifier().padding(12).onPressed(() async {
        final int count = await addNote(text: 'from the browser');
        saved.value = 'Saved, \$count in all';
      }),
    ),
  ]);
}
''');
    // The admin: a release build carries Studio only when the project
    // says so, and `dartvel create` says so (Studio is part of every app).
    // Adding the key again would be a duplicate key the build refuses.
    final File pubspec = File(p.join(project.path, 'pubspec.yaml'));
    final String declared = pubspec.readAsStringSync();
    expect(declared, contains('\ndartvel:\n'));
    expect(declared, contains('\n  admin:\n    enabled: true\n'));
    pubspec.writeAsStringSync(declared.replaceFirst(
        '\ndartvel:\n',
        '\ndartvel:\n'
        // The first-frame picture was removed: the key still builds, with a
        // warning. SSR-first is on by default (3.47.11); this project opts
        // out, so the splash test below checks that `ssrFirst: false` keeps
        // the splash in a real binary.
        '  web:\n    ssrFirst: false\n    firstFrame:\n      widths: [1366]\n'));

    final ProcessResult resolved = await Process.run(
      'flutter',
      <String>['pub', 'get'],
      workingDirectory: project.path,
      runInShell: true,
    );
    expect(resolved.exitCode, 0,
        reason: '${resolved.stdout}\n${resolved.stderr}');

    final ProcessResult built = await Process.run(
      'dart',
      <String>[
        'run',
        'dartvel_cli:dartvel',
        'build',
        'web-server',
        '--no-auto-install',
      ],
      workingDirectory: project.path,
      runInShell: true,
    );
    buildOutput = '${built.stdout}\n${built.stderr}';
    expect(built.exitCode, 0, reason: buildOutput);
    final File output = File(p.join(project.path,
        dvServerBinaryPath(windows: Platform.isWindows)));
    expect(output.existsSync(), isTrue, reason: buildOutput);

    // Alone. Nothing of the project, the build directory or this checkout.
    final Directory deploy = Directory(p.join(work.path, 'deploy'))
      ..createSync();
    binary = output.copySync(p.join(deploy.path, p.basename(output.path)));
    if (!Platform.isWindows) {
      await Process.run('chmod', <String>['755', binary.path]);
    }
  }

  Future<void>? preparing;
  Future<void> ready() => preparing ??= prepare();
  bool prepareStarted() => preparing != null;

  setUp(() async {
    if (skip == false) await ready();
  });
  test('the project builds into one binary', ready,
      skip: skip, timeout: const Timeout(Duration(minutes: 30)));

  tearDownAll(() {
    if (skip == false && prepareStarted()) work.deleteSync(recursive: true);
  });

  /// Starts the binary with nothing configured, and returns once it answers.
  Future<({Process process, int port, StringBuffer output})> start() async {
    final int port = await _freePort();
    final Process process = await Process.start(
      binary.path,
      const <String>[],
      workingDirectory: binary.parent.path,
      includeParentEnvironment: false,
      environment: <String, String>{
        ..._bareEnvironment(),
        'DARTVEL_PORT': '$port',
      },
    );
    final StringBuffer output = StringBuffer();
    process.stdout.transform(utf8.decoder).listen(output.write);
    process.stderr.transform(utf8.decoder).listen(output.write);
    int? exited;
    unawaited(process.exitCode.then((int code) => exited = code));
    final HttpClient client = HttpClient();
    try {
      final DateTime deadline = DateTime.now().add(const Duration(minutes: 1));
      while (DateTime.now().isBefore(deadline) && exited == null) {
        try {
          final HttpClientResponse response = await (await client
                  .getUrl(Uri.parse('http://127.0.0.1:$port/api/health')))
              .close();
          await response.drain<void>();
          return (process: process, port: port, output: output);
        } on SocketException {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
    } finally {
      client.close(force: true);
    }
    process.kill();
    fail('the binary never answered (exit $exited):\n$output');
  }

  Future<({int status, String type, String cache, String location, String body})> request(
    int port,
    String method,
    String path, {
    Object? json,
    String? bearer,
  }) async {
    final HttpClient client = HttpClient();
    try {
      final HttpClientRequest request =
          await client.openUrl(method, Uri.parse('http://127.0.0.1:$port$path'));
      request.followRedirects = false;
      if (bearer != null) request.headers.set('authorization', 'Bearer $bearer');
      if (json != null) {
        request.headers.contentType = ContentType.json;
        // What the generated client sends with a POST.
        request.headers.set('x-dartvel-csrf-token', 'a' * 32);
        request.write(jsonEncode(json));
      }
      final HttpClientResponse response = await request.close();
      return (
        status: response.statusCode,
        type: response.headers.contentType?.mimeType ?? '',
        cache: response.headers.value('cache-control') ?? '',
        location: response.headers.value('location') ?? '',
        body: await response.transform(utf8.decoder).join(),
      );
    } finally {
      client.close(force: true);
    }
  }

  test('the copied binary creates its database, serves the app and keeps '
      'what it wrote across a restart', () async {
    final File database = File(p.join(binary.parent.path, 'dartvel_data', 'data.db'));
    expect(database.existsSync(), isFalse);

    final first = await start();
    try {
      expect(database.existsSync(), isTrue,
          reason: 'no SQLite file beside the binary:\n${first.output}');
      expect('${first.output}', contains('notes'),
          reason: 'the model table was not reported as created');

      final page = await request(first.port, 'GET', '/');
      expect(page.status, 200, reason: page.body);
      expect(page.type, 'text/html');
      expect(page.body, contains('<title>'),
          reason: 'the page is assembled per request, with its head');

      final script = await request(first.port, 'GET', '/main.dart.js');
      expect(script.status, 200);
      expect(script.body.length, greaterThan(10000),
          reason: 'the web app code, served from inside the binary');

      final written = await request(first.port, 'POST', '/api/add_note',
          json: <String, Object?>{'text': 'kept across restarts'});
      expect(written.status, 200, reason: '${written.body}\n${first.output}');
    } finally {
      first.process.kill();
      await first.process.exitCode;
    }

    final second = await start();
    try {
      expect('${second.output}', isNot(contains('creating')),
          reason: 'the second run reuses the file');
      final notes = await request(second.port, 'GET', '/api/notes');
      expect(notes.status, 200, reason: notes.body);
      expect(notes.body, contains('kept across restarts'));
    } finally {
      second.process.kill();
      await second.process.exitCode;
    }
  }, skip: skip);

  test('a browser on the copied binary renders the page, calls a backend '
      'function through the generated client, and the write survives a restart',
      () async {
    final run = await start();
    final Browser browser = await puppeteer.launch(
      executablePath: await dvChromeExecutable(),
      args: dvChromeLaunchArgs,
    );
    try {
      final served = await request(run.port, 'GET', '/notes');
      expect(served.status, 200, reason: served.body);
      expect(served.body, contains('Nothing saved yet'),
          reason: 'the page is rendered on the server, before any script');

      final Page page = await browser.newPage();
      await page.setViewport(const DeviceViewport(width: 1024, height: 768));
      await page.evaluateOnNewDocument(
          'addEventListener("dartvel-first-frame", () => { window.dvFirstFrame = true })');
      await page.goto('http://127.0.0.1:${run.port}/notes', wait: Until.load);
      await dvWaitForWebRaster(page, ready: '() => window.dvFirstFrame === true',
          timeout: const Duration(minutes: 1));

      // The semantics tree is on by default: the button is a real element a
      // person (or a screen reader) presses.
      final ElementHandle button = await page.waitForSelector(
          'flt-semantics[role=button]',
          timeout: const Duration(seconds: 30)) as ElementHandle;
      expect(await button.evaluate<String>('(e) => e.textContent.trim()'), 'Save a note');
      await button.click();
      // What the page says now, as a screen reader reads it.
      await page.waitForFunction('''() => [...document.querySelectorAll("flt-semantics")]
          .some((e) => /^Saved, [1-9][0-9]* in all\$/.test(e.getAttribute("aria-label") || ""))''',
          timeout: const Duration(seconds: 30));
    } finally {
      await browser.close();
      run.process.kill();
      await run.process.exitCode;
    }

    final again = await start();
    try {
      final notes = await request(again.port, 'GET', '/api/notes');
      expect(notes.status, 200, reason: notes.body);
      expect(notes.body, contains('from the browser'),
          reason: 'what the browser wrote is in the store after a restart');
    } finally {
      again.process.kill();
      await again.process.exitCode;
    }
  }, skip: skip, timeout: const Timeout(Duration(minutes: 5)));

  // The first-frame picture is gone (7 Nov 2026): a picture of the page that
  // did nothing when pressed made visitors think the site was broken. Until
  // the app has drawn its first frame the page shows the splash, its loading
  // line and its loading bar, at every width; the app's first frame takes
  // them away, and never before the app is on screen.
  test('before the app loads only the splash shows, at every width, and the '
      'app\'s first frame takes it away', () async {
    expect(buildOutput, contains('dartvel.web.firstFrame is ignored'),
        reason: 'the project still names the removed key; the build says so');
    final run = await start();
    final Browser browser = await puppeteer.launch(
      executablePath: await dvChromeExecutable(),
      args: dvChromeLaunchArgs,
    );
    final List<String> pictureRequests = <String>[];
    /// The page at [width], with the app's code blocked or let through.
    Future<Page> open({required int width, required bool app}) async {
      final Page page = await browser.newPage();
      await page.setViewport(DeviceViewport(width: width, height: width < 700 ? 844 : 900));
      page.onRequest.listen((Request request) {
        if (request.url.contains('dv-first-frame')) pictureRequests.add(request.url);
      });
      // Only the page without the app intercepts: with interception on, Chrome
      // pauses the requests of the worker that multi-threaded skwasm draws on,
      // and puppeteer never lets them through, so the app would never start.
      if (!app) {
        await page.setRequestInterception(true);
        page.onRequest.listen((Request request) {
          if (RegExp(r'main\.dart|flutter_bootstrap|canvaskit|\.wasm').hasMatch(request.url)) {
            request.abort();
          } else {
            request.continueRequest();
          }
        });
      }
      // Registered before the page's own scripts, so it runs before the
      // splash's listener removes it: what was on screen as the app arrived.
      await page.evaluateOnNewDocument('addEventListener("dartvel-first-frame", () => {'
          'window.dvAtFirstFrame = {'
          'splash: !!document.getElementById("dartvel-splash"),'
          'view: !!document.querySelector("flutter-view")};'
          'window.dvFirstFrame = true })');
      await page.goto('http://127.0.0.1:${run.port}/notes', wait: Until.networkIdle);
      return page;
    }

    try {
      final served = await request(run.port, 'GET', '/notes');
      expect(served.status, 200, reason: served.body);
      expect(served.body, isNot(contains('dv-first-frame')),
          reason: 'no picture, no picture styles, no picture script');
      expect(served.body, isNot(contains('dv-ff-')));

      for (final int width in <int>[390, 1366, 1920]) {
        final Page server = await open(width: width, app: false);
        expect(await server.evaluate<bool>('() => document.getElementById("dv-first-frame") === null'),
            isTrue, reason: 'no picture at $width');
        expect(await server.evaluate<int>(
                '() => [...document.images].filter((i) => i.src.includes("dv-first-frame")).length'),
            0, reason: 'no picture at $width');
        final Map<dynamic, dynamic> splash = await server.evaluate<Map<dynamic, dynamic>>('''() => {
          const s = document.getElementById("dartvel-splash");
          const line = s && s.querySelector(".dv-loading");
          const bar = document.getElementById("dartvel-progress");
          const r = s ? s.getBoundingClientRect() : null;
          return {
            shown: !!s && getComputedStyle(s).display !== "none" && getComputedStyle(s).visibility !== "hidden",
            covers: !!r && r.left <= 0 && r.top <= 0 && r.right >= innerWidth && r.bottom >= innerHeight,
            line: !!line && getComputedStyle(line).display !== "none" && line.textContent.trim(),
            bar: !!bar && getComputedStyle(bar).display !== "none",
            barAbove: !!bar && !!s && Number(bar.style.zIndex) > Number(s.style.zIndex),
            top: (() => { const e = document.elementFromPoint(innerWidth / 2, innerHeight / 2);
                          return !!e && !!s && (e === s || s.contains(e)); })(),
          };
        }''');
        expect(splash['shown'], isTrue, reason: 'the splash shows at $width');
        expect(splash['covers'], isTrue, reason: 'the splash covers the window at $width');
        expect(splash['top'], isTrue, reason: 'nothing lies over the splash at $width');
        expect(splash['line'], 'Loading…', reason: 'the loading line shows at $width');
        expect(splash['bar'], isTrue, reason: 'the loading bar shows at $width');
        expect(splash['barAbove'], isTrue, reason: 'the bar stacks above the splash at $width');
        await server.close();
      }

      final Page app = await open(width: 1366, app: true);
      await dvWaitForWebRaster(app, ready: '() => window.dvFirstFrame === true', timeout: const Duration(minutes: 1));
      final Map<dynamic, dynamic> arrived =
          await app.evaluate<Map<dynamic, dynamic>>('() => window.dvAtFirstFrame');
      expect(arrived['splash'], isTrue,
          reason: 'the splash stayed until the app\'s first frame: no blank gap');
      expect(arrived['view'], isTrue, reason: 'the app was on the page when the splash went');
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(await app.evaluate<bool>('() => document.getElementById("dartvel-splash") === null'), isTrue,
          reason: 'the app\'s first frame takes the splash away');
      expect(await app.evaluate<bool>('() => document.getElementById("dartvel-progress") === null'), isTrue,
          reason: 'and the loading bar');
      expect(await app.evaluate<bool>('() => document.getElementById("dv-first-frame") === null'), isTrue);
      expect(pictureRequests, isEmpty, reason: 'nothing asked for a picture');
    } finally {
      await browser.close();
      run.process.kill();
      await run.process.exitCode;
    }
  }, skip: skip, timeout: const Timeout(Duration(minutes: 5)));

  test('the copied binary returns 404 for every Studio data endpoint without a grant',
      () async {
    final run = await start();
    try {
      // Keep aligned with DVStudioApi.respond and its nested handlers.
      // Auth and access are intentionally public and carry no project data.
      const endpoints = <String, List<String>>{
        '/__studio/graph.json': ['GET', 'HEAD'],
        '/__studio/api/graph': ['GET', 'HEAD'],
        '/__studio/api/models': ['GET', 'HEAD'],
        '/__studio/api/models/Note': ['GET', 'HEAD', 'PUT', 'DELETE'],
        '/__studio/api/models/Note/source': ['POST'],
        '/__studio/api/models/Note/records': ['GET', 'HEAD', 'POST'],
        '/__studio/api/models/Note/records/private-note': ['GET', 'HEAD', 'PUT', 'DELETE'],
        '/__studio/api/pages': ['GET', 'HEAD', 'PUT', 'DELETE'],
        '/__studio/api/site': ['GET', 'HEAD'],
        '/__studio/api/site/structure?route=%2F': ['GET', 'HEAD'],
        '/__studio/api/functions': ['GET', 'HEAD', 'PUT', 'DELETE'],
        '/__studio/api/grants': ['GET', 'HEAD', 'POST', 'DELETE'],
        '/__studio/api/queues': ['GET', 'HEAD'],
        '/__studio/api/queues/jobs/private-job/retry': ['POST'],
        '/__studio/api/queues/jobs/private-job/discard': ['POST'],
        '/__studio/api/cache/tags': ['GET', 'HEAD'],
        '/__studio/api/cache/tags/private-tag/revalidate': ['POST'],
      };
      for (final bearer in <String?>[null, 'dvs_not-a-session']) {
        for (final endpoint in endpoints.entries) {
          for (final method in endpoint.value) {
            final hidden = await request(run.port, method, endpoint.key,
                bearer: bearer,
                // A valid CSRF header ensures it is authorization that refuses writes.
                json: method == 'GET' || method == 'HEAD' ? null : {});
            expect(hidden.status, 404,
                reason: '$method ${endpoint.key}, bearer=$bearer: ${hidden.body}');
            final nowhere = await request(run.port, method,
                endpoint.key.replaceFirst('/__studio/', '/__nowhr/'),
                bearer: bearer,
                json: method == 'GET' || method == 'HEAD' ? null : {});
            expect(hidden.type, nowhere.type);
            expect(hidden.cache, nowhere.cache);
            expect(hidden.body.replaceAll('/__studio/', '/__nowhr/'),
                nowhere.body, reason: '$method ${endpoint.key}');
            expect(hidden.location, isEmpty);
            if (method == 'HEAD') expect(hidden.body, isEmpty);
          }
        }
      }
    } finally {
      run.process.kill();
      await run.process.exitCode;
    }
  }, skip: skip);

  test('the copied binary requires a Studio grant for Studio, its data and '
      'its code, and serves the sign-in page to anybody', () async {
    // Carried, and not among the web files the binary serves to anybody.
    final DVBinaryPayload? payload = DVBinaryPayload.read(binary.path);
    expect(payload?.names, containsAll(<String>['admin.mount', 'studio']),
        reason: buildOutput);
    // The files served to anybody: the pack's unprotected web/ entries.
    final ({int offset, int length}) at = payload!.locate('assets')!;
    final DVAssetPack pack =
        DVAssetPack.open(payload.path, offset: at.offset, length: at.length)!;
    final Map<String, DVPackedAsset> web = <String, DVPackedAsset>{
      for (final String path in pack.paths)
        if (path.startsWith('web/') && !pack[path]!.protected)
          path.substring(4): pack[path]!,
    };
    expect(web.keys.where((String path) => path.startsWith('__admin/')),
        isEmpty);
    // Studio's code is the application's deferred library, carried in a
    // section of its own: none of its parts is a web file, and nothing of
    // Studio's screens is in main.dart.js or any public part.
    final Map<String, List<int>> studioParts =
        dvUnpackFiles(payload.section('studio'));
    expect(studioParts, isNotEmpty);
    for (final String part in studioParts.keys) {
      expect(web.keys, isNot(contains(part)), reason: part);
    }
    const String screensOnly = 'dv-studio-record-save';
    expect(
        studioParts.values
            .any((List<int> b) => utf8.decode(b, allowMalformed: true).contains(screensOnly)),
        isTrue,
        reason: "Studio's screens are in its own parts");
    final String studioPart = studioParts.keys.first;

    final run = await start();
    try {
      // Every public script, as the binary serves it to anybody: the pack
      // keeps them brotli-compressed, and only the binary decodes that.
      for (final String script in web.keys.where((String path) => path.endsWith('.js'))) {
        final served = await request(run.port, 'GET', '/$script');
        expect(served.status, 200, reason: script);
        expect(served.body, isNot(contains(screensOnly)),
            reason: '$script is public and carries Studio screen code');
      }
      Future<void> expectLogin({String? bearer}) async {
        for (final path in ['/__studio', '/__studio/', '/__studio/pages', '/__studio/index.html']) {
          final page = await request(run.port, 'GET', path, bearer: bearer);
          expect(page.status, 302, reason: path);
          expect(page.location,
              '/__studio/login?from=${Uri.encodeQueryComponent(path)}');
          expect(page.cache, contains('no-store'));
          expect(page.body, isEmpty);
        }
      }

      // The operator's command, against the binary's own database while it
      // is serving.
      Future<ProcessResult> grantStudio(String account, String tenant) =>
          Process.run(
            Platform.resolvedExecutable,
            <String>[
              '--packages=${p.join(packages, 'dartvel_cli', '.dart_tool', 'package_config.json')}',
              p.join(packages, 'dartvel_cli', 'bin', 'dartvel.dart'),
              'admin',
              'grant',
              account,
              '--tenant',
              tenant,
              '--database',
              p.join(binary.parent.path, 'dartvel_data', 'data.db'),
            ],
          );

      // A fresh deployment has no Studio owner, and a setup code in its log:
      // every page of the mount goes to the claim at <mount>/setup.
      for (final path in ['/__studio', '/__studio/', '/__studio/pages']) {
        final page = await request(run.port, 'GET', path);
        expect(page.status, 302, reason: path);
        expect(page.location, '/__studio/setup', reason: path);
        expect(page.cache, contains('no-store'));
      }
      // Once somebody owns Studio, a stranger is sent to the sign-in.
      final ProcessResult owned =
          await grantStudio('first-owner', DVTenants.defaultTenant);
      expect(owned.exitCode, 0, reason: '${owned.stdout}\n${owned.stderr}');

      await expectLogin();
      await expectLogin(bearer: 'dvs_not-a-session');
      // The sign-in is a page of the application, rendered from its shell,
      // and its code is the application's own.
      final signIn = await request(run.port, 'GET', '/__studio/login');
      expect(signIn.status, 200);
      expect(signIn.body, contains('<title>Studio · shop</title>'));
      expect(signIn.body, contains('<meta name="robots" content="noindex, nofollow">'));
      expect((await request(run.port, 'GET', '/main.dart.js')).status, 200);
      // Studio's code, to a stranger, is a path that does not exist.
      final hiddenPart = await request(run.port, 'GET', '/$studioPart');
      final noPart = await request(run.port, 'GET', '/main.dart.js_99999.part.js');
      expect(hiddenPart.status, noPart.status);
      expect(hiddenPart.body.replaceAll(studioPart, 'X'),
          noPart.body.replaceAll('main.dart.js_99999.part.js', 'X'));
      final access = await request(run.port, 'GET', '/__studio/api/access');
      expect(access.status, 200);
      expect(jsonDecode(access.body), {'granted': false});
      // And the dashboard's files are not web files under any path.
      final raw = await request(run.port, 'GET', '/__admin/graph.json');
      expect(raw.body, isNot(contains('"models"')));

      // A session of the application's own, issued in the binary's database
      // on the tenant the server resolves for its own requests -- by the
      // same resolver, rather than by assuming which one that is.
      final DateTime waitForLine =
          DateTime.now().add(const Duration(seconds: 10));
      RegExpMatch? listening;
      while ((listening = RegExp(r'listening on http://([^:/\s]+):')
                  .firstMatch('${run.output}')) ==
              null &&
          DateTime.now().isBefore(waitForLine)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(listening, isNotNull, reason: '${run.output}');
      final String tenant = const DVTenants()
              .resolve(Uri(scheme: 'http', host: listening!.group(1))) ??
          DVTenants.defaultTenant;
      final DVDatabaseAdapter database = DVDatabaseConnection(
        engine: DVDatabaseEngine.sqlite,
        database: p.join(binary.parent.path, 'dartvel_data', 'data.db'),
      ).open();
      final DVIssuedSession issued =
          await DVSessions(store: DVDatabaseSessionStore(database))
              .create('operator', tenant: tenant);
      // Closed as soon as the session is written. Left open, this process
      // holds the binary's database file for the rest of the run, and on
      // Windows a file held open cannot be deleted: the tests passed and
      // tearDownAll failed. The SQLite adapter's close() is not on the
      // exported interface.
      (database as dynamic).close();

      // An application session alone grants no Studio access.
      await expectLogin(bearer: issued.token);
      expect((await request(run.port, 'GET', '/$studioPart', bearer: issued.token)).status,
          noPart.status);
      for (final path in ['/__studio/graph.json', '/__studio/api/models']) {
        final hidden = await request(run.port, 'GET', path, bearer: issued.token);
        expect(hidden.status, 404, reason: path);
        expect(hidden.body, isNot(contains('"models"')));
      }

      // Granted, with the command an operator runs against the binary's own
      // database while it is serving.
      final ProcessResult granted = await grantStudio('operator', tenant);
      expect(granted.exitCode, 0,
          reason: '${granted.stdout}\n${granted.stderr}');

      final page =
          await request(run.port, 'GET', '/__studio/', bearer: issued.token);
      expect(page.status, 200, reason: '${page.body}\n${run.output}');
      expect(page.type, 'text/html');
      // Studio is a page of the application: its own shell, rendered for
      // Studio's route, and the application's code, whose Studio library
      // the binary now hands to this session.
      expect(page.body, contains('<title>Studio · shop</title>'));
      expect(page.body, isNot(contains('<base href="/__studio/">')));
      final studio = await request(run.port, 'GET', '/$studioPart',
          bearer: issued.token);
      expect(studio.status, 200);
      expect(studio.type, 'text/javascript');
      expect(studio.cache, contains('no-store'));
      // And the records it shows: the model's table, read through the
      // admin mount, which a granted session reaches.
      final models = await request(run.port, 'GET', '/__studio/api/models',
          bearer: issued.token);
      expect(models.status, 200, reason: models.body);
      expect(models.body, contains('"model":"Note"'));
      final records = await request(
          run.port, 'GET', '/__studio/api/models/Note/records',
          bearer: issued.token);
      expect(records.status, 200, reason: records.body);
      expect(jsonDecode(records.body), containsPair('records', isA<List<Object?>>()));
      final graph = await request(run.port, 'GET', '/__studio/api/graph',
          bearer: issued.token);
      expect(graph.status, 200);
      expect(graph.type, 'application/json');
      expect(jsonDecode(graph.body), isA<Map<String, Object?>>());
      // Never a file under the mount, even to a granted session.
      final file = await request(run.port, 'GET', '/__studio/graph.json',
          bearer: issued.token);
      expect(file.body, isNot(contains('"models"')));

      // The control: a token that is not a live session is nobody.
      final forged = await request(run.port, 'GET', '/__studio/graph.json',
          bearer: 'dvs_not-a-session');
      expect(forged.status, 404);
      expect(forged.body, isNot(contains('"models"')));
    } finally {
      run.process.kill();
      await run.process.exitCode;
    }
  }, skip: skip);
}
