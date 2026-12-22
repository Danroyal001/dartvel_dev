// `DV.Theme.setMode(...)` has to redraw the running application.
//
// It stored the mode in a static field and nothing read it again: the
// generated root is `MaterialApp.router(..., themeMode: .system, ...)`, built
// once by `DV.run`, so choosing dark in a settings screen changed a value no
// widget depended on. App builders on 3.50.8 saw the new mode only after a
// reload, and the example app had grown its own `Appearance` global to work
// round it.
//
// These start the application the way `DV.run` does, with the root the
// generator writes, and look at the theme a page is actually drawn in.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What `ClientGenerator` writes for a project with no `@DVAppRoot`.
Widget _generatedRoot(GoRouter router) => MaterialApp.router(
  title: 'Theme App',
  theme: dartvelDefaultTheme(.light),
  darkTheme: dartvelDefaultTheme(.dark),
  themeMode: .system,
  routerConfig: router,
);

GoRouter _router(Widget Function(BuildContext context) page) => GoRouter(
  routes: <RouteBase>[
    GoRoute(
      path: '/',
      builder: (BuildContext context, GoRouterState _) => page(context),
    ),
  ],
);

const Key _pageKey = ValueKey<String>('page');

Brightness _drawnIn(WidgetTester tester) =>
    Theme.of(tester.element(find.byKey(_pageKey))).brightness;

void main() {
  tearDown(() {
    DV.Theme.setMode(.system);
    dvResetApplicationEntryForTest();
  });

  testWidgets(
    'setMode(dark) redraws the generated root in dark on the next frame',
    (WidgetTester tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = .light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final GoRouter router = _router(
        (BuildContext _) =>
            const KeyedSubtree(key: _pageKey, child: DVText('Home')),
      );
      await dvRunApplication(
        const <String>[],
        root: () => _generatedRoot(router),
      );
      await tester.pumpAndSettle();
      expect(_drawnIn(tester), Brightness.light);

      DV.Theme.setMode(.dark);
      await tester.pumpAndSettle();
      expect(_drawnIn(tester), Brightness.dark);

      DV.Theme.setMode(.light);
      await tester.pumpAndSettle();
      expect(_drawnIn(tester), Brightness.light);
    },
  );

  testWidgets(
    'system follows the device again, and light wins over a dark device',
    (WidgetTester tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = .dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final GoRouter router = _router(
        (BuildContext _) =>
            const KeyedSubtree(key: _pageKey, child: DVText('Home')),
      );
      await dvRunApplication(
        const <String>[],
        root: () => _generatedRoot(router),
      );
      await tester.pumpAndSettle();
      expect(_drawnIn(tester), Brightness.dark);

      DV.Theme.setMode(.light);
      await tester.pumpAndSettle();
      expect(_drawnIn(tester), Brightness.light);

      DV.Theme.setMode(.system);
      await tester.pumpAndSettle();
      expect(_drawnIn(tester), Brightness.dark);
    },
  );

  testWidgets(
    'switching keeps the page: same route, same state, no rebuilt router',
    (WidgetTester tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = .light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      int routers = 0;
      final GoRouter router = _router(
        (BuildContext _) =>
            const KeyedSubtree(key: _pageKey, child: DVText('Home')),
      );
      await dvRunApplication(
        const <String>[],
        root: () {
          routers++;
          return _generatedRoot(router);
        },
      );
      await tester.pumpAndSettle();
      final Element page = tester.element(find.byKey(_pageKey));

      DV.Theme.setMode(.dark);
      await tester.pumpAndSettle();
      expect(
        routers,
        1,
        reason: 'the root is built once; a new router would lose the route',
      );
      expect(tester.element(find.byKey(_pageKey)), same(page));
    },
  );

  testWidgets('a widget that watches the mode rebuilds with it', (
    WidgetTester tester,
  ) async {
    final GoRouter router = _router(
      (BuildContext context) => const _ModeLabel(key: _pageKey),
    );
    await dvRunApplication(
      const <String>[],
      root: () => _generatedRoot(router),
    );
    await tester.pumpAndSettle();
    expect(find.text('system'), findsOneWidget);

    DV.Theme.setMode(.dark);
    await tester.pump();
    expect(find.text('dark'), findsOneWidget);
  });
}

class _ModeLabel extends StatelessWidget {
  const _ModeLabel({super.key});

  @override
  Widget build(BuildContext context) => DVText(DV.Theme.watch(context).name);
}
