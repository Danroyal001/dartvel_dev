import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  group('DVSeoCard.merge', () {
    const DVSeoCard global = DVSeoCard(
      layout: DVSeoCardLayout.screenshot,
      eyebrow: 'Open source',
      background: 0xFF0B1020,
      accent: 0xFF5B8CFF,
      headlineSize: 64,
    );

    test('a value the page sets wins over the global one, field by field', () {
      final DVSeoCard merged = global.merge(const DVSeoCard(
        eyebrow: 'Pricing',
        background: 0xFFFFFFFF,
      ));
      expect(merged.eyebrow, 'Pricing');
      expect(merged.background, 0xFFFFFFFF);
      // Left unset by the page: the global value.
      expect(merged.layout, DVSeoCardLayout.screenshot);
      expect(merged.accent, 0xFF5B8CFF);
      expect(merged.headlineSize, 64);
    });

    test('unset everywhere stays null, so the built-in default applies', () {
      final DVSeoCard merged = global.merge(const DVSeoCard());
      expect(merged.headline, isNull);
      expect(merged.foreground, isNull);
      expect(merged.font, isNull);
      expect(merged.enabled, isNull);
      expect(merged.isEnabled, isTrue, reason: 'cards are on by default');
    });

    test('a page can turn its card off while the app keeps them on', () {
      final DVSeoCard merged =
          const DVSeoCard(enabled: true).merge(const DVSeoCard(enabled: false));
      expect(merged.isEnabled, isFalse);
    });

    test('merging null is the card itself', () {
      expect(global.merge(null).eyebrow, 'Open source');
    });
  });

  group('DVSeoCard.fromConfig (dartvel.seo.card)', () {
    test('absent is null: nothing global, the defaults apply', () {
      expect(DVSeoCard.fromConfig(null), isNull);
    });

    test('false turns cards off for the whole app, true keeps the defaults', () {
      expect(DVSeoCard.fromConfig(false)!.isEnabled, isFalse);
      expect(DVSeoCard.fromConfig(true)!.isEnabled, isTrue);
    });

    test('reads every field, colours as hex', () {
      final DVSeoCard card = DVSeoCard.fromConfig(<String, Object?>{
        'layout': 'fullBleed',
        'scheme': 'dark',
        'headline': 'Ship Flutter apps',
        'subline': 'One project',
        'eyebrow': 'New',
        'image': 'images/cover.png',
        'logo': 'icons/logo.png',
        'background': '#0B1020',
        'foreground': '#fff',
        'accent': '#5B8CFFCC',
        'font': 'Manrope',
        'headlineSize': 60,
        'padding': 48,
      })!;
      expect(card.layout, DVSeoCardLayout.fullBleed);
      expect(card.scheme, DVSeoCardScheme.dark);
      expect(card.headline, 'Ship Flutter apps');
      expect(card.subline, 'One project');
      expect(card.eyebrow, 'New');
      expect(card.image, 'images/cover.png');
      expect(card.logo, 'icons/logo.png');
      expect(card.background, 0xFF0B1020);
      expect(card.foreground, 0xFFFFFFFF);
      expect(card.accent, 0xCC5B8CFF);
      expect(card.font, 'Manrope');
      expect(card.headlineSize, 60);
      expect(card.padding, 48);
    });

    test('a misspelt key or a bad value stops the build rather than being ignored', () {
      expect(() => DVSeoCard.fromConfig(<String, Object?>{'headlin': 'x'}),
          throwsArgumentError);
      expect(() => DVSeoCard.fromConfig(<String, Object?>{'background': 'blue'}),
          throwsArgumentError);
      expect(() => DVSeoCard.fromConfig(<String, Object?>{'layout': 'grid'}),
          throwsArgumentError);
      expect(() => DVSeoCard.fromConfig('yes'), throwsArgumentError);
    });

    test('round-trips through JSON (what the capture hands the app)', () {
      const DVSeoCard card = DVSeoCard(
          layout: DVSeoCardLayout.text, eyebrow: 'Docs', accent: 0xFF112233);
      final DVSeoCard back = DVSeoCard.fromJson(card.toJson());
      expect(back.layout, DVSeoCardLayout.text);
      expect(back.eyebrow, 'Docs');
      expect(back.accent, 0xFF112233);
    });

    test('dartSource is a const expression the generator can write', () {
      expect(
        DVSeoCard.fromConfig(<String, Object?>{
          'eyebrow': "It's new",
          'background': '#000000',
          'layout': 'text',
        })!
            .dartSource,
        "DVSeoCard(layout: DVSeoCardLayout.text, eyebrow: 'It\\'s new', "
        'background: 0xff000000)',
      );
    });
  });

  group('dvSeoCardHeadline', () {
    test('drops the site name the card already shows top-left', () {
      expect(
          dvSeoCardHeadline(
              'Dartvel: the AI-native, full-stack platform for Dart and Flutter',
              'Dartvel'),
          'The AI-native, full-stack platform for Dart and Flutter');
      expect(dvSeoCardHeadline('Pricing — Dartvel', 'Dartvel'), 'Pricing');
      expect(dvSeoCardHeadline('Pricing | Dartvel', 'Dartvel'), 'Pricing');
      expect(dvSeoCardHeadline('Dartvel - Docs', 'Dartvel'), 'Docs');
    });

    test('keeps a title that is only the site name, or does not contain it', () {
      expect(dvSeoCardHeadline('Dartvel', 'Dartvel'), 'Dartvel');
      expect(dvSeoCardHeadline('Build apps faster', 'Dartvel'),
          'Build apps faster');
      // The name in the middle is part of the sentence.
      expect(dvSeoCardHeadline('Why Dartvel beats a stack of tools', 'Dartvel'),
          'Why Dartvel beats a stack of tools');
    });
  });

  group('dvSeoCardSubline', () {
    test('the first sentence of the description', () {
      expect(
          dvSeoCardSubline(
              'Pages, data models and backend functions in one Dart project. '
              'Dartvel generates the rest.'),
          'Pages, data models and backend functions in one Dart project.');
    });

    test('null or empty is null', () {
      expect(dvSeoCardSubline(null), isNull);
      expect(dvSeoCardSubline('  '), isNull);
    });

    test('skips the part that only repeats the headline', () {
      expect(
          dvSeoCardSubline(
              'Dartvel is the AI-native, full-stack platform for Dart and Flutter: '
              'pages, data models and backend functions in one Dart project.',
              headline: 'The AI-native, full-stack platform for Dart and Flutter'),
          'Pages, data models and backend functions in one Dart project.');
      expect(
          dvSeoCardSubline('Plans for every team. Cancel any time.',
              headline: 'Plans for every team'),
          'Cancel any time.');
      // Nothing else to say: the description as it is.
      expect(dvSeoCardSubline('Pricing', headline: 'Pricing'), 'Pricing');
    });

    test('a decimal point or e.g. is not a sentence end', () {
      expect(dvSeoCardSubline('Version 3.47 ships today. More soon.'),
          'Version 3.47 ships today.');
    });
  });

  group('card image tags', () {
    test('width, height and alt go with a card image', () {
      final String head = dvSeoHead(
        title: 'Pricing',
        siteUrl: 'https://example.com/pricing',
        image: 'https://example.com/og/pricing.0123456789.png',
        imageWidth: 1200,
        imageHeight: 630,
        imageAlt: 'Pricing',
      );
      expect(head, contains('<meta property="og:image:width" content="1200">'));
      expect(head, contains('<meta property="og:image:height" content="630">'));
      expect(head, contains('<meta property="og:image:alt" content="Pricing">'));
      expect(head, contains('<meta name="twitter:image:alt" content="Pricing">'));
      expect(head, contains('<meta name="twitter:card" content="summary_large_image">'));
    });

    test('a route page carries its card size through its manifest', () {
      const DVRoutePage page = DVRoutePage(
        route: '/pricing',
        title: 'Pricing',
        siteUrl: 'https://example.com',
        image: 'og/pricing.0123456789.png',
        imageWidth: 1200,
        imageHeight: 630,
      );
      final DVRoutePage back = DVRoutePage.fromJson(page.toJson());
      expect(back.imageWidth, 1200);
      expect(back.imageHeight, 630);
      final String html = dvRenderRoutePage(
          '<html><head></head><body></body></html>', back,
          minify: false);
      expect(html,
          contains('content="https://example.com/og/pricing.0123456789.png"'));
      expect(html, contains('og:image:width" content="1200"'));
      expect(html, contains('og:image:alt" content="Pricing"'));
      // A pattern route keeps the card's size.
      expect(back.at('/pricing/annual').imageWidth, 1200);
    });

    test("a record's own image wins over the card, without the card's size", () {
      const DVRoutePage route = DVRoutePage(
        route: '/articles/:slug',
        title: 'Articles',
        siteUrl: 'https://example.com',
        image: 'og/articles.0123456789.png',
        imageWidth: 1200,
        imageHeight: 630,
      );
      final String withCover = dvRenderPage(
        shell: '<html><head></head><body></body></html>',
        path: '/articles/hello',
        data: const DVPageData(title: 'Hello', image: 'https://cdn.example.com/cover.jpg'),
        route: route,
        minify: false,
      );
      expect(withCover, contains('og:image" content="https://cdn.example.com/cover.jpg"'));
      expect(withCover, isNot(contains('og:image:width')));
      final String withoutCover = dvRenderPage(
        shell: '<html><head></head><body></body></html>',
        path: '/articles/hello',
        data: const DVPageData(title: 'Hello'),
        route: route,
        minify: false,
      );
      expect(withoutCover, contains('og/articles.0123456789.png'));
      expect(withoutCover, contains('og:image:width" content="1200"'));
    });

    test('no size, no size tags', () {
      final String head = dvSeoHead(
          title: 'x', image: 'https://example.com/icon.png');
      expect(head, isNot(contains('og:image:width')));
    });
  });
}
