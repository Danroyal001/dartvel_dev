// A key pressed on an SSR-first page before the app takes over is pressed in
// the app once it is there, as an early click already is. A fresh deep link
// to a gallery photo showed the document first; ArrowRight pressed then went
// nowhere, because nothing in the document handles it and the app was not
// there yet.
//
// What the document itself does with a key is left to it and not done twice:
// typing in one of its fields, Tab moving its focus, a key that scrolled it,
// Enter or Space on one of its links or buttons.
import 'dart:io';

import 'package:dartvel_cli/src/build/chrome_launch.dart';
import 'package:dartvel_cli/src/build/native_splash.dart';
import 'package:dartvel_core/dartvel.dart' show dvApplyPageHtml;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

const String _shell = '''
<!DOCTYPE html>
<html>
<head><meta charset="UTF-8"><title>t</title></head>
<body>
  <script>/* flutter_bootstrap.js stands in here */</script>
</body>
</html>
''';

String _content({required bool long}) => <String>[
      '<a href="/">Home</a>',
      '<h1>A photo</h1>',
      '<label>Your name <input name="name" type="text"></label>',
      for (int i = 0; i < (long ? 60 : 1); i++) '<p>Paragraph $i of readable text for everybody.</p>',
    ].join();

late Browser browser;
late HttpServer server;

String _page({required bool long}) => dvApplyPageHtml(
      dvWebSplashApply(
        _shell,
        DVSplash(color: '#FFFFFF', darkColor: '#0A0A0A', progressColor: '#1D4ED8', ssrFirst: true),
      ),
      _content(long: long),
      path: '/photo',
    );

/// What Flutter's full-page embedding does while it boots, and the app's own
/// keyboard listener: like Flutter's, on the window in the capture phase. It
/// writes down only what reaches it once the app has taken over.
const String _engineBoots = '''() => {
  const b = document.body.style;
  b.position = "fixed"; b.top = b.right = b.bottom = b.left = "0";
  b.overflow = "hidden";
  const view = document.createElement("flutter-view");
  view.style.cssText = "position:absolute;inset:0;display:block";
  document.body.appendChild(view);
  window.appKeys = [];
  const note = (e) => {
    if (document.documentElement.hasAttribute("data-dv-app"))
      window.appKeys.push(e.type + ":" + e.key + ":" + e.code + ":" + e.keyCode);
  };
  window.addEventListener("keydown", note, true);
  window.addEventListener("keyup", note, true);
}''';

Future<Page> _open({bool long = false}) async {
  final Page page = await browser.newPage();
  await page.setViewport(const DeviceViewport(width: 390, height: 700));
  await page.goto('http://127.0.0.1:${server.port}/${long ? 'long' : 'short'}', wait: Until.load);
  await page.evaluate<void>(_engineBoots);
  return page;
}

Future<List<String>> _handOver(Page page) async {
  await page.evaluate<void>('() => window.dispatchEvent(new Event("dartvel-first-frame"))');
  await Future<void>.delayed(const Duration(milliseconds: 700));
  return (await page.evaluate<List<dynamic>>('() => window.appKeys')).cast<String>();
}

void main() {
  setUpAll(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) {
      request.response.headers.contentType = ContentType.html;
      request.response.write(_page(long: request.uri.path == '/long'));
      request.response.close();
    });
    browser = await puppeteer.launch(executablePath: await dvChromeExecutable(), args: dvChromeLaunchArgs);
  });

  tearDownAll(() async {
    await browser.close();
    await server.close(force: true);
  });

  test('keys pressed before the takeover reach the app after it, in order', () async {
    final Page page = await _open();
    await page.keyboard.press(Key.arrowRight);
    await page.keyboard.press(Key.escape);
    expect(await _handOver(page), <String>[
      'keydown:ArrowRight:ArrowRight:39',
      'keyup:ArrowRight:ArrowRight:39',
      'keydown:Escape:Escape:27',
      'keyup:Escape:Escape:27',
    ]);
    await page.close();
  });

  test('a key held across the takeover comes up after it went down', () async {
    final Page page = await _open();
    await page.keyboard.down(Key.arrowRight);
    final List<String> seen = await _handOver(page);
    await page.keyboard.up(Key.arrowRight);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final List<String> all = (await page.evaluate<List<dynamic>>('() => window.appKeys')).cast<String>();
    expect(seen, <String>['keydown:ArrowRight:ArrowRight:39']);
    expect(all, <String>['keydown:ArrowRight:ArrowRight:39', 'keyup:ArrowRight:ArrowRight:39']);
    await page.close();
  });

  test('what was typed into a field of the document is not typed again', () async {
    final Page page = await _open();
    await (await page.$('.dv-fallback input[name=name]')).click();
    await page.keyboard.type('Ada');
    expect(await _handOver(page), isEmpty);
    await page.close();
  });

  test('Tab, which moved focus in the document, is not pressed again', () async {
    final Page page = await _open();
    await page.keyboard.press(Key.tab);
    expect(await _handOver(page), isEmpty);
    await page.close();
  });

  test('a key that scrolled the document is not pressed again', () async {
    final Page page = await _open(long: true);
    // A click on its text, as a reader does, makes it the box the keys scroll.
    await (await page.$('.dv-fallback p')).click();
    final String before = await page.evaluate<String>('() => String(document.querySelector(".dv-fallback").scrollTop)');
    await page.keyboard.press(Key.pageDown);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(await page.evaluate<String>('() => String(document.querySelector(".dv-fallback").scrollTop)'), isNot(before),
        reason: 'the key scrolled the document');
    expect(await _handOver(page), isEmpty);
    await page.close();
  });
}
