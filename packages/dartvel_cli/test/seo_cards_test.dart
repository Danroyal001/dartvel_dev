// Link-preview cards, the build's side, in a real browser.
//
// The page here stands in for a running Dartvel app: its `__dartvelCapture`
// hook answers `cardPlan` and draws a "card" (a coloured block with the title)
// when told to, as dartvel_flutter's hook does with DVSeoCardView. What is
// checked is what the build does with it: asks first, photographs the page,
// photographs the card at 1200 x 630, writes it under a content-hashed name
// for the head, reuses an unchanged card, and leaves the page as it found it.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/chrome_launch.dart';
import 'package:dartvel_cli/src/build/seo_cards.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

late Browser browser;
late HttpServer server;

/// The plan the stub app answers with.
Map<String, Object?> plan = <String, Object?>{'state': 'render', 'scheme': 'light', 'card': <String, Object?>{}};

String get _page => '''
<!DOCTYPE html><html><head><meta charset="utf-8"><style>
body { margin: 0; background: #ffffff; font: 40px sans-serif; }
#card { position: fixed; left: 0; top: 0; width: 1200px; height: 630px; background: #102030; color: #fff; display: none; }
</style></head><body><h1>The page</h1><div id="card"></div><script>
window.__shown = [];
window.__dartvelCapture = {
  cardPlan: () => ${jsonEncode(jsonEncode(plan))},
  cardShow: (input) => {
    const data = JSON.parse(input);
    window.__shown.push({title: data.title, siteName: data.siteName, hasShot: !!data.screenshot, hasLogo: !!data.logo,
      scheme: matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light', width: innerWidth, height: innerHeight});
    const card = document.getElementById('card');
    card.textContent = data.title;
    card.style.display = 'block';
    window.__ready = true;
  },
  cardReady: () => !!window.__ready,
  cardHide: () => { document.getElementById('card').style.display = 'none'; window.__ready = false; },
};
</script></body></html>''';

Future<Page> _open() async {
  final Page page = await browser.newPage();
  await page.setViewport(const DeviceViewport(width: 1280, height: 1024));
  await page.goto('http://127.0.0.1:${server.port}/', wait: Until.load);
  return page;
}

DVSeoCardInputs _inputs(Directory root) => DVSeoCardInputs(
      siteName: 'Shop',
      logo: <int>[1, 2, 3],
      cacheDir: p.join(root.path, 'cards-cache'),
      heads: <String, ({String title, String? description})>{
        '/pricing': (title: 'Pricing | Shop', description: 'Plans.'),
      },
    );

void main() {
  late Directory root;

  setUpAll(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) {
      request.response.headers.contentType = ContentType.html;
      request.response
        ..write(_page)
        ..close();
    });
    browser = await puppeteer.launch(
      executablePath: await dvChromeExecutable(),
      args: dvChromeLaunchArgs,
    );
  });

  tearDownAll(() async {
    await browser.close();
    await server.close(force: true);
  });

  setUp(() {
    root = Directory.systemTemp.createTempSync('dartvel_seo_cards_');
    plan = <String, Object?>{'state': 'render', 'scheme': 'light', 'card': <String, Object?>{}};
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('a page gets a 1200 x 630 card drawn by the app, with the head\'s title, '
      'and the page is left at its size', () async {
    final Page page = await _open();
    final DVSeoCardOutcome outcome =
        await dvCaptureSeoCard(page, root.path, '/pricing', _inputs(root));
    expect(outcome, DVSeoCardOutcome.drawn);
    final List<Object?> shown = await page.evaluate<List<Object?>>('() => window.__shown');
    expect(shown, hasLength(1));
    final Map<Object?, Object?> told = shown.single! as Map<Object?, Object?>;
    expect(told['title'], 'Pricing | Shop');
    expect(told['siteName'], 'Shop');
    expect(told['hasShot'], isTrue, reason: 'the page photographed first');
    expect(told['hasLogo'], isTrue);
    expect(told['width'], 1200);
    expect(told['height'], 630);
    final List<int> card = File(dvSeoCardPathFor(root.path, '/pricing')).readAsBytesSync();
    expect(_jpegSize(card), (1200, 630));
    expect(card.length, lessThan(300 * 1024), reason: 'WhatsApp previews images under about 300 KB');
    final List<int> pixel = await _pixel(page, card, 600, 600);
    for (final (int channel, int expected) in <(int, int)>[(0, 0x10), (1, 0x20), (2, 0x30)]) {
      expect((pixel[channel] - expected).abs(), lessThan(8), reason: 'the picture is the card, not the page');
    }
    expect(page.viewport!.width, 1280);
    expect(await page.evaluate<String>('() => getComputedStyle(document.getElementById("card")).display'), 'none');
    await page.close();
  });

  test('the card goes into the web output under a hashed name, with its size', () async {
    final Page page = await _open();
    await dvCaptureSeoCard(page, root.path, '/pricing', _inputs(root));
    await page.close();
    final Directory web = Directory(p.join(root.path, 'build', 'web'))..createSync(recursive: true);
    final ({String image, int? width, int? height})? placed =
        dvPlaceSeoCard(root.path, web.path, '/pricing');
    expect(placed, isNotNull);
    expect(placed!.image, matches(RegExp(r'^/og/pricing\.[0-9a-f]{10}\.jpg$')));
    expect(placed.width, 1200);
    expect(placed.height, 630);
    expect(File(p.join(web.path, placed.image.substring(1))).existsSync(), isTrue);
  });

  test('an unchanged page reuses its card instead of drawing it again', () async {
    Page page = await _open();
    expect(await dvCaptureSeoCard(page, root.path, '/pricing', _inputs(root)), DVSeoCardOutcome.drawn);
    await page.close();
    page = await _open();
    expect(await dvCaptureSeoCard(page, root.path, '/pricing', _inputs(root)), DVSeoCardOutcome.reused);
    expect(await page.evaluate<List<Object?>>('() => window.__shown'), isEmpty);
    await page.close();
  });

  test('a card is drawn again when the app that draws it changes', () async {
    DVSeoCardInputs withApp(String app) => DVSeoCardInputs(
          siteName: 'Shop',
          appCode: app,
          cacheDir: p.join(root.path, 'cards-cache'),
          heads: _inputs(root).heads,
        );
    Page page = await _open();
    expect(await dvCaptureSeoCard(page, root.path, '/pricing', withApp('build-1')), DVSeoCardOutcome.drawn);
    await page.close();
    page = await _open();
    expect(await dvCaptureSeoCard(page, root.path, '/pricing', withApp('build-2')), DVSeoCardOutcome.drawn,
        reason: 'the template is the app\'s code; a new build of it may draw a different card');
    await page.close();
  });

  test('a card in the dark scheme is drawn dark, and the page is put back light', () async {
    plan = <String, Object?>{'state': 'render', 'scheme': 'dark', 'card': <String, Object?>{'scheme': 'dark'}};
    final Page page = await _open();
    await dvCaptureSeoCard(page, root.path, '/pricing', _inputs(root));
    final List<Object?> shown = await page.evaluate<List<Object?>>('() => window.__shown');
    expect((shown.single! as Map<Object?, Object?>)['scheme'], 'dark');
    expect(await page.evaluate<bool>("() => matchMedia('(prefers-color-scheme: dark)').matches"), isFalse);
    await page.close();
  });

  test('a page with its own picture: no card drawn, the picture in the head', () async {
    plan = <String, Object?>{'state': 'image', 'image': 'images/launch.png'};
    final Page page = await _open();
    expect(await dvCaptureSeoCard(page, root.path, '/pricing', _inputs(root)), DVSeoCardOutcome.image);
    expect(await page.evaluate<List<Object?>>('() => window.__shown'), isEmpty);
    await page.close();
    expect(File(dvSeoCardPathFor(root.path, '/pricing')).existsSync(), isFalse);
    final ({String image, int? width, int? height})? placed =
        dvPlaceSeoCard(root.path, p.join(root.path, 'web'), '/pricing');
    expect(placed!.image, 'images/launch.png');
    expect(placed.width, isNull, reason: 'the build does not know its size');
  });

  test('a page with its card off: nothing drawn, nothing placed (seo.image applies)', () async {
    plan = <String, Object?>{'state': 'off'};
    final Page page = await _open();
    expect(await dvCaptureSeoCard(page, root.path, '/pricing', _inputs(root)), DVSeoCardOutcome.off);
    await page.close();
    expect(dvPlaceSeoCard(root.path, p.join(root.path, 'web'), '/pricing'), isNull);
  });
}

/// A JPEG's width and height, from its start-of-frame marker.
(int, int) _jpegSize(List<int> bytes) {
  expect(bytes.sublist(0, 2), <int>[0xFF, 0xD8], reason: 'a JPEG');
  int at = 2;
  while (at + 9 < bytes.length) {
    if (bytes[at] != 0xFF) {
      at++;
      continue;
    }
    final int marker = bytes[at + 1];
    final int length = (bytes[at + 2] << 8) | bytes[at + 3];
    if (marker >= 0xC0 && marker <= 0xC3) {
      return ((bytes[at + 7] << 8) | bytes[at + 8], (bytes[at + 5] << 8) | bytes[at + 6]);
    }
    at += 2 + length;
  }
  fail('no start-of-frame marker');
}

/// The colour of [x], [y] in [jpeg], decoded by the browser.
Future<List<int>> _pixel(Page page, List<int> jpeg, int x, int y) async {
  final List<Object?> rgba = await page.evaluate<List<Object?>>(
    '''async (src, x, y) => {
      const image = new Image();
      image.src = src;
      await image.decode();
      const canvas = document.createElement('canvas');
      canvas.width = image.width;
      canvas.height = image.height;
      const context = canvas.getContext('2d');
      context.drawImage(image, 0, 0);
      return Array.from(context.getImageData(x, y, 1, 1).data);
    }''',
    args: <Object?>['data:image/jpeg;base64,${base64Encode(jpeg)}', x, y],
  );
  return rgba.cast<int>();
}
