// What the build's capture is told about the page on screen, and the card it
// asks the running app to draw over it. The plan comes from the same merged
// SeoProps DartvelSeo applies to the tab, so the card and the head agree.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/seo/seo_card_view.dart'
    show DVSeoCardPage, dvSeoCardHide, dvSeoCardPlan, dvSeoCardShow;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    DVSeoCardPage.current = null;
    dvSeoCardHide();
  });

  group('dvSeoCardPlan', () {
    test('a page that applies no SEO of its own (sign-in, the sitemap) still gets a card, in the app\'s settings', () {
      expect(dvSeoCardPlan()['state'], 'render');
      DVSeoCardPage.appDefaults = const DVSeoCard(eyebrow: 'Shop');
      addTearDown(() => DVSeoCardPage.appDefaults = null);
      expect((dvSeoCardPlan()['card']! as Map<Object?, Object?>)['eyebrow'], 'Shop');
      DVSeoCardPage.appDefaults = const DVSeoCard(enabled: false);
      expect(dvSeoCardPlan()['state'], 'off');
    });

    test('a page turning its card off is off, whatever the app says', () {
      final SeoProps merged = const SeoProps(card: DVSeoCard(enabled: true))
          .merge(const SeoProps(card: DVSeoCard(enabled: false)));
      expect(dvSeoCardPlan(DVSeoCardPage(card: merged.card))['state'], 'off');
    });

    test('the app turning cards off is off unless the page turns its own on', () {
      const SeoProps app = SeoProps(card: DVSeoCard(enabled: false));
      expect(dvSeoCardPlan(DVSeoCardPage(card: app.merge(const SeoProps()).card))['state'], 'off');
      expect(
          dvSeoCardPlan(DVSeoCardPage(
                  card: app.merge(const SeoProps(card: DVSeoCard(enabled: true))).card))['state'],
          'render');
    });

    test('a picture the page set wins over a drawn card', () {
      final Map<String, Object?> plan =
          dvSeoCardPlan(const DVSeoCardPage(pageImage: 'images/launch.png'));
      expect(plan, <String, Object?>{'state': 'image', 'image': 'images/launch.png'});
    });

    test('otherwise a card, in the merged settings and scheme', () {
      final SeoProps merged = const SeoProps(
        title: 'Shop',
        card: DVSeoCard(scheme: DVSeoCardScheme.dark, eyebrow: 'Shop', accent: 0xFF112233),
      ).merge(const SeoProps(title: 'Pricing', card: DVSeoCard(eyebrow: 'Pricing')));
      final Map<String, Object?> plan = dvSeoCardPlan(
          DVSeoCardPage(title: merged.title, card: merged.card));
      expect(plan['state'], 'render');
      expect(plan['scheme'], 'dark');
      expect(plan['title'], 'Pricing');
      expect(plan['card'], <String, Object?>{
        'scheme': 'dark',
        'eyebrow': 'Pricing',
        'accent': 0xFF112233,
      });
    });

    test('a card with nothing set is drawn light', () {
      expect(dvSeoCardPlan(const DVSeoCardPage(title: 'x'))['scheme'], 'light');
    });
  });

  testWidgets('dvSeoCardShow draws the page\'s card over the app, in the app\'s theme, and dvSeoCardHide takes it down',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 630);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final GoRouter router = GoRouter(routes: <RouteBase>[
      GoRoute(path: '/', builder: (BuildContext context, GoRouterState state) => const Text('the page')),
    ]);
    await tester.pumpWidget(MaterialApp.router(
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal)),
      routerConfig: router,
    ));
    DVSeoCardPage.current = const DVSeoCardPage(
      title: 'Ignored: the build passes the head title',
      siteName: 'Shop',
      card: DVSeoCard(eyebrow: 'Fresh'),
    );
    dvSeoCardShow(router, jsonEncode(<String, Object?>{
      'title': 'Shop: bread before breakfast',
      'description': 'Order by nine. We bake overnight.',
    }));
    await tester.pump();
    expect(find.text('Bread before breakfast'), findsOneWidget);
    expect(find.text('FRESH'), findsOneWidget);
    expect(find.text('Order by nine.'), findsOneWidget);
    final BuildContext context = tester.element(find.byType(DVSeoCardView));
    expect(Theme.of(context).colorScheme.primary,
        ColorScheme.fromSeed(seedColor: Colors.teal).primary,
        reason: 'the card is drawn inside the app, in its theme');
    dvSeoCardHide();
    await tester.pump();
    expect(find.byType(DVSeoCardView), findsNothing);
    expect(find.text('the page'), findsOneWidget);
  });
}
