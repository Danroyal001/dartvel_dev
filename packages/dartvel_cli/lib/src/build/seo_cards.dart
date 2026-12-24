/// Link-preview cards, the build's side.
///
/// While the semantics capture has a route open in Chrome, [dvCaptureSeoCard]
/// asks the running app what the page's card is (`cardPlan`, from the same
/// merged SEO the tab's head comes from: `dartvel.seo.card` under the page's
/// `@DVPage(card:)`). For a card to draw it photographs the page at
/// 1280 x 800, hands the picture to the app, which draws the card over the
/// page in its own theme (`DVSeoCardView`), and photographs that at
/// 1200 x 630. [dvPlaceSeoCard] then puts the picture in the web output under
/// a content-hashed name, so a changed card is a new URL and an unfurler's
/// cache of the old one never shows.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' show Rectangle;

import 'package:crypto/crypto.dart';
import 'package:dartvel_core/dartvel.dart' show dvSeoCardHeight, dvSeoCardWidth;
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';

import 'semantics_capture.dart' show dvSemanticsPathFor;

/// Raised when the card template or what it is handed changes, so a cached
/// card from an older build is drawn again.
const int dvSeoCardVersion = 2;

/// The folder under the web root the cards are written to.
const String dvSeoCardFolder = 'og';

/// The JPEG quality cards are written at: sharp text, well under the 300 KB
/// WhatsApp previews.
const int dvSeoCardQuality = 88;

/// Where a route's card picture is written: beside its semantics tree.
String dvSeoCardPathFor(String projectRoot, String route) =>
    dvSemanticsPathFor(projectRoot, route).replaceFirst(RegExp(r'\.json$'), '.card.jpg');

/// Where what the app said about a route's card is written.
String dvSeoCardPlanPathFor(String projectRoot, String route) =>
    dvSemanticsPathFor(projectRoot, route).replaceFirst(RegExp(r'\.json$'), '.card.json');

/// What the build hands the app for each route's card.
class DVSeoCardInputs {
  const DVSeoCardInputs({
    required this.heads,
    required this.siteName,
    this.logo,
    this.cacheDir,
    this.appCode = '',
  });

  /// A hash of the app's code. The card is drawn by the app (its template, or
  /// the app's own builder), so a new build of it may draw a different card
  /// from the same inputs.
  final String appCode;

  /// Each route's title and description, as its head says them.
  final Map<String, ({String title, String? description})> heads;
  final String siteName;

  /// The app icon's bytes, for the logo beside the site name.
  final List<int>? logo;

  /// Cards drawn before, by the hash of everything that went into them.
  final String? cacheDir;

  /// What the cache key of a capture must carry so a changed card setting is
  /// a different key.
  /// [identity] without the app's code: what keys a route's capture, card
  /// included. The card is drawn in the route's own tab after its read, so
  /// the code that drew it is among the code files recorded for the route
  /// (capture_deps.dart), and only the routes whose code changed are read
  /// again. A kept card ([identity]) is still keyed by all of it.
  String get captureIdentity => jsonEncode(<String, Object?>{
        'version': dvSeoCardVersion,
        'siteName': siteName,
        'logo': logo == null ? null : sha256.convert(logo!).toString(),
      });

  String get identity => jsonEncode(<String, Object?>{
        'version': dvSeoCardVersion,
        'app': appCode,
        'siteName': siteName,
        'logo': logo == null ? null : sha256.convert(logo!).toString(),
      });
}

/// The app icon in [webRoot], the largest there is, for a card's logo.
List<int>? dvSeoCardLogo(String webRoot) {
  for (final String name in <String>[
    'icons/Icon-512.png',
    'icons/Icon-maskable-512.png',
    'icons/Icon-192.png',
    'favicon.png',
  ]) {
    final File file = File(p.join(webRoot, name));
    if (file.existsSync()) return file.readAsBytesSync();
  }
  return null;
}

const String _planScript = '''() => {
  const hook = globalThis.__dartvelCapture;
  return hook && typeof hook.cardPlan === "function" ? hook.cardPlan() : null;
}''';

const String _readyScript = '''() => {
  const hook = globalThis.__dartvelCapture;
  return !!(hook && hook.cardReady && hook.cardReady());
}''';

Future<void> _scheme(Page page, String scheme) =>
    page.devTools.client.send('Emulation.setEmulatedMedia', <String, Object?>{
      'features': <Map<String, String>>[
        <String, String>{'name': 'prefers-color-scheme', 'value': scheme},
        <String, String>{'name': 'prefers-reduced-motion', 'value': 'reduce'},
      ],
    });

/// What one card cost: whether it was drawn, reused from [DVSeoCardInputs.cacheDir],
/// or not needed (off, the page's own image, no hook).
enum DVSeoCardOutcome { drawn, reused, image, off, none }

/// The card for [route], open in [page]: asks the app, draws it when there is
/// one to draw, and writes the plan and the picture beside the route's
/// semantics tree. The page is left at the size and scheme it was found in.
Future<DVSeoCardOutcome> dvCaptureSeoCard(
  Page page,
  String projectRoot,
  String route,
  DVSeoCardInputs inputs, {
  Duration budget = const Duration(seconds: 8),
}) async {
  final File planFile = File(dvSeoCardPlanPathFor(projectRoot, route));
  final File cardFile = File(dvSeoCardPathFor(projectRoot, route));
  if (cardFile.existsSync()) cardFile.deleteSync();
  if (planFile.existsSync()) planFile.deleteSync();
  final Object? raw = await page.evaluate<Object?>(_planScript);
  if (raw is! String) return DVSeoCardOutcome.none;
  final Map<String, Object?> plan = (jsonDecode(raw) as Map<Object?, Object?>).cast<String, Object?>();
  planFile.parent.createSync(recursive: true);
  final String state = '${plan['state']}';
  if (state != 'render') {
    planFile.writeAsStringSync(jsonEncode(plan));
    return switch (state) {
      'image' => DVSeoCardOutcome.image,
      'off' => DVSeoCardOutcome.off,
      _ => DVSeoCardOutcome.none,
    };
  }

  final DeviceViewport back = page.viewport ?? const DeviceViewport(width: 1280, height: 1024);
  final ({String title, String? description})? head = inputs.heads[route];
  // The page as a visitor on a laptop first sees it: the top 1280 x 800.
  final List<int> shot = await page.screenshot(
    format: ScreenshotFormat.jpeg,
    quality: 88,
    clip: const Rectangle<num>(0, 0, 1280, 800),
  );
  final String key = sha256.convert(utf8.encode(jsonEncode(<String, Object?>{
    'identity': inputs.identity,
    'plan': plan,
    'title': head?.title,
    'description': head?.description,
    'shot': sha256.convert(shot).toString(),
  }))).toString();
  final File? cached = inputs.cacheDir == null ? null : File(p.join(inputs.cacheDir!, '$key.jpg'));
  if (cached != null && cached.existsSync()) {
    cached.copySync(cardFile.path);
    planFile.writeAsStringSync(jsonEncode(<String, Object?>{...plan, 'key': key}));
    return DVSeoCardOutcome.reused;
  }

  final String scheme = '${plan['scheme'] ?? 'light'}';
  try {
    if (scheme != 'light') await _scheme(page, scheme);
    await page.setViewport(const DeviceViewport(width: dvSeoCardWidth, height: dvSeoCardHeight));
    await page.evaluate<Object?>(
      '(input) => globalThis.__dartvelCapture.cardShow(input)',
      args: <Object?>[
        jsonEncode(<String, Object?>{
          'title': head?.title,
          'description': head?.description,
          'siteName': inputs.siteName,
          'screenshot': base64Encode(shot),
          if (inputs.logo != null) 'logo': base64Encode(inputs.logo!),
        }),
      ],
    );
    final DateTime deadline = DateTime.now().add(budget);
    bool ready = false;
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (await page.evaluate<bool>(_readyScript)) {
        ready = true;
        break;
      }
    }
    if (!ready) {
      planFile.writeAsStringSync(jsonEncode(<String, Object?>{'state': 'none', 'reason': 'card not drawn in time'}));
      return DVSeoCardOutcome.none;
    }
    // JPEG: a card is mostly a photograph of a page, and WhatsApp shows no
    // preview for an image over about 300 KB; a PNG of one is that size.
    final List<int> card = await page.screenshot(
      format: ScreenshotFormat.jpeg,
      quality: dvSeoCardQuality,
      clip: const Rectangle<num>(0, 0, dvSeoCardWidth, dvSeoCardHeight),
    );
    cardFile.writeAsBytesSync(card);
    if (cached != null) {
      cached.parent.createSync(recursive: true);
      cardFile.copySync(cached.path);
    }
    planFile.writeAsStringSync(jsonEncode(<String, Object?>{...plan, 'key': key}));
    return DVSeoCardOutcome.drawn;
  } finally {
    await page.evaluate<Object?>(
        '() => { const h = globalThis.__dartvelCapture; if (h && h.cardHide) h.cardHide(); }');
    if (scheme != 'light') await _scheme(page, 'light');
    await page.setViewport(back);
  }
}

/// [route]'s link-preview picture for its head, from what the capture wrote:
/// the page's own image, or its card copied into [webRoot] under
/// `og/<route>.<hash>.jpg` with its size. Null when the page has neither (its
/// card is off, or nothing was captured): the app's `seo.image` applies.
({String image, int? width, int? height})? dvPlaceSeoCard(
    String projectRoot, String webRoot, String route) {
  final File planFile = File(dvSeoCardPlanPathFor(projectRoot, route));
  if (!planFile.existsSync()) return null;
  final Object? plan;
  try {
    plan = jsonDecode(planFile.readAsStringSync());
  } on FormatException {
    return null;
  }
  if (plan is! Map) return null;
  switch (plan['state']) {
    case 'image':
      final Object? image = plan['image'];
      return image is String && image.isNotEmpty ? (image: image, width: null, height: null) : null;
    case 'render':
      final File card = File(dvSeoCardPathFor(projectRoot, route));
      if (!card.existsSync()) return null;
      final List<int> bytes = card.readAsBytesSync();
      final String hash = sha256.convert(bytes).toString().substring(0, 10);
      final String trimmed = route.replaceAll(RegExp(r'^/+|/+$'), '');
      final String slug = trimmed.isEmpty
          ? 'home'
          : trimmed.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-');
      final String relative = '/$dvSeoCardFolder/$slug.$hash.jpg';
      final File target = File(p.join(webRoot, relative.substring(1)));
      if (!target.existsSync()) {
        target.parent.createSync(recursive: true);
        target.writeAsBytesSync(bytes);
      }
      return (image: relative, width: dvSeoCardWidth, height: dvSeoCardHeight);
  }
  return null;
}

/// A hash of the app's code in [webRoot] (`main.dart.js`, `.wasm`, `.mjs`),
/// for [DVSeoCardInputs.appCode].
String dvSeoCardAppCode(String webRoot) {
  final Directory web = Directory(webRoot);
  if (!web.existsSync()) return '';
  final List<File> code = <File>[
    for (final FileSystemEntity entity in web.listSync())
      if (entity is File && p.basename(entity.path).startsWith('main.dart')) entity,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
  final List<int> bytes = <int>[];
  for (final File file in code) {
    bytes
      ..addAll(utf8.encode(p.basename(file.path)))
      ..addAll(sha256.convert(file.readAsBytesSync()).bytes);
  }
  return sha256.convert(bytes).toString();
}
