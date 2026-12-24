// Asking each guarded route's own guard where a signed-out visitor goes.
//
// The build opens the route in its browser, which has no session, and records
// where the app ended up. The stand-in app below is a router as the capture
// hook reports it: no route until its guard has decided, then the route it
// settled on, with the address bar showing the redirect and its query.
@Tags(<String>['browser'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/guard_probe.dart';
import 'package:dartvel_core/dartvel.dart' show dvGuardProbePath;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _app = '''<!DOCTYPE html><html><head><title>app</title></head><body>
<script>
const asked = location.pathname;
let at = null;
globalThis.__dartvelCapture = { location: () => at };
setTimeout(() => {
  if (asked.startsWith('/desk')) {
    // ChopDesk's guard: everyone signed out to its own sign-in page.
    history.replaceState(null, '', '/sign-in?from=' + encodeURIComponent(asked));
    at = '/sign-in';
  } else if (asked === '/waits') {
    // A guard waiting on a server the build does not run: never settles.
  } else {
    // A guard that lets a signed-out visitor stay (a sign-in form in place).
    at = asked;
  }
}, 700);
</script></body></html>''';

void main() {
  late Directory project;
  late Directory web;
  setUp(() {
    project = Directory.systemTemp.createTempSync('dartvel_guard_probe_');
    web = Directory(p.join(project.path, 'build', 'web'))..createSync(recursive: true);
    File(p.join(web.path, 'index.html')).writeAsStringSync(_app);
  });
  tearDown(() => project.deleteSync(recursive: true));

  test('records where each guard sent a browser with no session', () async {
    final Map<String, String>? landed = await dvProbeSignedOut(
      projectRoot: project.path,
      webRoot: web.path,
      guarded: <String>['/desk', '/desk/order/:id', '/my-account', '/waits', '/files/*'],
      settle: const Duration(seconds: 8),
    );
    if (landed == null) {
      markTestSkipped('no browser on this machine');
      return;
    }
    expect(landed['/desk'], '/sign-in?from=%2Fdesk');
    expect(landed['/desk/order/:id'],
        '/sign-in?from=${Uri.encodeComponent(dvGuardProbePath('/desk/order/:id')!)}');
    expect(landed['/my-account'], '/my-account');
    expect(landed.containsKey('/waits'), isFalse, reason: 'a guard that never decided says nothing');
    expect(landed.containsKey('/files/*'), isFalse);
    expect(dvReadSignedOut(project.path), landed);
    expect(dvKeptInPlace(landed), <String>{'/my-account'});
  }, timeout: const Timeout(Duration(minutes: 3)));

  test("what an earlier build saw is gone before this one looks", () async {
    final File stale = File(dvSignedOutPathFor(project.path))
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(<String, String>{'/desk': '/old-sign-in'}));
    await dvProbeSignedOut(projectRoot: project.path, webRoot: web.path, guarded: const <String>[]);
    expect(stale.existsSync(), isFalse);
    expect(dvReadSignedOut(project.path), isEmpty);
  });
}
