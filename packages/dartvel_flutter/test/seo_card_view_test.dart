// The link-preview card the build draws for each page, from the Flutter side:
// how a page's card settings merge with the app's (the same SeoProps merge
// every SEO field goes through), how the built-in template sets a headline,
// and the three levels an app customises it at.
//
// To look at the cards themselves:
//
//   DV_CARD_SHOTS=1 flutter test test/seo_card_view_test.dart
//
// writes them into build/seo_cards/.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/seo/seo_card_view.dart' show dvOneLine;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final bool _shots = Platform.environment['DV_CARD_SHOTS'] == '1';

Future<void> _loadManrope() async {
  final FontLoader loader = FontLoader('packages/dartvel_flutter/Manrope');
  loader.addFont(Future<ByteData>.value(ByteData.sublistView(
      File('assets/fonts/Manrope.ttf').readAsBytesSync())));
  await loader.load();
  final FontLoader plain = FontLoader('Manrope');
  plain.addFont(Future<ByteData>.value(ByteData.sublistView(
      File('assets/fonts/Manrope.ttf').readAsBytesSync())));
  await plain.load();
}

/// A flat picture standing in for a page screenshot: a header bar and a few
/// blocks, so a card's frame and shadow can be seen.
Future<Uint8List> _fakeShot(WidgetTester tester) async {
  late Uint8List bytes;
  await tester.runAsync(() async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 1280, 800), Paint()..color = const Color(0xFFF6F7FB));
    canvas.drawRect(const Rect.fromLTWH(0, 0, 1280, 64), Paint()..color = const Color(0xFF1B2140));
    canvas.drawRRect(RRect.fromLTRBR(96, 140, 760, 220, const Radius.circular(8)), Paint()..color = const Color(0xFF1B2140));
    canvas.drawRRect(RRect.fromLTRBR(96, 250, 640, 280, const Radius.circular(6)), Paint()..color = const Color(0xFF9AA3B8));
    canvas.drawRRect(RRect.fromLTRBR(96, 330, 300, 384, const Radius.circular(10)), Paint()..color = const Color(0xFF4F6BFF));
    canvas.drawRRect(RRect.fromLTRBR(820, 140, 1184, 560, const Radius.circular(16)), Paint()..color = const Color(0xFFE2E6F2));
    final ui.Image image = await recorder.endRecording().toImage(1280, 800);
    final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
    bytes = data!.buffer.asUint8List();
  });
  return bytes;
}

Future<void> _pump(WidgetTester tester, DVSeoCardContent content,
    {ThemeData? theme}) async {
  tester.view.physicalSize = const Size(1200, 630);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme ?? dartvelDefaultTheme(Brightness.light),
    home: RepaintBoundary(
      key: const ValueKey<String>('card'),
      child: DVSeoCardView(content: content),
    ),
  ));
  // Decoding the pictures happens off the fake clock.
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await tester.pump();
  await tester.pump();
}

Future<void> _save(WidgetTester tester, String name) async {
  if (!_shots) return;
  final RenderRepaintBoundary boundary = tester
      .renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey<String>('card')));
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: 1);
    final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/seo_cards/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_loadManrope);

  group('SeoProps.merge carries the card field by field', () {
    test('a page value wins, an unset one is the app\'s', () {
      const SeoProps app = SeoProps(
        title: 'Shop',
        card: DVSeoCard(eyebrow: 'Shop', accent: 0xFF112233, layout: DVSeoCardLayout.text),
      );
      final SeoProps merged = app.merge(const SeoProps(
        card: DVSeoCard(eyebrow: 'Pricing'),
      ));
      expect(merged.card!.eyebrow, 'Pricing');
      expect(merged.card!.accent, 0xFF112233);
      expect(merged.card!.layout, DVSeoCardLayout.text);
    });

    test('a page with no card keeps the app\'s; an app with none takes the page\'s', () {
      const SeoProps app = SeoProps(card: DVSeoCard(eyebrow: 'Shop'));
      expect(app.merge(const SeoProps(title: 'x')).card!.eyebrow, 'Shop');
      expect(const SeoProps().merge(const SeoProps(card: DVSeoCard(eyebrow: 'P'))).card!.eyebrow, 'P');
      expect(const SeoProps().merge(const SeoProps()).card, isNull);
    });
  });

  group('DVSeoCardContent.resolve', () {
    test('headline and subline come from the title and description by default', () {
      final DVSeoCardContent content = DVSeoCardContent.resolve(
        title: 'Shop: fresh bread delivered before breakfast',
        description: 'Order by 9pm. We bake overnight.',
        siteName: 'Shop',
      );
      expect(content.headline, 'Fresh bread delivered before breakfast');
      expect(content.subline, 'Order by 9pm.');
      expect(content.card.isEnabled, isTrue);
    });

    test('a title of a word or two becomes the eyebrow, and the description says what the page is', () {
      final DVSeoCardContent content = DVSeoCardContent.resolve(
        title: 'Dartvel Cloud',
        description: 'Upload your Dartvel web app and we build and run it. '
            'Cloud builds it and runs it.',
        siteName: 'Dartvel',
      );
      expect(content.eyebrow, 'Dartvel Cloud');
      expect(content.headline, 'Upload your Dartvel web app and we build and run it.');
      expect(content.subline, 'Cloud builds it and runs it.');
    });

    test('a promoted sentence with a colon is split there: the point, then the detail', () {
      final DVSeoCardContent content = DVSeoCardContent.resolve(
        title: 'Dartvel Cloud',
        description: 'Host your Dartvel web app on Dartvel Cloud: built from your upload or GitHub, '
            'served at its own address. Plans from \$45 a month.',
        siteName: 'Dartvel',
      );
      expect(content.eyebrow, 'Dartvel Cloud');
      expect(content.headline, 'Host your Dartvel web app on Dartvel Cloud');
      expect(content.subline, 'Built from your upload or GitHub, served at its own address.');
    });

    test('a page that sets its own headline or eyebrow keeps it', () {
      final DVSeoCardContent content = DVSeoCardContent.resolve(
        title: 'Pricing',
        description: 'Free to start. Pay when you ship.',
        siteName: 'Shop',
        card: const DVSeoCard(eyebrow: 'Plans'),
      );
      expect(content.eyebrow, 'Plans');
      expect(content.headline, 'Pricing');
      expect(content.subline, 'Free to start.');
    });

    test('a card value wins over the derived one; unset falls back', () {
      final DVSeoCardContent content = DVSeoCardContent.resolve(
        title: 'Pricing — Shop',
        description: 'Plans for every bakery.',
        siteName: 'Shop',
        card: const DVSeoCard(headline: 'Bread, by subscription'),
      );
      expect(content.headline, 'Bread, by subscription');
      expect(content.subline, 'Plans for every bakery.');
    });
  });

  group('the subline', () {
    const TextStyle style = TextStyle(fontFamily: 'Manrope', fontSize: 24);

    test('a subline too long for its line ends at a clause, not mid-phrase', () {
      expect(
          dvOneLine(
              'Pages, data models and backend functions in one Dart project, with AI, sign-in and a database',
              style,
              720),
          'Pages, data models and backend functions in one Dart project');
    });

    test('with no clause that fits, it ends at a word with an ellipsis', () {
      final String line = dvOneLine(
          'dartvel build web fails when a screen reader would meet an unnamed button', style, 560);
      expect(line, endsWith('…'));
      expect(line, startsWith('dartvel build web fails'));
    });

    test('the subline does not repeat the headline', () {
      final DVSeoCardContent content = DVSeoCardContent.resolve(
        title: 'Dartvel: the AI-native, full-stack platform for Dart and Flutter',
        description: 'Dartvel is the AI-native, full-stack platform for Dart and Flutter: '
            'pages, data models and backend functions in one Dart project.',
        siteName: 'Dartvel',
      );
      expect(content.subline, 'Pages, data models and backend functions in one Dart project.');
    });
  });

  group('dvFitHeadline', () {
    const TextStyle style = TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w800, height: 1.08);

    test('a short title is set at the largest size', () {
      final DVHeadlineFit fit = dvFitHeadline('Pricing', style,
          maxWidth: 540, maxHeight: 300, maxSize: 68, maxLines: 3);
      expect(fit.fontSize, 68);
      expect(fit.lines, 1);
    });

    test('a long title shrinks to fit, never breaking a word', () {
      const String long =
          'The AI-native, full-stack platform for Dart and Flutter developers '
          'who want one project for every screen';
      final DVHeadlineFit fit = dvFitHeadline(long, style,
          maxWidth: 540, maxHeight: 300, maxSize: 68, maxLines: 4);
      expect(fit.fontSize, lessThan(68));
      expect(fit.fontSize, greaterThanOrEqualTo(36));
      expect(fit.lines, lessThanOrEqualTo(4));
      expect(fit.height, lessThanOrEqualTo(300));
      // Every word is narrower than the box at that size.
      for (final String word in long.split(' ')) {
        final TextPainter painter = TextPainter(
          text: TextSpan(text: word, style: style.copyWith(fontSize: fit.fontSize)),
          textDirection: TextDirection.ltr,
        )..layout();
        expect(painter.width, lessThanOrEqualTo(540), reason: word);
      }
    });

    test('lines are balanced: the box narrows while the line count holds', () {
      final DVHeadlineFit fit = dvFitHeadline(
          'Game-ready 3D from a prompt or a picture', style,
          maxWidth: 540, maxHeight: 300, maxSize: 68, maxLines: 3);
      final int unbalanced = (TextPainter(
        text: TextSpan(text: 'Game-ready 3D from a prompt or a picture',
            style: style.copyWith(fontSize: fit.fontSize)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 540)).computeLineMetrics().length;
      expect(unbalanced, greaterThan(1));
      expect(fit.lines, unbalanced);
      expect(fit.width, lessThan(540));
      final TextPainter at = TextPainter(
        text: TextSpan(text: 'Game-ready 3D from a prompt or a picture',
            style: style.copyWith(fontSize: fit.fontSize)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: fit.width);
      expect(at.computeLineMetrics().length, unbalanced);
      final List<ui.LineMetrics> lines = at.computeLineMetrics();
      // Neither line is a lonely word under a full one.
      expect(lines.last.width / lines.first.width, greaterThan(0.6));
    });
  });

  group('the built-in template', () {
    testWidgets('screenshot layout: logo row, headline, subline, picture', (WidgetTester tester) async {
      final Uint8List shot = await _fakeShot(tester);
      await _pump(
        tester,
        DVSeoCardContent.resolve(
          title: 'Dartvel: the AI-native, full-stack platform for Dart and Flutter',
          description: 'Pages, data models and backend functions in one Dart project. Dartvel generates the rest.',
          siteName: 'Dartvel',
          screenshot: MemoryImage(shot),
        ),
      );
      expect(find.text('Dartvel'), findsOneWidget);
      expect(find.text('The AI-native, full-stack platform for Dart and Flutter'), findsOneWidget);
      expect(find.textContaining('Pages, data models'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('dv-seo-card-picture')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _save(tester, 'screenshot-light');
    });

    testWidgets('dark theme, full-bleed, eyebrow, colours from the app settings', (WidgetTester tester) async {
      final Uint8List shot = await _fakeShot(tester);
      await _pump(
        tester,
        DVSeoCardContent.resolve(
          title: 'Pricing — Dartvel',
          description: 'Free to start. Pay when you ship.',
          siteName: 'Dartvel',
          screenshot: MemoryImage(shot),
          card: const DVSeoCard(layout: DVSeoCardLayout.fullBleed, eyebrow: 'Pricing', accent: 0xFF7C5CFF),
        ),
        theme: dartvelDefaultTheme(Brightness.dark),
      );
      expect(find.text('PRICING'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _save(tester, 'fullbleed-dark');
    });

    testWidgets('text layout draws no picture, even with a screenshot', (WidgetTester tester) async {
      final Uint8List shot = await _fakeShot(tester);
      await _pump(
        tester,
        DVSeoCardContent.resolve(
          title: 'Docs — Dartvel',
          description: 'Everything a Dartvel app can do, with code you can copy.',
          siteName: 'Dartvel',
          screenshot: MemoryImage(shot),
          card: const DVSeoCard(layout: DVSeoCardLayout.text, background: 0xFF0B1020, foreground: 0xFFFFFFFF),
        ),
      );
      expect(find.byKey(const ValueKey<String>('dv-seo-card-picture')), findsNothing);
      final ColoredBox background = tester.widget<ColoredBox>(find.byKey(const ValueKey<String>('dv-seo-card-background')));
      expect(background.color, const Color(0xFF0B1020));
      await _save(tester, 'text-custom-colours');
    });

    testWidgets('a long title still fits the card', (WidgetTester tester) async {
      final Uint8List shot = await _fakeShot(tester);
      await _pump(
        tester,
        DVSeoCardContent.resolve(
          title: 'How we cut a Flutter web app\'s first load from nine seconds to under one on a cheap Android phone over 3G',
          description: 'A field report.',
          siteName: 'SigmaDev',
          screenshot: MemoryImage(shot),
        ),
      );
      expect(tester.takeException(), isNull, reason: 'no overflow');
      await _save(tester, 'long-title');
    });
  });

  group('a card drawn by the app\'s own widget', () {
    testWidgets('the card\'s builder wins over the template', (WidgetTester tester) async {
      await _pump(
        tester,
        DVSeoCardContent.resolve(
          title: 'Launch',
          siteName: 'Shop',
          card: const DVSeoCard(builder: _launchCard),
        ),
      );
      expect(find.text('LAUNCH WEEK: Launch'), findsOneWidget);
    });

    testWidgets('the app-wide template draws every card without a builder of its own', (WidgetTester tester) async {
      DVSeoCardView.template = _appCard;
      addTearDown(() => DVSeoCardView.template = null);
      await _pump(tester, DVSeoCardContent.resolve(title: 'About', siteName: 'Shop'));
      expect(find.text('Shop / About'), findsOneWidget);
      // A page's builder still wins over the app's.
      await _pump(tester, DVSeoCardContent.resolve(title: 'Launch', siteName: 'Shop', card: const DVSeoCard(builder: _launchCard)));
      expect(find.text('LAUNCH WEEK: Launch'), findsOneWidget);
    });
  });
}

Widget _launchCard(BuildContext context, DVSeoCardContent card) =>
    ColoredBox(color: const Color(0xFF000000), child: Center(child: Text('LAUNCH WEEK: ${card.headline}')));

Widget _appCard(BuildContext context, DVSeoCardContent card) =>
    Center(child: Text('${card.siteName} / ${card.headline}'));

void _oneLineTests() {}
