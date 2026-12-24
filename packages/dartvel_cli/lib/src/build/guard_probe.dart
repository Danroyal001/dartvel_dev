/// Where each guarded route's own guard sends somebody signed out, read by
/// opening the route in the build's browser, which has no session.
///
/// A `_guard.dart` is application code: it returns whatever path it likes,
/// and only the client runs it. The server answers a signed-out request
/// before the client exists, and when the application declared no sign-in
/// page (`dartvel.auth.pages: false`, an app with its own) it had nowhere to
/// send anybody and answered 401 with the splash and "Loading..." (ChopDesk's
/// /desk on Dartvel 3.50.8). Asking the guard itself, the way the capture asks
/// every other page what it shows, makes the server's answer the client's.
library dartvel_cli.build.guard_probe;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show dvGuardProbePath;
import 'package:path/path.dart' as p;
import 'package:puppeteer/protocol/target.dart' show TargetID;
import 'package:puppeteer/puppeteer.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import '../utils/logger.dart';
import 'chrome_launch.dart';
import 'semantics_capture.dart' show dvCaptureHandler, dvReadEach;

/// Where [dvProbeSignedOut] keeps what it saw, for the manifest the server
/// reads.
String dvSignedOutPathFor(String projectRoot) =>
    p.join(projectRoot, '.dart_tool', 'dartvel_semantics', 'signed_out.json');

/// What the build's browser saw at each guarded route pattern: the path and
/// query the guard sent it to, which is the route's own probe path when the
/// guard let it stay. Empty when there is no file.
Map<String, String> dvReadSignedOut(String projectRoot) {
  final File file = File(dvSignedOutPathFor(projectRoot));
  if (!file.existsSync()) return const <String, String>{};
  try {
    final Object? decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map) return const <String, String>{};
    return <String, String>{
      for (final MapEntry<Object?, Object?> e in decoded.entries)
        if (e.value is String) '${e.key}': e.value! as String,
    };
  } on FormatException {
    return const <String, String>{};
  }
}

/// The guarded routes whose guard let a signed-out browser stay: the page a
/// signed-out visitor is shown there is the route itself (a sign-in form in
/// place), so the capture reads it like a public page.
Set<String> dvKeptInPlace(Map<String, String> signedOut) => <String>{
      for (final MapEntry<String, String> e in signedOut.entries)
        if (!e.key.contains(':') && Uri.parse(e.value).path == dvGuardProbePath(e.key)) e.key,
    };

/// Reads, for the router's state as the page reports it, where the app is:
/// null until the router has settled on a route -- a guard still deciding
/// leaves it with none -- then the router's path and the address bar's.
const String _whereScript = '''() => {
  const hook = globalThis.__dartvelCapture;
  if (typeof hook !== 'object' || hook === null) return null;
  const at = hook.location();
  if (!at) return null;
  return JSON.stringify({at: at, path: location.pathname, search: location.search});
}''';

/// Opens each of the [guarded] route patterns, signed out, in the app built
/// into [webRoot], and writes where each one's guard sent the browser to
/// [dvSignedOutPathFor]. Returns what it wrote, or null when there is no
/// browser.
///
/// A route with a parameter is opened with a stand-in for it
/// ([dvGuardProbePath]), which the server swaps for the request's value. A
/// route whose guard has not settled by [settle] -- one waiting on a server
/// this build does not run -- is left out, and the server falls back to the
/// declared sign-in page.
Future<Map<String, String>?> dvProbeSignedOut({
  required String projectRoot,
  required String webRoot,
  required Iterable<String> guarded,
  Duration settle = const Duration(seconds: 30),
  Duration steady = const Duration(milliseconds: 1500),
  int concurrency = 2,
}) async {
  final File out = File(dvSignedOutPathFor(projectRoot));
  // Gone before anything else: what an earlier build saw describes a guard
  // that may since have changed.
  if (out.existsSync()) out.deleteSync();
  final List<String> patterns = <String>[
    for (final String pattern in guarded)
      if (dvGuardProbePath(pattern) != null) pattern,
  ];
  if (patterns.isEmpty) return const <String, String>{};

  Browser browser;
  try {
    browser = await puppeteer.launch(
      headless: true,
      executablePath: await dvChromeExecutable(),
      args: dvChromeLaunchArgs,
    );
  } on Object catch (error) {
    Logger.log('   No browser to ask the guards where a signed-out visitor goes ($error).');
    return null;
  }
  final HttpServer server = await shelf_io.serve(dvCaptureHandler(webRoot), InternetAddress.loopbackIPv4, 0);
  final String base = 'http://${server.address.host}:${server.port}';
  final Map<String, String> landed = <String, String>{};
  try {
    Future<bool> probe(String pattern, int slot) async {
      // A window of its own: Flutter draws only in a page a window shows.
      final TargetID id = await browser.connection.targetApi.createTarget('about:blank', newWindow: true);
      final Target target = await browser.waitForTarget((Target candidate) => candidate.targetID == id);
      final Page page = await target.page;
      try {
        try {
          await page.goto('$base${dvGuardProbePath(pattern)}',
              wait: Until.domContentLoaded, timeout: const Duration(seconds: 120));
        } on TimeoutException {
          return false;
        }
        String? last;
        DateTime since = DateTime.now();
        final DateTime giveUp = DateTime.now().add(settle);
        while (DateTime.now().isBefore(giveUp)) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          final String? where = await page.evaluate<String?>(_whereScript);
          if (where != last) {
            last = where;
            since = DateTime.now();
            continue;
          }
          if (where == null || DateTime.now().difference(since) < steady) continue;
          final Map<String, Object?> read = (jsonDecode(where) as Map).cast<String, Object?>();
          final String at = '${read['at']}';
          // The address bar carries the query a guard put on its redirect
          // (`from=`); with a hash URL strategy it does not name the route,
          // and the router's path is all there is.
          landed[pattern] = read['path'] == at ? '$at${read['search'] ?? ''}' : at;
          return true;
        }
        return false;
      } finally {
        await page.close();
      }
    }

    await dvReadEach<String>(patterns, probe, concurrency: concurrency);
  } finally {
    await server.close(force: true);
    await browser.close();
  }
  out
    ..createSync(recursive: true)
    ..writeAsStringSync(jsonEncode(landed));
  final List<String> unknown = <String>[for (final String pattern in patterns) if (!landed.containsKey(pattern)) pattern];
  if (unknown.isNotEmpty) {
    Logger.log('   ⚠ ${unknown.length} guarded route(s) did not settle signed out in '
        '${settle.inSeconds} s: ${unknown.join(', ')}. The server sends a signed-out '
        'visitor of these to the declared sign-in page, or answers 401.');
  }
  return landed;
}
