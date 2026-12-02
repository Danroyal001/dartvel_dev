// The SSR-first layout capture is made faster without changing what it
// writes: the layout file of a route and the HTML laid out from it are the
// bytes the capture wrote before, for the same app.
//
// The fixture is a stand-in app that answers the capture hook the way
// dartvel_flutter's does -- it says when it is idle and which scheme it has
// been told, it hears about a resize and a scheme switch late, its hero is the
// height of the screen and its colours follow the scheme -- and that draws the
// same picture for the same size and scheme every time. The golden files under
// test/fixtures/ssr_first_capture were written by the capture as it was before
// the speed work (DV_UPDATE_GOLDENS=1 writes them again; do that only on
// purpose, when the output is meant to change).
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/chrome_launch.dart';
import 'package:dartvel_cli/src/build/ssr_first_capture.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

/// A stand-in app with a hook that says when it is idle.
const String dvIdenticalFixtureApp = r'''<!DOCTYPE html><html><head><style>
body{margin:0}
flt-semantics-host{position:absolute;left:0;top:0;width:100vw;height:200vh}
flt-semantics{position:absolute;display:block}
</style></head><body><flt-semantics-host>
<flt-semantics style="left:0;top:0;width:100vw;height:100vh"><h1 style="margin:0;position:absolute;left:16px;top:80px">Welcome</h1></flt-semantics>
<a href="/pricing" style="position:absolute;left:16px;top:calc(100vh + 20px);width:80px;height:24px">Pricing</a>
<flt-semantics role="button" aria-label="Get in touch" style="left:calc(100vw - 136px);top:16px;width:120px;height:40px"></flt-semantics>
</flt-semantics-host><script>
let told = matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
let busyUntil = 0;
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', (event) => {
  busyUntil = Date.now() + 400;
  setTimeout(() => { told = event.matches ? 'dark' : 'light'; }, 200);
});
let seenWidth = innerWidth;
let seenHeight = innerHeight;
addEventListener('resize', () => {
  busyUntil = Date.now() + 250;
  const width = innerWidth;
  const height = innerHeight;
  setTimeout(() => { seenWidth = width; seenHeight = height; }, 120);
});
const ink = () => told === 'dark' ? '#f5f5f5' : '#111111';
globalThis.__dartvelCapture = {
  idle: () => Date.now() > busyUntil,
  brightness: () => told,
  snapshot: () => JSON.stringify({
    width: seenWidth, height: seenHeight, brightness: told,
    items: [
      {k: 'b', r: [0, 0, seenWidth, seenHeight], z: 0, s: false, bg: told === 'dark' ? '#0a0a0a' : '#ffffff'},
      {k: 't', r: [16, 80, Math.min(600, seenWidth - 32), 40], z: 1, s: true, text: 'Welcome',
        runs: [{t: 'Welcome', f: 'Inter', fs: seenWidth < 600 ? 28 : 40, fw: 700, c: ink()}],
        al: 'left', lines: 1, lh: 40, nw: true},
      {k: 't', r: [16, seenHeight + 20, 80, 24], z: 1, s: true, text: 'Pricing',
        runs: [{t: 'Pricing', f: 'Inter', fs: 16, fw: 400, c: told === 'dark' ? '#8ab4f8' : '#1a0dab'}],
        al: 'left', lines: 1, lh: 24, nw: true},
      {k: 'b', r: [seenWidth - 136, 16, 120, 40], z: 1, s: false, bg: told === 'dark' ? '#333333' : '#eeeeee'},
    ],
  }),
};
</script></body></html>''';

/// The route's semantic HTML the layout is laid onto.
const String dvIdenticalFixtureHtml =
    '<header><button>Get in touch</button></header><main><h1>Welcome</h1><p><a href="/pricing">Pricing</a></p></main>';

final String _goldens = p.join('test', 'fixtures', 'ssr_first_capture');

void main() {
  late Browser browser;
  setUpAll(() async {
    browser = await puppeteer.launch(executablePath: await dvChromeExecutable(), args: dvChromeLaunchArgs);
  });
  tearDownAll(() => browser.close());

  test('the layout file and the HTML laid out from it are the bytes the capture wrote before', () async {
    final Directory root = Directory.systemTemp.createTempSync('dv_identical');
    addTearDown(() => root.deleteSync(recursive: true));
    final String path = dvLayoutCapturePathFor(root.path, '/');
    final Page page = await browser.newPage();
    await page.setViewport(dvSemanticsReadViewport);
    await page.setContent(dvIdenticalFixtureApp);
    expect(await dvCaptureLayout(page, dvSsrFirstDefaultWidths, path: path), isTrue);
    // Put back as it was found, light: the next route is read there.
    expect(page.viewport!.width, dvSemanticsReadViewport.width);
    expect(page.viewport!.height, dvSemanticsReadViewport.height);
    await page.close();

    final String layout = File(path).readAsStringSync();
    final String html = dvApplySsrFirstLayout(root.path, '/', dvIdenticalFixtureHtml, const {});
    final File layoutGolden = File(p.join(_goldens, 'index.layout.json'));
    final File htmlGolden = File(p.join(_goldens, 'index.html'));
    if (Platform.environment['DV_UPDATE_GOLDENS'] == '1') {
      layoutGolden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(layout);
      htmlGolden.writeAsStringSync(html);
    }
    // Something real was captured: six widths, light, tall and dark each.
    final List<Object?> widths = (jsonDecode(layout) as Map<String, Object?>)['widths']! as List<Object?>;
    expect(widths, hasLength(dvSsrFirstDefaultWidths.length));
    for (final Object? entry in widths) {
      expect((entry! as Map<String, Object?>).keys, containsAll(<String>['light', 'tall', 'dark', 'controls']));
    }
    expect(html, startsWith('<div class="dvl">'));
    expect(layout, layoutGolden.readAsStringSync(), reason: 'layout file changed');
    expect(html, htmlGolden.readAsStringSync(), reason: 'laid-out HTML changed');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
