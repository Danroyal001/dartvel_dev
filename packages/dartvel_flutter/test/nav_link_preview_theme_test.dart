// A link's preview card is drawn in the theme the link itself is drawn in
// (owner, 5 Dec 2026: on dorxtra.com the cards came up in the framework's
// default black and white instead of the site's navy).
//
// The card is inserted into the root overlay, which sits under MaterialApp's
// theme and above everything a page, a module or a project puts below it. So
// a theme applied anywhere under the MaterialApp -- a module's theme, a page's
// own Theme, the theme a project's root wraps its routes in -- never reached
// the card: its frame, its text and its address bar took the MaterialApp's
// colours, and those are the framework's defaults. The card now carries the
// link's own theme into the overlay, light and dark alike. What a card shows
// about another site (its title, its picture) is content; the card's chrome
// is always this app's.
import 'package:dartvel_core/dartvel.dart' show DVLinkPreviewData;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A navy theme nobody would get by accident: every role the card paints
/// with is set to a colour of its own.
ThemeData navy(Brightness brightness) {
  final bool dark = brightness == Brightness.dark;
  final ThemeData base = dartvelDefaultTheme(brightness, fontPackage: null);
  return base.copyWith(
    colorScheme: base.colorScheme.copyWith(
      surface: dark ? const Color(0xFF14214F) : const Color(0xFFFDFEFF),
      onSurface: dark ? const Color(0xFFF2F5FF) : const Color(0xFF13235B),
      onSurfaceVariant: dark ? const Color(0xFFB7C3E8) : const Color(0xFF4A5680),
      surfaceContainerHighest:
          dark ? const Color(0xFF1B2A60) : const Color(0xFFEAF0FC),
    ),
    canvasColor: dark ? const Color(0xFF14214F) : const Color(0xFFFDFEFF),
  );
}

Future<void> pump(
  WidgetTester tester,
  Widget subject, {
  required Brightness brightness,
}) async {
  final GoRouter router = GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        // The page's theme is below the MaterialApp, as a module's or a
        // project's is: the MaterialApp itself keeps the framework default.
        builder: (BuildContext context, GoRouterState state) => Theme(
          data: navy(brightness),
          child: Scaffold(body: SelectionArea(child: Center(child: subject))),
        ),
      ),
      GoRoute(
        path: '/services',
        builder: (BuildContext context, GoRouterState state) =>
            const Scaffold(body: Text('services page')),
      ),
    ],
  );
  DVNavigation.attach(router);
  addTearDown(DVNavigation.detach);
  await tester.pumpWidget(MaterialApp.router(
    theme: dartvelDefaultTheme(.light, fontPackage: null),
    darkTheme: dartvelDefaultTheme(.dark, fontPackage: null),
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    routerConfig: router,
  ));
  await tester.pump();
}

Future<void> rest(WidgetTester tester, String words) async {
  final TestGesture mouse =
      await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  await mouse.moveTo(tester.getCenter(find.text(words)));
  await tester.pump(dvLinkPreviewDelay + const Duration(milliseconds: 50));
  await tester.idle();
  await tester.pump();
  await tester.pump();
}

/// The colour the card's frame is really painted with.
Color frameColour(WidgetTester tester, Finder insideCard) {
  final Material frame = tester
      .widgetList<Material>(
        find.ancestor(of: insideCard, matching: find.byType(Material)),
      )
      .firstWhere((Material material) => material.elevation == 12);
  final BuildContext frameContext = tester.element(
    find.byWidget(frame),
  );
  return frame.color ?? Theme.of(frameContext).canvasColor;
}

/// The colour of the band under the card that names its address.
Color addressBand(WidgetTester tester, String address) {
  final Container band = tester
      .widgetList<Container>(
        find.ancestor(of: find.text(address), matching: find.byType(Container)),
      )
      .firstWhere((Container container) => container.color != null);
  return band.color!;
}

void main() {
  setUp(() {
    DVRoutePreviews.clear();
    DVLinkSummaries.reset();
    DVLinkSummaries.load = (String href) async => const DVLinkPreviewData(
          url: 'https://www.sigmadev.digital',
          title: 'SigmaDev Digital',
          description: 'Another site, with colours of its own.',
          siteName: 'SigmaDev',
        );
  });
  tearDown(() {
    DVRoutePreviews.clear();
    DVLinkSummaries.reset();
  });

  for (final Brightness brightness in Brightness.values) {
    final ThemeData expected = navy(brightness);

    testWidgets(
        'a card for another site is framed in this app\'s theme ($brightness)',
        (WidgetTester tester) async {
      await pump(
        tester,
        const DVNavLink.external('https://www.sigmadev.digital',
            child: DVText('Made by SigmaDev Digital')),
        brightness: brightness,
      );
      await rest(tester, 'Made by SigmaDev Digital');
      final Finder title = find.text('SigmaDev Digital');
      expect(title, findsOneWidget);
      // The destination's words are shown, in this app's ink and card.
      expect(frameColour(tester, title), expected.canvasColor);
      expect(
        addressBand(tester, 'https://www.sigmadev.digital'),
        expected.colorScheme.surfaceContainerHighest,
      );
      expect(
        Theme.of(tester.element(title)).colorScheme.onSurface,
        expected.colorScheme.onSurface,
      );
      final Text description =
          tester.widget<Text>(find.text('Another site, with colours of its own.'));
      expect(description.style?.color, expected.colorScheme.onSurfaceVariant);
    });

    testWidgets(
        'a card for a page on this site is framed in this app\'s theme ($brightness)',
        (WidgetTester tester) async {
      await pump(
        tester,
        const DVNavLink(to: DVRouteTarget('/services'), child: DVText('Services')),
        brightness: brightness,
      );
      await rest(tester, 'Services');
      final Finder address = find.textContaining('/services');
      expect(address, findsOneWidget);
      expect(frameColour(tester, address), expected.canvasColor);
    });

    testWidgets(
        'a page preview is built inside this app\'s theme ($brightness)',
        (WidgetTester tester) async {
      DVRoutePreviews.register(
        '/services',
        (BuildContext context) => Builder(
          builder: (BuildContext context) => ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            child: const Text('services preview'),
          ),
        ),
      );
      await pump(
        tester,
        const DVNavLink(to: DVRouteTarget('/services'), child: DVText('Services')),
        brightness: brightness,
      );
      await rest(tester, 'Services');
      final Finder preview = find.text('services preview');
      expect(preview, findsOneWidget);
      // The destination itself sees this app's theme...
      expect(
        Theme.of(tester.element(preview)).colorScheme.surface,
        expected.colorScheme.surface,
      );
      // ...and so do the card around it and the band with its address.
      expect(frameColour(tester, preview), expected.canvasColor);
      expect(addressBand(tester, '/services'),
          expected.colorScheme.surfaceContainerHighest);
    });
  }
}
