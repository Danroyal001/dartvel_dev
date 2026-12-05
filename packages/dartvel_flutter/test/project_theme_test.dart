// A project's own theme, declared once (`dartvel.theme` in pubspec.yaml), is
// the theme every surface the framework draws for it is painted in: pages,
// link preview cards, menus, tooltips, dialogs, Studio.
//
// Before it a project that painted its pages from its own palette left
// Flutter's theme at the framework default, so everything the framework drew
// for it -- the preview cards on dorxtra.com (owner, 5 Dec 2026) -- came up
// in Dartvel's default black and white instead of the project's colours.
import 'package:dartvel_core/dartvel.dart' show DVLinkPreviewData;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const DVThemeColors navyLight = DVThemeColors(
  background: Color(0xFFF6F8FE),
  surface: Color(0xFFFFFFFE),
  sunken: Color(0xFFEAF0FC),
  text: Color(0xFF13235B),
  muted: Color(0xFF4A5680),
  outline: Color(0xFFD5DEF5),
  primary: Color(0xFF2B4FBF),
  onPrimary: Color(0xFFFFFFFF),
);

const DVThemeColors navyDark = DVThemeColors(
  background: Color(0xFF0D173D),
  surface: Color(0xFF14214F),
  sunken: Color(0xFF1B2A60),
  text: Color(0xFFF2F5FF),
  muted: Color(0xFFB7C3E8),
  outline: Color(0xFF2A3A75),
  primary: Color(0xFF9DB4F2),
  onPrimary: Color(0xFF0D173D),
);

void main() {
  for (final (Brightness brightness, DVThemeColors colors) in <(Brightness, DVThemeColors)>[
    (Brightness.light, navyLight),
    (Brightness.dark, navyDark),
  ]) {
    test('every role a surface paints with comes from the project ($brightness)', () {
      final ThemeData theme = dvProjectTheme(
        dartvelDefaultTheme(brightness, fontPackage: null),
        colors,
      );
      final ColorScheme scheme = theme.colorScheme;
      expect(theme.brightness, brightness);
      expect(theme.scaffoldBackgroundColor, colors.background);
      expect(theme.canvasColor, colors.surface);
      expect(theme.cardColor, colors.surface);
      expect(scheme.surface, colors.surface);
      expect(scheme.onSurface, colors.text);
      expect(scheme.onSurfaceVariant, colors.muted);
      expect(scheme.primary, colors.primary);
      expect(scheme.onPrimary, colors.onPrimary);
      expect(scheme.outline, colors.outline);
      // Every raised container is the project's, not Material's tint of a
      // seed the project never chose.
      for (final Color container in <Color>[
        scheme.surfaceContainerLowest,
        scheme.surfaceContainerLow,
        scheme.surfaceContainer,
        scheme.surfaceContainerHigh,
      ]) {
        expect(container, colors.surface);
      }
      expect(scheme.surfaceContainerHighest, colors.sunken);
      expect(theme.textTheme.bodyMedium?.color, colors.text);
      expect(theme.textTheme.titleSmall?.color, colors.text);
      // The framework's other defaults (its scrollbars, its font) stay.
      expect(theme.scrollbarTheme.thumbVisibility?.resolve(<WidgetState>{}), isTrue);
    });
  }

  test('a colour the project leaves out keeps the base theme\'s', () {
    final ThemeData base = dartvelDefaultTheme(.light, fontPackage: null);
    final ThemeData theme =
        dvProjectTheme(base, const DVThemeColors(primary: Color(0xFF2B4FBF)));
    expect(theme.colorScheme.primary, const Color(0xFF2B4FBF));
    expect(theme.scaffoldBackgroundColor, base.scaffoldBackgroundColor);
    expect(theme.colorScheme.surface, base.colorScheme.surface);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('a link preview card is painted in the project theme ($brightness)',
        (WidgetTester tester) async {
      final DVThemeColors colors = brightness == Brightness.dark ? navyDark : navyLight;
      DVLinkSummaries.load = (String href) async => const DVLinkPreviewData(
            url: 'https://www.sigmadev.digital',
            title: 'SigmaDev Digital',
            siteName: 'SigmaDev',
          );
      addTearDown(DVLinkSummaries.reset);
      final GoRouter router = GoRouter(
        routes: <RouteBase>[
          GoRoute(
            path: '/',
            builder: (BuildContext context, GoRouterState state) => const Scaffold(
              body: Center(
                child: DVNavLink.external('https://www.sigmadev.digital',
                    child: DVText('Made by SigmaDev Digital')),
              ),
            ),
          ),
        ],
      );
      DVNavigation.attach(router);
      addTearDown(DVNavigation.detach);
      await tester.pumpWidget(MaterialApp.router(
        theme: dvProjectTheme(dartvelDefaultTheme(.light, fontPackage: null), navyLight),
        darkTheme: dvProjectTheme(dartvelDefaultTheme(.dark, fontPackage: null), navyDark),
        themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        routerConfig: router,
      ));
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Made by SigmaDev Digital')));
      await tester.pump(dvLinkPreviewDelay + const Duration(milliseconds: 50));
      await tester.idle();
      await tester.pump();
      await tester.pump();

      final Finder title = find.text('SigmaDev Digital');
      expect(title, findsOneWidget);
      final Material frame = tester
          .widgetList<Material>(find.ancestor(of: title, matching: find.byType(Material)))
          .firstWhere((Material material) => material.elevation == 12);
      final Color painted =
          frame.color ?? Theme.of(tester.element(find.byWidget(frame))).canvasColor;
      expect(painted, colors.surface);
      final Container band = tester
          .widgetList<Container>(find.ancestor(
              of: find.text('https://www.sigmadev.digital'), matching: find.byType(Container)))
          .firstWhere((Container container) => container.color != null);
      expect(band.color, colors.sunken);
      expect(tester.widget<Text>(title).style?.color, colors.text);
      expect(Theme.of(tester.element(title)).colorScheme.onSurface, colors.text);
    });
  }
}
